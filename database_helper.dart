import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:intl/intl.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;
  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('dental_v1.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;

    // getApplicationSupportDirectory ведет в AppData/Roaming/ваше_приложение
    final dbDir = await getApplicationSupportDirectory();

    // Создаем путь к файлу базы данных
    final path = join(dbDir.path, filePath);

    // Полезно для отладки: напечатать путь, чтобы знать, где искать файл БД
    print("База данных находится здесь: $path");

    return await openDatabase(
      path,
      version: 1,
      onCreate: _createDB,
      // Можно добавить onUpgrade если планируете менять структуру таблиц
    );
  }

  Future _createDB(Database db, int version) async {
    const idType = 'INTEGER PRIMARY KEY AUTOINCREMENT';
    const textType = 'TEXT NOT NULL';
    const numType = 'REAL NOT NULL';
    const intType = 'INTEGER NOT NULL';

    // 1. Единицы измерения
    await db.execute('CREATE TABLE units (id $idType, name $textType, short_name $textType, type TEXT, UNIQUE(short_name, type))');

    // 2. Пациенты
    await db.execute('''CREATE TABLE patients (
      id $idType, last_name $textType, first_name $textType, middle_name TEXT, 
      address TEXT, phone TEXT, birth_date TEXT
    )''');

    // 3. Услуги (Добавлен UNIQUE для code)
    await db.execute('''CREATE TABLE services (
      id $idType, 
      code TEXT UNIQUE, 
      name TEXT, 
      price $numType, 
      unit TEXT
    )''');

    // 4. Материалы (Добавлен UNIQUE для code)
    await db.execute('''CREATE TABLE materials (
      id $idType, 
      code TEXT UNIQUE, 
      name TEXT, 
      price $numType, 
      unit TEXT, 
      dosage TEXT
    )''');

    // 5. Заказ-наряды
    await db.execute('''CREATE TABLE orders (
      id $idType, order_date $textType, diagnosis TEXT, patient_id INTEGER,
      FOREIGN KEY (patient_id) REFERENCES patients (id)
    )''');

    // 6. Услуги в заказе
    await db.execute('''CREATE TABLE order_services (
      id $idType,
      order_id $intType,
      service_id $intType,
      quantity $intType,
      price_at_time $numType,
      FOREIGN KEY (order_id) REFERENCES orders (id) ON DELETE CASCADE,
      FOREIGN KEY (service_id) REFERENCES services (id)
    )''');

    // 7. Материалы в заказе
    await db.execute('''CREATE TABLE order_materials (
      id $idType,
      order_id $intType,
      material_id $intType,
      quantity $numType, 
      price_at_time $numType,
      FOREIGN KEY (order_id) REFERENCES orders (id) ON DELETE CASCADE,
      FOREIGN KEY (material_id) REFERENCES materials (id)
    )''');
  }

  // --- МЕТОДЫ ДЛЯ ПАЦИЕНТОВ ---
  Future<int> addPatient(Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert('patients', row);
  }

