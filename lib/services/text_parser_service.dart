import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/estimate.dart';
import '../models/treatment.dart';

class TextParserService {
  TextParserService._();

  static final TextParserService instance = TextParserService._();
  static const String _aiApiUrl = String.fromEnvironment('AI_INTERPRETER_API_URL');
  static const String _aiApiKey = String.fromEnvironment('AI_INTERPRETER_API_KEY');
  static const String _aiModel = String.fromEnvironment('AI_INTERPRETER_MODEL', defaultValue: 'gpt-4o-mini');
  String? _lastAiError;
  ParseSource _lastParseSource = ParseSource.localOnly;

  static const Set<String> _validFdiToothCodes = {
    '11', '12', '13', '14', '15', '16', '17', '18',
    '21', '22', '23', '24', '25', '26', '27', '28',
    '31', '32', '33', '34', '35', '36', '37', '38',
    '41', '42', '43', '44', '45', '46', '47', '48',
  };

  static const Map<String, String> _spokenFdiToothCode = {
    'once': '11',
    'doce': '12',
    'trece': '13',
    'catorce': '14',
    'quince': '15',
    'dieciseis': '16',
    'diecisiete': '17',
    'dieciocho': '18',
    'veintiuno': '21',
    'veintidos': '22',
    'veintitres': '23',
    'veinticuatro': '24',
    'veinticinco': '25',
    'veintiseis': '26',
    'veintisiete': '27',
    'veintiocho': '28',
    'treinta y uno': '31',
    'treinta y dos': '32',
    'treinta y tres': '33',
    'treinta y cuatro': '34',
    'treinta y cinco': '35',
    'treinta y seis': '36',
    'treinta y siete': '37',
    'treinta y ocho': '38',
    'cuarenta y uno': '41',
    'cuarenta y dos': '42',
    'cuarenta y tres': '43',
    'cuarenta y cuatro': '44',
    'cuarenta y cinco': '45',
    'cuarenta y seis': '46',
    'cuarenta y siete': '47',
    'cuarenta y ocho': '48',
  };

  static const Map<String, int> _wordToNumber = {
    'un': 1,
    'una': 1,
    'uno': 1,
    'dos': 2,
    'tres': 3,
    'cuatro': 4,
    'cinco': 5,
    'seis': 6,
    'siete': 7,
    'ocho': 8,
    'nueve': 9,
    'diez': 10,
  };

  static const Map<String, List<String>> _synonymByCanonical = {
    'implante': ['implante', 'implantes', 'poner implante', 'colocar implante'],
    'limpieza': ['limpieza', 'profilaxis', 'higiene dental'],
    'corona': ['corona', 'coronas', 'funda dental'],
    'obturacion': ['obturacion', 'obturación', 'empaste', 'empastes'],
    'endodoncia': ['endodoncia', 'tratamiento de conducto', 'conducto'],
    'extraccion': ['extraccion', 'extracción', 'sacar muela', 'extraccion dental'],
    'blanqueamiento': ['blanqueamiento', 'blanqueamiento dental'],
    'protesis': ['protesis', 'prótesis', 'dentadura'],
  };

  bool get isAiEnhancerEnabled => _aiApiUrl.trim().isNotEmpty && _aiApiKey.trim().isNotEmpty;
  String? get lastAiError => _lastAiError;
  ParseSource get lastParseSource => _lastParseSource;

  String get aiAvailabilityMessage {
    if (_aiApiUrl.trim().isEmpty) {
      return 'IA desactivada: falta AI_INTERPRETER_API_URL';
    }
    if (_aiApiKey.trim().isEmpty) {
      return 'IA desactivada: falta AI_INTERPRETER_API_KEY';
    }
    return 'IA configurada correctamente';
  }

