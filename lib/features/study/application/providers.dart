import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/database.dart';
import '../../../core/now.dart';
import '../../../core/providers.dart';
import '../../projects/application/providers.dart';
import '../data/card_repository.dart';
import '../data/session_repository.dart';
import '../domain/session_planner.dart';

final cardRepositoryProvider = Provider<CardRepository>(
  (ref) => CardRepository(
    ref.watch(databaseProvider),
    ref.watch(libraryProvider),
    clock: ref.watch(clockProvider),
    runner: ref.watch(backgroundRunnerProvider),
  ),
);

final projectCardsProvider = StreamProvider.family<List<StudyCard>, int>(
  (ref, repoId) => ref.watch(cardRepositoryProvider).watchProjectCards(repoId),
);

final browsableCardsProvider = StreamProvider.autoDispose
    .family<List<StudyCard>, int>(
      (ref, repoId) =>
          ref.watch(cardRepositoryProvider).watchBrowsableCards(repoId),
    );

final loadedCardProvider = FutureProvider.autoDispose
    .family<LoadedCard?, String>(
      (ref, cardId) => ref.watch(cardRepositoryProvider).load(cardId),
    );

/// One position in a session queue.
typedef CardSlot = ({String cardId, String sessionId, int position});

/// The card at one position of a session. A card rated "again" comes back
/// at the end of the session; there it is loaded again, with the schedule
/// the rating gave it.
final sessionCardProvider = FutureProvider.autoDispose
    .family<LoadedCard?, CardSlot>(
      (ref, slot) => ref.watch(cardRepositoryProvider).load(slot.cardId),
    );

/// The learner's own note on a card, if there is one.
final cardNoteProvider = StreamProvider.autoDispose.family<Note?, String>(
  (ref, cardId) => ref.watch(sessionRepositoryProvider).watchNote(cardId),
);

final sessionRepositoryProvider = Provider<SessionRepository>(
  (ref) => SessionRepository(
    ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
  ),
);

final activeSessionProvider = StreamProvider<StudySession?>(
  (ref) => ref.watch(sessionRepositoryProvider).watchActive(),
);

final sessionProvider = StreamProvider.autoDispose
    .family<StudySession?, String>(
      (ref, id) => ref.watch(sessionRepositoryProvider).watchSession(id),
    );

/// All cards that can be studied offline, for the counts on the study tab.
final candidatesProvider = StreamProvider<List<PlanCandidate>>(
  (ref) => ref.watch(sessionRepositoryProvider).watchCandidates(),
);

/// Ratings today, the streak and the forecast count calendar days, so they
/// are read again when the day changes while the app stays open.
final progressProvider = StreamProvider<ProgressStats>((ref) {
  ref.watch(nowProvider.select(_localDay));
  return ref.watch(sessionRepositoryProvider).watchProgress();
});

DateTime _localDay(DateTime time) {
  final local = time.toLocal();
  return DateTime(local.year, local.month, local.day);
}
