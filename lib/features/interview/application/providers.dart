import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/audio.dart';
import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import '../data/recording_store.dart';

final audioRecorderProvider = Provider<AudioRecorder>(
  (ref) => ChannelAudioRecorder(),
);

final recordingStoreProvider = Provider<RecordingStore>(
  (ref) => RecordingStore(
    ref.watch(databaseProvider),
    getApplicationSupportDirectory,
    clock: ref.watch(clockProvider),
  ),
);

final cardRecordingsProvider = StreamProvider.autoDispose
    .family<List<Recording>, String>(
      (ref, cardId) => ref.watch(recordingStoreProvider).watchForCard(cardId),
    );

final recordingUsageProvider = StreamProvider.autoDispose<(int, int)>(
  (ref) => ref.watch(recordingStoreProvider).watchUsage(),
);

/// Card kinds that make sense to answer out loud.
const interviewKinds = {'explain', 'section', 'change', 'condition'};
