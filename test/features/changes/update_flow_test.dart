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
