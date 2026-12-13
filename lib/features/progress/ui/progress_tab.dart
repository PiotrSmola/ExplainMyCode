import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers.dart';
import '../../../l10n/strings.dart';
import '../../settings/settings_screen.dart';
import '../../study/application/providers.dart';

class ProgressTab extends ConsumerWidget {
  const ProgressTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final stats = ref.watch(progressProvider).value;
    final now = ref.watch(clockProvider).now().toLocal();
    final locale = Localizations.localeOf(context).toLanguageTag();

    Widget tile(String label, int value, {Key? key}) => Expanded(
      child: Card(
        key: key,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Column(
            children: [
              Text('$value', style: theme.textTheme.headlineMedium),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(t.progressTitle),
        actions: const [SettingsButton()],
      ),
      body: SafeArea(
        child: stats == null
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Row(
                        children: [
                          tile(t.statReviewsToday, stats.reviewsToday),
                          const SizedBox(width: 8),
                          tile(t.statTotalReviews, stats.totalReviews),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          tile(t.statNew, stats.fresh),
                          const SizedBox(width: 8),
                          tile(t.statLearning, stats.learning),
                          const SizedBox(width: 8),
                          tile(t.statFlagged, stats.flagged),
                        ],
                      ),
                      const SizedBox(height: 16),
                      ListTile(
                        leading: const Icon(
                          Icons.local_fire_department_outlined,
                        ),
                        title: Text(t.streakDays(stats.streakDays)),
                      ),
                      if (stats.totalReviews == 0)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(t.noReviewsYet),
                        ),
                      const SizedBox(height: 8),
                      Text(t.forecastTitle, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 12),
                      for (var i = 0; i < stats.forecast.length; i++)
                        _ForecastRow(
                          label: i == 0
                              ? t.today
                              : DateFormat.E(locale).add_d().format(
                                  DateTime(now.year, now.month, now.day + i),
                                ),
                          value: stats.forecast[i],
                          max: stats.forecast.fold(1, math.max),
                        ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _ForecastRow extends StatelessWidget {
  const _ForecastRow({
    required this.label,
    required this.value,
    required this.max,
  });

  final String label;
  final int value;
  final int max;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label: $value',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 72, child: Text(label)),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: value / max, minHeight: 12),
            ),
          ),
          SizedBox(width: 40, child: Text('$value', textAlign: TextAlign.end)),
        ],
      ),
    ),
  );
}
