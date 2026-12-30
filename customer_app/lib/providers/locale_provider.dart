import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/l10n/app_strings.dart';
import '../core/network/dio_client.dart';

/// Persisted language preference supporting English (`en`), Urdu (`ur`, RTL), and Roman Urdu (`roman_ur`).
class LocaleProvider extends ChangeNotifier {
  LocaleProvider([this._dioClient]);

  static const String _prefKey = 'orderyar_language_code_v1';
  final DioClient? _dioClient;

  String _code = 'en';

  String get code => _code;
  AppStrings get strings => AppStrings(_code);
  bool get isRtl => _code == 'ur';
  Locale get flutterLocale => _code == 'ur' ? const Locale('ur') : const Locale('en');

  String get displayName {
    switch (_code) {
      case 'ur':
        return 'اردو';
      case 'roman_ur':
        return 'Roman Urdu';
      default:
        return 'English';
    }
  }

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      if (saved == 'en' || saved == 'ur' || saved == 'roman_ur') {
        _code = saved!;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> setLanguage(String newCode, {bool syncBackend = false}) async {
    if (newCode != 'en' && newCode != 'ur' && newCode != 'roman_ur') return;
    _code = newCode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, newCode);
    } catch (_) {}
    if (syncBackend && _dioClient != null) {
      try {
        await _dioClient.dio.patch<Map<String, dynamic>>(
          '/users/me/language',
          data: <String, dynamic>{'preferred_language': newCode},
        );
      } catch (_) {
        // Non-fatal when guest or offline
      }
    }
  }
}