  Future<List<ParsedTreatment>> parseTranscriptionSmart({
    required String transcribedText,
    required List<Treatment> availableTreatments,
  }) async {
    _lastAiError = null;

    if (!isAiEnhancerEnabled) {
      final local = parseTranscription(
        transcribedText: transcribedText,
        availableTreatments: availableTreatments,
      );
      _lastParseSource = ParseSource.localOnly;
      _lastAiError = aiAvailabilityMessage;
      return local;
    }

    try {
      final ai = await _parseWithAi(
        transcribedText: transcribedText,
        availableTreatments: availableTreatments,
      );

      if (ai.isNotEmpty) {
        _lastParseSource = ParseSource.aiOnly;
        return ai;
      }

      _lastParseSource = ParseSource.localFallback;
      _lastAiError ??= 'La IA no devolvió resultados útiles.';
      return parseTranscription(
        transcribedText: transcribedText,
        availableTreatments: availableTreatments,
      );
    } catch (e) {
      _lastParseSource = ParseSource.localFallback;
      _lastAiError = e.toString();
      return parseTranscription(
        transcribedText: transcribedText,
        availableTreatments: availableTreatments,
      );
    }
  }

  List<ParsedTreatment> parseTranscription({
    required String transcribedText,
    required List<Treatment> availableTreatments,
  }) {
    final normalizedText = _normalize(transcribedText);
    if (normalizedText.isEmpty) return [];

    final structured = _parseStructuredPairs(
      transcribedText: transcribedText,
      availableTreatments: availableTreatments,
    );
    if (structured.isNotEmpty) {
      return _mergeByTreatment(structured);
    }

    final matches = <ParsedTreatment>[];
    final segments = _splitSegments(normalizedText);

    for (final segment in segments) {
      final treatmentMentions = _findTreatmentMentions(segment, availableTreatments);
      if (treatmentMentions.isEmpty) continue;

      final toothMentions = _extractToothMentions(segment);

      for (var i = 0; i < treatmentMentions.length; i++) {
        final mention = treatmentMentions[i];
        final prevEnd = i > 0 ? treatmentMentions[i - 1].end : 0;
        final nextStart = i < treatmentMentions.length - 1 ? treatmentMentions[i + 1].start : segment.length;
        final quantityScope = segment.substring(prevEnd, nextStart).trim();

        final teethAfterMention = toothMentions
            .where((tooth) => tooth.position >= mention.end && tooth.position < nextStart)
            .map((tooth) => tooth.code)
            .toSet()
            .toList();

        final teethBeforeMention = toothMentions
            .where((tooth) => tooth.position >= prevEnd && tooth.position < mention.start)
            .map((tooth) => tooth.code)
            .toSet()
            .toList();

        final localToothCodes = teethAfterMention.isNotEmpty
            ? teethAfterMention
            : teethBeforeMention;

        final quantity = _detectQuantity(quantityScope, [mention.alias]) ?? 1;

        if (localToothCodes.isEmpty) {
          if (treatmentMentions.length == 1 && toothMentions.isNotEmpty) {
            for (final toothCode in toothMentions.map((t) => t.code).toSet()) {
              matches.add(
                ParsedTreatment(
                  treatment: mention.treatment,
                  quantity: quantity,
                  note: 'Pieza $toothCode',
                ),
              );
            }
            continue;
          }

          matches.add(
            ParsedTreatment(
              treatment: mention.treatment,
              quantity: quantity,
              note: null,
            ),
          );
          continue;
        }

        for (final toothCode in localToothCodes) {
          matches.add(
            ParsedTreatment(
              treatment: mention.treatment,
              quantity: quantity,
              note: 'Pieza $toothCode',
            ),
          );
        }
      }
    }

    return _mergeByTreatment(matches);
  }

