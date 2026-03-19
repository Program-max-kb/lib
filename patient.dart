import 'package:flutter/material.dart';
import '../database_helper.dart';
import 'orders/add_orders.dart';
import 'package:flutter/services.dart';

class PatientsPage extends StatefulWidget {
  const PatientsPage({super.key});
  @override
  State<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends State<PatientsPage> {
  List<Map<String, dynamic>> _patients = [];
  String _searchQuery = "";
  bool _isDeleteMode = false;
  List<int> _selectedIds = [];
  // ДОБАВИТЬ В НАЧАЛО _PatientsPageState
  final ScrollController _scrollController = ScrollController();
  bool _isLoading = false;
  bool _hasMore = true;
  int _currentOffset = 0;
  final int _limit = 40; // Количество за раз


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

// ЗАМЕНИТЬ _refresh
  void _refresh() async {
    if (_isLoading) return;
    setState(() {
      _isLoading = true;
      _currentOffset = 0;
      _patients.clear();
      _hasMore = true;
    });

    final data = await DatabaseHelper.instance.getPatients(
        limit: _limit,
        offset: 0,
        search: _searchQuery
    );

    setState(() {
      _patients = data;
      _isLoading = false;
      _currentOffset = data.length;
      if (data.length < _limit) _hasMore = false;
      _selectedIds = [];
      _isDeleteMode = false;
    });
  }

// ДОБАВИТЬ _loadMore
  void _loadMore() async {
    if (_isLoading || !_hasMore) return;
    setState(() => _isLoading = true);

    final data = await DatabaseHelper.instance.getPatients(
        limit: _limit,
        offset: _currentOffset,
        search: _searchQuery
    );

    setState(() {
      _isLoading = false;
      if (data.isEmpty) {
        _hasMore = false;
      } else {
        _patients.addAll(data);
        _currentOffset += data.length;
        if (data.length < _limit) _hasMore = false;
      }
    });
  }

  // --- МЕТОД: ДИАЛОГ ДОБАВЛЕНИЯ НОВОГО КЛИЕНТА ---
  void _showAddPatientDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AddPatientDialog(onRefresh: _refresh),
    );
  }

  // --- МЕТОД ПОДТВЕРЖДЕНИЯ И УДАЛЕНИЯ ---
  void _confirmDelete() async {
    if (_selectedIds.isEmpty) return;

    bool? confirm = await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("Подтверждение удаления"),
        content: Text("Удалить выбранных клиентов (${_selectedIds.length} шт.)? Это действие нельзя отменить."),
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
        await DatabaseHelper.instance.deletePatient(id);
      }
      _refresh();
    }
  }

  // --- ДИАЛОГ: КАРТОЧКА КЛИЕНТА + ИСТОРИЯ ---
  void _showPatientCard(Map<String, dynamic> patient) async {
    final orders = await DatabaseHelper.instance.getOrdersByPatient(patient['id']);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Container(
          width: 900,
          height: 700,
          padding: const EdgeInsets.all(32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: Colors.blue.withValues(alpha: 0.1),
                  child: const Icon(Icons.person, size: 35, color: Colors.blue),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "${patient['last_name']} ${patient['first_name']} ${patient['middle_name'] ?? ''}",
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      Text("ID клиента: ${patient['id']}", style: const TextStyle(color: Colors.grey)),
                    ],
                  ),
                ),
                IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
              ]),
              const SizedBox(height: 30),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.grey.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _infoBlock("ТЕЛЕФОН", patient['phone'] ?? '—', Icons.phone),
                    _infoBlock("ДАТА РОЖДЕНИЯ", patient['birth_date'] ?? '—', Icons.cake),
                    _infoBlock("АДРЕС", patient['address'] ?? '—', Icons.location_on),
                  ],
                ),
              ),
              const SizedBox(height: 40),
              const Text("ИСТОРИЯ ПОСЕЩЕНИЙ",
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
              const SizedBox(height: 15),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.black12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: orders.isEmpty
                      ? const Center(child: Text("История заказов пуста", style: TextStyle(color: Colors.grey)))
                      : ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SingleChildScrollView(
                      child: DataTable(
                        showCheckboxColumn: false,
                        dataRowMinHeight: 50,
                        dataRowMaxHeight: 100, // Увеличили высоту, чтобы влезло до 5 строк текста
                        headingRowColor: WidgetStateProperty.all(Colors.grey.withValues(alpha: 0.05)),
                        columns: const [
                          DataColumn(label: Text("Дата приема")),
                          DataColumn(label: Text("Диагноз / Комментарий")),
                        ],
                        rows: orders.map((o) => DataRow(
                          onSelectChanged: (selected) async {
                            if (selected == true) {
                              final fullOrder = await DatabaseHelper.instance.getOrderById(o['id']);
                              if (fullOrder != null && mounted) {
                                final result = await showDialog(
                                  context: context,
                                  builder: (context) => OrderDialog(
                                    existingOrder: fullOrder,
                                    orders: const [],
                                  ),
                                );
                                if (result == true) {
                                  Navigator.pop(ctx);
                                  _refresh();
                                }
                              }
                            }
                          },
                          cells: [
                            DataCell(Text(
                              o['order_date'],
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.blue),
                            )),
                            DataCell(
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8.0),
                                child: SizedBox(
                                  width: 500, // Задаем ширину, чтобы текст начал переноситься
                                  child: Text(
                                    o['diagnosis'] ?? '—',
                                    maxLines: 5, // Возвращаем 5 строк
                                    overflow: TextOverflow.ellipsis, // Если больше 5 строк — обрежет с точками
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )).toList(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoBlock(String label, String value, IconData icon) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(children: [
        Icon(icon, size: 14, color: Colors.blue),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 4),
      Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(children: [
          // --- ВЕРХНЯЯ ПАНЕЛЬ (без изменений) ---
          Row(children: [
            if (!_isDeleteMode)
              _iconBtn(Icons.person_add_alt_1_rounded, Colors.green[600]!, () {
                _showAddPatientDialog();
              }, tooltip: "Новый клиент")
            else
              _iconBtn(Icons.close, Colors.grey, () => setState(() {
                _isDeleteMode = false;
                _selectedIds.clear();
              }), tooltip: "Отмена"),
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
                height: 40,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: TextField(
                  onChanged: (v) {
                    _searchQuery = v;
                    _refresh(); // Пагинация подхватит поиск
                  },
                  decoration: const InputDecoration(
                    hintText: "Поиск по ФИО или телефону...",
                    prefixIcon: Icon(Icons.search, size: 20),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.only(top: 6),
                  ),
                ),
              ),
            ),
          ]),

          const SizedBox(height: 20),

          // --- ТАБЛИЦА В ВАШЕМ СТАРОМ ДИЗАЙНЕ ---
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
                    // ШАПКА ТАБЛИЦЫ (Копия дизайна DataTable)
                    Container(
                      height: 56, // Стандартная высота шапки DataTable
                      decoration: BoxDecoration(
                        // Убрали серый фон, оставили только нижнюю границу
                        border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black12, width: 1)),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          if (_isDeleteMode) const SizedBox(width: 42),
                          _headerCell('ID', 1),
                          _headerCell('Фамилия', 3),
                          _headerCell('Имя', 3),
                          _headerCell('Отчество', 3),
                          _headerCell('Телефон', 3),
                          _headerCell('Дата рождения', 3),
                        ],
                      ),
                    ),
                    // ТЕЛО ТАБЛИЦЫ (ListView.builder для скорости)
                    Expanded(
                      child: ListView.builder(
                        controller: _scrollController,
                        itemCount: _patients.length + (_hasMore ? 1 : 0),
                        itemExtent: 52, // Фиксированная высота строки как в DataTable
                        itemBuilder: (context, index) {
                          if (index == _patients.length) {
                            return const Center(child: Padding(
                              padding: EdgeInsets.all(8.0),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ));
                          }

                          final p = _patients[index];
                          final id = p['id'] as int;
                          bool isSelected = _selectedIds.contains(id);

                          return InkWell(
                            onTap: () => _isDeleteMode ? _toggleSelect(id) : _showPatientCard(p),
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
                                  _dataCell(p['id'].toString(), 1, color: Colors.grey),
                                  _dataCell(p['last_name'] ?? '', 3),
                                  _dataCell(p['first_name'] ?? '', 3),
                                  _dataCell(p['middle_name'] ?? '-', 3),
                                  _dataCell(p['phone'] ?? '-', 3),
                                  _dataCell(p['birth_date'] ?? '-', 3),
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

          // ПАНЕЛЬ УДАЛЕНИЯ (Ваш дизайн)
          if (_isDeleteMode && _selectedIds.isNotEmpty)
            _buildDeletePanel(),
        ]),
      ),
    );
  }

  // --- Вспомогательные методы для соблюдения стиля ---

  Widget _headerCell(String label, int flex) => Expanded(
    flex: flex,
    child: Text(
      label,
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        fontSize: 14, // Стандартный размер заголовка DataTable
        // Убрали color: Colors.blueGrey
      ),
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

  void _toggleSelect(int id) {
    setState(() {
      _selectedIds.contains(id) ? _selectedIds.remove(id) : _selectedIds.add(id);
    });
  }

  Widget _buildDeletePanel() {
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
      ),
      child: Row(children: [
        Text("Выбрано для удаления: ${_selectedIds.length}",
            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.red)),
        const Spacer(),
        ElevatedButton(
          onPressed: _confirmDelete,
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
          child: const Text("ПОДТВЕРДИТЬ УДАЛЕНИЕ"),
        )
      ]),
    );
  }

  Widget _iconBtn(IconData i, Color c, VoidCallback t, {bool isOutlined = false, String? tooltip}) {
    return Tooltip(
      message: tooltip ?? "",
      child: InkWell(
        onTap: t,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          height: 40, width: 40,
          decoration: BoxDecoration(
            color: isOutlined ? Colors.transparent : c,
            border: isOutlined ? Border.all(color: c.withValues(alpha: 0.5)) : null,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(i, size: 22, color: isOutlined ? c : Colors.white),
        ),
      ),
    );
  }
}

