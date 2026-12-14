import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:explain_my_code/features/study/domain/card_filter.dart';
import 'package:explain_my_code/features/study/domain/cards.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';

void main() {
  late AppDatabase db;
  late CardRepository cards;
  late SessionRepository sessions;
  final clock = FixedClock(DateTime(2026, 4, 2, 9));

  setUp(() async {
    db = memoryDatabase();
    final library = LibraryRepository(db, clock: clock);
    cards = CardRepository(db, library, clock: clock);
    sessions = SessionRepository(db, clock: clock);
    await installSampleProject(library, cards);
  });
  tearDown(() => db.close());

  Future<List<StudyCard>> browsable() =>
      cards.watchBrowsableCards(sampleRepoId).first;

  test('status filters, search and kind', () async {
    final id = (await sessions.start(size: 3))!;
    final queue = (await sessions.session(id))!.queue;
    await sessions.answer(id, 0, Outcome.good); // learned, due in 3 days
    await sessions.answer(id, 1, Outcome.again); // due in 10 minutes
    await sessions.answer(id, 2, Outcome.flag);

    final all = await browsable();
    final now = clock.now().toUtc();
    List<String> ids(CardFilter f) =>
        filterCards(all, f, now: now).map((c) => c.cardId).toList();

    // "All" means all: reported cards too.
    expect(ids(const CardFilter()), hasLength(all.length));
    expect(ids(const CardFilter()), contains(queue[2]));
    expect(ids(const CardFilter(status: CardStatusFilter.flagged)), [queue[2]]);
    expect(ids(const CardFilter(status: CardStatusFilter.learned)), [
      queue[0],
      queue[1],
    ]);
    final later = now.add(const Duration(minutes: 11));
    expect(
      filterCards(
        all,
        const CardFilter(status: CardStatusFilter.due),
        now: later,
      ).map((c) => c.cardId),
      [queue[1]],
    );
    final fresh = ids(const CardFilter(status: CardStatusFilter.fresh));
    expect(fresh, hasLength(all.length - 3));

    final python = filterCards(
      all,
      const CardFilter(query: '  TOOLS  weekly_report '),
      now: now,
    );
    expect(python, isNotEmpty);
    expect(python.every((c) => c.path == 'tools/weekly_report.py'), isTrue);
    expect(ids(const CardFilter(query: 'no-such-thing')), isEmpty);

    final sections = filterCards(
      all,
      const CardFilter(kind: CardKind.section),
      now: now,
    );
    expect(sections, isNotEmpty);
    expect(sections.every((c) => c.path.endsWith('.md')), isTrue);
    // Kind names given by the UI are searched too.
    expect(
      filterCards(
        all,
        const CardFilter(query: 'Docs part'),
        now: now,
        kindLabel: (k) => k == CardKind.section ? 'Docs part' : k.name,
      ).map((c) => c.cardId),
      sections.map((c) => c.cardId),
    );
  });

  test('restoring a flagged card keeps its progress', () async {
    final id = (await sessions.start(size: 2))!;
    final queue = (await sessions.session(id))!.queue;
    await sessions.answer(id, 0, Outcome.flag);
    await sessions.answer(id, 1, Outcome.good);
    await cards.setStatus(queue[1], 'flagged');

    await cards.restore(queue[0]);
    await cards.restore(queue[1]);
    expect((await cards.card(queue[0]))!.status, 'new');
    final reviewed = (await cards.card(queue[1]))!;
    expect(reviewed.status, 'active');
    expect(reviewed.step, 1);

    // Only flagged cards are touched.
    await cards.setStatus(queue[0], 'archived');
    await cards.restore(queue[0]);
    expect((await cards.card(queue[0]))!.status, 'archived');
  });
}
