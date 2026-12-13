import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';

/// An app update keeps the database file. Opening it with the new version
/// must keep every review, note and schedule.
void main() {
  test('reopening the database file keeps reviews and schedules', () async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    final dir = await Directory.systemTemp.createTemp('emc-db');
    addTearDown(() => dir.delete(recursive: true));
    final path = File('${dir.path}/explain_my_code.sqlite');
    final clock = FixedClock(DateTime.utc(2026, 6, 1, 8));

    var db = AppDatabase(NativeDatabase(path));
    var library = LibraryRepository(db, clock: clock);
    var cards = CardRepository(db, library, clock: clock);
    var sessions = SessionRepository(db, clock: clock);
    await installSampleProject(library, cards);
    final id = (await sessions.start(size: 3))!;
    final queue = (await sessions.session(id))!.queue;
    await sessions.answer(id, 0, Outcome.good);
    await sessions.saveNote(queue[1], 'my note');
    final before = (await cards.card(queue[0]))!;
    await db.close();

    db = AppDatabase(NativeDatabase(path));
    addTearDown(db.close);
    library = LibraryRepository(db, clock: clock);
    cards = CardRepository(db, library, clock: clock);
    sessions = SessionRepository(db, clock: clock);
    final after = (await cards.card(queue[0]))!;
    expect(after.step, before.step);
    expect(after.dueUtc, before.dueUtc);
    expect(after.status, 'active');
    expect(await db.select(db.reviews).get(), hasLength(1));
    expect((await sessions.note(queue[1]))!.body, 'my note');
    final resumed = (await sessions.session(id))!;
    expect(resumed.index, 1);
    // Reinstalling the example does not reset what was learned.
    await installSampleProject(library, cards);
    expect((await cards.card(queue[0]))!.step, before.step);
  });
}
