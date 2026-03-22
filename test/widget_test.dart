import 'package:flutter_test/flutter_test.dart';
import 'package:odontopresupuesto_voice/models/treatment.dart';
import 'package:odontopresupuesto_voice/services/text_parser_service.dart';

void main() {
  test('Parser detecta tratamientos y cantidades', () {
    final parser = TextParserService.instance;
    final treatments = [
      const Treatment(id: 1, name: 'Implante dental', price: 750),
      const Treatment(id: 2, name: 'Limpieza dental', price: 60),
      const Treatment(id: 3, name: 'Corona', price: 320),
    ];

    final result = parser.parseTranscription(
      transcribedText: 'dos implantes en 46, limpieza y corona',
      availableTreatments: treatments,
    );

    expect(result.length, 3);
    final implante = result.firstWhere((item) => item.treatment.id == 1);
    expect(implante.quantity, 2);
    expect(implante.note, 'Pieza 46');
  });
}
