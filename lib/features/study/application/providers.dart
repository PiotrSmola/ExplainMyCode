import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import '../../projects/application/providers.dart';
import '../data/card_repository.dart';

final cardRepositoryProvider = Provider<CardRepository>(
  (ref) => CardRepository(
    ref.watch(databaseProvider),
    ref.watch(libraryProvider),
    clock: ref.watch(clockProvider),
  ),
);

final projectCardsProvider = StreamProvider.family<List<StudyCard>, int>(
  (ref, repoId) => ref.watch(cardRepositoryProvider).watchProjectCards(repoId),
);

final loadedCardProvider = FutureProvider.autoDispose
    .family<LoadedCard?, String>(
      (ref, cardId) => ref.watch(cardRepositoryProvider).load(cardId),
    );