class AddPatientDialog extends StatefulWidget {
  final Function() onRefresh;
  const AddPatientDialog({super.key, required this.onRefresh});

  @override
  State<AddPatientDialog> createState() => _AddPatientDialogState();
}

class _AddPatientDialogState extends State<AddPatientDialog> {
  final lname = TextEditingController();
  final fname = TextEditingController();
  final mname = TextEditingController();
  final phone = TextEditingController();
  final birth = TextEditingController();
  final address = TextEditingController();

  // Узлы фокуса
  final fn1 = FocusNode();
  final fn2 = FocusNode();
  final fn3 = FocusNode();
  final fn4 = FocusNode();
  final fn5 = FocusNode();
  final fn6 = FocusNode();

  String? lnameError;
  String? fnameError;

  @override
  void initState() {
    super.initState();
    // Настраиваем обработку стрелок для каждого узла
    _setupFocusNode(fn1, next: fn2, prev: null);
    _setupFocusNode(fn2, next: fn3, prev: fn1);
    _setupFocusNode(fn3, next: fn4, prev: fn2);
    _setupFocusNode(fn4, next: fn5, prev: fn3);
    _setupFocusNode(fn5, next: fn6, prev: fn4);
    _setupFocusNode(fn6, next: null, prev: fn5);
  }

