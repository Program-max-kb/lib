import 'package:flutter/material.dart';
import 'units_page.dart';
import 'orders/orders_page.dart';
import 'materials_page.dart';
import 'service_page.dart';
import 'patient.dart';
import 'yandex_disk_service.dart';
import 'dart:async';

class MainLayout extends StatefulWidget {
  final VoidCallback onThemeToggle;
  const MainLayout({super.key, required this.onThemeToggle});
  @override
  State<MainLayout> createState() => _MainLayoutState();
}
class _MainLayoutState extends State<MainLayout> with WidgetsBindingObserver {
  Timer? _syncTimer; // Добавь эту переменную
  int _selectedIndex = 1; // По умолчанию Заказ-наряды
  bool _isPinned = false;
  bool _isHovered = false;
  double _pinnedWidth = 160;
  final double _collapsedWidth = 60;
  final double _maxWidth = 180;

  String _lastSync = "Не выполнялось";

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this); // Следим за приложением
    _loadSyncStatus();

    // Таймер: каждые 15 минут проверяем, не пора ли сделать бэкап
    _syncTimer = Timer.periodic(const Duration(minutes: 15), (timer) {
      _loadSyncStatus();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this); // Перестаем следить
    _syncTimer?.cancel(); // Выключаем таймер
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Если пользователь вернулся в приложение — проверяем бэкап
    if (state == AppLifecycleState.resumed) {
      _loadSyncStatus();
    }
  }
  void _showYandexDialog() async {
    final currentToken = await YandexDiskService.getToken();
    final currentPeriod = await YandexDiskService.getPeriod();

    final tokenCtrl = TextEditingController(text: currentToken);
    int selectedPeriod = currentPeriod;

    // Сохраняем мессенджер заранее, используя контекст страницы
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        // ПЕРЕИМЕНОВАЛИ context в stfContext, чтобы не было конфликта
        builder: (stfContext, setDialogState) => AlertDialog(
          title: const Text("Настройка облака"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: tokenCtrl,
                decoration: const InputDecoration(
                    labelText: "OAuth-токен Яндекс",
                    border: OutlineInputBorder(),
                    hintText: "Введите ваш токен"
                ),
              ),
              const SizedBox(height: 20),
              DropdownButtonFormField<int>(
                value: selectedPeriod,
                decoration: const InputDecoration(
                    labelText: "Период авто-бэкапа",
                    border: OutlineInputBorder()
                ),
                items: const [
                  DropdownMenuItem(value: 1, child: Text("Каждый час")),
                  DropdownMenuItem(value: 6, child: Text("Каждые 6 часов")),
                  DropdownMenuItem(value: 24, child: Text("Раз в сутки")),
                  DropdownMenuItem(value: 168, child: Text("Раз в неделю")),
                ],
                onChanged: (v) => setDialogState(() => selectedPeriod = v!),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text("Отмена")
            ),

            // КНОПКА: БЭКАП СЕЙЧАС
            TextButton(
              onPressed: () async {
                // Сначала закрываем диалог, чтобы он не мешал
                Navigator.pop(ctx);

                // Затем запускаем долгую операцию
                SyncResult res = await YandexDiskService.uploadBackup(force: true);

                // Используем сохраненный messenger
                if (res == SyncResult.success) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text("✅ База успешно сохранена"), backgroundColor: Colors.green),
                  );
                } else if (res == SyncResult.noInternet) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text("❌ Ошибка: Нет интернета"), backgroundColor: Colors.red),
                  );
                }

                _loadSyncStatus();
              },
              child: const Text("Бэкап сейчас", style: TextStyle(color: Colors.orange)),
            ),

            // КНОПКА: СОХРАНИТЬ НАСТРОЙКИ
            ElevatedButton(
              onPressed: () async {
                String token = tokenCtrl.text.trim();
                await YandexDiskService.saveToken(token);
                await YandexDiskService.savePeriod(selectedPeriod);

                Navigator.pop(ctx);

                if (token.isNotEmpty) {
                  SyncResult res = await YandexDiskService.uploadBackup(force: true);
                  if (res == SyncResult.noInternet) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text("⚠️ Настройки сохранены, но нет интернета"), backgroundColor: Colors.orange),
                    );
                  } else if (res == SyncResult.success) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text("✅ Настройки сохранены и бэкап выполнен"), backgroundColor: Colors.green),
                    );
                  }
                }

                _loadSyncStatus();
              },
              child: const Text("Сохранить"),
            ),
          ],
        ),
      ),
    );
  }
  @override
  Widget build(BuildContext context) {
    bool isDark = Theme.of(context).brightness == Brightness.dark;

    // Определяем ширину боковой панели
    double targetWidth = _isPinned ? _pinnedWidth : (_isHovered ? 160 : _collapsedWidth);
    Duration animDuration = _isPinned ? Duration.zero : const Duration(milliseconds: 200);

    return Scaffold(
      body: Row(
        children: [
          // БОКОВАЯ ПАНЕЛЬ
          MouseRegion(
            onEnter: (_) => setState(() => _isHovered = true),
            onExit: (_) => setState(() => _isHovered = false),
            child: AnimatedContainer(
              duration: animDuration,
              curve: Curves.easeOut,
              width: targetWidth,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF181818) : const Color(0xFFFBFBF9),
                border: Border(right: BorderSide(color: isDark ? Colors.white12 : Colors.black12, width: 0.5)),
              ),
              child: ClipRect(
                child: Column(
                  children: [
                    const SizedBox(height: 16),

                    // Кнопка закрепить
                    _menuButton(
                        icon: _isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                        label: "Закрепить",
                        isSelected: _isPinned,
                        onTap: () => setState(() => _isPinned = !_isPinned)),

                    // ПРУЖИНА 1: Толкает меню в центр
                    const Spacer(),

                    // ОСНОВНОЕ МЕНЮ (Центральный блок)
                    _menuButton(
                        icon: Icons.people_rounded,
                        label: "Клиенты",
                        isSelected: _selectedIndex == 0,
                        onTap: () => setState(() => _selectedIndex = 0)
                    ),
                    _menuButton(
                        icon: Icons.assignment_rounded,
                        label: "Заказ-наряд",
                        isSelected: _selectedIndex == 1,
                        onTap: () => setState(() => _selectedIndex = 1)
                    ),
                    _menuButton(
                        icon: Icons.handyman_rounded,
                        label: "Услуги",
                        isSelected: _selectedIndex == 2,
                        onTap: () => setState(() => _selectedIndex = 2)
                    ),
                    _menuButton(
                        icon: Icons.medication_rounded,
                        label: "Материалы",
                        isSelected: _selectedIndex == 3,
                        onTap: () => setState(() => _selectedIndex = 3)
                    ),
                    _menuButton(
                        icon: Icons.straighten_rounded,
                        label: "Ед. измерения",
                        isSelected: _selectedIndex == 4,
                        onTap: () => setState(() => _selectedIndex = 4)
                    ),

                    // ПРУЖИНА 2: Поддерживает меню снизу
                    const Spacer(),

                    // НИЖНИЙ БЛОК (Облако и Тема)
                    _cloudButton(isDark),

                    _menuButton(
                        icon: isDark ? Icons.light_mode : Icons.dark_mode,
                        label: "Тема",
                        onTap: widget.onThemeToggle),

                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),

          // Разделитель для изменения ширины (появляется если панель закреплена)
          if (_isPinned)
            GestureDetector(
              onHorizontalDragUpdate: (d) => setState(() {
                _pinnedWidth = (_pinnedWidth + d.delta.dx).clamp(_collapsedWidth, _maxWidth);
              }),
              child: MouseRegion(
                  cursor: SystemMouseCursors.resizeLeftRight,
                  child: Container(width: 4, color: Colors.transparent)
              ),
            ),

          // ОСНОВНОЙ КОНТЕНТ СТРАНИЦЫ
          Expanded(
            child: Scaffold(
              appBar: AppBar(
                title: Text(["Клиенты", "Заказ-наряды", "Услуги", "Материалы", "Единицы измерения"][_selectedIndex]),
              ),
              body: _buildPageContent(),
            ),
          ),
        ],
      ),
    );
  }
  // TODO: Добавить остальные страницы
  Widget _buildPageContent() {
    switch (_selectedIndex) {
      case 0: return const PatientsPage();
      case 1: return const OrdersPage();
      case 2: return const ServicesPage();
      case 3: return const MaterialsPage();
      case 4: return const UnitsPage();
      default: return const Center(child: Text("Раздел в разработке"));
    }
  }

// ... внутри _MainLayoutState ...

  void _loadSyncStatus() async {
    final date = await YandexDiskService.getLastSyncDate();
    if (date != null) setState(() => _lastSync = date);

    // Вызываем бэкап (результат теперь SyncResult)
    final result = await YandexDiskService.uploadBackup();

    if (result == SyncResult.success) {
      final newDate = await YandexDiskService.getLastSyncDate();
      if (newDate != null) setState(() => _lastSync = newDate);
    }
  }

  // Обновленная кнопка облака
  Widget _cloudButton(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Tooltip(
        message: "Последняя синхронизация: $_lastSync", // Дата всплывет даже если панель узкая
        child: InkWell(
          onTap: _showYandexDialog,
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: 44,
            child: Stack(
              children: [
                // Иконка облака
                Positioned(
                    left: 0,
                    width: 48,
                    top: 0,
                    bottom: 0,
                    child: Icon(
                        Icons.cloud_done_rounded,
                        size: 22,
                        color: Colors.orange[400]
                    )
                ),
                // Текстовый блок (появляется при расширении панели)
                Positioned(
                  left: 48,
                  top: 0,
                  bottom: 0,
                  right: 0,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Яндекс.Диск",
                          maxLines: 1,
                          overflow: TextOverflow.fade,
                          softWrap: false,
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold
                          ),
                        ),
                        Text(
                          _lastSync, // Здесь будет формат 00.00.0000 00:00
                          maxLines: 1,
                          overflow: TextOverflow.clip,
                          softWrap: false,
                          style: TextStyle(
                              fontSize: 10, // Чуть увеличили шрифт
                              letterSpacing: 0.2,
                              color: isDark ? Colors.white38 : Colors.black45,
                              fontFamily: 'monospace' // Моноширинный шрифт для цифр смотрится ровнее
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  Widget _menuButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool isSelected = false})
  {
    bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 44,
          child: Stack(
            children: [
              Positioned(left: 0, width: 48, top: 0, bottom: 0, child: Icon(icon, size: 22, color: isSelected ? Colors.blue : (isDark ? Colors.white54 : Colors.black45))),
              Positioned(left: 48, top: 0, bottom: 0, right: 0, child: Align(alignment: Alignment.centerLeft, child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: isSelected ? Colors.blue : (isDark ? Colors.white70 : Colors.black87), fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)))),
            ],
          ),
        ),
      ),
    );

  }
}