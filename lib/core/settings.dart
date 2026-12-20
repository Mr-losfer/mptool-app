import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'config/app_config.dart';
import 'l10n/strings.dart';

final prefsProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('prefsProvider 必须在 main 中 override');
});

class AppSettings {
  const AppSettings({
    required this.lang,
    required this.serverUrl,
    required this.token,
    required this.onboarded,
  });

  final AppLang lang;
  final String serverUrl;
  final String token;
  final bool onboarded;

  AppSettings copyWith({AppLang? lang, String? serverUrl, String? token, bool? onboarded}) => AppSettings(
        lang: lang ?? this.lang,
        serverUrl: serverUrl ?? this.serverUrl,
        token: token ?? this.token,
        onboarded: onboarded ?? this.onboarded,
      );
}

class SettingsController extends Notifier<AppSettings> {
  static const _kLang = 'app_lang';
  static const _kServer = 'app_server';
  static const _kToken = 'app_token';
  static const _kOnboarded = 'app_onboarded';

  SharedPreferences get _prefs => ref.read(prefsProvider);

  @override
  AppSettings build() {
    final prefs = ref.watch(prefsProvider);
    final savedLang = prefs.getString(_kLang);
    AppLang lang;
    if (savedLang != null) {
      lang = AppLang.fromCode(savedLang);
    } else {
      final sys = WidgetsBinding.instance.platformDispatcher.locale.languageCode;
      lang = sys == 'ug' ? AppLang.ug : (sys == 'kk' ? AppLang.kk : AppLang.zh);
    }
    var server = (prefs.getString(_kServer) ?? AppConfig.defaultServer).trim();
    server = normalizeServer(server);
    return AppSettings(
      lang: lang,
      serverUrl: server,
      token: prefs.getString(_kToken) ?? '',
      onboarded: prefs.getBool(_kOnboarded) ?? false,
    );
  }

  static String normalizeServer(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return AppConfig.defaultServer;
    if (!s.startsWith('http://') && !s.startsWith('https://')) {
      s = 'https://$s';
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  Future<void> setLang(AppLang lang) async {
    await _prefs.setString(_kLang, lang.code);
    state = state.copyWith(lang: lang);
  }

  Future<void> setServer(String url) async {
    final normalized = normalizeServer(url);
    await _prefs.setString(_kServer, normalized);
    state = state.copyWith(serverUrl: normalized);
  }

  Future<void> resetServer() async {
    await _prefs.remove(_kServer);
    state = state.copyWith(serverUrl: AppConfig.defaultServer);
  }

  Future<void> setToken(String token) async {
    if (token.isEmpty) {
      await _prefs.remove(_kToken);
    } else {
      await _prefs.setString(_kToken, token);
    }
    state = state.copyWith(token: token);
  }

  Future<void> clearToken() async {
    await _prefs.remove(_kToken);
    state = state.copyWith(token: '');
  }

  Future<void> completeOnboarding() async {
    await _prefs.setBool(_kOnboarded, true);
    state = state.copyWith(onboarded: true);
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);
