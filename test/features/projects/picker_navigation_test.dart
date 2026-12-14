import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/ui/file_picker_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';
import 'file_picker_test.dart' show openPicker;

/// Moving around folders of the file picker and leaving it.
void main() {
  late AppDatabase db;

  Future<void> open(WidgetTester tester, Map<String, String> files) async {
    db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: files,
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
  }

  Future<void> tapFolder(WidgetTester tester, String name) async {
    await tester.scrollUntilVisible(find.text(name), 100);
    await tester.pumpAndSettle();
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  final picker = find.byType(FilePickerScreen);

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  ScrollPosition position(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable).first).position;

  testWidgets('Back goes up one folder at a time', (tester) async {
    await open(tester, {
      'src/app.py': 'def main():\n    return 1\n',
      'src/lib/util.py': 'def helper():\n    return 2\n',
      'docs/guide.md': '# Guide\n',
    });
    await tapFolder(tester, 'src');
    await tapFolder(tester, 'lib');
    expect(find.text('src/lib'), findsOneWidget);

    await back(tester);
    expect(find.text('src'), findsOneWidget);
    expect(find.text('Up one level'), findsOneWidget);
    await back(tester);
    expect(find.text('Repository root'), findsOneWidget);
    await back(tester);
    expect(picker, findsNothing);
    await tearDownApp(tester, db);
  });

  testWidgets('a folder opens at the top', (tester) async {
    await open(tester, {
      for (var i = 0; i < 30; i++) 'd${'$i'.padLeft(2, '0')}/f.py': 'x = $i\n',
      for (var i = 0; i < 40; i++) 'd25/m$i.py': 'y = $i\n',
    });
    await tester.scrollUntilVisible(find.text('d25'), 300);
    await tester.pumpAndSettle();
    final offset = position(tester).pixels;
    expect(offset, greaterThan(0));
    await tester.tap(find.text('d25'));
    await tester.pumpAndSettle();
    expect(find.text('Up one level'), findsOneWidget);
    expect(position(tester).pixels, 0);

    await back(tester);
    expect(position(tester).pixels, offset);
    await tearDownApp(tester, db);
  });

  testWidgets('choosing files again reuses the file list', (tester) async {
    db = memoryDatabase();
    final fake = FakeRepoSource(
      metadata: {sampleRepo: sampleMetadata},
      files: {
        'src/app.py': 'def main():\n    return 1\n',
        'src/lib/util.py': 'def helper():\n    return 2\n',
      },
    );
    await pumpTestApp(tester, source: fake, db: db);
    await openPicker(tester);
    await tapFolder(tester, 'src');
    await back(tester);
    await back(tester);
    expect(picker, findsNothing);
    final reads = fake.calls.where((c) => c.startsWith('tree')).length;

    await tester.tap(find.byKey(const ValueKey('choose-files')));
    await tester.pumpAndSettle();
    await tapFolder(tester, 'src');
    expect(find.text('lib'), findsOneWidget);
    expect(fake.calls.where((c) => c.startsWith('tree')), hasLength(reads));
    await tearDownApp(tester, db);
  });

  testWidgets('leaving after changing the choice asks first', (tester) async {
    await open(tester, {
      'src/app.py': 'def main():\n    return 1\n',
      'docs/guide.md': '# Guide\n',
    });
    await tester.tap(find.byKey(const ValueKey('file-docs/guide.md')));
    await tester.pumpAndSettle();
    expect(find.text('Selected 1 of 3'), findsOneWidget);

    await back(tester);
    expect(find.text('Leave without downloading?'), findsOneWidget);
    expect(
      find.text('The file you chose will not be downloaded.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('stay-in-picker')));
    await tester.pumpAndSettle();
    expect(picker, findsOneWidget);

    await back(tester);
    await tester.tap(find.byKey(const ValueKey('leave-picker')));
    await tester.pumpAndSettle();
    expect(picker, findsNothing);
    await tearDownApp(tester, db);
  });
}
