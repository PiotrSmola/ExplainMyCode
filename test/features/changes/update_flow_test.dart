import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../fixtures/samples.dart';
import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import '../projects/file_picker_test.dart' show openPicker;

void main() {
  testWidgets('check for updates, then compare the versions', (tester) async {
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {'app.py': pythonSample, 'README.md': markdownSample},
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();
    expect(find.text('Files to study'), findsOneWidget);

    // Nothing new yet.
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('check-updates')));
    await tester.pumpAndSettle();
    expect(find.text('You have the newest version.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    fake
      ..files = {
        'app.py': pythonSample.replaceFirst(
          'return due < today',
          'return due <= today',
        ),
        'README.md': markdownSample,
      }
      ..headSha = 'b' * 40
      ..treeSha = 'u' * 40;
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('check-updates')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Updated to bbbbbbb'), findsOneWidget);
    expect(find.textContaining('1 studied file changed'), findsOneWidget);
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();

    expect(find.text('Compare versions'), findsOneWidget);
    expect(find.text('changed: +1 −1'), findsOneWidget);
    expect(find.text('unchanged'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('change-app.py')));
    await tester.pumpAndSettle();
    expect(find.textContaining('return due <= today'), findsOneWidget);
    expect(find.textContaining('return due < today'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('versions are compared with the active one by default', (
    tester,
  ) async {
    final db = memoryDatabase();
    final clock = FixedClock(DateTime.utc(2026, 6, 1, 8));
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {'app.py': pythonSample, 'README.md': markdownSample},
    );
    await pumpTestApp(tester, source: fake, db: db, clock: clock);
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();

    Future<void> update(String sha, String extra) async {
      clock.advance(const Duration(days: 1));
      fake
        ..files = {'app.py': '$pythonSample$extra', 'README.md': markdownSample}
        ..headSha = sha * 40
        ..treeSha = '${sha}0' * 20;
      await tester.tap(find.byKey(const ValueKey('project-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('check-updates')));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    await update('b', '\n# b\n');
    // This version is stored, but its download fails: b stays active.
    fake.blobError = const RepoSourceException(RepoErrorKind.rateLimited);
    await update('d', '\n# d\n');

    Finder version(String key, String sha) => find.descendant(
      of: find.byKey(ValueKey(key)),
      matching: find.textContaining(sha * 7),
    );
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('compare-versions')));
    await tester.pumpAndSettle();
    expect(version('to-version', 'b'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('from-version')),
        matching: find.textContaining('c0ffee0'),
      ),
      findsOneWidget,
    );
    expect(find.text('changed: +2 −0'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('a file that can no longer be studied is reported', (
    tester,
  ) async {
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {'app.py': pythonSample, 'README.md': markdownSample},
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();

    fake
      ..files = {'app.py': '\n', 'README.md': markdownSample}
      ..headSha = 'b' * 40
      ..treeSha = 'u' * 40;
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('check-updates')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Updated to bbbbbbb'), findsOneWidget);
    expect(
      find.textContaining('1 file can no longer be studied'),
      findsOneWidget,
    );
    await tearDownApp(tester, db);
  });

  testWidgets('a file that is not found is downloaded on the next check', (
    tester,
  ) async {
    final db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {'app.py': pythonSample, 'README.md': markdownSample},
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();

    // The repository is made private after its tree was listed.
    fake
      ..files = {
        'app.py': '$pythonSample\n# more\n',
        'README.md': markdownSample,
      }
      ..headSha = 'b' * 40
      ..treeSha = 'u' * 40
      ..blobError = const RepoSourceException(RepoErrorKind.notFound);
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('check-updates')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('1 changed file could not be downloaded'),
      findsOneWidget,
    );
    expect(
      find.textContaining('No public repository was found'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    fake.blobError = null;
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('check-updates')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Updated to bbbbbbb'), findsOneWidget);
    expect(find.textContaining('can no longer be studied'), findsNothing);
    await tearDownApp(tester, db);
  });

  testWidgets('a link that leads to another repository is reported', (
    tester,
  ) async {
    final db = memoryDatabase();
    final metadata = {sampleRepo: sampleMetadata};
    final fake = FakeRepoSource(
      metadata: metadata,
      files: {'app.py': pythonSample, 'README.md': markdownSample},
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();

    metadata[sampleRepo] = const RepoMetadata(
      id: 4242,
      owner: 'octo-org',
      name: 'sample.app',
      defaultBranch: 'main',
    );
    fake
      ..headSha = 'b' * 40
      ..treeSha = 'u' * 40;
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('check-updates')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('now points to a different repository'),
      findsOneWidget,
    );
    expect(find.text('Files to study'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