  List<ParsedTreatment> _parseStructuredPairs({
    required String transcribedText,
    required List<Treatment> availableTreatments,
  }) {
    final pairPattern = RegExp(
      r'\b(tratamiento|pieza|cantidad)\s*:\s*([^,;\n]+)',
      caseSensitive: false,
    );

    final matches = pairPattern.allMatches(transcribedText).toList();
    if (matches.isEmpty) return const [];

    String? treatmentRaw;
    int? quantityRaw;
    final teeth = <String>[];
    final parsed = <ParsedTreatment>[];

    void flushCurrent() {
      if (treatmentRaw == null || treatmentRaw!.trim().isEmpty) {
        treatmentRaw = null;
        quantityRaw = null;
        teeth.clear();
        return;
      }

      final treatment = _resolveTreatmentByName(treatmentRaw!, availableTreatments);
      if (treatment == null) {
        treatmentRaw = null;
        quantityRaw = null;
        teeth.clear();
        return;
      }

      final sanitizedQuantity = _sanitizeQuantity(quantityRaw, teeth: teeth);
      final uniqueTeeth = teeth.toSet().toList();
      if (uniqueTeeth.isEmpty) {
        parsed.add(
          ParsedTreatment(
            treatment: treatment,
            quantity: sanitizedQuantity,
          ),
        );
      } else {
        for (final tooth in uniqueTeeth) {
          parsed.add(
            ParsedTreatment(
              treatment: treatment,
              quantity: sanitizedQuantity,
              note: 'Pieza $tooth',
            ),
          );
        }
      }

      treatmentRaw = null;
      quantityRaw = null;
      teeth.clear();
    }

    for (final match in matches) {
      final key = _normalize(match.group(1) ?? '');
      final value = (match.group(2) ?? '').trim();
      if (value.isEmpty) continue;

      if (key == 'tratamiento') {
        if (treatmentRaw != null) {
          flushCurrent();
        }
        treatmentRaw = value;
        continue;
      }

      if (key == 'cantidad') {
        final digits = RegExp(r'\d+').firstMatch(value)?.group(0);
        if (digits != null) {
          quantityRaw = int.tryParse(digits);
        } else {
          quantityRaw = _wordToNumber[_normalize(value)];
        }
        continue;
      }

      if (key == 'pieza') {
        final normalizedValue = _normalize(value);
        final codes = _extractToothMentions(normalizedValue).map((item) => item.code);
        for (final code in codes) {
          if (_validFdiToothCodes.contains(code)) {
            teeth.add(code);
          }
        }
      }
    }

    flushCurrent();
    return parsed;
  }

  Future<List<ParsedTreatment>> _parseWithAi({
    required String transcribedText,
    required List<Treatment> availableTreatments,
  }) async {
    final endpoint = _aiApiUrl.trim();
    if (endpoint.isEmpty) return [];

    final treatmentNames = availableTreatments.map((t) => t.name).toList();

    final payload = {
      'model': _aiModel,
      'temperature': 0,
      'messages': [
        {
          'role': 'system',
          'content':
              'Eres un asistente odontologico. Extrae tratamientos y piezas FDI de 2 digitos. Devuelve solo JSON valido con forma {"items":[{"treatment":"...","quantity":1,"teeth":["11","12"]}]}. Si no hay datos, items vacio.',
        },
        {
          'role': 'user',
          'content':
              'Texto: "$transcribedText". Tratamientos permitidos: ${treatmentNames.join(', ')}. Usa solo tratamientos permitidos o sinonimos claros.',
        },
      ],
    };

    final headers = <String, String>{
      'Content-Type': 'application/json',
    };
    if (_aiApiKey.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${_aiApiKey.trim()}';
    }

    final response = await http
        .post(
          Uri.parse(endpoint),
          headers: headers,
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 5));

    if (response.statusCode < 200 || response.statusCode >= 300) {
      _lastAiError = 'Error IA HTTP ${response.statusCode}';
      return [];
    }

    final decoded = jsonDecode(response.body);
    final items = _extractAiItems(decoded);
    if (items.isEmpty) {
      _lastAiError = 'Respuesta IA sin items válidos';
      return [];
    }

    final parsed = <ParsedTreatment>[];
    for (final raw in items) {
      final treatmentRaw = (raw['treatment'] ?? raw['name'] ?? '').toString();
      final treatment = _resolveTreatmentByName(treatmentRaw, availableTreatments);
      if (treatment == null) continue;

      final quantityRaw = raw['quantity'];
      final quantity = quantityRaw is num ? quantityRaw.toInt() : int.tryParse(quantityRaw?.toString() ?? '') ?? 1;

      final teeth = _extractTeethFromAiItem(raw);
      final sanitizedQuantity = _sanitizeQuantity(quantity, teeth: teeth);
      if (teeth.isEmpty) {
        parsed.add(
          ParsedTreatment(
            treatment: treatment,
            quantity: sanitizedQuantity,
          ),
        );
        continue;
      }

      for (final tooth in teeth) {
        parsed.add(
          ParsedTreatment(
            treatment: treatment,
            quantity: sanitizedQuantity,
            note: 'Pieza $tooth',
          ),
        );
      }
    }

