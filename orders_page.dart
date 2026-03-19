import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../database_helper.dart';
import 'add_orders.dart';
import 'dart:io';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
// ИСПРАВЛЕННЫЙ ИМПОРТ:
import 'package:excel/excel.dart' as ex; // Добавляем префикс ex
import 'dart:typed_data';
import 'dart:convert';
import 'package:archive/archive.dart';



// ... далее ваш класс OrdersPage и остальной код без изменений

class OrdersPage extends StatefulWidget {
  const OrdersPage({super.key});
  @override
  State<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends State<OrdersPage> {
  List<Map<String, dynamic>> _orders = [];
  bool _isDeleteMode = false;
  List<int> _selectedIds = [];
  String _searchQuery = "";
  DateTime? _startDate, _endDate;

  @override
  void initState() { super.initState(); _refresh(); }

  void _refresh() async {
    final data = await DatabaseHelper.instance.getOrders();
    setState(() {
      _orders = data;
      _selectedIds = [];
      _isDeleteMode = false;
    });
  }

  void _confirmDelete() async {
    if (_selectedIds.isEmpty) return;
    bool? confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Подтверждение"),
        content: Text("Удалить выбранные заказы (${_selectedIds.length} шт.)?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Отмена")),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text("Удалить", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm == true) {
      for (int id in _selectedIds) {
        await DatabaseHelper.instance.deleteOrder(id);
      }
      _refresh();
    }
  }

