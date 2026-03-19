import 'package:flutter/material.dart';
import '../database_helper.dart';
import 'package:flutter/services.dart';

class MaterialsPage extends StatefulWidget {
  const MaterialsPage({super.key});
  @override
  State<MaterialsPage> createState() => _MaterialsPageState();
}

class _MaterialsPageState extends State<MaterialsPage> {
  List<Map<String, dynamic>> _materials = [];
  List<Map<String, dynamic>> _units = [];

  bool _isDeleteMode = false;
  List<int> _selectedIds = [];
  String _searchQuery = "";

  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _hasMore = true;
  int _currentOffset = 0;
  final int _limit = 50;

  @override
  void initState() {
    super.initState();
    _refresh();
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >= _scrollController.position.maxScrollExtent - 200) {
        _loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _refresh() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _currentOffset = 0;
      _materials.clear();
      _hasMore = true;
    });

    // Вызываем метод БД с лимитом и поиском
    final data = await DatabaseHelper.instance.getMaterials(
      limit: _limit,
      offset: 0,
      search: _searchQuery,
    );
    final unitsData = await DatabaseHelper.instance.getUnits();

    setState(() {
      _materials = data;
      _units = unitsData.where((u) => u['type'] == 'material').toList();
      _isLoading = false;
      _currentOffset = data.length;
      if (data.length < _limit) _hasMore = false;
      _selectedIds = [];
      _isDeleteMode = false;
    });
  }

  void _loadMore() async {
    if (_isLoading || !_hasMore) return;
    setState(() => _isLoading = true);

    final data = await DatabaseHelper.instance.getMaterials(
      limit: _limit,
      offset: _currentOffset,
      search: _searchQuery,
    );

    setState(() {
      _isLoading = false;
      if (data.isEmpty) {
        _hasMore = false;
      } else {
        _materials.addAll(data);
        _currentOffset += data.length;
        if (data.length < _limit) _hasMore = false;
      }
    });
  }

  void _showMaterialDialog({Map<String, dynamic>? existing}) {
    showDialog(
      context: context,
      builder: (ctx) => MaterialEditDialog(
        existing: existing,
        units: _units,
        onRefresh: _refresh,
      ),
    );
  }

  void _confirmDelete() async {
    if (_selectedIds.isEmpty) return;
    bool? confirm = await showDialog(context: context, builder: (ctx) => AlertDialog(
      title: const Text("Удаление"),
      content: Text("Удалить выбранные материалы (${_selectedIds.length} шт.)?"),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Отмена")),
        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text("Удалить", style: TextStyle(color: Colors.white))),
      ],
    ));
    if (confirm == true) {
      for (int id in _selectedIds) await DatabaseHelper.instance.deleteMaterial(id);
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
        child: Column(
          children: [
            // --- ПАНЕЛЬ УПРАВЛЕНИЯ ---
            Row(children: [
              if (!_isDeleteMode)
                _iconBtn(Icons.add_rounded, Colors.green[600]!, () => _showMaterialDialog(), tooltip: "Добавить материал")
              else
                _iconBtn(Icons.close, Colors.grey, () => setState(() { _isDeleteMode = false; _selectedIds.clear(); })),

              const SizedBox(width: 8),

              _iconBtn(
                Icons.delete_outline,
                _isDeleteMode ? Colors.red : Colors.redAccent,
                    () => setState(() => _isDeleteMode = !_isDeleteMode),
                isOutlined: !_isDeleteMode,
                tooltip: "Удаление",
              ),

              const SizedBox(width: 16),

              Expanded(
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                      color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(8)
                  ),
                  child: TextField(
                    onChanged: (v) {
                      _searchQuery = v;
                      _refresh(); // Сбрасываем список и ищем заново
                    },
                    decoration: const InputDecoration(
                        hintText: "Поиск по названию или коду...",
                        prefixIcon: Icon(Icons.search, size: 18),
                        border: InputBorder.none,
                        isCollapsed: true,
                        contentPadding: EdgeInsets.only(top: 10)
                    ),
                  ),
                ),
              ),
            ]),

            const SizedBox(height: 16),

            // --- ТАБЛИЦА С ПАГИНАЦИЕЙ ---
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
                  child: Column(
                    children: [
                      // ШАПКА ТАБЛИЦЫ
                      Container(
                        height: 56,
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black12)),
                          color: isDark ? Colors.white.withValues(alpha: 0.02) : Colors.black.withValues(alpha: 0.01),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            if (_isDeleteMode) const SizedBox(width: 42),
                            _headerCell('Код', 1),
                            _headerCell('Наименование', 3),
                            _headerCell('Дозировка', 2),
                            _headerCell('Ед.изм.', 1),
                            _headerCell('Цена', 2),
                          ],
                        ),
                      ),
                      // ТЕЛО ТАБЛИЦЫ
                      Expanded(
                        child: ListView.builder(
                          controller: _scrollController,
                          itemCount: _materials.length + (_hasMore ? 1 : 0),
                          itemExtent: 52, // Фиксированная высота строки для скорости
                          itemBuilder: (context, index) {
                            if (index == _materials.length) {
                              return const Center(
                                child: Padding(
                                  padding: EdgeInsets.all(8.0),
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                ),
                              );
                            }

                            final m = _materials[index];
                            final id = m['id'] as int;
                            bool isSelected = _selectedIds.contains(id);

                            return InkWell(
                              onTap: () => _isDeleteMode
                                  ? _toggleSelect(id)
                                  : _showMaterialDialog(existing: m),
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black12)),
                                  color: isSelected ? Colors.red.withValues(alpha: 0.05) : null,
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: Row(
                                  children: [
                                    if (_isDeleteMode)
                                      SizedBox(
                                        width: 42,
                                        child: Checkbox(
                                          value: isSelected,
                                          onChanged: (_) => _toggleSelect(id),
                                        ),
                                      ),
                                    _dataCell(m['code'] ?? '-', 1, color: Colors.grey),
                                    _dataCell(m['name'] ?? '', 3),
                                    _dataCell(m['dosage'] ?? '-', 2),
                                    _dataCell(m['unit'] ?? 'шт', 1),
                                    // ЦЕНА (Увеличенный блок)
                                    Expanded(
                                      flex: 2,
                                      child: Text(
                                        "${m['price']} р.",
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            color: Colors.blue
                                        ),
                                        softWrap: false,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // --- ПАНЕЛЬ УДАЛЕНИЯ ---
            if (_isDeleteMode && _selectedIds.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
                ),
                child: Row(children: [
                  Text("Выбрано: ${_selectedIds.length}", style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: _confirmDelete,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                    child: const Text("ПОДТВЕРДИТЬ УДАЛЕНИЕ"),
                  )
                ]),
              )
          ],
        ),
      ),
    );
  }

  // Не забудьте добавить эти вспомогательные методы в класс _MaterialsPageState:
  void _toggleSelect(int id) {
    setState(() {
      _selectedIds.contains(id) ? _selectedIds.remove(id) : _selectedIds.add(id);
    });
  }

  Widget _headerCell(String label, int flex) => Expanded(
    flex: flex,
    child: Text(
      label,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
    ),
  );

  Widget _dataCell(String text, int flex, {Color? color}) => Expanded(
    flex: flex,
    child: Text(
      text,
      style: TextStyle(fontSize: 14, color: color),
      overflow: TextOverflow.ellipsis,
    ),
  );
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
}
class MaterialEditDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final List<Map<String, dynamic>> units;
  final VoidCallback onRefresh;

  const MaterialEditDialog({super.key, this.existing, required this.units, required this.onRefresh});

  @override
  State<MaterialEditDialog> createState() => _MaterialEditDialogState();
}

