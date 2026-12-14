import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../projects/application/providers.dart';
import '../projects/data/library_repository.dart';

const sessionSizes = [3, 5, 10];
const cacheLimitsMiB = [20, 50, 100, 200];
const codeScales = [0.85, 1.0, 1.15, 1.3];

/// User settings stored locally in the preferences table.
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.localeCode,
    this.codeScale = 1,
    this.codeWrap = false,
    this.sessionSize = 5,
    this.cacheLimitMiB = 50,
  });

  factory AppSettings.fromMap(Map<String, String> map) {
    T pick<T>(String key, List<T> allowed, T fallback, T Function(String) p) {
      final raw = map[key];
      if (raw == null) return fallback;
      try {
        final value = p(raw);
        return allowed.contains(value) ? value : fallback;
      } on Object {
        return fallback;
      }
    }

    return AppSettings(
      themeMode: pick(
        _theme,
        ThemeMode.values,
        ThemeMode.system,
        ThemeMode.values.byName,
      ),
      localeCode: pick(_locale, const ['pl', 'en'], null, (v) => v),
      codeScale: pick(_codeScale, codeScales, 1.0, double.parse),
      codeWrap: map[_codeWrap] == 'true',
      sessionSize: pick(_sessionSize, sessionSizes, 5, int.parse),
      cacheLimitMiB: pick(_cacheLimit, cacheLimitsMiB, 50, int.parse),
    );
  }

  static const _theme = 'theme';
  static const _locale = 'locale';
  static const _codeScale = 'code_scale';
  static const _codeWrap = 'code_wrap';
  static const _sessionSize = 'session_size';
  static const _cacheLimit = 'cache_limit_mib';

  final ThemeMode themeMode;

  /// null follows the system language.
  final String? localeCode;
  final double codeScale;
  final bool codeWrap;
  final int sessionSize;
  final int cacheLimitMiB;

  int get cacheLimitBytes => cacheLimitMiB * 1024 * 1024;
}

final preferencesProvider = StreamProvider<Map<String, String>>(
  (ref) => ref.watch(libraryProvider).watchPreferences(),
);

final settingsProvider = Provider<AppSettings>(
  (ref) => AppSettings.fromMap(ref.watch(preferencesProvider).value ?? {}),
);

/// Reads the stored settings into [container] before the app is shown, so
/// its first frame already has the stored theme and language. After
/// [timeout] the app starts with the defaults instead and follows the
/// settings as soon as they are read.
Future<void> loadSettings(
  ProviderContainer container, {
  Duration timeout = const Duration(seconds: 1),
}) async {
  try {
    await container.read(preferencesProvider.future).timeout(timeout);
  } on Object {
    // Shown with the defaults; errors surface where the data is used.
  }
}

final settingsControllerProvider = Provider<SettingsController>(
  (ref) => SettingsController(ref.watch(libraryProvider)),
);

class SettingsController {
  SettingsController(this._library);

  final LibraryRepository _library;

  Future<void> setThemeMode(ThemeMode mode) => _library.setPreference(
    AppSettings._theme,
    mode == ThemeMode.system ? null : mode.name,
  );

  Future<void> setLocale(String? code) =>
      _library.setPreference(AppSettings._locale, code);

  Future<void> setCodeScale(double scale) =>
      _library.setPreference(AppSettings._codeScale, '$scale');

  Future<void> setCodeWrap(bool wrap) =>
      _library.setPreference(AppSettings._codeWrap, '$wrap');

  Future<void> setSessionSize(int size) =>
      _library.setPreference(AppSettings._sessionSize, '$size');

  Future<void> setCacheLimit(int mib) =>
      _library.setPreference(AppSettings._cacheLimit, '$mib');
}
