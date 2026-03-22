import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/estimate.dart';
import '../models/doctor.dart';
import '../models/patient.dart';
import '../models/treatment.dart';

class DatabaseHelper {
  DatabaseHelper._();

  static final DatabaseHelper instance = DatabaseHelper._();
  static Database? _database;

  Future<Database> get database async {
    if (_database != null) {
      await ensureDefaults();
      return _database!;
    }
    _database = await _initDb();
    await ensureDefaults();
    return _database!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'odonto_presupuestos.db');

    return openDatabase(
      path,
      version: 5,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) async {
        await _ensureSchemaCompatibility(db);
      },
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE doctores (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE pacientes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        doctor_id INTEGER,
        telefono TEXT,
        notas TEXT,
        FOREIGN KEY (doctor_id) REFERENCES doctores (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE tratamientos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        precio REAL NOT NULL,
        color_hex TEXT,
        icono TEXT,
        pieza_tipo TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE presupuestos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        paciente_id INTEGER NOT NULL,
        fecha TEXT NOT NULL,
        total REAL NOT NULL,
        FOREIGN KEY (paciente_id) REFERENCES pacientes (id)
      )
    ''');

    await db.execute('''
      CREATE TABLE presupuesto_detalle (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        presupuesto_id INTEGER NOT NULL,
        tratamiento_id INTEGER NOT NULL,
        cantidad INTEGER NOT NULL,
        precio_unitario REAL NOT NULL,
        pieza_dental TEXT,
        FOREIGN KEY (presupuesto_id) REFERENCES presupuestos (id),
        FOREIGN KEY (tratamiento_id) REFERENCES tratamientos (id)
      )
    ''');

    await _seedTreatments(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE presupuesto_detalle ADD COLUMN pieza_dental TEXT');
    }
    if (oldVersion < 3) {
      await _ensureSchemaCompatibility(db);
    }
    if (oldVersion < 4) {
      await _ensureSchemaCompatibility(db);
    }
    if (oldVersion < 5) {
      await _ensureSchemaCompatibility(db);
    }
  }

  Future<void> _ensureSchemaCompatibility(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS doctores (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL
      )
    ''');

    final hasDoctorId = await _columnExists(db, 'pacientes', 'doctor_id');
    if (!hasDoctorId) {
      await db.execute('ALTER TABLE pacientes ADD COLUMN doctor_id INTEGER');
    }

    final hasPhone = await _columnExists(db, 'pacientes', 'telefono');
    if (!hasPhone) {
      await db.execute('ALTER TABLE pacientes ADD COLUMN telefono TEXT');
    }

    final hasNotes = await _columnExists(db, 'pacientes', 'notas');
    if (!hasNotes) {
      await db.execute('ALTER TABLE pacientes ADD COLUMN notas TEXT');
    }

    final hasColorHex = await _columnExists(db, 'tratamientos', 'color_hex');
    if (!hasColorHex) {
      await db.execute('ALTER TABLE tratamientos ADD COLUMN color_hex TEXT');
    }

    final hasIcon = await _columnExists(db, 'tratamientos', 'icono');
    if (!hasIcon) {
      await db.execute('ALTER TABLE tratamientos ADD COLUMN icono TEXT');
    }

