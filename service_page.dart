import 'package:flutter/material.dart';
import '../database_helper.dart';
import 'package:flutter/services.dart';


class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key});
  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage> {
  List<Map<String, dynamic>> _services = [];
  List<Map<String, dynamic>> _units = [];

  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _hasMore = true;
  int _currentOffset = 0;
  final int _limit = 50;

  bool _isDeleteMode = false;
  List<int> _selectedIds = [];
  String _searchQuery = "";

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
      _services.clear();
      _hasMore = true;
    });

    final data = await DatabaseHelper.instance.getServices(
      limit: _limit,
      offset: 0,
      search: _searchQuery,
    );
    final unitsData = await DatabaseHelper.instance.getUnits();

    setState(() {
      _services = data;
      _units = unitsData.where((u) => u['type'] == 'service').toList();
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

    final data = await DatabaseHelper.instance.getServices(
      limit: _limit,
      offset: _currentOffset,
      search: _searchQuery,
    );

    setState(() {
      _isLoading = false;
      if (data.isEmpty) {
        _hasMore = false;
      } else {
        _services.addAll(data);
        _currentOffset += data.length;
        if (data.length < _limit) _hasMore = false;
      }
    });
  }

  void _showServiceDialog({Map<String, dynamic>? existing}) {
    showDialog(
      context: context,
      builder: (ctx) => ServiceEditDialog(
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
      content: Text("Удалить выбранные услуги (${_selectedIds.length} шт.)?"),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text("Отмена")),
        ElevatedButton(style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: () => Navigator.pop(ctx, true), child: const Text("Удалить", style: TextStyle(color: Colors.white))),
      ],
    ));
    if (confirm == true) {
      for (int id in _selectedIds) await DatabaseHelper.instance.deleteService(id);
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
            // ПАНЕЛЬ УПРАВЛЕНИЯ
            Row(children: [
              if (!_isDeleteMode)
                _iconBtn(Icons.add_rounded, Colors.green[600]!, () => _showServiceDialog(), tooltip: "Новая услуга")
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
                      _refresh();
                    },
                    decoration: const InputDecoration(
                        hintText: "Поиск по названию или коду услуги...",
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
                            // Возвращаем flex 12 и отступ справа 30, чтобы "вытолкнуть" Ед.изм вправо
                            _headerCell('Наименование', 12, padding: const EdgeInsets.only(right: 30)),
                            _headerCell('Ед.изм.', 2),

                            // ФИКСИРОВАННЫЙ РАЗРЫВ 100 ПИКСЕЛЕЙ ПЕРЕД ЦЕНОЙ
                            const SizedBox(width: 100),

                            _headerCell('Цена', 3),
                          ],
                        ),
                      ),
                      // ТЕЛО ТАБЛИЦЫ
                      Expanded(
                        child: ListView.builder(
                          controller: _scrollController,
                          itemCount: _services.length + (_hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == _services.length) {
                              return const Center(child: Padding(
                                padding: EdgeInsets.all(12),
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ));
                            }

                            final s = _services[index];
                            final id = s['id'] as int;
                            bool isSelected = _selectedIds.contains(id);

                            return InkWell(
                              onTap: () => _isDeleteMode ? _toggleSelect(id) : _showServiceDialog(existing: s),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(
                                  border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black12)),
                                  color: isSelected ? Colors.red.withValues(alpha: 0.05) : null,
                                ),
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
                                    _dataCell(s['code'] ?? '-', 1, color: Colors.grey),
                                    // Возвращаем flex 12 и отступ 30
                                    _dataCell(s['name'] ?? '', 12, wrap: true, padding: const EdgeInsets.only(right: 30)),
                                    _dataCell(s['unit'] ?? 'усл', 2),

                                    // ФИКСИРОВАННЫЙ РАЗРЫВ 100 ПИКСЕЛЕЙ ПЕРЕД ЦЕНОЙ
                                    const SizedBox(width: 100),

                                    _dataCell("${s['price']} р.", 3,
                                      color: Colors.blue,
                                      fontWeight: FontWeight.bold,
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

            // ПАНЕЛЬ ПОДТВЕРЖДЕНИЯ УДАЛЕНИЯ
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
  // --- ВСПОМОГАТЕЛЬНЫЕ МЕТОДЫ ЯЧЕЕК ---

  Widget _headerCell(String label, int flex, {TextAlign align = TextAlign.left, EdgeInsets padding = EdgeInsets.zero}) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: padding,
        child: Text(
          label,
          textAlign: align,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
    );
  }

  Widget _dataCell(String text, int flex, {Color? color, FontWeight? fontWeight, TextAlign align = TextAlign.left, bool wrap = false, EdgeInsets padding = EdgeInsets.zero}) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: padding,
        child: Text(
          text,
          textAlign: align,
          style: TextStyle(fontSize: 14, color: color, fontWeight: fontWeight),
          softWrap: wrap, // Разрешаем перенос, если wrap: true
          overflow: wrap ? TextOverflow.visible : TextOverflow.ellipsis,
        ),
      ),
    );
  }
  void _toggleSelect(int id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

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
class ServiceEditDialog extends StatefulWidget {
  final Map<String, dynamic>? existing;
  final List<Map<String, dynamic>> units;
  final VoidCallback onRefresh;

  const ServiceEditDialog({super.key, this.existing, required this.units, required this.onRefresh});

  @override
  State<ServiceEditDialog> createState() => _ServiceEditDialogState();
}

class _ServiceEditDialogState extends State<ServiceEditDialog> {
  late TextEditingController codeCtrl, nameCtrl, priceCtrl;
  final fn1 = FocusNode(), fn2 = FocusNode(), fn3 = FocusNode();
  String? nameError, priceError, codeError, selectedUnit;

  @override
  void initState() {
    super.initState();
    bool isEdit = widget.existing != null;
    codeCtrl = TextEditingController(text: isEdit ? widget.existing!['code'] : "");
    nameCtrl = TextEditingController(text: isEdit ? widget.existing!['name'] : "");
    priceCtrl = TextEditingController(text: isEdit ? widget.existing!['price'].toString() : "");
    selectedUnit = isEdit ? widget.existing!['unit'] : (widget.units.isNotEmpty ? widget.units[0]['short_name'] : "усл");

    _setupNode(fn1, next: fn2);
    _setupNode(fn2, next: fn3, prev: fn1);
    _setupNode(fn3, prev: fn2);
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
    final data = {'code': codeCtrl.text.trim(), 'name': nameCtrl.text.trim(), 'price': double.parse(priceCtrl.text), 'unit': selectedUnit};
    try {
      if (widget.existing != null) {
        await DatabaseHelper.instance.updateService(widget.existing!['id'], data);
      } else {
        await DatabaseHelper.instance.addItem('services', data);
      }
      widget.onRefresh(); Navigator.pop(context);
    } catch (e) {
      if (e.toString().contains("UNIQUE")) setState(() => codeError = "Код уже занят");
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing != null ? "Редактировать услугу" : "Новая услуга"),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(codeCtrl, "Код", fn1, error: codeError, next: fn2),
        _field(nameCtrl, "Наименование *", fn2, error: nameError, next: fn3, autoFocus: true),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: _field(priceCtrl, "Цена *", fn3, error: priceError, isNumeric: true)),
          const SizedBox(width: 10),
          Expanded(child: DropdownButtonFormField<String>(
            value: selectedUnit, decoration: const InputDecoration(labelText: "Ед.изм", border: OutlineInputBorder(), isDense: true),
            items: widget.units.map((u) => DropdownMenuItem(value: u['short_name'].toString(), child: Text(u['short_name']))).toList(),
            onChanged: (v) => selectedUnit = v,
          )),
        ]),
      ]),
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