  void _setupFocusNode(FocusNode node, {FocusNode? next, FocusNode? prev}) {
    node.onKeyEvent = (node, event) {
      if (event is KeyDownEvent) {
        if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
          next?.requestFocus();
          return KeyEventResult.handled;
        } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
          prev?.requestFocus();
          return KeyEventResult.handled;
        }
      }
      return KeyEventResult.ignored;
    };
  }

  @override
  void dispose() {
    lname.dispose(); fname.dispose(); mname.dispose();
    phone.dispose(); birth.dispose(); address.dispose();
    fn1.dispose(); fn2.dispose(); fn3.dispose();
    fn4.dispose(); fn5.dispose(); fn6.dispose();
    super.dispose();
  }

  bool _validateAll() {
    setState(() {
      lnameError = lname.text.trim().isEmpty ? "Обязательное поле" : null;
      fnameError = fname.text.trim().isEmpty ? "Обязательное поле" : null;
    });
    return lnameError == null && fnameError == null;
  }

  Future<void> _onSave() async {
    if (_validateAll()) {
      await DatabaseHelper.instance.addPatient({
        'last_name': lname.text.trim(),
        'first_name': fname.text.trim(),
        'middle_name': mname.text.trim(),
        'phone': phone.text.trim(),
        'birth_date': birth.text.trim(),
        'address': address.text.trim(),
      });
      widget.onRefresh();
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Новый клиент"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildField(lname, "Фамилия *", fn1, next: fn2, error: lnameError, autoFocus: true),
            _buildField(fname, "Имя *", fn2, next: fn3, error: fnameError),
            _buildField(mname, "Отчество", fn3, next: fn4),
            // ПРИМЕНЯЕМ ЗДЕСЬ:
            _buildField(
                phone,
                "Телефон",
                fn4,
                next: fn5,
                formatters: [PhoneInputFormatter()] // Наш кастомный класс
            ),
            _buildField(
                birth,
                "Дата рождения (ДД.ММ.ГГГГ)",
                fn5,
                next: fn6,
                formatters: [DateInputFormatter()] // <--- Добавили форматер
            ),
            _buildField(address, "Адрес", fn6, next: null),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text("Отмена")),
        ElevatedButton(onPressed: _onSave, child: const Text("Создать")),
      ],
    );
  }

  // Метод перенесен ВНЕ метода build
  // Метод перенесен ВНЕ метода build
  Widget _buildField(TextEditingController ctrl, String label, FocusNode current,
      {FocusNode? next, String? error, bool autoFocus = false, List<TextInputFormatter>? formatters}) {
    return Padding(
      padding: const EdgeInsets.all(0), // Убрал лишний отступ, чтобы не раздувать диалог
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12.0),
        child: TextField(
          controller: ctrl,
          focusNode: current,
          autofocus: autoFocus,
          inputFormatters: formatters,
          decoration: InputDecoration(
            labelText: label,
            errorText: error,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
          onSubmitted: (_) {
            if (_validateAll()) {
              if (next != null) {
                next.requestFocus();
              } else {
                _onSave();
              }
            }
          },
          onChanged: (v) {
            if (error != null) {
              setState(() {
                if (ctrl == lname) lnameError = null;
                if (ctrl == fname) fnameError = null;
              });
            }
          },
        ),
      ),
    );
  }
} // ЗАКРЫВАЕМ КЛАСС _AddPatientDialogState

