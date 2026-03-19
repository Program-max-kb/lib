import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import 'dart:async';

// Статусы результата для уведомлений
enum SyncResult { success, noInternet, noToken, tooEarly, error }

class YandexDiskService {
  static const String _tokenKey = 'yandex_token';
  static const String _lastSyncKey = 'last_sync_date';
  static const String _periodKey = 'sync_period_hours';
  static const String _lastAttemptKey = 'last_attempt_timestamp';

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_tokenKey);
  }

  static Future<void> savePeriod(int hours) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_periodKey, hours);
  }

  static Future<int> getPeriod() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_periodKey) ?? 24;
  }

  static Future<String?> getLastSyncDate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastSyncKey);
  }

  static Future<SyncResult> uploadBackup({bool force = false}) async {
    final token = await getToken();
    if (token == null || token.isEmpty) return SyncResult.noToken;

    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();

    // 1. ЗАЩИТА ОТ ЧАСТЫХ ПОВТОРОВ (1 МИНУТА)
    final lastAttempt = prefs.getInt(_lastAttemptKey) ?? 0;
    if (!force && (now.millisecondsSinceEpoch - lastAttempt) < 60000) {
      return SyncResult.tooEarly;
    }
    await prefs.setInt(_lastAttemptKey, now.millisecondsSinceEpoch);

    // 2. ПРОВЕРКА ПЕРИОДА (ЧАСЫ)
    if (!force) {
      final lastSyncStr = prefs.getString(_lastSyncKey);
      if (lastSyncStr != null) {
        try {
          final parts = lastSyncStr.split(' ');
          final d = parts[0].split('.');
          final t = parts[1].split(':');
          final lastDate = DateTime(
            int.parse(d[2]), int.parse(d[1]), int.parse(d[0]),
            int.parse(t[0]), int.parse(t[1]),
          );
          final period = await getPeriod();
          if (now.difference(lastDate).inHours < period) return SyncResult.tooEarly;
        } catch (_) {}
      }
    }

    try {
      final dbDir = await getApplicationSupportDirectory();
      final dbFile = File(join(dbDir.path, 'dental_v1.db'));
      if (!await dbFile.exists()) return SyncResult.error;

      final folderName = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

      // Создание папки
      await http.put(
        Uri.parse('https://cloud-api.yandex.net/v1/disk/resources?path=app:/$folderName'),
        headers: {'Authorization': 'OAuth $token'},
      ).timeout(const Duration(seconds: 15));

      final remotePath = "$folderName/${basename(dbFile.path)}";
      final encodedPath = Uri.encodeComponent(remotePath);

      // Ссылка на загрузку
      final urlResponse = await http.get(
        Uri.parse('https://cloud-api.yandex.net/v1/disk/resources/upload?path=app:/$encodedPath&overwrite=true'),
        headers: {'Authorization': 'OAuth $token'},
      ).timeout(const Duration(seconds: 15));

      if (urlResponse.statusCode == 200) {
        final uploadUrl = jsonDecode(urlResponse.body)['href'];
        final bytes = await dbFile.readAsBytes();

        // Загрузка файла
        final uploadResponse = await http.put(
            Uri.parse(uploadUrl),
            body: bytes
        ).timeout(const Duration(seconds: 40));

        if (uploadResponse.statusCode == 201 || uploadResponse.statusCode == 202) {
          // УСПЕХ: Сохраняем дату с нулями
          String day = now.day.toString().padLeft(2, '0');
          String month = now.month.toString().padLeft(2, '0');
          String hour = now.hour.toString().padLeft(2, '0');
          String minute = now.minute.toString().padLeft(2, '0');
          final dateStr = "$day.$month.${now.year} $hour:$minute";

          await prefs.setString(_lastSyncKey, dateStr);
          return SyncResult.success;
        }
      }
    } on SocketException {
      return SyncResult.noInternet;
    } on TimeoutException {
      return SyncResult.noInternet;
    } catch (e) {
      print("Ошибка: $e");
      return SyncResult.error;
    }
    return SyncResult.error;
  }
}