import 'package:explain_my_code/core/background.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/core/providers.dart';
import 'package:explain_my_code/features/changes/application/providers.dart';
import 'package:explain_my_code/features/changes/domain/line_diff.dart';
import 'package:explain_my_code/features/projects/data/library_repository.dart';
import 'package:explain_my_code/features/source/domain/source_text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_app.dart';
import '../study/card_repository_test.dart' show storeVersion;
import 'line_diff_test.dart' show render;

String numbered(String prefix, int count) =>
    [for (var i = 0; i < count; i++) '$prefix$i = compute($i)'].join('\n');

void main() {
  late AppDatabase db;
  late LibraryRepository library;
  final oldLarge = numbered('value', 600);
  final newLarge = numbered('other', 600);

  setUp(() async {
    db = memoryDatabase();
    library = LibraryRepository(db);
    await storeVersion(library, 'c1', {
      'big.py': ('b1', oldLarge),
      'small.py': ('s1', 'x = 1\ny = 2\n'),
      'same.py': ('k1', 'z = 3\n'),
    });
    await storeVersion(library, 'c2', {
      'big.py': ('b2', newLarge),
      'small.py': ('s2', 'x = 1\ny = 5\n'),
      'same.py': ('k1', 'z = 3\n'),
    });
  });
  tearDown(() => db.close());

  Future<Map<String, FileChange>> compare(BackgroundRunner runner) async {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        backgroundRunnerProvider.overrideWithValue(runner),
      ],
    );
    addTearDown(container.dispose);
    final changes = await container.read(
      comparisonProvider((42, 'c1', 'c2')).future,
    );
    return {for (final c in changes) c.path: c};
  }

  test('only large diffs are computed with the background runner', () async {
    var background = 0;
    Future<R> recording<R>(R Function() task) async {
      background++;
      return task();
    }

    final changes = await compare(recording);
    expect(background, 1);
    expect(changes['same.py']!.status, ChangeStatus.same);
    expect(changes['small.py']!.diff!.addedCount, 1);
    expect(
      render(changes['big.py']!.diff!),
      render(diffLines(splitLines(oldLarge), splitLines(newLarge))),
    );
  });

  test('the default runner compares in another isolate', () async {
    final changes = await compare(runInIsolate);
    final diff = changes['big.py']!.diff!;
    final direct = diffLines(splitLines(oldLarge), splitLines(newLarge));
    expect(render(diff), render(direct));
    expect(
      [for (final l in diff.lines) (l.oldLine, l.newLine)],
      [for (final l in direct.lines) (l.oldLine, l.newLine)],
    );
    expect(diff.addedCount, 600);
    expect(diff.hunks(), hasLength(1));
  });
}