// В классе DatabaseHelper измените метод getPatients:

  Future<List<Map<String, dynamic>>> getPatients({int limit = 50, int offset = 0, String? search}) async {
    final db = await instance.database;

    String? whereClause;
    List<dynamic>? whereArgs;

    if (search != null && search.isNotEmpty) {
      whereClause = '(last_name LIKE ? OR phone LIKE ?)';
      whereArgs = ['%$search%', '%$search%'];
    }

    final res = await db.query(
      'patients',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'last_name',
      limit: limit,
      offset: offset,
    );
    return res.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  // --- УНИВЕРСАЛЬНЫЕ МЕТОДЫ ДЛЯ СПРАВОЧНИКОВ (addItem / getItems / getUnits) ---
  Future<int> addItem(String table, Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.insert(table, row);
  }

  Future<List<Map<String, dynamic>>> getItems(String table) async {
    final db = await instance.database;
    final res = await db.query(table);
    return res.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<List<Map<String, dynamic>>> getUnits() async => getItems('units');

  // --- МЕТОДЫ ДЛЯ ЗАКАЗ-НАРЯДОВ ---
  Future<List<Map<String, dynamic>>> getOrders() async {
    final db = await instance.database;
    final res = await db.rawQuery('''
      SELECT o.*, p.last_name, p.first_name, p.middle_name, p.phone, p.address, p.birth_date
      FROM orders o JOIN patients p ON o.patient_id = p.id 
      ORDER BY o.id DESC
    ''');
    return res.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<int> addOrder(String date, String diagnosis, int patientId) async {
    // Гарантируем, что дата берется локальная, а не UTC
    final String localDate = DateFormat('dd.MM.yyyy HH:mm').format(DateTime.now());

    final db = await instance.database;
    return await db.insert('orders', {
      'order_date': localDate, // Используем локальную переменную
      'diagnosis': diagnosis,
      'patient_id': patientId
    });
  }

  Future<int> updateOrder(int id, String date, String diagnosis, int patientId) async {
    final db = await instance.database;
    return await db.update(
      'orders',
      {'order_date': date, 'diagnosis': diagnosis, 'patient_id': patientId},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> deleteOrder(int id) async {
    final db = await instance.database;
    return await db.delete('orders', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteUnit(int id) async {
    final db = await instance.database;
    return await db.delete('units', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateUnit(int id, Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.update(
      'units',
      row,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<int> updateMaterial(int id, Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.update('materials', row, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteMaterial(int id) async {
    final db = await instance.database;
    return await db.delete('materials', where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateService(int id, Map<String, dynamic> row) async {
    final db = await instance.database;
    return await db.update('services', row, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> deleteService(int id) async {
    final db = await instance.database;
    return await db.delete('services', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getOrdersByPatient(int patientId) async {
    final db = await instance.database;
    return await db.query(
        'orders',
        where: 'patient_id = ?',
        whereArgs: [patientId],
        orderBy: 'id DESC'
    );
  }
  Future<Map<String, dynamic>?> getOrderById(int id) async {
    final db = await instance.database;
    final res = await db.rawQuery('''
    SELECT o.*, p.last_name, p.first_name, p.middle_name, p.phone, p.address, p.birth_date
    FROM orders o JOIN patients p ON o.patient_id = p.id 
    WHERE o.id = ?
  ''', [id]);
    return res.isNotEmpty ? res.first : null;
  }


// Удаление пациента (опционально)
  Future<int> deletePatient(int id) async {
    final db = await instance.database;
    return await db.delete('patients', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Map<String, dynamic>>> getOrderServices(int orderId) async {
    final db = await instance.database;
    return await db.query('order_services', where: 'order_id = ?', whereArgs: [orderId]);
  }

  Future<List<Map<String, dynamic>>> getOrderMaterials(int orderId) async {
    final db = await instance.database;
    return await db.query('order_materials', where: 'order_id = ?', whereArgs: [orderId]);
  }
  // Добавить услугу в заказ (с фиксацией текущей цены)
  Future<int> addServiceToOrder(int orderId, int serviceId, int quantity, double currentPrice) async {
    final db = await instance.database;
    return await db.insert('order_services', {
      'order_id': orderId,
      'service_id': serviceId,
      'quantity': quantity,
      'price_at_time': currentPrice,
    });
  }

  // Добавить материал в заказ (с фиксацией текущей цены)
  Future<int> addMaterialToOrder(int orderId, int materialId, double quantity, double currentPrice) async {
    final db = await instance.database;
    return await db.insert('order_materials', {
      'order_id': orderId,
      'material_id': materialId,
      'quantity': quantity,
      'price_at_time': currentPrice,
    });
  }

  // Удалить позицию из заказа
  Future<int> removeServiceFromOrder(int itemId) async {
    final db = await instance.database;
    return await db.delete('order_services', where: 'id = ?', whereArgs: [itemId]);
  }

  Future<int> removeMaterialFromOrder(int itemId) async {
    final db = await instance.database;
    return await db.delete('order_materials', where: 'id = ?', whereArgs: [itemId]);
  }

  // --- РАСЧЕТ ИТОГО ---

  // Получить итоговую стоимость заказа (сумма услуг + сумма материалов)
  Future<double> getOrderTotal(int orderId) async {
    final db = await instance.database;

    // Считаем услуги
    final servicesRes = await db.rawQuery(
        'SELECT SUM(quantity * price_at_time) as total FROM order_services WHERE order_id = ?',
        [orderId]
    );
    double servicesTotal = (servicesRes.first['total'] as num?)?.toDouble() ?? 0.0;

    // Считаем материалы
    final materialsRes = await db.rawQuery(
        'SELECT SUM(quantity * price_at_time) as total FROM order_materials WHERE order_id = ?',
        [orderId]
    );
    double materialsTotal = (materialsRes.first['total'] as num?)?.toDouble() ?? 0.0;

    return servicesTotal + materialsTotal;
  }
// НОВЫЙ МЕТОД: Получение услуг с названиями для Excel
  Future<List<Map<String, dynamic>>> getOrderServicesForReport(int orderId) async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT os.*, s.name, s.unit 
      FROM order_services os
      JOIN services s ON os.service_id = s.id
      WHERE os.order_id = ?
    ''', [orderId]);
  }

  // НОВЫЙ МЕТОД: Получение материалов с названиями для Excel
  Future<List<Map<String, dynamic>>> getOrderMaterialsForReport(int orderId) async {
    final db = await instance.database;
    return await db.rawQuery('''
      SELECT om.*, m.name, m.unit 
      FROM order_materials om
      JOIN materials m ON om.material_id = m.id
      WHERE om.order_id = ?
    ''', [orderId]);
  }

  // Метод для материалов с пагинацией и поиском
  Future<List<Map<String, dynamic>>> getMaterials({int limit = 50, int offset = 0, String? search}) async {
    final db = await instance.database;
    String? whereClause;
    List<dynamic>? whereArgs;

    if (search != null && search.isNotEmpty) {
      whereClause = '(name LIKE ? OR code LIKE ?)';
      whereArgs = ['%$search%', '%$search%'];
    }

    final res = await db.query(
      'materials',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'name',
      limit: limit,
      offset: offset,
    );
    return res.map((e) => Map<String, dynamic>.from(e)).toList();
  }

  // Метод для услуг с пагинацией и поиском (понадобится для ServicesPage)
  Future<List<Map<String, dynamic>>> getServices({int limit = 50, int offset = 0, String? search}) async {
    final db = await instance.database;
    String? whereClause;
    List<dynamic>? whereArgs;

    if (search != null && search.isNotEmpty) {
      whereClause = '(name LIKE ? OR code LIKE ?)';
      whereArgs = ['%$search%', '%$search%'];
    }

    final res = await db.query(
      'services',
      where: whereClause,
      whereArgs: whereArgs,
      orderBy: 'name',
      limit: limit,
      offset: offset,
    );
    return res.map((e) => Map<String, dynamic>.from(e)).toList();
  }
  // Получить пациентов вместе с количеством их заказов
}