import 'package:explain_my_code/core/cancel.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/projects/domain/repo_ref.dart';
import 'package:explain_my_code/features/projects/ui/file_picker_screen.dart'
    show cancelDelay;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import 'file_picker_test.dart' show openPicker;

/// Network calls that wait until they are cancelled.
class _HeldSource extends FakeRepoSource {
  _HeldSource({required super.metadata, required super.files});

  bool holdBlobs = false;
  bool holdHead = false;
  var cancelled = 0;

  Future<Never> _wait(CancelToken? cancel) async {
    await cancel!.whenCancelled;
    cancelled++;
    throw const RepoSourceException(RepoErrorKind.cancelled);
  }

  @override
  Future<RepoHead?> head(RepoRef ref, {String? branch, CancelToken? cancel}) =>
      holdHead
      ? _wait(cancel)
      : super.head(ref, branch: branch, cancel: cancel);

  @override
  Future<List<int>> blob(RepoRef ref, String blobSha, {CancelToken? cancel}) =>
      holdBlobs ? _wait(cancel) : super.blob(ref, blobSha, cancel: cancel);
}

_HeldSource _source() => _HeldSource(
  metadata: {sampleRepo: sampleMetadata},
  files: {
    'src/app.py': 'def main():\n    return 1\n' * 60,
    'docs/guide.md': '# Guide\n\nText\n' * 80,
  },
);

void main() {
  testWidgets('a download shows its progress and can be cancelled', (
    tester,
  ) async {
    final db = memoryDatabase();
    final fake = _source();
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    fake.holdBlobs = true;
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pump();
    expect(find.text('Downloaded 0 of 2 files'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    // Cancel sits where Download was: the second tap of a double tap does
    // not stop the download.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('cancel-download')));
    await tester.pump();
    expect(fake.cancelled, 0);
    expect(find.text('Downloaded 0 of 2 files'), findsOneWidget);

    await tester.pump(cancelDelay);
    await tester.tap(find.byKey(const ValueKey('cancel-download')));
    await tester.pumpAndSettle();
    expect(fake.cancelled, 1);
    expect(find.text('Choose files'), findsOneWidget);
    expect(find.text('Selected 2 of 3'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(await db.select(db.studyFiles).get(), isEmpty);

    fake.holdBlobs = false;
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();
    expect(find.text('Files to study'), findsOneWidget);
    await tearDownApp(tester, db);
  });

  testWidgets('Back stops a download and stays in the picker', (tester) async {
    final db = memoryDatabase();
    final fake = _source();
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    fake.holdBlobs = true;
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(fake.cancelled, 1);
    expect(find.text('Choose files'), findsOneWidget);
    expect(find.byKey(const ValueKey('download')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tearDownApp(tester, db);
  });

  testWidgets('the check for a newer version can be cancelled', (tester) async {
    final db = memoryDatabase();
    final fake = _source();
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    await tester.tap(find.byKey(const ValueKey('download')));
    await tester.pumpAndSettle();
    final before = (await db.select(db.repositories).getSingle()).activeCommit;

    fake.holdHead = true;
    await tester.tap(find.byKey(const ValueKey('project-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('check-updates')));
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cancel-update')));
    await tester.pumpAndSettle();
    expect(fake.cancelled, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Files to study'), findsOneWidget);
    expect((await db.select(db.repositories).getSingle()).activeCommit, before);
    await tearDownApp(tester, db);
  });
}
