import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/audio.dart';
import '../../../l10n/strings.dart';
import '../application/answer_recorder.dart';
import '../application/providers.dart';

String formatClock(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Records a spoken answer for one card. The microphone permission is asked
/// only after the record button is tapped. The recording itself belongs to
/// [answerRecorderProvider], so this panel only shows it: it stops when the
/// card is left or the app goes to the background.
class RecorderPanel extends ConsumerWidget {
  const RecorderPanel({super.key, required this.slot});

  final AnswerSlot slot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final state = ref.watch(answerRecorderProvider(slot));
    final recorder = ref.read(answerRecorderProvider(slot).notifier);
    final recordings =
        ref.watch(cardRecordingsProvider(slot.cardId)).value ?? const [];
    final message = switch (state.notice) {
      null => null,
      RecorderNotice.saved => t.recordingSaved,
      RecorderNotice.tooShort => t.recordingEmpty,
      RecorderNotice.limit => t.recordingLimit(maxRecording.inSeconds),
      RecorderNotice.permission => t.micPermissionDenied,
      RecorderNotice.noSpace => t.recordingNoSpace,
      RecorderNotice.missing => t.recordingMissing,
      RecorderNotice.failed => t.recordingFailed,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.answerOutLoud, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            if (state.mode == RecorderMode.recording)
              Row(
                children: [
                  // Announced once when the recording starts. The clock next
                  // to it is not a live region, so it is not read out every
                  // second.
                  Semantics(
                    container: true,
                    liveRegion: true,
                    label: t.recordingNow,
                    child: Icon(
                      Icons.fiber_manual_record,
                      color: theme.colorScheme.error,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      container: true,
                      child: Text(
                        '${formatClock(state.elapsed)} / '
                        '${formatClock(maxRecording)}',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('stop-recording'),
                    icon: const Icon(Icons.stop),
                    label: Text(t.stopRecording),
                    onPressed: recorder.stop,
                  ),
                ],
              )
            else
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  key: const ValueKey('start-recording'),
                  icon: const Icon(Icons.mic_none),
                  label: Text(t.recordAnswer),
                  onPressed: state.mode == RecorderMode.starting
                      ? null
                      : recorder.start,
                ),
              ),
            if (message != null) ...[
              const SizedBox(height: 8),
              // How the recording ended, announced when it changes.
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: state.notice == RecorderNotice.saved
                        ? theme.colorScheme.onSurfaceVariant
                        : theme.colorScheme.error,
                  ),
                ),
              ),
            ],
            for (final (i, r) in recordings.indexed)
              ListTile(
                key: ValueKey('recording-$i'),
                contentPadding: EdgeInsets.zero,
                leading: IconButton(
                  key: ValueKey('play-$i'),
                  tooltip: state.playingId == r.id
                      ? t.stopPlayback
                      : t.playRecording,
                  icon: Icon(
                    state.playingId == r.id
                        ? Icons.stop_circle_outlined
                        : Icons.play_circle_outline,
                  ),
                  onPressed: () => recorder.togglePlay(r),
                ),
                title: Text(t.recordingNumber(i + 1)),
                subtitle: Text(
                  formatClock(Duration(milliseconds: r.durationMs)),
                ),
                trailing: IconButton(
                  key: ValueKey('delete-recording-$i'),
                  tooltip: t.delete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => recorder.delete(r),
                ),
              ),
            Text(t.recordingPrivacy, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