// НОВЫЙ КЛАСС СТОИТ ОТДЕЛЬНО
class PhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;

    // 1. Оставляем только цифры
    String digits = text.replaceAll(RegExp(r'\D'), '');

    // 2. Ограничиваем длину (12 цифр для маски +XXX (XX) XXX-XX-XX)
    if (digits.length > 12) digits = digits.substring(0, 12);

    final buffer = StringBuffer();
    if (digits.isNotEmpty) buffer.write('+');

    for (int i = 0; i < digits.length; i++) {
      buffer.write(digits[i]);
      if (i == 2) {
        if (digits.length > 3) buffer.write(' (');
      } else if (i == 4) {
        if (digits.length > 5) buffer.write(') ');
      } else if (i == 7) {
        if (digits.length > 8) buffer.write('-');
      } else if (i == 9) {
        if (digits.length > 10) buffer.write('-');
      }
    }

    String formatted = buffer.toString();

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}

class DateInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;

    // 1. Оставляем только цифры
    String digits = text.replaceAll(RegExp(r'\D'), '');

    // 2. Ограничиваем длину (8 цифр для ДД.ММ.ГГГГ)
    if (digits.length > 8) digits = digits.substring(0, 8);

    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      buffer.write(digits[i]);
      // Ставим точки после 2-го и 4-го символа, если ввод продолжается
      if (i == 1 && digits.length > 2) {
        buffer.write('.');
      } else if (i == 3 && digits.length > 4) {
        buffer.write('.');
      }
    }

    String formatted = buffer.toString();

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}