  // Вызов отдельного класса диалога
  void _showOrderDialog({Map<String, dynamic>? existingOrder}) async {
    final result = await showDialog(
      context: context,
      builder: (ctx) => OrderDialog(existingOrder: existingOrder, orders: _orders),
    );
    if (result == true) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _orders.where((o) {
      final q = _searchQuery.toLowerCase();
      final full = "${o['last_name']} ${o['first_name']} ${o['middle_name'] ?? ''}".toLowerCase();
      bool mS = full.contains(q) || o['id'].toString().contains(q);
      bool mD = true;
      try {
        if (_startDate != null || _endDate != null) {
          DateTime d = DateFormat('dd.MM.yyyy').parse(o['order_date'].split(' ')[0]);
          if (_startDate != null && d.isBefore(_startDate!)) mD = false;
          if (_endDate != null && d.isAfter(_endDate!)) mD = false;
        }
      } catch (e) { mD = true; }
      return mS && mD;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(children: [
          Row(children: [
            if (!_isDeleteMode)
              _iconBtn(Icons.add_rounded, Colors.green[600]!, () => _showOrderDialog(), tooltip: "Новый наряд")
            else
              _iconBtn(Icons.close, Colors.grey, () => setState(() { _isDeleteMode = false; _selectedIds.clear(); }), tooltip: "Отмена"),
            const SizedBox(width: 8),
            _iconBtn(Icons.delete_outline, _isDeleteMode ? Colors.red : Colors.redAccent, () => setState(() => _isDeleteMode = !_isDeleteMode), isOutlined: !_isDeleteMode, tooltip: "Удаление"),
            const SizedBox(width: 16),
            Expanded(
              child: Container(
                height: 38,
                decoration: BoxDecoration(color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.03), borderRadius: BorderRadius.circular(8)),
                child: TextField(
                  onChanged: (v) => setState(() => _searchQuery = v),
                  textAlignVertical: TextAlignVertical.center,
                  decoration: const InputDecoration(hintText: "Поиск по номеру или ФИО...", prefixIcon: Icon(Icons.search, size: 18), border: InputBorder.none, isCollapsed: true, contentPadding: EdgeInsets.only(top: 2)),
                ),
              ),
            ),
            const SizedBox(width: 16),
            _dateFilter(isDark),
          ]),
          const SizedBox(height: 16),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(color: isDark ? const Color(0xFF1A1A1A) : Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: isDark ? Colors.white10 : Colors.black12)),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SingleChildScrollView(
                  child: DataTable(
                    showCheckboxColumn: _isDeleteMode,
                    showBottomBorder: true,
                    columns: const [
                      DataColumn(label: Text('№')),
                      DataColumn(label: Text('Дата')),
                      DataColumn(label: Text('Код')),
                      DataColumn(label: Expanded(child: Text('ФИО клиента'))),
                      DataColumn(label: SizedBox(width: 90, child: Center(child: Text('Документы')))) // Увеличили ширину
                    ],
                    rows: filtered.map((o) {
                      final id = o['id'] as int;
                      return DataRow(
                        selected: _selectedIds.contains(id),
                        onSelectChanged: (v) {
                          if (_isDeleteMode) {
                            setState(() { v! ? _selectedIds.add(id) : _selectedIds.remove(id); });
                          } else {
                            _showOrderDialog(existingOrder: o);
                          }
                        },
                        cells: [
                          DataCell(Text(id.toString())),
                          DataCell(Text(o['order_date'])),
                          DataCell(Text(o['patient_id'].toString(), style: const TextStyle(color: Colors.blue))),
                          DataCell(Text("${o['last_name']} ${o['first_name']} ${o['middle_name'] ?? ''}")),
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Excel
                                IconButton(
                                  constraints: const BoxConstraints(),
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  icon: Icon(Icons.description_rounded, color: Colors.green[600], size: 20),
                                  onPressed: () => _generateExcel(o),
                                  tooltip: "Excel",
                                ),
                                // Word
                                IconButton(
                                  constraints: const BoxConstraints(),
                                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                  icon: Icon(Icons.article_rounded, color: Colors.blue[600], size: 20),
                                  onPressed: () => _generateWord(o),
                                  tooltip: "Word",
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
          if (_isDeleteMode && _selectedIds.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.red.withValues(alpha: 0.3))),
              child: Row(children: [
                Text("Выбрано: ${_selectedIds.length}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                const Spacer(),
                ElevatedButton(onPressed: _confirmDelete, style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white), child: const Text("ПОДТВЕРДИТЬ УДАЛЕНИЕ"))
              ]),
            )
        ]),
      ),
    );
  }

  Widget _dateFilter(bool isDark) => Container(height: 38, padding: const EdgeInsets.symmetric(horizontal: 12), decoration: BoxDecoration(color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.03), borderRadius: BorderRadius.circular(8), border: Border.all(color: isDark ? Colors.white10 : Colors.black12)),
      child: Row(children: [
        _dateBtn("С:", _startDate, (d) => setState(() => _startDate = d)),
        const VerticalDivider(width: 20, indent: 10, endIndent: 10),
        _dateBtn("По:", _endDate, (d) => setState(() => _endDate = d)),
        if (_startDate != null || _endDate != null) IconButton(onPressed: () => setState(() { _startDate = null; _endDate = null; }), icon: const Icon(Icons.close, size: 14)),
      ]));

  Widget _dateBtn(String l, DateTime? d, Function(DateTime) onS) => InkWell(onTap: () async {
    final s = await showDatePicker(context: context, initialDate: DateTime.now(), firstDate: DateTime(2024), lastDate: DateTime(2030), locale: const Locale("ru"));
    if (s != null) onS(s);
  }, child: Row(children: [Text(l, style: const TextStyle(color: Colors.grey, fontSize: 11)), const SizedBox(width: 4), Text(d == null ? "—" : DateFormat('dd.MM.yy').format(d), style: const TextStyle(fontSize: 12))]));

  Widget _iconBtn(IconData i, Color c, VoidCallback t, {bool isOutlined = false, String? tooltip}) {
    return Tooltip(
      message: tooltip ?? "",
      child: InkWell(
        onTap: t,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 38, width: 38,
          decoration: BoxDecoration(
            color: isOutlined ? Colors.transparent : c,
            border: isOutlined ? Border.all(color: c.withValues(alpha: 0.5)) : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(i, size: 20, color: isOutlined ? c : Colors.white),
        ),
      ),
    );
  }

  // Метод для формирования Word документа
// 1. Метод для Word (исправлен await для DocxTemplate)
  // В начало файла добавьте импорт:

// ... внутри класса _OrdersPageState ...

  Future<void> _generateWord(Map<String, dynamic> order) async {
    try {
      final db = DatabaseHelper.instance;
      final int orderId = order['id'] ?? 0;

      // 1. ПОЛУЧАЕМ СУММУ И ПЕРЕВОДИМ В СЛОВА
      double totalSum = await db.getOrderTotal(orderId);
      String totalSumStr = _numberToRussianWords(totalSum); // Например: "Семьдесят восемь рублей 00 копеек"

      // 2. ФОРМИРУЕМ ДАННЫЕ
      String last = order['last_name'] ?? "";
      String first = order['first_name'] ?? "";
      String middle = order['middle_name'] ?? "";
      String fullFio = "$last $first $middle".trim();

      // Исправление даты
      String orderDate = "";
      if (order['order_date'] != null) {
        orderDate = order['order_date'].toString().split(' ')[0];
      } else {
        orderDate = DateFormat('dd.MM.yyyy').format(DateTime.now());
      }

      String birthDate = order['birth_date'] ?? "________________";
      String address = order['address'] ?? "________________";
      String phone = order['phone'] ?? "________________";
      String diagnosis = order['diagnosis'] ?? "Обследование";

      // 3. ПОДГОТОВКА ШАБЛОНА
      final ByteData data = await rootBundle.load('assets/templates/word_doc.docx');
      final List<int> bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final oldArchive = ZipDecoder().decodeBytes(bytes);
      final newArchive = Archive();

      // Карта замен
      final Map<String, String> replacements = {
        'sum_str': totalSumStr, // Сначала длинный тег!
        'sum': totalSum.toStringAsFixed(2),
        'fio': fullFio,
        'date': orderDate,
        'id_order': orderId.toString(),
        'diagnoz': diagnosis,
        'address': address,
        'phone': phone,
        'birth_date': birthDate,
      };

      for (var file in oldArchive) {
        if (file.name == 'word/document.xml') {
          String content = utf8.decode(file.content);

          // Сортируем ключи по длине (от длинных к коротким), чтобы sum_str не испортился от sum
          final sortedKeys = replacements.keys.toList()
            ..sort((a, b) => b.length.compareTo(a.length));

          for (var key in sortedKeys) {
            final value = replacements[key]!;
            // Регулярное выражение, которое находит тег {{key}}, даже если внутри него XML-мусор
            final regex = RegExp('\\{\\{[^}]*?$key[^}]*?\\}\\}');
            content = content.replaceAll(regex, value);
          }

          final newBytes = utf8.encode(content);
          newArchive.addFile(ArchiveFile('word/document.xml', newBytes.length, newBytes));
        } else {
          newArchive.addFile(file);
        }
      }

      // 4. СОХРАНЕНИЕ
      final List<int>? docGenerated = ZipEncoder().encode(newArchive);
      if (docGenerated != null) {
        final docDir = await getApplicationDocumentsDirectory();
        // Создаем путь: Документы\Медицинские_Документы\Договора
        final String folderPath = "${docDir.path}\\Медицинские_Документы\\Договора";
        final Directory directory = Directory(folderPath);

        if (!await directory.exists()) {
          await directory.create(recursive: true);
        }

        String safeFio = fullFio.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        final fileName = "${safeFio}_Dogovor_$orderId.docx";
        final filePath = "$folderPath\\$fileName";

        final file = File(filePath);
        await file.writeAsBytes(docGenerated, flush: true);
        await OpenFilex.open(filePath);
      }
    } catch (e) {
      debugPrint("Ошибка Word: $e");
      _showErrorSnackBar("Не удалось создать документ: $e");
    }
  }

  // --- ФУНКЦИЯ СУММЫ ПРОПИСЬЮ ---
  String _numberToRussianWords(double amount) {
    int intPart = amount.floor();
    int fractionPart = ((amount - intPart) * 100).round();

    if (intPart == 0 && fractionPart == 0) return "Ноль рублей 00 копеек";

    String result = _intToWords(intPart, false);
    if (result.isEmpty) result = "ноль";

    // Первая буква заглавная
    result = result[0].toUpperCase() + result.substring(1);

    // Рубли
    result += " " + _getDeclension(intPart, "рубль", "рубля", "рублей");

    // Копейки
    String kopStr = fractionPart.toString().padLeft(2, '0');
    result += " $kopStr " + _getDeclension(fractionPart, "копейка", "копейки", "копеек");

    return result;
  }

  String _getDeclension(int n, String one, String two, String five) {
    int n100 = n % 100;
    int n10 = n % 10;
    if (n100 >= 11 && n100 <= 19) return five;
    if (n10 == 1) return one;
    if (n10 >= 2 && n10 <= 4) return two;
    return five;
  }

  String _intToWords(int n, bool feminine) {
    if (n == 0) return "";

    final units = ["", "один", "два", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять"];
    final unitsFem = ["", "одна", "две", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять"];
    final teens = ["десять", "одиннадцать", "двенадцать", "тринадцать", "четырнадцать", "пятнадцать", "шестнадцать", "семнадцать", "восемнадцать", "девятнадцать"];
    final tens = ["", "", "двадцать", "тридцать", "сорок", "пятьдесят", "шестьдесят", "семьдесят", "восемьдесят", "девяносто"];
    final hundreds = ["", "сто", "двести", "триста", "четыреста", "пятьсот", "шестьсот", "семьсот", "восемьсот", "девятьсот"];

    List<String> parts = [];

    // Тысячи
    if (n >= 1000) {
      int thousands = n ~/ 1000;
      parts.add(_intToWordsSimplified(thousands, true));
      parts.add(_getDeclension(thousands, "тысяча", "тысячи", "тысяч"));
      n %= 1000;
    }

    // Сотни
    if (n >= 100) {
      parts.add(hundreds[n ~/ 100]);
      n %= 100;
    }

    // Десятки
    if (n >= 10 && n <= 19) {
      parts.add(teens[n - 10]);
    } else {
      if (n >= 20) {
        parts.add(tens[n ~/ 10]);
        n %= 10;
      }
      if (n > 0) {
        parts.add(feminine ? unitsFem[n] : units[n]);
      }
    }

    return parts.where((s) => s.isNotEmpty).join(" ");
  }

  String _intToWordsSimplified(int n, bool feminine) {
    if (n == 0) return "";
    final units = ["", "один", "два", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять"];
    final unitsFem = ["", "одна", "две", "три", "четыре", "пять", "шесть", "семь", "восемь", "девять"];
    final teens = ["десять", "одиннадцать", "двенадцать", "тринадцать", "четырнадцать", "пятнадцать", "шестнадцать", "семнадцать", "восемнадцать", "девятнадцать"];
    final tens = ["", "", "двадцать", "тридцать", "сорок", "пятьдесят", "шестьдесят", "семьдесят", "восемьдесят", "девяносто"];
    final hundreds = ["", "сто", "двести", "триста", "четыреста", "пятьсот", "шестьсот", "семьсот", "восемьсот", "девятьсот"];

    List<String> parts = [];
    if (n >= 100) { parts.add(hundreds[n ~/ 100]); n %= 100; }
    if (n >= 10 && n <= 19) { parts.add(teens[n - 10]); }
    else {
      if (n >= 20) { parts.add(tens[n ~/ 10]); n %= 10; }
      if (n > 0) parts.add(feminine ? unitsFem[n] : units[n]);
    }
    return parts.where((s) => s.isNotEmpty).join(" ");
  }



  Future<void> _generateExcel(Map<String, dynamic> order) async {
    try {
      final db = DatabaseHelper.instance;
      final int orderId = order['id'];

      final services = await db.getOrderServicesForReport(orderId);
      final materials = await db.getOrderMaterialsForReport(orderId);

      double sumUsl = 0;
      double sumMat = 0;

      final ByteData byteData = await rootBundle.load('assets/templates/excel.xlsx');
      var excel = ex.Excel.decodeBytes(byteData.buffer.asUint8List());
      ex.Sheet sheet = excel[excel.tables.keys.first];

      // --- СТИЛИ ---
      ex.CellStyle centerStyle = ex.CellStyle(
        horizontalAlign: ex.HorizontalAlign.Center,
        verticalAlign: ex.VerticalAlign.Center,
      );

      ex.CellStyle leftStyle = ex.CellStyle(
        horizontalAlign: ex.HorizontalAlign.Left,
        verticalAlign: ex.VerticalAlign.Center,
      );

      ex.CellStyle underlineStyle = ex.CellStyle(
        bottomBorder: ex.Border(borderStyle: ex.BorderStyle.Thin),
        verticalAlign: ex.VerticalAlign.Center,
        horizontalAlign: ex.HorizontalAlign.Left,
      );

      void applyStyleToRange(int startRow, int endRow, int startCol, int endCol, ex.CellStyle style) {
        for (int row = startRow; row <= endRow; row++) {
          for (int col = startCol; col <= endCol; col++) {
            var cell = sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row));
            cell.cellStyle = style;
          }
        }
      }

      // --- 1. ШАПКА ---
      String date = order['order_date']?.toString().split(' ')[0] ?? "";
      String fio = "${order['last_name']} ${order['first_name']} ${order['middle_name'] ?? ''}".trim();

      var titleCell = sheet.cell(ex.CellIndex.indexByString("A8"));
      titleCell.value = ex.TextCellValue("АКТ о выполнении медицинских услуг № $orderId от $date");
      titleCell.cellStyle = centerStyle;

      sheet.cell(ex.CellIndex.indexByString("A11")).value = ex.TextCellValue("заказчик $fio с другой стороны");
      sheet.cell(ex.CellIndex.indexByString("A12")).value = ex.TextCellValue("составляли настоящий акт в том, что в соответствии с договором № $orderId от $date");

      var diagCell = sheet.cell(ex.CellIndex.indexByString("A14"));
      diagCell.value = ex.TextCellValue("диагнозом: ${order['diagnosis'] ?? ''}");
      diagCell.cellStyle = underlineStyle;

      // --- 2. ТАБЛИЦА УСЛУГ ---
      int currentRow = 16; // 17-я строка в Excel (индекс 16)
      int numP = 1;

      if (services.isEmpty) {
        currentRow++; // Оставляем пустую строку, если услуг нет
      } else {
        for (int i = 0; i < services.length; i++) {
          var s = services[i];
          if (i > 0) sheet.insertRow(currentRow);

          double p = (s['price_at_time'] ?? 0).toDouble();
          double q = (s['quantity'] ?? 0).toDouble();
          double rowSum = p * q;
          sumUsl += rowSum;

          // №
          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: currentRow))
            ..value = ex.TextCellValue(numP.toString())
            ..cellStyle = centerStyle;

          // Наименование (Объединение B и C)
          sheet.merge(
            ex.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: currentRow),
            ex.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: currentRow),
          );
          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: currentRow))
            ..value = ex.TextCellValue(s['name']?.toString() ?? "")
            ..cellStyle = leftStyle;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: currentRow))
            ..value = ex.TextCellValue(s['unit']?.toString() ?? "шт.")
            ..cellStyle = centerStyle;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: currentRow))
            ..value = ex.DoubleCellValue(q)
            ..cellStyle = centerStyle;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: currentRow))
            ..value = ex.DoubleCellValue(p)
            ..cellStyle = centerStyle;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: currentRow))
            ..value = ex.DoubleCellValue(rowSum)
            ..cellStyle = centerStyle;

          currentRow++;
          numP++;
        }
      }

      // Итого по услугам
      sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: currentRow))
        ..value = ex.TextCellValue(sumUsl.toStringAsFixed(2))
        ..cellStyle = centerStyle;

      // --- 3. ТАБЛИЦА МАТЕРИАЛОВ ---
      currentRow += 5; // Отступ до таблицы материалов
      int matHeaderIdx = currentRow - 1; // Запоминаем строку заголовка материалов
      numP = 1;

      if (materials.isEmpty) {
        currentRow++;
      } else {
        for (int i = 0; i < materials.length; i++) {
          var m = materials[i];
          if (i > 0) sheet.insertRow(currentRow);

          double p = (m['price_at_time'] ?? 0).toDouble();
          double q = (m['quantity'] ?? 0).toDouble();
          double rowSum = p * q;
          sumMat += rowSum;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: currentRow))
            ..value = ex.TextCellValue(numP.toString())
            ..cellStyle = centerStyle;

          // Название (Объединение B и C)
          sheet.merge(
            ex.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: currentRow),
            ex.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: currentRow),
          );
          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: currentRow))
            ..value = ex.TextCellValue(m['name']?.toString() ?? "")
            ..cellStyle = leftStyle;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: currentRow))
            ..value = ex.TextCellValue(m['unit']?.toString() ?? "шт.")
            ..cellStyle = centerStyle;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: currentRow))
            ..value = ex.DoubleCellValue(q)
            ..cellStyle = centerStyle;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: currentRow))
            ..value = ex.DoubleCellValue(p)
            ..cellStyle = centerStyle;

          sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: currentRow))
            ..value = ex.DoubleCellValue(rowSum)
            ..cellStyle = centerStyle;

          currentRow++;
          numP++;
        }
      }

      // --- 4. ИТОГИ ---
      double totalSum = sumUsl + sumMat;

      // Сумма материалов
      sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: currentRow))
        ..value = ex.TextCellValue(sumMat.toStringAsFixed(2))
        ..cellStyle = centerStyle;

      // Общий итог (к оплате)
      currentRow += 4;
      sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 6, rowIndex: currentRow-1))
        ..value = ex.TextCellValue(totalSum.toStringAsFixed(2))
        ..cellStyle = centerStyle;

      // Сумма прописью
      currentRow += 1;
      sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: currentRow))
        ..value = ex.TextCellValue(_numberToRussianWords(totalSum));

      // Линия подписи
      currentRow += 5;
      sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: currentRow)).cellStyle = underlineStyle;

      // ФИО под подписью (БЕЗ центрирования)
      currentRow += 2;
      sheet.cell(ex.CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: currentRow-1))
        ..value = ex.TextCellValue(fio)
        ..cellStyle = leftStyle;

      // --- ФИНАЛЬНЫЙ ФИКС СТИЛЕЙ ШАПОК ---
      // Шапка услуг (16-я строка в Excel = индекс 15)
      applyStyleToRange(15, 15, 0, 6, centerStyle);

      // Шапка материалов (динамический индекс)
      if (matHeaderIdx > 0) {
        applyStyleToRange(matHeaderIdx, matHeaderIdx, 0, 6, centerStyle);
      }

      // --- 5. СОХРАНЕНИЕ В ДОКУМЕНТЫ ---
      final fileBytes = excel.encode();
      if (fileBytes != null) {
        final docDir = await getApplicationDocumentsDirectory();
        // Создаем путь: Документы\Медицинские_Документы\Акты
        final String folderPath = "${docDir.path}\\Медицинские_Документы\\Акты";
        final Directory directory = Directory(folderPath);

        if (!await directory.exists()) {
          await directory.create(recursive: true);
        }

        String safeFio = fio.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
        final fileName = "${safeFio}_Akt_$orderId.xlsx";
        final filePath = "$folderPath\\$fileName";

        final file = File(filePath);
        await file.writeAsBytes(fileBytes);
        await OpenFilex.open(filePath);
      }
    } catch (e) {
      debugPrint("Ошибка Excel: $e");
      _showErrorSnackBar("Ошибка при создании Excel: $e");
    }
  }



  // 3. ОБЯЗАТЕЛЬНО ДОБАВЬТЕ ЭТОТ МЕТОД (его не было в вашем коде)
  void _showErrorSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.redAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

}
