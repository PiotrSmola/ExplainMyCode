import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/version.dart';
import '../../core/format.dart';
import '../../l10n/strings.dart';
import '../backup/ui/export_screen.dart';
import '../projects/application/providers.dart';
import '../interview/application/providers.dart';
import 'settings.dart';

class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('open-settings'),
    tooltip: Strings.of(context)!.settings,
    icon: const Icon(Icons.settings_outlined),
    onPressed: () => Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen())),
  );
}

final _cacheBytesProvider = FutureProvider.autoDispose<int>(
  (ref) => ref.watch(libraryProvider).cacheBytes(),
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final s = ref.watch(settingsProvider);
    final c = ref.watch(settingsControllerProvider);
    final used = ref.watch(_cacheBytesProvider).value;
    final recordings = ref.watch(recordingUsageProvider).value;

    Widget section(String title) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(t.settings)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                section(t.themeTitle),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<ThemeMode>(
                    key: const ValueKey('theme'),
                    segments: [
                      ButtonSegment(
                        value: ThemeMode.system,
                        label: Text(t.themeSystem),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        label: Text(t.themeLight),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        label: Text(t.themeDark),
                      ),
                    ],
                    selected: {s.themeMode},
                    onSelectionChanged: (v) => c.setThemeMode(v.single),
                  ),
                ),
                section(t.languageTitle),
                RadioGroup<String>(
                  groupValue: s.localeCode ?? '',
                  onChanged: (v) => c.setLocale(v == '' ? null : v),
                  child: Column(
                    children: [
                      RadioListTile(value: '', title: Text(t.languageSystem)),
                      const RadioListTile(
                        key: ValueKey('locale-pl'),
                        value: 'pl',
                        title: Text('Polski'),
                      ),
                      const RadioListTile(
                        key: ValueKey('locale-en'),
                        value: 'en',
                        title: Text('English'),
                      ),
                    ],
                  ),
                ),
                section(t.codeSizeTitle),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<double>(
                    segments: [
                      for (final v in codeScales)
                        ButtonSegment(
                          value: v,
                          label: Text('${(v * 100).round()}%'),
                        ),
                    ],
                    selected: {s.codeScale},
                    onSelectionChanged: (v) => c.setCodeScale(v.single),
                  ),
                ),
                SwitchListTile(
                  key: const ValueKey('wrap-code'),
                  title: Text(t.wrapCodeTitle),
                  value: s.codeWrap,
                  onChanged: c.setCodeWrap,
                ),
                section(t.sessionSizeTitle),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<int>(
                    key: const ValueKey('session-size'),
                    segments: [
                      for (final v in sessionSizes)
                        ButtonSegment(value: v, label: Text('$v')),
                    ],
                    selected: {s.sessionSize},
                    onSelectionChanged: (v) => c.setSessionSize(v.single),
                  ),
                ),
                section(t.cacheLimitTitle),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<int>(
                    segments: [
                      for (final v in cacheLimitsMiB)
                        ButtonSegment(value: v, label: Text('$v')),
                    ],
                    selected: {s.cacheLimitMiB},
                    onSelectionChanged: (v) => c.setCacheLimit(v.single),
                  ),
                ),
                if (used != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      t.cacheUsed(
                        formatBytes(
                          used,
                          Localizations.localeOf(context).toLanguageTag(),
                        ),
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                section(t.yourDataTitle),
                ListTile(
                  key: const ValueKey('open-export'),
                  leading: const Icon(Icons.ios_share),
                  title: Text(t.exportTitle),
                  subtitle: Text(t.exportSettingsHint),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ExportScreen(),
                    ),
                  ),
                ),
                section(t.recordingsTitle),
                ListTile(
                  key: const ValueKey('recordings-usage'),
                  leading: const Icon(Icons.mic_none),
                  title: Text(t.recordingsCount(recordings?.$1 ?? 0)),
                  subtitle: Text(t.recordingPrivacy),
                  trailing: (recordings?.$1 ?? 0) == 0
                      ? null
                      : TextButton(
                          key: const ValueKey('delete-recordings'),
                          onPressed: () async {
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: Text(t.deleteRecordingsTitle),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: Text(t.cancel),
                                  ),
                                  FilledButton(
                                    key: const ValueKey(
                                      'confirm-delete-recordings',
                                    ),
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: Text(t.delete),
                                  ),
                                ],
                              ),
                            );
                            if (ok == true) {
                              await ref
                                  .read(recordingStoreProvider)
                                  .deleteAll();
                            }
                          },
                          child: Text(t.delete),
                        ),
                ),
                section(t.aboutTitle),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(t.aboutBody),
                ),
                const SizedBox(height: 8),
                ListTile(
                  key: const ValueKey('licenses'),
                  leading: const Icon(Icons.description_outlined),
                  title: Text(t.licensesTitle),
                  subtitle: const Text('ExplainMyCode $appVersion'),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: t.appTitle,
                    applicationVersion: appVersion,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
