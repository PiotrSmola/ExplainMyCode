import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import 'file_picker_test.dart' show openPicker;

void main() {
  testWidgets('a file removed by the offline limit can be downloaded again', (
    tester,
  ) async {
    final app = _python('area');
    final util = _python('helper');
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {'src/app.py': app, 'src/util.py': util},
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();
    expect(find.text('Files to study'), findsOneWidget);

    Future<void> tapFile(String path) async {
      await tester.scrollUntilVisible(find.text(path), 100);
      await tester.pumpAndSettle();
      await tester.tap(find.text(path));
      await tester.pumpAndSettle();
    }

    int blobs() => fake.calls.where((c) => c.startsWith('blob')).length;

    // The offline data limit removes the text of one file.
    await (db.delete(
      db.sources,
    )..where((s) => s.blobSha.equals(FakeRepoSource.shaFor(util)))).go();
    await tester.pumpAndSettle();
    expect(find.textContaining('tap to download again'), findsOneWidget);

    final before = blobs();
    await tapFile('src/util.py');
    expect(blobs(), before + 1);
    expect(
      find.text('src/util.py is available offline again.'),
      findsOneWidget,
    );
    expect(find.textContaining('tap to download again'), findsNothing);

    // An update could not store the new version of the other file: its
    // cards were left out and it cannot be downloaded again.
    expect(
      await (db.select(
        db.cards,
      )..where((c) => c.path.equals('src/app.py'))).get(),
      isNotEmpty,
    );
    await db.customUpdate(
      "UPDATE cards SET status = 'archived' WHERE path = 'src/app.py'",
      updates: {db.cards},
    );
    await (db.delete(
      db.sources,
    )..where((s) => s.blobSha.equals(FakeRepoSource.shaFor(app)))).go();
    await tester.pumpAndSettle();
    expect(
      find.textContaining('cannot be studied in this version'),
      findsOneWidget,
    );
    expect(find.textContaining('tap to download again'), findsNothing);
    final after = blobs();
    await tapFile('src/app.py');
    expect(blobs(), after);
    await tearDownApp(tester, db);
  });
}

String _python(String name) => [
  for (var i = 0; i < 6; i++)
    'def ${name}_$i(a, b):\n'
        '    total = a * b + $i\n'
        '    if total < 0:\n'
        '        raise ValueError("negative")\n'
        '    return total\n',
].join('\n');
