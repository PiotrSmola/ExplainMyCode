import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/backup/data/export_repository.dart';
import 'package:explain_my_code/features/backup/domain/export_data.dart';
import 'package:explain_my_code/features/demo/sample_project.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/study/data/card_repository.dart';
import 'package:explain_my_code/features/study/data/session_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';

final labels = MarkdownLabels(
  title: 'Notes',
  exported: 'Exported',
  note: 'Note',
  reviews: 'Reviews',
  due: 'next review',
  project: 'Project',
  lines: (a, b) => 'lines $a–$b',
);

void main() {
  late AppDatabase db;
  late SessionRepository sessions;
  late ExportRepository export;
  late List<String> queue;
  final clock = FixedClock(DateTime.utc(2026, 4, 2, 9));
  const note = '### My heading\n- a list item\n\nsecond paragraph';

  setUp(() async {
    db = memoryDatabase();
    final library = LibraryRepository(db, clock: clock);
    final cards = CardRepository(db, library, clock: clock);
    sessions = SessionRepository(db, clock: clock);
    export = ExportRepository(db, clock: clock);
    await installSampleProject(library, cards);
    final id = (await sessions.start(size: 4))!;
    queue = (await sessions.session(id))!.queue;
    await sessions.answer(id, 0, Outcome.good);
    await sessions.answer(id, 1, Outcome.flag);
    await sessions.saveNote(queue[2], note);
    // An unrelated recording must never be exported.
    await db
        .into(db.recordings)
        .insert(
          RecordingsCompanion.insert(
            cardId: const Value('x'),
            relPath: 'answer-1.m4a',
            durationMs: 1000,
            createdAtUtc: clock.now(),
          ),
        );
  });
  tearDown(() => db.close());

  test('nothing to export before any answer or note', () async {
    final fresh = memoryDatabase();
    addTearDown(fresh.close);
    final data = await ExportRepository(
      fresh,
      clock: clock,
    ).collect(const ExportOptions());
    expect(data.isEmpty, isTrue);
  });

  test('exports own notes and ratings without any code', () async {
    final data = await export.collect(const ExportOptions());
    expect(data.cardCount, 3);
    expect(data.noteCount, 1);

    final text = data.toJsonText();
    final json = jsonDecode(text) as Map<String, Object?>;
    expect(json['format'], 'explainmycode-notes');
    final project = (json['projects']! as List).single as Map;
    expect(project['repository'], 'explainmycode/example');
    final exported = {
      for (final c in project['cards'] as List) (c as Map)['id']: c,
    };
    expect(exported.keys.toSet(), {queue[0], queue[1], queue[2]});
    expect((exported[queue[0]]!['reviews'] as List).single, {
      'at': '2026-04-02T09:00:00.000Z',
      'grade': 'good',
    });
    expect(exported[queue[1]]!['status'], 'flagged');
    expect(exported[queue[2]]!['note'], note);
    expect(exported[queue[2]]!['lines'], isA<List>());

    // No line of the downloaded source and no recording reaches the file.
    for (final source in sampleFiles.values) {
      for (final line in source.split('\n')) {
        if (line.trim().length < 12) continue;
        expect(text, isNot(contains(line.trim())));
      }
    }
    expect(text, isNot(contains('m4a')));
    expect(text, isNot(contains('"label"')));
  });

  test('options leave out notes, ratings or references', () async {
    final noRefs = await export.collect(const ExportOptions(sourceRefs: false));
    final text = noRefs.toJsonText();
    expect(text, isNot(contains('explainmycode/example')));
    expect(text, isNot(contains('"path"')));
    expect(text, isNot(contains('"lines"')));

    final onlyNotes = await export.collect(const ExportOptions(ratings: false));
    expect(onlyNotes.cardCount, 1);
    expect(onlyNotes.toJsonText(), isNot(contains('"reviews"')));

    final onlyRatings = await export.collect(const ExportOptions(notes: false));
    expect(onlyRatings.cardCount, 2);
    expect(onlyRatings.noteCount, 0);
  });

  test('markdown keeps notes inside quote blocks', () async {
    final data = await export.collect(const ExportOptions());
    final md = exportMarkdown(data, labels);
    expect(md, startsWith('# Notes\n'));
    expect(md, contains('## explainmycode/example'));
    expect(md, contains('> ### My heading\n> - a list item\n>\n> second'));
    expect(md, contains('Reviews: 2026-04-02 good'));
    expect(RegExp(r'^### My heading', multiLine: true).hasMatch(md), isFalse);
  });
}