    final hasPieceType = await _columnExists(db, 'tratamientos', 'pieza_tipo');
    if (!hasPieceType) {
      await db.execute('ALTER TABLE tratamientos ADD COLUMN pieza_tipo TEXT');
    }
  }

  Future<bool> _columnExists(Database db, String tableName, String columnName) async {
    final rows = await db.rawQuery('PRAGMA table_info($tableName)');
    return rows.any((row) => (row['name'] as String?) == columnName);
  }

  Future<void> _seedTreatments(Database db) async {
    const seed = [
      {'nombre': 'Implante dental', 'precio': 750.0, 'pieza_tipo': 'pieza'},
      {'nombre': 'Limpieza dental', 'precio': 60.0, 'pieza_tipo': 'general'},
      {'nombre': 'Corona', 'precio': 320.0, 'pieza_tipo': 'pieza'},
      {'nombre': 'Obturación', 'precio': 85.0, 'pieza_tipo': 'pieza'},
      {'nombre': 'Endodoncia', 'precio': 250.0, 'pieza_tipo': 'pieza'},
      {'nombre': 'Extracción', 'precio': 110.0, 'pieza_tipo': 'pieza'},
      {'nombre': 'Blanqueamiento dental', 'precio': 240.0, 'pieza_tipo': 'general'},
      {'nombre': 'Incrustación', 'precio': 220.0, 'pieza_tipo': 'pieza'},
      {'nombre': 'Prótesis removible', 'precio': 680.0, 'pieza_tipo': 'arcada'},
      {'nombre': 'Prótesis fija', 'precio': 1200.0, 'pieza_tipo': 'sector'},
      {'nombre': 'Ortodoncia (mes)', 'precio': 95.0, 'pieza_tipo': 'general'},
      {'nombre': 'Férula de descarga', 'precio': 180.0, 'pieza_tipo': 'arcada'},
      {'nombre': 'Radiografía periapical', 'precio': 25.0, 'pieza_tipo': 'pieza'},
      {'nombre': 'Tac dental', 'precio': 95.0, 'pieza_tipo': 'general'},
    ];

    for (final treatment in seed) {
      await db.insert('tratamientos', treatment);
    }
  }

  Future<void> ensureDefaults() async {
    final db = _database;
    if (db == null) return;

    const defaultDoctorName = 'Doctor principal';
    const defaultPatientName = 'Paciente general';
    const defaultTreatments = [
      {
        'nombre': 'Implante dental',
        'precio': 750.0,
        'color_hex': '0E7C7B',
        'icono': 'implant',
        'pieza_tipo': 'pieza',
      },
      {
        'nombre': 'Limpieza dental',
        'precio': 60.0,
        'color_hex': '2A9D8F',
        'icono': 'cleaning',
        'pieza_tipo': 'general',
      },
      {
        'nombre': 'Corona',
        'precio': 320.0,
        'color_hex': '3A86FF',
        'icono': 'crown',
        'pieza_tipo': 'pieza',
      },
      {
        'nombre': 'Obturación',
        'precio': 85.0,
        'color_hex': '111111',
        'icono': 'caries',
        'pieza_tipo': 'pieza',
      },
      {
        'nombre': 'Endodoncia',
        'precio': 250.0,
        'color_hex': '8338EC',
        'icono': 'root',
        'pieza_tipo': 'pieza',
      },
      {
        'nombre': 'Extracción',
        'precio': 110.0,
        'color_hex': 'D90429',
        'icono': 'extraction',
        'pieza_tipo': 'pieza',
      },
      {
        'nombre': 'Blanqueamiento dental',
        'precio': 240.0,
        'color_hex': '8ECAE6',
        'icono': 'whitening',
        'pieza_tipo': 'general',
      },
      {
        'nombre': 'Incrustación',
        'precio': 220.0,
        'color_hex': '6C757D',
        'icono': 'restoration',
        'pieza_tipo': 'pieza',
      },
      {
        'nombre': 'Prótesis removible',
        'precio': 680.0,
        'color_hex': '6D597A',
        'icono': 'prosthesis',
        'pieza_tipo': 'arcada',
      },
      {
        'nombre': 'Prótesis fija',
        'precio': 1200.0,
        'color_hex': '355070',
        'icono': 'prosthesis',
        'pieza_tipo': 'sector',
      },
      {
        'nombre': 'Ortodoncia (mes)',
        'precio': 95.0,
        'color_hex': '4D908E',
        'icono': 'ortho',
        'pieza_tipo': 'general',
      },
      {
        'nombre': 'Férula de descarga',
        'precio': 180.0,
        'color_hex': '7D8597',
        'icono': 'guard',
        'pieza_tipo': 'arcada',
      },
      {
        'nombre': 'Radiografía periapical',
        'precio': 25.0,
        'color_hex': 'ADB5BD',
        'icono': 'xray',
        'pieza_tipo': 'pieza',
      },
      {
        'nombre': 'Tac dental',
        'precio': 95.0,
        'color_hex': '6C757D',
        'icono': 'scan',
        'pieza_tipo': 'general',
      },
    ];

    int? defaultDoctorId;
    final doctorCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM doctores'));
    if ((doctorCount ?? 0) == 0) {
      defaultDoctorId = await db.insert('doctores', {'nombre': defaultDoctorName});
    } else {
      final doctorRows = await db.query('doctores', columns: ['id'], orderBy: 'id ASC', limit: 1);
      if (doctorRows.isNotEmpty) {
        defaultDoctorId = doctorRows.first['id'] as int;
      }
    }

    final patientCount = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM pacientes'));
    if ((patientCount ?? 0) == 0) {
      await db.insert('pacientes', {'nombre': defaultPatientName, 'doctor_id': defaultDoctorId});
    }

    for (final treatment in defaultTreatments) {
      final exists = Sqflite.firstIntValue(
        await db.rawQuery(
          'SELECT COUNT(*) FROM tratamientos WHERE LOWER(nombre) = LOWER(?)',
          [treatment['nombre']],
        ),
      );
      if ((exists ?? 0) == 0) {
        await db.insert('tratamientos', treatment);
      } else {
        await db.update(
          'tratamientos',
          {
            'color_hex': treatment['color_hex'],
            'icono': treatment['icono'],
            'pieza_tipo': treatment['pieza_tipo'],
          },
          where: 'LOWER(nombre) = LOWER(?) AND (color_hex IS NULL OR icono IS NULL OR pieza_tipo IS NULL)',
          whereArgs: [treatment['nombre']],
        );
      }
    }
  }

  Future<List<Doctor>> getDoctors({String? query}) async {
    final db = await database;
    final where = query != null && query.trim().isNotEmpty ? 'nombre LIKE ?' : null;
    final whereArgs = where != null ? ['%${query!.trim()}%'] : null;

    final rows = await db.query(
      'doctores',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'nombre ASC',
    );
    return rows.map(Doctor.fromMap).toList();
  }

  Future<int> insertDoctor(Doctor doctor) async {
    final db = await database;
    return db.insert('doctores', doctor.toMap()..remove('id'));
  }

  Future<List<Patient>> getPatients({String? query, int? doctorId}) async {
    final db = await database;
    final clauses = <String>[];
    final whereArgs = <Object?>[];

    if (query != null && query.trim().isNotEmpty) {
      clauses.add('nombre LIKE ?');
      whereArgs.add('%${query.trim()}%');
    }
    if (doctorId != null) {
      clauses.add('(doctor_id = ? OR doctor_id IS NULL)');
      whereArgs.add(doctorId);
    }

    final where = clauses.isEmpty ? null : clauses.join(' AND ');

    final rows = await db.query(
      'pacientes',
      where: where,
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: 'nombre ASC',
    );
    return rows.map(Patient.fromMap).toList();
  }

  Future<Patient?> getPatientById(int patientId) async {
    final db = await database;
    final rows = await db.query(
      'pacientes',
      where: 'id = ?',
      whereArgs: [patientId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Patient.fromMap(rows.first);
  }

  Future<int> insertPatient(Patient patient, {int? doctorId}) async {
    final db = await database;
    final map = patient.toMap()..remove('id');
    map['doctor_id'] = doctorId;
    return db.insert('pacientes', map);
  }

  Future<int> updatePatient(Patient patient) async {
    if (patient.id == null) return 0;
    final db = await database;
    return db.update(
      'pacientes',
      patient.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [patient.id],
    );
  }

  Future<List<Treatment>> getTreatments({String? query}) async {
    final db = await database;
    final where = query != null && query.trim().isNotEmpty ? 'nombre LIKE ?' : null;
    final whereArgs = where != null ? ['%${query!.trim()}%'] : null;

    final rows = await db.query(
      'tratamientos',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'nombre ASC',
    );
    return rows.map(Treatment.fromMap).toList();
  }

  Future<int> insertTreatment(Treatment treatment) async {
    final db = await database;
    return db.insert('tratamientos', treatment.toMap()..remove('id'));
  }

  Future<int> updateTreatment(Treatment treatment) async {
    final db = await database;
    return db.update(
      'tratamientos',
      treatment.toMap()..remove('id'),
      where: 'id = ?',
      whereArgs: [treatment.id],
    );
  }

  Future<int> deleteTreatment(int id) async {
    final db = await database;
    return db.delete('tratamientos', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> insertEstimate({
    required int patientId,
    required DateTime date,
    required List<EstimateDetail> details,
  }) async {
    final db = await database;

    return db.transaction((txn) async {
      final total = details.fold<double>(0, (sum, item) => sum + item.lineTotal);

      final estimateId = await txn.insert('presupuestos', {
        'paciente_id': patientId,
        'fecha': date.toIso8601String(),
        'total': total,
      });

      for (final detail in details) {
        await txn.insert('presupuesto_detalle', {
          'presupuesto_id': estimateId,
          'tratamiento_id': detail.treatmentId,
          'cantidad': detail.quantity,
          'precio_unitario': detail.unitPrice,
          'pieza_dental': detail.toothCode,
        });
      }

      return estimateId;
    });
  }

  Future<void> updateEstimate({
    required int estimateId,
    required int patientId,
    required DateTime date,
    required List<EstimateDetail> details,
  }) async {
    final db = await database;

    await db.transaction((txn) async {
      final total = details.fold<double>(0, (sum, item) => sum + item.lineTotal);

      await txn.update(
        'presupuestos',
        {
          'paciente_id': patientId,
          'fecha': date.toIso8601String(),
          'total': total,
        },
        where: 'id = ?',
        whereArgs: [estimateId],
      );

      await txn.delete('presupuesto_detalle', where: 'presupuesto_id = ?', whereArgs: [estimateId]);

      for (final detail in details) {
        await txn.insert('presupuesto_detalle', {
          'presupuesto_id': estimateId,
          'tratamiento_id': detail.treatmentId,
          'cantidad': detail.quantity,
          'precio_unitario': detail.unitPrice,
          'pieza_dental': detail.toothCode,
        });
      }
    });
  }

  Future<List<EstimateSummary>> getEstimates({
    int? patientId,
    String? patientFilter,
    String? doctorFilter,
    String orderBy = 'fecha',
    bool descending = true,
  }) async {
    final db = await database;

    final clauses = <String>[];
    final whereArgs = <Object?>[];

    if (patientId != null) {
      clauses.add('pr.paciente_id = ?');
      whereArgs.add(patientId);
    }

    final normalizedPatientFilter = patientFilter?.trim() ?? '';
    final normalizedDoctorFilter = doctorFilter?.trim() ?? '';

    if (normalizedPatientFilter.isNotEmpty &&
        normalizedDoctorFilter.isNotEmpty &&
        normalizedPatientFilter.toLowerCase() == normalizedDoctorFilter.toLowerCase()) {
      final query = '%$normalizedPatientFilter%';
      clauses.add('(p.nombre LIKE ? OR COALESCE(d.nombre, \'\') LIKE ?)');
      whereArgs
        ..add(query)
        ..add(query);
    } else {
      if (normalizedPatientFilter.isNotEmpty) {
        clauses.add('p.nombre LIKE ?');
        whereArgs.add('%$normalizedPatientFilter%');
      }
      if (normalizedDoctorFilter.isNotEmpty) {
        clauses.add('COALESCE(d.nombre, \'\') LIKE ?');
        whereArgs.add('%$normalizedDoctorFilter%');
      }
    }

    final orderColumn = switch (orderBy) {
      'paciente' => 'p.nombre',
      'doctor' => 'd.nombre',
      'total' => 'pr.total',
      _ => 'pr.fecha',
    };
    final orderDirection = descending ? 'DESC' : 'ASC';
    final where = clauses.isEmpty ? '' : 'WHERE ${clauses.join(' AND ')}';

    final rows = await db.rawQuery(
      '''
      SELECT pr.id, pr.paciente_id, p.nombre AS paciente_nombre, d.nombre AS doctor_nombre, pr.fecha, pr.total
      FROM presupuestos pr
      INNER JOIN pacientes p ON p.id = pr.paciente_id
      LEFT JOIN doctores d ON d.id = p.doctor_id
      $where
      ORDER BY $orderColumn $orderDirection, pr.id DESC
      ''',
      whereArgs.isEmpty ? null : whereArgs,
    );

    return rows.map(EstimateSummary.fromMap).toList();
  }

  Future<EstimateSummary?> getEstimateSummary(int estimateId) async {
    final db = await database;

    final rows = await db.rawQuery(
      '''
      SELECT pr.id, pr.paciente_id, p.nombre AS paciente_nombre, d.nombre AS doctor_nombre, pr.fecha, pr.total
      FROM presupuestos pr
      INNER JOIN pacientes p ON p.id = pr.paciente_id
      LEFT JOIN doctores d ON d.id = p.doctor_id
      WHERE pr.id = ?
      LIMIT 1
      ''',
      [estimateId],
    );

    if (rows.isEmpty) return null;
    return EstimateSummary.fromMap(rows.first);
  }

  Future<List<EstimateDetailView>> getEstimateDetails(int estimateId) async {
    final db = await database;

    final rows = await db.rawQuery(
      '''
      SELECT pd.id, pd.tratamiento_id, t.nombre AS tratamiento_nombre, pd.cantidad, pd.precio_unitario, pd.pieza_dental
      FROM presupuesto_detalle pd
      INNER JOIN tratamientos t ON t.id = pd.tratamiento_id
      WHERE pd.presupuesto_id = ?
      ORDER BY pd.id ASC
      ''',
      [estimateId],
    );

    return rows.map(EstimateDetailView.fromMap).toList();
  }

  Future<void> deleteEstimate(int estimateId) async {
    final db = await database;

    await db.transaction((txn) async {
      await txn.delete('presupuesto_detalle', where: 'presupuesto_id = ?', whereArgs: [estimateId]);
      await txn.delete('presupuestos', where: 'id = ?', whereArgs: [estimateId]);
    });
  }
}