class _MaterialEditDialogState extends State<MaterialEditDialog> {
  late TextEditingController codeCtrl, nameCtrl, dosageCtrl, priceCtrl;
  final fn1 = FocusNode(), fn2 = FocusNode(), fn3 = FocusNode(), fn4 = FocusNode();
  String? nameError, priceError, codeError, selectedUnit;

  @override
  void initState() {
    super.initState();
    bool isEdit = widget.existing != null;
    codeCtrl = TextEditingController(text: isEdit ? widget.existing!['code'] : "");
    nameCtrl = TextEditingController(text: isEdit ? widget.existing!['name'] : "");
    dosageCtrl = TextEditingController(text: isEdit ? widget.existing!['dosage'] : "");
    priceCtrl = TextEditingController(text: isEdit ? widget.existing!['price'].toString() : "");
    selectedUnit = isEdit ? widget.existing!['unit'] : (widget.units.isNotEmpty ? widget.units[0]['short_name'] : "шт");

    _setupNode(fn1, next: fn2);
    _setupNode(fn2, next: fn3, prev: fn1);
    _setupNode(fn3, next: fn4, prev: fn2);
    _setupNode(fn4, prev: fn3);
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

  bool _validate() {
    setState(() {
      nameError = nameCtrl.text.trim().isEmpty ? "Обязательное поле" : null;
      double? p = double.tryParse(priceCtrl.text.trim());
      priceError = (priceCtrl.text.isEmpty || p == null) ? "Введите цену" : null;
      codeError = null;
    });
    return nameError == null && priceError == null;
  }

  Future<void> onSave() async {
    if (!_validate()) return;
    final data = {
      'code': codeCtrl.text.trim(), 'name': nameCtrl.text.trim(),
      'dosage': dosageCtrl.text.trim(), 'price': double.parse(priceCtrl.text), 'unit': selectedUnit
    };
    try {
      if (widget.existing != null) {
        await DatabaseHelper.instance.updateMaterial(widget.existing!['id'], data);
      } else {
        await DatabaseHelper.instance.addItem('materials', data);
      }
      widget.onRefresh(); Navigator.pop(context);
    } catch (e) {
      if (e.toString().contains("UNIQUE")) setState(() => codeError = "Артикул уже существует");
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing != null ? "Редактировать материал" : "Новый материал"),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(codeCtrl, "Артикул / Код", fn1, error: codeError, next: fn2),
        _field(nameCtrl, "Наименование *", fn2, error: nameError, next: fn3, autoFocus: true),
        _field(dosageCtrl, "Дозировка", fn3, next: fn4),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: _field(priceCtrl, "Цена *", fn4, error: priceError, isNumeric: true)),
          const SizedBox(width: 10),
          Expanded(child: DropdownButtonFormField<String>(
            value: selectedUnit, decoration: const InputDecoration(labelText: "Ед.изм", border: OutlineInputBorder(), isDense: true),
            items: widget.units.map((u) => DropdownMenuItem(value: u['short_name'].toString(), child: Text(u['short_name']))).toList(),
            onChanged: (v) => selectedUnit = v,
          )),
        ]),
      ])),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text("Отмена")), ElevatedButton(onPressed: onSave, child: const Text("Сохранить"))],
    );
  }

  Widget _field(TextEditingController ctrl, String label, FocusNode node, {FocusNode? next, String? error, bool isNumeric = false, bool autoFocus = false}) {
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(
      controller: ctrl, focusNode: node, autofocus: autoFocus,
      keyboardType: isNumeric ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(labelText: label, errorText: error, border: const OutlineInputBorder(), isDense: true),
      onSubmitted: (_) => _validate() ? (next != null ? next.requestFocus() : onSave()) : null,
      onChanged: (_) => setState(() { nameError = null; priceError = null; codeError = null; }),
    ));
  }
}