    return _mergeByTreatment(parsed);
  }

  List<Map<String, dynamic>> _extractAiItems(dynamic decodedBody) {
    dynamic root = decodedBody;

    if (root is Map<String, dynamic> && root['choices'] is List && (root['choices'] as List).isNotEmpty) {
      final firstChoice = (root['choices'] as List).first;
      if (firstChoice is Map<String, dynamic>) {
        final content = firstChoice['message'] is Map<String, dynamic>
            ? firstChoice['message']['content']
            : firstChoice['text'];
        if (content is String && content.trim().isNotEmpty) {
          try {
            root = jsonDecode(content);
          } catch (_) {
            return [];
          }
        }
      }
    }

    if (root is! Map<String, dynamic>) return [];
    final items = root['items'];
    if (items is! List) return [];

    return items.whereType<Map>().map((item) => item.map((key, value) => MapEntry('$key', value))).toList();
  }

  List<String> _extractTeethFromAiItem(Map<String, dynamic> item) {
    final teeth = <String>[];

    final dynamic teethRaw = item['teeth'];
    if (teethRaw is List) {
      for (final entry in teethRaw) {
        final code = entry.toString().replaceAll(RegExp(r'[^0-9]'), '');
        if (_validFdiToothCodes.contains(code)) {
          teeth.add(code);
        }
      }
    }

    final dynamic singleRaw = item['tooth'];
    if (singleRaw != null) {
      final code = singleRaw.toString().replaceAll(RegExp(r'[^0-9]'), '');
      if (_validFdiToothCodes.contains(code)) {
        teeth.add(code);
      }
    }

    return teeth.toSet().toList();
  }

  Treatment? _resolveTreatmentByName(String rawName, List<Treatment> availableTreatments) {
    final target = _normalize(rawName);
    if (target.isEmpty) return null;

    for (final treatment in availableTreatments) {
      final canonical = _normalize(treatment.name);
      final aliases = _buildAliases(canonical);
      if (aliases.any((alias) => target == alias || target.contains(alias) || alias.contains(target))) {
        return treatment;
      }
    }

    return null;
  }

  List<String> _splitSegments(String text) {
    return text
        .split(RegExp(r'\s*(?:,|;|luego|mas|ademas)\s*'))
        .where((segment) => segment.trim().isNotEmpty)
        .toList();
  }

  List<_TreatmentMention> _findTreatmentMentions(String segment, List<Treatment> treatments) {
    final mentions = <_TreatmentMention>[];

    for (final treatment in treatments) {
      final canonical = _normalize(treatment.name);
      final aliases = _buildAliases(canonical);

      for (final alias in aliases) {
        final pattern = RegExp('(^|\\s)${RegExp.escape(alias)}(\\s|${r'$'})');
        for (final match in pattern.allMatches(segment)) {
          final start = match.start + (match.group(1)?.length ?? 0);
          mentions.add(
            _TreatmentMention(
              treatment: treatment,
              alias: alias,
              start: start,
              end: start + alias.length,
            ),
          );
        }
      }
    }

    mentions.sort((a, b) {
      final startComparison = a.start.compareTo(b.start);
      if (startComparison != 0) return startComparison;
      return b.alias.length.compareTo(a.alias.length);
    });

    final deduped = <_TreatmentMention>[];
    for (final mention in mentions) {
      final alreadyCovered = deduped.any(
        (existing) =>
            existing.treatment.id == mention.treatment.id &&
            mention.start >= existing.start &&
            mention.end <= existing.end,
      );
      if (!alreadyCovered) {
        deduped.add(mention);
      }
    }

    return deduped;
  }

  List<String> _buildAliases(String canonical) {
    final direct = <String>[canonical];

    final baseParts = canonical.split(' ');
    if (baseParts.isNotEmpty) {
      direct.add(baseParts.first);
      if (baseParts.first.endsWith('es')) {
        direct.add(baseParts.first.substring(0, baseParts.first.length - 2));
      } else if (baseParts.first.endsWith('s') && baseParts.first.length > 3) {
        direct.add(baseParts.first.substring(0, baseParts.first.length - 1));
      }
    }

    final synonymEntry = _synonymByCanonical.entries.firstWhere(
      (entry) => canonical.contains(_normalize(entry.key)) || _normalize(entry.key).contains(canonical),
      orElse: () => const MapEntry('', []),
    );

    final synonyms = synonymEntry.value.map(_normalize).toList();
    return {...direct, ...synonyms}.toList();
  }

  int? _detectQuantity(String text, List<String> aliases) {
    for (final alias in aliases) {
      final escapedAlias = RegExp.escape(alias);

      final withDigit = RegExp('(\\d+)\\s+$escapedAlias');
      final digitMatch = withDigit.firstMatch(text);
      if (digitMatch != null) {
        final parsed = int.tryParse(digitMatch.group(1)!);
        final safe = _sanitizeQuantity(parsed, teeth: const []);
        if (safe != 1 || parsed == 1) return safe;
      }

      final withWord = RegExp('([a-záéíóúñ]+)\\s+$escapedAlias');
      final wordMatch = withWord.firstMatch(text);
      if (wordMatch != null) {
        final word = _normalize(wordMatch.group(1)!);
        if (_wordToNumber.containsKey(word)) return _wordToNumber[word];
      }

      final afterAliasDigit = RegExp('$escapedAlias\\s+(\\d+)');
      final afterDigitMatch = afterAliasDigit.firstMatch(text);
      if (afterDigitMatch != null) {
        final parsed = int.tryParse(afterDigitMatch.group(1)!);
        final safe = _sanitizeQuantity(parsed, teeth: const []);
        if (safe != 1 || parsed == 1) return safe;
      }
    }

    return null;
  }

  int _sanitizeQuantity(int? raw, {required List<String> teeth}) {
    final parsed = raw ?? 1;
    if (parsed <= 0) return 1;

    if (_validFdiToothCodes.contains(parsed.toString())) {
      return 1;
    }

    if (teeth.isNotEmpty && parsed > 8) {
      return 1;
    }

    return parsed;
  }

  List<_ToothMention> _extractToothMentions(String text) {
    final found = <_ToothMention>[];

    final contextualPattern = RegExp(
      r'\b(?:en|pieza|diente|muela)\s*(?:numero|número|num|#)?\s*(?:el|la)?\s*(\d{2})\b',
    );
    for (final match in contextualPattern.allMatches(text)) {
      final code = match.group(1);
      if (code != null && _validFdiToothCodes.contains(code)) {
        found.add(_ToothMention(code: code, position: match.start));
      }
    }

    final standalonePattern = RegExp(r'\b(\d{2})\b');
    for (final match in standalonePattern.allMatches(text)) {
      final code = match.group(1);
      if (code != null && _validFdiToothCodes.contains(code)) {
        found.add(_ToothMention(code: code, position: match.start));
      }
    }

    for (final entry in _spokenFdiToothCode.entries) {
      final pattern = RegExp('(^|\\s)${RegExp.escape(entry.key)}(\\s|${r'$'})');
      for (final match in pattern.allMatches(text)) {
        final start = match.start + (match.group(1)?.length ?? 0);
        found.add(_ToothMention(code: entry.value, position: start));
      }
    }

    found.sort((a, b) => a.position.compareTo(b.position));

    final deduped = <_ToothMention>[];
    for (final mention in found) {
      final exists = deduped.any((item) => item.code == mention.code && item.position == mention.position);
      if (!exists) {
        deduped.add(mention);
      }
    }

    return deduped;
  }

  List<ParsedTreatment> _mergeByTreatment(List<ParsedTreatment> parsed) {
    final map = <String, ParsedTreatment>{};

    for (final item in parsed) {
      final key = '${item.treatment.id ?? -1}|${item.note ?? ''}';
      if (!map.containsKey(key)) {
        map[key] = item;
      } else {
        final existing = map[key]!;
        map[key] = ParsedTreatment(
          treatment: existing.treatment,
          quantity: existing.quantity + item.quantity,
          note: existing.note ?? item.note,
        );
      }
    }

    return map.values.toList();
  }

  String _normalize(String value) {
    return value
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('é', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ú', 'u')
        .replaceAll(',', ' ')
        .replaceAll('.', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }
}

class _TreatmentMention {
  final Treatment treatment;
  final String alias;
  final int start;
  final int end;

  const _TreatmentMention({
    required this.treatment,
    required this.alias,
    required this.start,
    required this.end,
  });
}

enum ParseSource {
  localOnly,
  localFallback,
  aiOnly,
  hybrid,
}

class _ToothMention {
  final String code;
  final int position;

  const _ToothMention({
    required this.code,
    required this.position,
  });
}



