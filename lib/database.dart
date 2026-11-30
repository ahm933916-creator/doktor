import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

class ClinicDatabase {
  ClinicDatabase._();
  static final ClinicDatabase instance = ClinicDatabase._();
  Database? _db;

  String? _databasePath;
  String get databasePath => _db?.path ?? _databasePath ?? '';

  Future<void> initialize() async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
    final Directory dir = await getApplicationDocumentsDirectory();
    final config =
        File(p.join(dir.path, 'clinic_manager_database_location.txt'));
    String dbPath;
    if (await config.exists()) {
      final saved = (await config.readAsString()).trim();
      dbPath = saved.isEmpty
          ? p.join(dir.path, 'clinic_manager', 'clinic.db')
          : saved;
    } else {
      dbPath = p.join(dir.path, 'clinic_manager', 'clinic.db');
    }
    final dbDirectory = Directory(p.dirname(dbPath));
    final linkType =
        await FileSystemEntity.type(dbDirectory.path, followLinks: false);
    if (linkType == FileSystemEntityType.link && !await dbDirectory.exists()) {
      throw StateError(
          'مكان قاعدة البيانات غير متاح. تأكد من توصيل القرص الذي يحتوي عليها.');
    }
    if (await config.exists() && !await dbDirectory.exists()) {
      throw StateError(
          'القرص المحدد لقاعدة البيانات غير متصل أو أن المجلد غير موجود.');
    }
    await dbDirectory.create(recursive: true);
    _databasePath = dbPath;
    _db = await openDatabase(
      dbPath,
      version: 10,
      onCreate: (db, version) async {
        await _createSchema(db);
        await _seedUsers(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createV2(db);
          await _seedUsers(db);
        }
        if (oldVersion < 3) {
          await _createV3(db);
        }
        if (oldVersion < 4) {
          await _createV4(db);
        }
        if (oldVersion < 5) {
          await _createV5(db);
        }
        if (oldVersion < 6) {
          await _createV6(db);
        }
        if (oldVersion < 7) {
          await _createV7(db);
        }
        if (oldVersion < 8) {
          await _createV8(db);
        }
        if (oldVersion < 9) {
          await _createV9(db);
        }
        if (oldVersion < 10) {
          await _createV10(db);
        }
      },
    );
    await _migrateDemoCredentials();
  }

  Future<void> changeDatabaseLocation(String directoryPath) async {
    final targetDir = Directory(directoryPath);
    await targetDir.create(recursive: true);
    final targetPath = p.join(targetDir.path, 'clinic.db');
    final oldPath = databasePath;
    try {
      final oldResolved = await File(oldPath).resolveSymbolicLinks();
      final targetResolved = await File(targetPath).resolveSymbolicLinks();
      if (oldResolved == targetResolved) return;
    } catch (_) {
      if (p.normalize(targetPath) == p.normalize(oldPath)) return;
    }
    await _db?.close();
    _db = null;
    final oldFile = File(oldPath);
    if (await oldFile.exists()) {
      await oldFile.copy(targetPath);
    } else {
      final fresh =
          await openDatabase(targetPath, version: 10, onCreate: (d, v) async {
        await _createSchema(d);
        await _seedUsers(d);
        await _createV5(d);
      });
      await fresh.close();
    }
    final docs = await getApplicationDocumentsDirectory();
    await File(p.join(docs.path, 'clinic_manager_database_location.txt'))
        .writeAsString(targetPath, flush: true);
    _databasePath = targetPath;
    await initialize();
  }

  Future<void> _createV5(DatabaseExecutor db) async {
    await db.execute("""CREATE TABLE IF NOT EXISTS patient_files (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL,
      file_path TEXT NOT NULL,
      file_name TEXT NOT NULL,
      file_type TEXT NOT NULL,
      created_at TEXT NOT NULL,
      FOREIGN KEY(patient_id) REFERENCES patients(id) ON DELETE CASCADE
    )""");
    final defaults = <String, String>{
      'appointment_duration': '30',
      'work_start': '09:00',
      'work_end': '17:00',
      'work_days': '0,1,2,3,4,5,6',
      'dark_mode': 'false',
      'theme_style': 'main',
    };
    for (final entry in defaults.entries) {
      await db.insert('app_settings',
          {'setting_key': entry.key, 'setting_value': entry.value},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<void> _createV6(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS medical_conditions (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE,
      description TEXT NOT NULL DEFAULT '', price REAL NOT NULL DEFAULT 0, created_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS invoice_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT, invoice_id INTEGER NOT NULL, condition_id INTEGER,
      condition_name TEXT NOT NULL, price REAL NOT NULL,
      FOREIGN KEY(invoice_id) REFERENCES invoices(id) ON DELETE CASCADE,
      FOREIGN KEY(condition_id) REFERENCES medical_conditions(id)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS expense_categories (
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL UNIQUE, created_at TEXT NOT NULL
    )''');
    for (final name in [
      'إيجار',
      'رواتب',
      'كهرباء وماء',
      'مستلزمات طبية',
      'صيانة',
      'أخرى'
    ]) {
      await db.insert('expense_categories',
          {'name': name, 'created_at': DateTime.now().toIso8601String()},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<void> _createV7(DatabaseExecutor db) async {
    await db.execute(
        'ALTER TABLE expense_categories ADD COLUMN default_amount REAL NOT NULL DEFAULT 0');
  }

  Future<void> _createV8(DatabaseExecutor db) async {
    await db.insert('app_settings',
        {'setting_key': 'theme_style', 'setting_value': 'main'},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<void> _createV9(DatabaseExecutor db) async {
    await db.update('app_settings', {'setting_value': 'main'},
        where: 'setting_key = ? AND setting_value = ?',
        whereArgs: ['theme_style', 'classic']);
  }

  Future<void> _createV10(DatabaseExecutor db) async {
    await db.update('app_settings', {'setting_value': 'false'},
        where: 'setting_key = ? AND setting_value = ?',
        whereArgs: ['dark_mode', 'true']);
  }

  // Update only untouched demo accounts from earlier app versions.
  // Accounts whose passwords were already changed by the clinic are left intact.
  Future<void> _migrateDemoCredentials() async {
    final database = db;
    final doctor = await database.query('users',
        where: 'username = ?', whereArgs: ['doctor'], limit: 1);
    if (doctor.isNotEmpty &&
        doctor.first['password_hash'] == _hash('Doctor123!')) {
      final collision = await database.query('users',
          where: 'username = ?', whereArgs: ['123'], limit: 1);
      if (collision.isEmpty) {
        await database.update(
            'users', {'username': '123', 'password_hash': _hash('123')},
            where: 'id = ?', whereArgs: [doctor.first['id']]);
      }
    }
    final secretary = await database.query('users',
        where: 'username = ?', whereArgs: ['secretary'], limit: 1);
    if (secretary.isNotEmpty &&
        secretary.first['password_hash'] == _hash('Secretary123!')) {
      final collision = await database.query('users',
          where: 'username = ?', whereArgs: ['456'], limit: 1);
      if (collision.isEmpty) {
        await database.update(
            'users', {'username': '456', 'password_hash': _hash('456')},
            where: 'id = ?', whereArgs: [secretary.first['id']]);
      }
    }
  }

  Future<void> _createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE patients (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        phone TEXT NOT NULL UNIQUE,
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE appointments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id INTEGER,
        patient_name TEXT NOT NULL,
        phone TEXT NOT NULL,
        starts_at TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'بانتظار التأكيد',
        created_at TEXT NOT NULL,
        FOREIGN KEY(patient_id) REFERENCES patients(id)
      )
    ''');
    await db.execute('CREATE INDEX idx_patient_phone ON patients(phone)');
    await db.execute(
        'CREATE INDEX idx_appointment_date ON appointments(starts_at)');
    await _createV2(db);
    await _createV3(db);
    await _createV4(db);
    await _createV5(db);
    await _createV6(db);
    await _createV7(db);
    await _createV8(db);
    await _createV9(db);
    await _createV10(db);
  }

  Future<void> _createV4(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS app_settings (
      setting_key TEXT PRIMARY KEY, setting_value TEXT NOT NULL
    )''');
    await db.insert('app_settings',
        {'setting_key': 'clinic_name', 'setting_value': 'إدارة العيادة'},
        conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.insert(
        'app_settings', {'setting_key': 'currency', 'setting_value': 'د.أ'},
        conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  Future<Map<String, String>> getSettings() async {
    final rows = await db.query('app_settings');
    return {
      for (final r in rows) '${r['setting_key']}': '${r['setting_value']}'
    };
  }

  Future<void> saveSetting(String key, String value) async {
    await db.insert(
        'app_settings', {'setting_key': key, 'setting_value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String, Object?>>> listUsers() => db.query('users',
      columns: ['id', 'username', 'role', 'display_name', 'active'],
      orderBy: 'id');

  Future<void> setUserActive(int id, bool active) async {
    await db.update('users', {'active': active ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> changePassword(int id, String password) async {
    if (password.trim().length < 8)
      throw Exception('كلمة المرور يجب ألا تقل عن 8 أحرف');
    await db.update('users', {'password_hash': _hash(password)},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> _createV3(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS invoices (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      patient_id INTEGER NOT NULL,
      description TEXT NOT NULL,
      total REAL NOT NULL,
      created_at TEXT NOT NULL,
      FOREIGN KEY(patient_id) REFERENCES patients(id)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS payments (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      invoice_id INTEGER NOT NULL,
      amount REAL NOT NULL,
      paid_at TEXT NOT NULL,
      method TEXT NOT NULL DEFAULT 'نقدي',
      note TEXT NOT NULL DEFAULT '',
      FOREIGN KEY(invoice_id) REFERENCES invoices(id)
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS expenses (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      amount REAL NOT NULL,
      spent_at TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT ''
    )''');
  }

  Future<void> _createV2(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS users (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        username TEXT NOT NULL UNIQUE,
        password_hash TEXT NOT NULL,
        role TEXT NOT NULL,
        display_name TEXT NOT NULL,
        active INTEGER NOT NULL DEFAULT 1
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS medical_notes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id INTEGER NOT NULL,
        note TEXT NOT NULL,
        created_at TEXT NOT NULL,
        created_by TEXT NOT NULL,
        FOREIGN KEY(patient_id) REFERENCES patients(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS patient_files (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        patient_id INTEGER NOT NULL,
        file_path TEXT NOT NULL,
        file_name TEXT NOT NULL,
        file_type TEXT NOT NULL,
        created_at TEXT NOT NULL,
        FOREIGN KEY(patient_id) REFERENCES patients(id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _seedUsers(DatabaseExecutor db) async {
    final count = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM users')) ??
        0;
    if (count > 0) return;
    // Demo accounts for initial local testing only. Change/remove these before any real deployment.
    await db.insert('users', {
      'username': '123',
      'password_hash': _hash('123'),
      'role': 'مدير / طبيب',
      'display_name': 'الطبيب',
    });
    await db.insert('users', {
      'username': '456',
      'password_hash': _hash('456'),
      'role': 'سكرتير',
      'display_name': 'السكرتير',
    });
  }

  String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

  Future<Map<String, Object?>?> authenticate(
      String username, String password) async {
    final rows = await db.query('users',
        where: 'username = ? AND password_hash = ? AND active = 1',
        whereArgs: [username.trim(), _hash(password)]);
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> addUser(
      String username, String password, String role, String displayName) async {
    return db.insert('users', {
      'username': username.trim(),
      'password_hash': _hash(password),
      'role': role,
      'display_name': displayName.trim(),
    });
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Database get db {
    final value = _db;
    if (value == null) throw StateError('Database is not initialized');
    return value;
  }

  Future<int> addPatient(String name, String phone, String notes) async {
    final normalizedPhone = phone.trim().replaceAll(RegExp(r'\s+'), '');
    final existing = await db
        .query('patients', where: 'phone = ?', whereArgs: [normalizedPhone]);
    if (existing.isNotEmpty)
      throw Exception('رقم الهاتف مسجل لمريض آخر؛ ابحث عنه بدلاً من تكراره.');
    final sameName = await db.rawQuery(
        'SELECT id FROM patients WHERE lower(trim(name)) = lower(trim(?))',
        [name.trim()]);
    if (sameName.isNotEmpty)
      throw Exception(
          'اسم المريض مسجل بالفعل؛ ابحث عنه بدلاً من إنشاء سجل مكرر.');
    return db.insert('patients', {
      'name': name.trim(),
      'phone': normalizedPhone,
      'notes': notes,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, Object?>>> searchPatients(String query,
      {String sort = 'name'}) async {
    final q = query.trim();
    final where = q.isEmpty ? '' : 'WHERE p.name LIKE ? OR p.phone LIKE ?';
    final args = q.isEmpty ? <Object?>[] : ['%$q%', '%$q%'];
    final order = sort == 'debt'
        ? 'debt DESC, p.name COLLATE NOCASE'
        : sort == 'appointment'
            ? 'next_appointment IS NULL, next_appointment ASC, p.name COLLATE NOCASE'
            : 'p.name COLLATE NOCASE';
    return db.rawQuery('''
      SELECT p.*, COALESCE(i.total_due, 0) AS debt, i.next_appointment
      FROM patients p LEFT JOIN (
        SELECT invoices.patient_id,
          SUM(invoices.total - COALESCE(pay.paid, 0)) AS total_due,
          MIN(CASE WHEN appointments.starts_at >= datetime('now') AND appointments.status != 'ملغي' THEN appointments.starts_at END) AS next_appointment
        FROM invoices LEFT JOIN (SELECT invoice_id, SUM(amount) paid FROM payments GROUP BY invoice_id) pay ON pay.invoice_id=invoices.id
        LEFT JOIN appointments ON appointments.patient_id=invoices.patient_id
        GROUP BY invoices.patient_id
      ) i ON i.patient_id=p.id
      $where ORDER BY $order
    ''', args);
  }

  Future<Map<String, Object?>?> getPatient(int id) async {
    final rows =
        await db.query('patients', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> deletePatient(int id) async {
    final invoices = await db.query('invoices',
        columns: ['id'], where: 'patient_id = ?', whereArgs: [id]);
    for (final invoice in invoices) {
      await db.delete('payments',
          where: 'invoice_id = ?', whereArgs: [invoice['id']]);
      await db.delete('invoice_items',
          where: 'invoice_id = ?', whereArgs: [invoice['id']]);
    }
    await db.delete('invoices', where: 'patient_id = ?', whereArgs: [id]);
    await db.delete('medical_notes', where: 'patient_id = ?', whereArgs: [id]);
    await db.delete('patient_files', where: 'patient_id = ?', whereArgs: [id]);
    await db.delete('appointments', where: 'patient_id = ?', whereArgs: [id]);
    return db.delete('patients', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updatePatient(
      int id, String name, String phone, String notes) async {
    final normalizedPhone = phone.trim().replaceAll(RegExp(r'\s+'), '');
    if ((await db.query('patients',
            where: 'phone = ? AND id != ?', whereArgs: [normalizedPhone, id]))
        .isNotEmpty) throw Exception('رقم الهاتف مسجل لمريض آخر.');
    if ((await db.rawQuery(
            'SELECT id FROM patients WHERE lower(trim(name)) = lower(trim(?)) AND id != ?',
            [name.trim(), id]))
        .isNotEmpty) throw Exception('اسم المريض مسجل بالفعل.');
    await db.update('patients',
        {'name': name.trim(), 'phone': normalizedPhone, 'notes': notes.trim()},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deletePatientFile(int id) =>
      db.delete('patient_files', where: 'id = ?', whereArgs: [id]);
  Future<int> deleteAppointment(int id) =>
      db.delete('appointments', where: 'id = ?', whereArgs: [id]);
  Future<int> deleteInvoice(int id) async {
    await db.delete('payments', where: 'invoice_id = ?', whereArgs: [id]);
    await db.delete('invoice_items', where: 'invoice_id = ?', whereArgs: [id]);
    return db.delete('invoices', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deletePayment(int id) =>
      db.delete('payments', where: 'id = ?', whereArgs: [id]);

  Future<int> addMedicalNote(int patientId, String note, String author) =>
      db.insert('medical_notes', {
        'patient_id': patientId,
        'note': note,
        'created_at': DateTime.now().toIso8601String(),
        'created_by': author,
      });

  Future<List<Map<String, Object?>>> getMedicalNotes(int patientId) =>
      db.query('medical_notes',
          where: 'patient_id = ?',
          whereArgs: [patientId],
          orderBy: 'created_at DESC');

  Future<int> addPatientFile(
          int patientId, String path, String name, String type) =>
      db.insert('patient_files', {
        'patient_id': patientId,
        'file_path': path,
        'file_name': name,
        'file_type': type,
        'created_at': DateTime.now().toIso8601String(),
      });

  Future<List<Map<String, Object?>>> getPatientFiles(int patientId) =>
      db.query('patient_files',
          where: 'patient_id = ?',
          whereArgs: [patientId],
          orderBy: 'created_at DESC');

  Future<void> _checkAppointmentOverlap(DateTime startsAt,
      {int? excludeId}) async {
    final settings = await getSettings();
    final duration =
        int.tryParse(settings['appointment_duration'] ?? '30') ?? 30;
    final workDays = (settings['work_days'] ?? '0,1,2,3,4,5,6')
        .split(',')
        .map((x) => int.tryParse(x) ?? -1)
        .toSet();
    final dayCode = startsAt.weekday == DateTime.sunday ? 0 : startsAt.weekday;
    if (!workDays.contains(dayCode))
      throw Exception('العيادة مغلقة في هذا اليوم حسب جدول الدوام.');
    int toMinutes(String value) {
      final parts = value.split(':');
      return (int.tryParse(parts[0]) ?? 0) * 60 +
          (int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0);
    }

    final startMinutes = startsAt.hour * 60 + startsAt.minute;
    final workStart = toMinutes(settings['work_start'] ?? '09:00');
    final workEnd = toMinutes(settings['work_end'] ?? '17:00');
    if (startMinutes < workStart || startMinutes + duration > workEnd) {
      throw Exception('وقت الموعد خارج ساعات دوام العيادة.');
    }
    if ((startMinutes - workStart) % duration != 0) {
      throw Exception(
          'وقت الموعد يجب أن يطابق إحدى الفترات المحددة في جدول المواعيد.');
    }
    final newEnd = startsAt.add(Duration(minutes: duration));
    final rows = await db
        .query('appointments', where: "status != ?", whereArgs: ['ملغي']);
    for (final row in rows) {
      if (excludeId != null && row['id'] == excludeId) continue;
      final existingStart = DateTime.parse('${row['starts_at']}');
      final existingEnd = existingStart.add(Duration(minutes: duration));
      if (startsAt.isBefore(existingEnd) && existingStart.isBefore(newEnd)) {
        throw Exception('هذا الوقت يتداخل مع موعد محجوز آخر.');
      }
    }
  }

  Future<int> createAppointment(
      String name, String phone, DateTime startsAt) async {
    await _checkAppointmentOverlap(startsAt);
    final normalizedPhone = phone.trim().replaceAll(RegExp(r'\s+'), '');
    final patient = await db.query('patients',
        where: 'phone = ?', whereArgs: [normalizedPhone], limit: 1);
    final patientId = patient.isEmpty
        ? await addPatient(name.trim(), normalizedPhone, '')
        : patient.first['id'] as int;
    final patientName =
        patient.isEmpty ? name.trim() : '${patient.first['name']}';
    return db.insert('appointments', {
      'patient_id': patientId,
      'patient_name': patientName,
      'phone': normalizedPhone,
      'starts_at': startsAt.toIso8601String(),
      'status': 'بانتظار التأكيد',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, Object?>>> listAppointments() =>
      db.query('appointments', orderBy: 'starts_at ASC');

  Future<int> setAppointmentStatus(int id, String status) =>
      db.update('appointments', {'status': status},
          where: 'id = ?', whereArgs: [id]);

  Future<Map<String, Object?>?> findPatientByPhone(String phone) async {
    final normalized = phone.trim().replaceAll(RegExp(r'\s+'), '');
    final rows = await db.query('patients',
        where: 'phone = ?', whereArgs: [normalized], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<List<Map<String, Object?>>> appointmentsForDate(DateTime date) async {
    final start = DateTime(date.year, date.month, date.day).toIso8601String();
    final end = DateTime(date.year, date.month, date.day)
        .add(const Duration(days: 1))
        .toIso8601String();
    return db.query('appointments',
        where: 'starts_at >= ? AND starts_at < ? AND status != ?',
        whereArgs: [start, end, 'ملغي'],
        orderBy: 'starts_at');
  }

  Future<List<Map<String, Object?>>> appointmentsBetween(
      DateTime from, DateTime to) async {
    final start = DateTime(from.year, from.month, from.day).toIso8601String();
    final end = DateTime(to.year, to.month, to.day)
        .add(const Duration(days: 1))
        .toIso8601String();
    return db.query('appointments',
        where: 'starts_at >= ? AND starts_at < ? AND status != ?',
        whereArgs: [start, end, 'ملغي'],
        orderBy: 'starts_at');
  }

  Future<List<Map<String, Object?>>> patientAppointments(int patientId) =>
      db.query('appointments',
          where: 'patient_id = ?',
          whereArgs: [patientId],
          orderBy: 'starts_at DESC');

  Future<List<Map<String, Object?>>> patientInvoices(int patientId) async =>
      db.rawQuery("""
    SELECT invoices.*,
      COALESCE((SELECT SUM(amount) FROM payments WHERE invoice_id=invoices.id),0) AS paid
    FROM invoices WHERE patient_id=? ORDER BY created_at DESC
  """, [patientId]);

  Future<List<Map<String, Object?>>> patientPayments(int patientId) async =>
      db.rawQuery("""
    SELECT payments.*, invoices.description, invoices.patient_id
    FROM payments JOIN invoices ON invoices.id=payments.invoice_id
    WHERE invoices.patient_id=? ORDER BY payments.paid_at DESC
  """, [patientId]);

  Future<void> updateAppointment(
      int id, String name, String phone, DateTime startsAt) async {
    await _checkAppointmentOverlap(startsAt, excludeId: id);
    final patient = await findPatientByPhone(phone);
    final patientId = patient == null
        ? await addPatient(name.trim(), phone.trim(), '')
        : patient['id'] as int;
    final patientName = patient == null ? name.trim() : '${patient['name']}';
    await db.update(
        'appointments',
        {
          'patient_id': patientId,
          'patient_name': patientName,
          'phone': phone.trim(),
          'starts_at': startsAt.toIso8601String(),
          'status': 'بانتظار التأكيد'
        },
        where: 'id = ?',
        whereArgs: [id]);
  }

  Future<int> createInvoice(int patientId, String description, double total,
      List<Map<String, Object?>> items, DateTime createdAt) async {
    return db.transaction((txn) async {
      final invoiceId = await txn.insert('invoices', {
        'patient_id': patientId,
        'description': description,
        'total': total,
        'created_at': createdAt.toIso8601String()
      });
      for (final item in items)
        await txn.insert('invoice_items', {
          'invoice_id': invoiceId,
          'condition_id': item['condition_id'],
          'condition_name': item['condition_name'],
          'price': item['price']
        });
      return invoiceId;
    });
  }

  Future<void> updateInvoice(
      int id, String description, double total, DateTime createdAt) async {
    await db.update(
        'invoices',
        {
          'description': description.trim(),
          'total': total,
          'created_at': createdAt.toIso8601String()
        },
        where: 'id = ?',
        whereArgs: [id]);
  }

  Future<int> addPayment(
          int invoiceId, double amount, String method, String note,
          [DateTime? paidAt]) =>
      db.insert('payments', {
        'invoice_id': invoiceId,
        'amount': amount,
        'method': method,
        'note': note,
        'paid_at': (paidAt ?? DateTime.now()).toIso8601String()
      });

  Future<void> updatePayment(int id, double amount, String method, String note,
      DateTime paidAt) async {
    await db.update(
        'payments',
        {
          'amount': amount,
          'method': method,
          'note': note,
          'paid_at': paidAt.toIso8601String()
        },
        where: 'id = ?',
        whereArgs: [id]);
  }

  Future<int> addExpense(
          String title, double amount, String note, DateTime spentAt) =>
      db.insert('expenses', {
        'title': title,
        'amount': amount,
        'note': note,
        'spent_at': spentAt.toIso8601String()
      });
  Future<void> updateExpense(int id, String title, double amount, String note,
          DateTime spentAt) async =>
      db.update(
          'expenses',
          {
            'title': title.trim(),
            'amount': amount,
            'note': note.trim(),
            'spent_at': spentAt.toIso8601String()
          },
          where: 'id = ?',
          whereArgs: [id]);
  Future<int> deleteExpense(int id) =>
      db.delete('expenses', where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, Object?>>> listMedicalConditions() =>
      db.query('medical_conditions', orderBy: 'name COLLATE NOCASE');
  Future<int> addMedicalCondition(
          String name, String description, double price) =>
      db.insert('medical_conditions', {
        'name': name.trim(),
        'description': description.trim(),
        'price': price,
        'created_at': DateTime.now().toIso8601String()
      });
  Future<void> updateMedicalCondition(
          int id, String name, String description, double price) async =>
      db.update(
          'medical_conditions',
          {
            'name': name.trim(),
            'description': description.trim(),
            'price': price
          },
          where: 'id = ?',
          whereArgs: [id]);
  Future<int> deleteMedicalCondition(int id) =>
      db.delete('medical_conditions', where: 'id = ?', whereArgs: [id]);
  Future<List<Map<String, Object?>>> listExpenseCategories() =>
      db.query('expense_categories', orderBy: 'name COLLATE NOCASE');
  Future<int> addExpenseCategory(String name, double amount) =>
      db.insert('expense_categories', {
        'name': name.trim(),
        'default_amount': amount,
        'created_at': DateTime.now().toIso8601String()
      });
  Future<void> updateExpenseCategory(
          int id, String name, double amount) async =>
      db.update(
          'expense_categories', {'name': name.trim(), 'default_amount': amount},
          where: 'id = ?', whereArgs: [id]);
  Future<int> deleteExpenseCategory(int id) =>
      db.delete('expense_categories', where: 'id = ?', whereArgs: [id]);
  Future<List<Map<String, Object?>>> invoiceItems(int invoiceId) => db
      .query('invoice_items', where: 'invoice_id = ?', whereArgs: [invoiceId]);

  Future<List<Map<String, Object?>>> financeInvoices(
          {DateTime? from, DateTime? to}) async =>
      db.rawQuery('''
    SELECT invoices.*, patients.name AS patient_name, patients.phone AS patient_phone,
      COALESCE((SELECT SUM(amount) FROM payments WHERE invoice_id=invoices.id),0) AS paid
    FROM invoices JOIN patients ON patients.id=invoices.patient_id
    ${from == null ? '' : "WHERE invoices.created_at >= '${from.toIso8601String()}' AND invoices.created_at < '${(to ?? from).add(const Duration(days: 1)).toIso8601String()}'"}
    ORDER BY invoices.created_at DESC
  ''');

  Future<List<Map<String, Object?>>> financeExpenses(
          {DateTime? from, DateTime? to}) =>
      db.query('expenses',
          where: from == null ? null : 'spent_at >= ? AND spent_at < ?',
          whereArgs: from == null
              ? null
              : [
                  from.toIso8601String(),
                  (to ?? from).add(const Duration(days: 1)).toIso8601String()
                ],
          orderBy: 'spent_at DESC');

  Future<Map<String, double>> financeTotals(
      {DateTime? from, DateTime? to}) async {
    final start = from?.toIso8601String();
    final end = (to ?? from)?.add(const Duration(days: 1)).toIso8601String();
    final incomeRows = await db.rawQuery(
        'SELECT COALESCE(SUM(amount),0) AS total FROM payments${start == null ? '' : ' WHERE paid_at >= ? AND paid_at < ?'}',
        start == null ? null : [start, end]);
    final expenseRows = await db.rawQuery(
        'SELECT COALESCE(SUM(amount),0) AS total FROM expenses${start == null ? '' : ' WHERE spent_at >= ? AND spent_at < ?'}',
        start == null ? null : [start, end]);
    final income = (incomeRows.first['total'] as num?)?.toDouble() ?? 0;
    final expenses = (expenseRows.first['total'] as num?)?.toDouble() ?? 0;
    final dueRows = await db.rawQuery('''
      SELECT COALESCE(SUM(invoices.total - COALESCE(p.total_paid,0)),0) AS due
      FROM invoices LEFT JOIN (SELECT invoice_id, SUM(amount) AS total_paid FROM payments GROUP BY invoice_id) p ON p.invoice_id=invoices.id
      ${start == null ? '' : 'WHERE invoices.created_at >= ? AND invoices.created_at < ?'}
    ''', start == null ? null : [start, end]);
    final due = (dueRows.first['due'] as num?)?.toDouble() ?? 0;
    return {
      'income': income,
      'expenses': expenses,
      'profit': income - expenses,
      'due': due
    };
  }

  Future<Map<String, int>> dashboardCounts() async {
    final patients = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COUNT(*) FROM patients')) ??
        0;
    final appointments = Sqflite.firstIntValue(await db.rawQuery(
            "SELECT COUNT(*) FROM appointments WHERE status != 'ملغي'")) ??
        0;
    return {'patients': patients, 'appointments': appointments};
  }
}
