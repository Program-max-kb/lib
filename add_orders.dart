import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../database_helper.dart';
import 'package:flutter/services.dart';

class OrderDialog extends StatefulWidget {
  final Map<String, dynamic>? existingOrder;
  final List<Map<String, dynamic>> orders;

  const OrderDialog({super.key, this.existingOrder, required this.orders});

  @override
  State<OrderDialog> createState() => _OrderDialogState();
}
 // TODo: Изменение верстки
class _OrderDialogState extends State<OrderDialog> {
  List<Map<String, dynamic>> patients = [];
  List<Map<String, dynamic>> allServices = [];
  List<Map<String, dynamic>> allMaterials = [];
  List<Map<String, dynamic>> allUnits = []; // Добавить это

  String sSearch = ""; // Поиск для услуг
  String mSearch = ""; // Поиск для материалов
  final Map<String, TextEditingController> _qtyControllers = {};

  late bool isEdit;
  late int orderId;
  late DateTime selDate;
  late TextEditingController dateCtrl;
  late TextEditingController diagCtrl;
  final pSearchCtrl = TextEditingController();

  int? selectedPId;
  String pSearch = "";
  Map<int, double> selServiceIds = {};
  Map<int, double> selMaterialIds = {};

  @override
  void dispose() {
    // Обязательно очищаем контроллеры
    for (var c in _qtyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _getQtyController(String key, double initialValue) {
    if (!_qtyControllers.containsKey(key)) {
      String text = initialValue.toString();
      if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
      _qtyControllers[key] = TextEditingController(text: text);
    }
    return _qtyControllers[key]!;
  }

  @override
  void initState() {
    super.initState();
    isEdit = widget.existingOrder != null;

    if (isEdit) {
      orderId = widget.existingOrder!['id'];
      selDate = DateFormat('dd.MM.yyyy').parse(widget.existingOrder!['order_date']);
      diagCtrl = TextEditingController(text: widget.existingOrder!['diagnosis']);
      selectedPId = widget.existingOrder!['patient_id'];
    } else {
      orderId = widget.orders.isEmpty
          ? 1
          : widget.orders.map((e) => e['id'] as int).reduce((a, b) => a > b ? a : b) + 1;
      selDate = DateTime.now();
      diagCtrl = TextEditingController();
    }

    dateCtrl = TextEditingController(text: DateFormat('dd.MM.yyyy').format(selDate));
    _loadInitialData();
  }

  void _loadInitialData() async {
    final p = await DatabaseHelper.instance.getPatients();
    final s = await DatabaseHelper.instance.getItems('services');
    final m = await DatabaseHelper.instance.getItems('materials');
    final u = await DatabaseHelper.instance.getUnits();

    if (isEdit) {
      final savedServices = await DatabaseHelper.instance.getOrderServices(orderId);
      final savedMaterials = await DatabaseHelper.instance.getOrderMaterials(orderId);

      setState(() {
        for (var item in savedServices) {
          int id = item['service_id'];
          double qty = (item['quantity'] as num).toDouble();
          selServiceIds[id] = qty;
          _getQtyController("s_$id", qty); // Создаем контроллер сразу
        }
        for (var item in savedMaterials) {
          int id = item['material_id'];
          double qty = (item['quantity'] as num).toDouble();
          selMaterialIds[id] = qty;
          _getQtyController("m_$id", qty); // Создаем контроллер сразу
        }
      });
    }

    setState(() {
      patients = p;
      allServices = s;
      allMaterials = m;
      allUnits = u;
    });
  }
  void _quickAddPatient(Function(int) onAdded) {
    showDialog(
      context: context,
      builder: (ctx) => PatientQuickAddDialog(onAdded: onAdded),
    );
  }
  void _addItemToCatalog(String table, VoidCallback onAdded) {
    final nameCtrl = TextEditingController();
    final codCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final dosageCtrl = TextEditingController();

    // СОЗДАЕМ УЗЛЫ ФОКУСА
    final f1 = FocusNode(); // Код
    final f2 = FocusNode(); // Название
    final f3 = FocusNode(); // Дозировка
    final f4 = FocusNode(); // Цена

    // Функция настройки стрелок
    void setup(FocusNode n, {FocusNode? next, FocusNode? prev}) {
      n.onKeyEvent = (node, event) {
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

    // Связываем их в цепочку
    setup(f1, next: f2);
    if (table == 'materials') {
      setup(f2, prev: f1, next: f3);
      setup(f3, prev: f2, next: f4);
      setup(f4, prev: f3);
    } else {
      setup(f2, prev: f1, next: f4);
      setup(f4, prev: f2);
    }

    String unitType = (table == 'services') ? 'service' : 'material';
    List<Map<String, dynamic>> filteredUnits = allUnits.where((u) => u['type'] == unitType).toList();

    String? selectedUnit = filteredUnits.isNotEmpty ? filteredUnits[0]['short_name'] : "шт";
    String? codeError;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (context, setS) {
        return AlertDialog(
          title: Text(table == 'services' ? "Новая услуга" : "Новый материал"),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: codCtrl,
                  focusNode: f1, // ПРИМЕНЯЕМ
                  autofocus: true,
                  decoration: InputDecoration(labelText: "Код / Артикул", errorText: codeError),
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setS(() => codeError = null),
                ),
                TextField(
                  controller: nameCtrl,
                  focusNode: f2, // ПРИМЕНЯЕМ
                  decoration: const InputDecoration(labelText: "Наименование *"),
                  textInputAction: TextInputAction.next,
                ),
                if (table == 'materials')
                  TextField(
                    controller: dosageCtrl,
                    focusNode: f3, // ПРИМЕНЯЕМ
                    decoration: const InputDecoration(labelText: "Дозировка (напр. 500 мг)"),
                    textInputAction: TextInputAction.next,
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: priceCtrl,
                        focusNode: f4, // ПРИМЕНЯЕМ
                        decoration: const InputDecoration(labelText: "Цена *"),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 15),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: selectedUnit,
                        decoration: const InputDecoration(labelText: "Ед. изм"),
                        items: filteredUnits.map((u) => DropdownMenuItem<String>(
                          value: u['short_name'].toString(),
                          child: Text(u['short_name']),
                        )).toList(),
                        onChanged: (v) => setS(() => selectedUnit = v),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text("Отмена")),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.isNotEmpty && priceCtrl.text.isNotEmpty) {
                  try {
                    await DatabaseHelper.instance.addItem(table, {
                      'code': codCtrl.text.trim(),
                      'name': nameCtrl.text.trim(),
                      'price': double.tryParse(priceCtrl.text) ?? 0,
                      'unit': selectedUnit,
                      if (table == 'materials') 'dosage': dosageCtrl.text.trim(),
                    });
                    onAdded();
                    Navigator.pop(ctx);
                  } catch (e) {
                    if (e.toString().contains("UNIQUE constraint failed")) {
                      setS(() => codeError = "Код уже существует");
                    }
                  }
                }
              },
              child: const Text("Сохранить в базу"),
            )
          ],
        );
      }),
    ).then((_) {
      // Очищаем фокусы после закрытия диалога
      f1.dispose(); f2.dispose(); f3.dispose(); f4.dispose();
    });
  }
  @override
  Widget build(BuildContext context) {
    final filteredServices = allServices.where((s) {
      final query = sSearch.toLowerCase();
      return s['name'].toString().toLowerCase().contains(query) ||
          (s['code'] ?? "").toString().toLowerCase().contains(query);
    }).toList();

    final filteredMaterials = allMaterials.where((m) {
      final query = mSearch.toLowerCase();
      return m['name'].toString().toLowerCase().contains(query) ||
          (m['code'] ?? "").toString().toLowerCase().contains(query);
    }).toList();

    final filteredPatients = patients.where((p) => "${p['last_name']} ${p['first_name']}".toLowerCase().contains(pSearch.toLowerCase())).toList();

    // Безопасный поиск пациента
    final pData = selectedPId == null
        ? null
        : patients.firstWhere((p) => p['id'] == selectedPId, orElse: () => {});

    // ИСПРАВЛЕНИЕ: Безопасный расчет суммы услуг
    double sumS = 0;
    selServiceIds.forEach((id, qty) {
      final item = allServices.firstWhere((e) => e['id'] == id, orElse: () => {});
      if (item.isNotEmpty) {
        sumS += ((item['price'] as num).toDouble() * qty);
      }
    });

    // ИСПРАВЛЕНИЕ: Безопасный расчет суммы материалов
    double sumM = 0;
    selMaterialIds.forEach((id, qty) {
      final item = allMaterials.firstWhere((e) => e['id'] == id, orElse: () => {});
      if (item.isNotEmpty) {
        sumM += ((item['price'] as num).toDouble() * qty);
      }
    });

    // ... далее ваш возврат Widget Dialog ...

    return Dialog(
      insetPadding: const EdgeInsets.all(20),
      child: Container(
        width: 1300, height: 900, padding: const EdgeInsets.all(24),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text("Заказ-наряд №$orderId", style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
            IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
          ]),
          const Divider(),
          Row(children: [
            SizedBox(width: 180, child: TextField(
              controller: dateCtrl, readOnly: true,
              decoration: const InputDecoration(labelText: "Дата приема", border: OutlineInputBorder(), isDense: true, prefixIcon: Icon(Icons.calendar_today, size: 16)),
              onTap: () async {
                final date = await showDatePicker(context: context, initialDate: selDate, firstDate: DateTime(2020), lastDate: DateTime(2030), locale: const Locale("ru"));
                if (date != null) setState(() => dateCtrl.text = DateFormat('dd.MM.yyyy').format(date));
              },
            )),
            const SizedBox(width: 30),
            const Text("Врач: ", style: TextStyle(color: Colors.grey)),
            const Text("Леута А. С.", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ]),
          const SizedBox(height: 15),
          Row(children: [
            Expanded(child: Column(children: [
              TextField(
                controller: pSearchCtrl,
                decoration: InputDecoration(
                  hintText: selectedPId == null ? "Поиск пациента по ФИО..." : "Выбран: ${pData?['last_name']} ${pData?['first_name']}",
                  prefixIcon: const Icon(Icons.search), border: const OutlineInputBorder(), isDense: true,
                  suffixIcon: selectedPId != null ? IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(() { selectedPId = null; pSearchCtrl.clear(); pSearch = ""; })) : null,
                ),
                onChanged: (v) => setState(() => pSearch = v),
              ),
              if (pSearch.isNotEmpty && selectedPId == null)
                Container(
                  constraints: const BoxConstraints(maxHeight: 200),
                  decoration: BoxDecoration(border: Border.all(color: Colors.blue.withValues(alpha: 0.3)), borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8))),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredPatients.length,
                    itemBuilder: (c, i) => ListTile(
                      dense: true,
                      title: Text("${filteredPatients[i]['last_name']} ${filteredPatients[i]['first_name']} ${filteredPatients[i]['middle_name'] ?? ''}"),
                      subtitle: Text("Дата рождения: ${filteredPatients[i]['birth_date']} | Тел: ${filteredPatients[i]['phone']}"),
                      onTap: () => setState(() { selectedPId = filteredPatients[i]['id']; pSearch = ""; pSearchCtrl.clear(); }),
                    ),
                  ),
                )
            ])),
            const SizedBox(width: 10),
            _iconBtn(Icons.person_add, Colors.blue, () => _quickAddPatient((id) async {
              final up = await DatabaseHelper.instance.getPatients();
              setState(() { patients = up; selectedPId = id; pSearch = ""; });
            })),
          ]),
          if (selectedPId != null && pSearch.isEmpty)
            Container(
              margin: const EdgeInsets.only(top: 15), padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Colors.blue.withValues(alpha:0.07), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.blue.withValues(alpha: 0.2))),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                _infoB(Icons.badge, "Код клиента", selectedPId.toString()),
                _infoB(Icons.cake, "Дата рождения", pData?['birth_date'] ?? '-'),
                _infoB(Icons.phone, "Телефон", pData?['phone'] ?? '-'),
                _infoB(Icons.location_on, "Адрес проживания", pData?['address'] ?? '-'),
              ]),
            ),
          const SizedBox(height: 15),
          TextField(controller: diagCtrl,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(labelText: "Диагноз / Комментарий",
                  border: OutlineInputBorder(),
                  isDense: true,
                  )),
          const SizedBox(height: 20),
          Expanded(child: Row(children: [
            Expanded(flex: 3, child: DefaultTabController(length: 2, child: Column(children: [
              TabBar(labelColor: Colors.blue, tabs: [
                Tab(child: Row(children: [const Text("Услуги"), IconButton(onPressed: () => _addItemToCatalog('services', () async {
                  var up = await DatabaseHelper.instance.getItems('services'); setState(() => allServices = up);
                }), icon: const Icon(Icons.add_box, color: Colors.blue, size: 20))])),
                Tab(child: Row(children: [const Text("Материалы"), IconButton(onPressed: () => _addItemToCatalog('materials', () async {
                  var up = await DatabaseHelper.instance.getItems('materials'); setState(() => allMaterials = up);
                }), icon: const Icon(Icons.add_box, color: Colors.blue, size: 20))])),
              ]),
              Expanded(
                child: TabBarView(
                  children: [
                    // ВКЛАДКА УСЛУГ
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch, // Растягиваем по горизонтали
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: TextField(
                            decoration: const InputDecoration(
                              hintText: "Поиск услуги...",
                              prefixIcon: Icon(Icons.search, size: 20),
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) => setState(() => sSearch = v),
                          ),
                        ),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade200),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: _selectionTable(filteredServices, selServiceIds, true), // Добавили true
                          ),
                        ),
                      ],
                    ),

                    // ВКЛАДКА МАТЕРИАЛОВ
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch, // Растягиваем по горизонтали
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: TextField(
                            decoration: const InputDecoration(
                              hintText: "Поиск материала...",
                              prefixIcon: Icon(Icons.search, size: 20),
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) => setState(() => mSearch = v),
                          ),
                        ),
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade200),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: _selectionTable(filteredMaterials, selMaterialIds, false), // Добавили false
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              )]))),
            const VerticalDivider(width: 40),
            SizedBox(width: 320, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text("СОСТАВ ЗАКАЗА", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey, fontSize: 11)),
              const SizedBox(height: 10),
              Expanded(child: ListView(children: [
                ...allServices.where((e) => selServiceIds.containsKey(e['id'])).map((e) => _itemRow(e, selServiceIds[e['id']]!, Colors.blue)),
                ...allMaterials.where((e) => selMaterialIds.containsKey(e['id'])).map((e) => _itemRow(e, selMaterialIds[e['id']]!, Colors.orange)),
              ])),
              const Divider(),
              _totalLine("Всего по услугам:", sumS),
              _totalLine("Всего по материалам:", sumM),
              const SizedBox(height: 15),
              Container(
                width: double.infinity, padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(15), border: Border.all(color: Colors.blue.withValues(alpha: 0.2))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text("ИТОГО К ОПЛАТЕ:", style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueGrey)),
                  const SizedBox(height: 5),
                  Text("${(sumS + sumM).toStringAsFixed(2)} руб.", style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.blue)),
                ]),
              ),
              const SizedBox(height: 20),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green[700], foregroundColor: Colors.white, minimumSize: const Size(double.infinity, 60), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: () async {
                  if (selectedPId != null) {
                    int currentOrderId;

                    if (isEdit) {
                      currentOrderId = widget.existingOrder!['id'];
                      await DatabaseHelper.instance.updateOrder(
                          currentOrderId, dateCtrl.text, diagCtrl.text, selectedPId!);

                      final db = await DatabaseHelper.instance.database;
                      await db.delete('order_services', where: 'order_id = ?', whereArgs: [currentOrderId]);
                      await db.delete('order_materials', where: 'order_id = ?', whereArgs: [currentOrderId]);
                    } else {
                      currentOrderId = await DatabaseHelper.instance.addOrder(
                          dateCtrl.text, diagCtrl.text, selectedPId!);
                    }

                    // ИСПРАВЛЕНИЕ: Безопасное сохранение УСЛУГ
                    for (var entry in selServiceIds.entries) {
                      final serviceId = entry.key;
                      final quantity = entry.value;

                      final originalService = allServices.firstWhere((s) => s['id'] == serviceId, orElse: () => {});
                      if (originalService.isNotEmpty) {
                        double currentPrice = (originalService['price'] as num).toDouble();
                        await DatabaseHelper.instance.addServiceToOrder(
                            currentOrderId, serviceId, quantity.toInt(), currentPrice);
                      }
                    }

                    // ИСПРАВЛЕНИЕ: Безопасное сохранение МАТЕРИАЛОВ
                    for (var entry in selMaterialIds.entries) {
                      final materialId = entry.key;
                      final quantity = entry.value;

                      final originalMaterial = allMaterials.firstWhere((m) => m['id'] == materialId, orElse: () => {});
                      if (originalMaterial.isNotEmpty) {
                        double currentPrice = (originalMaterial['price'] as num).toDouble();
                        await DatabaseHelper.instance.addMaterialToOrder(
                            currentOrderId, materialId, quantity, currentPrice);
                      }
                    }

                    Navigator.pop(context, true);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("Пожалуйста, выберите пациента")),
                    );
                  }
                }, child: const Text("СОХРАНИТЬ ЗАКАЗ", style: TextStyle(fontWeight: FontWeight.bold)),
              )
            ]))
          ])),
        ]),
      ),
    );
  }

  Widget _totalLine(String lab, double val) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(lab, style: const TextStyle(color: Colors.grey, fontSize: 13)),
      Text("${val.toStringAsFixed(2)} р.", style: const TextStyle(fontWeight: FontWeight.bold)),
    ]),
  );

  Widget _infoB(IconData i, String l, String v) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(l, style: const TextStyle(fontSize: 10, color: Colors.grey)),
    Row(children: [
      Icon(i, size: 14, color: Colors.blue),
      const SizedBox(width: 6),
      Text(v.isEmpty ? "—" : v, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
    ])
  ]);

  Widget _itemRow(Map e, double qty, Color c) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(children: [
      Container(width: 4, height: 20, color: c, margin: const EdgeInsets.only(right: 10)),
      Expanded(child: Text("${e['name']} (x$qty)", style: const TextStyle(fontSize: 12), overflow: TextOverflow.ellipsis)),
      Text("${(e['price'] * qty).toStringAsFixed(2)} р.", style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
    ]),
  );

  Widget _selectionTable(List<Map<String, dynamic>> items, Map<int, double> selectionMap, bool isServiceTable) {
    return SingleChildScrollView(
      child: SizedBox(
        width: double.infinity,
        child: DataTable(
          columnSpacing: 12,
          headingRowHeight: 40,
          horizontalMargin: 10,
          showCheckboxColumn: false,
          columns: [
            const DataColumn(label: Text("Выбор")),
            const DataColumn(label: Text("Код")),
            const DataColumn(label: Text("Наименование")),
            const DataColumn(label: Text("Кол.")),
            if (!isServiceTable) const DataColumn(label: Text("Дозировка")),
            const DataColumn(label: Text("Ед. изм")),
            const DataColumn(label: Text("Цена")),
            const DataColumn(label: Text("Сумма")),
          ],
          rows: items.map<DataRow>((i) {
            bool isSelected = selectionMap.containsKey(i['id']);
            String key = isServiceTable ? "s_${i['id']}" : "m_${i['id']}";
            var controller = _getQtyController(key, selectionMap[i['id']] ?? 1.0);

            return DataRow(
              selected: isSelected,
              cells: [
                DataCell(Checkbox(
                    value: isSelected,
                    onChanged: (v) {
                      setState(() {
                        if (v!) {
                          selectionMap[i['id']] = 1.0;
                          controller.text = "1";
                        } else {
                          selectionMap.remove(i['id']);
                        }
                      });
                    }
                )),
                DataCell(Text(i['code'] ?? '-')),
                DataCell(SizedBox(
                  width: isServiceTable ? 350 : 250, // Немного меняем ширину, если дозировка скрыта
                  child: Text(i['name'] ?? '-', overflow: TextOverflow.ellipsis),
                )),

                // ДОБАВЛЯЕМ ЯЧЕЙКУ С ДОЗИРОВКОЙ ТОЛЬКО ДЛЯ МАТЕРИАЛОВ


                DataCell(SizedBox(width: 60, child: TextField(
                  enabled: isSelected,
                  controller: controller,
                  keyboardType: TextInputType.numberWithOptions(decimal: !isServiceTable),
                  inputFormatters: [
                    isServiceTable
                        ? FilteringTextInputFormatter.digitsOnly
                        : FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: const InputDecoration(isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 4)),
                  onChanged: (v) {
                    double? val = double.tryParse(v.replaceAll(',', '.'));
                    if (val != null) {
                      setState(() {
                        selectionMap[i['id']] = val;
                      });
                    }
                  },
                ))),
                if (!isServiceTable) DataCell(Text(i['dosage'] ?? '-')),
                DataCell(Text(i['unit'] ?? 'шт')),
                DataCell(Text(i['price'].toString())),
                DataCell(Text(isSelected ? (i['price'] * (selectionMap[i['id']] ?? 0)).toStringAsFixed(2) : "0.00")),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
  Widget _iconBtn(IconData i, Color c, VoidCallback t) => InkWell(
    onTap: t, borderRadius: BorderRadius.circular(8),
    child: Container(height: 38, width: 38, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8)), child: Icon(i, size: 20, color: Colors.white)),
  );
}
class PatientQuickAddDialog extends StatefulWidget {
  final Function(int) onAdded;
  const PatientQuickAddDialog({super.key, required this.onAdded});

  @override
  State<PatientQuickAddDialog> createState() => _PatientQuickAddDialogState();
}

class _PatientQuickAddDialogState extends State<PatientQuickAddDialog> {
  final lname = TextEditingController(), fname = TextEditingController(),
      mname = TextEditingController(), dbirth = TextEditingController(),
      phone = TextEditingController(), adress = TextEditingController();

  String? _lnameError;
  String? _fnameError;

  final fn1 = FocusNode(), fn2 = FocusNode(), fn3 = FocusNode(),
      fn4 = FocusNode(), fn5 = FocusNode(), fn6 = FocusNode();

  @override
  void initState() {
    super.initState();
    // Настраиваем переходы по стрелкам в НОВОМ порядке: 1-2-3-5-4-6
    _setupNode(fn1, next: fn2);
    _setupNode(fn2, next: fn3, prev: fn1);
    _setupNode(fn3, next: fn5, prev: fn2); // Из 3 в 5 (Телефон)
    _setupNode(fn5, next: fn4, prev: fn3); // Из 5 в 4 (Дата)
    _setupNode(fn4, next: fn6, prev: fn5); // Из 4 в 6 (Адрес)
    _setupNode(fn6, prev: fn4);
  }

  void _setupNode(FocusNode node, {FocusNode? next, FocusNode? prev}) {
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
    dbirth.dispose(); phone.dispose(); adress.dispose();
    fn1.dispose(); fn2.dispose(); fn3.dispose();
    fn4.dispose(); fn5.dispose(); fn6.dispose();
    super.dispose();
  }

  // Метод валидации
  bool _validate() {
    bool valid = true;
    setState(() {
      if (lname.text.trim().isEmpty) {
        _lnameError = "Введите фамилию";
        valid = false;
      } else {
        _lnameError = null;
      }

      if (fname.text.trim().isEmpty) {
        _fnameError = "Введите имя";
        valid = false;
      } else {
        _fnameError = null;
      }
    });
    return valid;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text("Новый клиент"),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _f(lname, "Фамилия *", fn1, auto: true, error: _lnameError),
            _f(fname, "Имя *", fn2, error: _fnameError),
            _f(mname, "Отчество", fn3),

            // Сначала ТЕЛЕФОН (fn5)
            _f(phone, "Телефон", fn5,
                formatters: [PhoneInputFormatter()]),

            // Потом ДАТА РОЖДЕНИЯ (fn4)
            _f(dbirth, "Дата рождения (ДД.ММ.ГГГГ)", fn4,
                formatters: [DateInputFormatter()]),

            _f(adress, "Адрес", fn6),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text("Отмена")),
        ElevatedButton(
            onPressed: () async {
              if (_validate()) {
                final id = await DatabaseHelper.instance.addPatient({
                  'last_name': lname.text.trim(),
                  'first_name': fname.text.trim(),
                  'middle_name': mname.text.trim(),
                  'birth_date': dbirth.text.trim(),
                  'phone': phone.text.trim(),
                  'address': adress.text.trim()
                });
                widget.onAdded(id);
                Navigator.pop(context);
              }
            },
            child: const Text("Создать")
        )
      ],
    );
  }
  // ОБНОВЛЕННЫЙ МЕТОД _f (добавлен параметр formatters)
  Widget _f(TextEditingController c, String l, FocusNode n, {bool auto = false, String? error, List<TextInputFormatter>? formatters}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: TextField(
        controller: c,
        focusNode: n,
        autofocus: auto,
        inputFormatters: formatters, // <-- ПРИМЕНЯЕМ ФОРМАТЕРЫ ЗДЕСЬ
        decoration: InputDecoration(
          labelText: l,
          errorText: error,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        textInputAction: TextInputAction.next,
        onChanged: (v) {
          if (error != null) {
            setState(() {
              if (l.contains("Фамилия")) _lnameError = null;
              if (l.contains("Имя")) _fnameError = null;
            });
          }
        },
      ),
    );
  }

  // Обновленный виджет поля ввода с поддержкой ошибки
}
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