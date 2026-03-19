import 'package:flutter/material.dart';
import '../database_helper.dart';
import 'package:flutter/services.dart';
class UnitsPage extends StatefulWidget {
  const UnitsPage({super.key});
  @override
  State<UnitsPage> createState() => _UnitsPageState();
}

class _UnitsPageState extends State<UnitsPage> {
  List<Map<String, dynamic>> _units = [];

  // Раздельные состояния для двух колонок
  bool _delModeS = false;
  List<int> _selS = [];

  bool _delModeM = false;
  List<int> _selM = [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  void _refresh() async {
    final data = await DatabaseHelper.instance.getUnits();
    setState(() {
      _units = data;
      _selS = []; _selM = [];
      _delModeS = false; _delModeM = false;
    });
  }

  void _showUnitDialog({Map<String, dynamic>? existingUnit, required String defaultType}) {
    showDialog(
      context: context,
      builder: (ctx) => UnitEditDialog(
        existingUnit: existingUnit,
        defaultType: defaultType,
        allUnits: _units, // Передаем список для проверки дубликатов
        onRefresh: _refresh,
      ),
    );
  }

  void _confirmDelete(List<int> ids) async {
    bool? confirm = await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text("Удаление"),
      content: Text("Удалить выбранные записи (${ids.length} шт.)?"),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Отмена")),
        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text("Удалить", style: TextStyle(color: Colors.white))),
      ],
    ));
    if (confirm == true) {
      for (int id in ids) await DatabaseHelper.instance.deleteUnit(id);
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          children: [
            // КОЛОНКА УСЛУГ
            Expanded(child: _buildSection("УСЛУГИ", "service", isDark, _delModeS, _selS, (val) => setState(() => _delModeS = val))),
            const SizedBox(width: 24),
            // КОЛОНКА МАТЕРИАЛОВ
            Expanded(child: _buildSection("МАТЕРИАЛЫ", "material", isDark, _delModeM, _selM, (val) => setState(() => _delModeM = val))),
          ],
        ),
      ),
    );
  }

  Widget _buildSection(String title, String type, bool isDark, bool isDelMode, List<int> selList, Function(bool) setDelMode) {
    final filtered = _units.where((u) {
      if (type == 'service') return u['type'] == 'service' || u['type'] == null;
      return u['type'] == 'material';
    }).toList();

    return Column(
      children: [
        // ЗАГОЛОВОК СЕКЦИИ С КНОПКАМИ
        Row(
          children: [
            Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.blue)),
            const Spacer(),
            // Кнопка мусорки
            IconButton(
              onPressed: () => setDelMode(!isDelMode),
              icon: Icon(isDelMode ? Icons.close : Icons.delete_outline, size: 20, color: isDelMode ? Colors.grey : Colors.redAccent),
            ),
            // Кнопка плюса
            if (!isDelMode)
              IconButton(
                onPressed: () => _showUnitDialog(defaultType: type),
                icon: const Icon(Icons.add_circle_outline, color: Colors.green, size: 20),
              ),
          ],
        ),

        const SizedBox(height: 8),

        // ТАБЛИЦА
        Expanded(
          child: Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SingleChildScrollView(
                child: DataTable(
                  columnSpacing: 10,
                  showCheckboxColumn: isDelMode,
                  columns: const [
                    DataColumn(label: Text('Наименование')),
                    DataColumn(label: Text('Сокращение')),
                  ],
                  showBottomBorder: true,
                  rows: filtered.map((u) {
                    final id = u['id'] as int;
                    return DataRow(
                      selected: selList.contains(id),
                      onSelectChanged: (v) {
                        if (isDelMode) {
                          setState(() { v! ? selList.add(id) : selList.remove(id); });
                        } else {
                          _showUnitDialog(existingUnit: u, defaultType: type);
                        }
                      },
                      cells: [
                        DataCell(Text(u['name'], style: const TextStyle(fontSize: 13))),
                        DataCell(Text(u['short_name'], style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue, fontSize: 13))),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
        ),

        // ПАНЕЛЬ УДАЛЕНИЯ ДЛЯ КОНКРЕТНОЙ ТАБЛИЦЫ
        if (isDelMode && selList.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ElevatedButton(
              onPressed: () => _confirmDelete(selList),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size(double.infinity, 40)),
              child: Text("УДАЛИТЬ (${selList.length})"),
            ),
          )
      ],
    );
  }
}
class UnitEditDialog extends StatefulWidget {
  final Map<String, dynamic>? existingUnit;
  final String defaultType;
  final List<Map<String, dynamic>> allUnits;
  final VoidCallback onRefresh;

  const UnitEditDialog({
    super.key,
    this.existingUnit,
    required this.defaultType,
    required this.allUnits,
    required this.onRefresh,
  });

  @override
  State<UnitEditDialog> createState() => _UnitEditDialogState();
}

class _UnitEditDialogState extends State<UnitEditDialog> {
  late TextEditingController nameCtrl, shortCtrl;
  final fn1 = FocusNode(), fn2 = FocusNode();

  String? nameError;
  String? shortError;
  String? duplicateError;
  late bool isEdit;

  @override
  void initState() {
    super.initState();
    isEdit = widget.existingUnit != null;
    nameCtrl = TextEditingController(text: isEdit ? widget.existingUnit!['name'] : "");
    shortCtrl = TextEditingController(text: isEdit ? widget.existingUnit!['short_name'] : "");

    // Настройка перемещения по стрелкам
    _setupNode(fn1, next: fn2);
    _setupNode(fn2, prev: fn1);
  }

  void _setupNode(FocusNode node, {FocusNode? next, FocusNode? prev}) {
    node.onKeyEvent = (node, event) {
      if (event is KeyDownEvent) {
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          next?.requestFocus(); return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          prev?.requestFocus(); return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    };
  }

  @override
  void dispose() {
    nameCtrl.dispose();
    shortCtrl.dispose();
    fn1.dispose();
    fn2.dispose();
    super.dispose();
  }

  Future<void> onSave() async {
    String n = nameCtrl.text.trim();
    String s = shortCtrl.text.trim();

    setState(() {
      nameError = n.isEmpty ? "Введите наименование" : null;
      shortError = s.isEmpty ? "Введите сокращение" : null;
      duplicateError = null;
    });

    if (nameError != null || shortError != null) return;

    // Проверка на дубликаты
    bool isDuplicate = widget.allUnits.any((u) =>
    u['type'] == widget.defaultType &&
        u['short_name'].toString().toLowerCase() == s.toLowerCase() &&
        u['id'] != (isEdit ? widget.existingUnit!['id'] : -1)
    );

    if (isDuplicate) {
      setState(() => duplicateError = "В этой категории '$s' уже есть!");
      return;
    }

    final data = {'name': n, 'short_name': s, 'type': widget.defaultType};
    if (isEdit) {
      await DatabaseHelper.instance.updateUnit(widget.existingUnit!['id'], data);
    } else {
      await DatabaseHelper.instance.addItem('units', data);
    }

    widget.onRefresh();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(isEdit ? "Редактировать" : "Новая единица"),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (duplicateError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(duplicateError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
            ),

          TextField(
            controller: nameCtrl,
            focusNode: fn1,
            autofocus: true,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: "Наименование",
              errorText: nameError,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (_) => onSave(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: shortCtrl,
            focusNode: fn2,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: "Сокращение",
              errorText: shortError,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onSubmitted: (_) => onSave(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text("Отмена")),
        ElevatedButton(
          onPressed: onSave,
          child: const Text("Сохранить"),
        ),
      ],
    );
  }
}