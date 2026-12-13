import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_repo_source.dart';
import '../../helpers/test_app.dart';

void main() {
  testWidgets('folder map opens a file and its dependencies', (tester) async {
    final db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        error: const RepoSourceException(RepoErrorKind.network),
      ),
      db: db,
    );
    await tester.tap(find.byKey(const ValueKey('try-example')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('folder-map')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dir-lib')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('dir-lib')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('map-file-lib/main.dart')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('show-imports')));
    await tester.pumpAndSettle();
    expect(find.text('Imports (1)'), findsOneWidget);
    expect(find.text('lib/shopping_list.dart'), findsOneWidget);

    // Follow the edge: the list file is imported by main.dart.
    await tester.tap(find.text('lib/shopping_list.dart'));
    await tester.pumpAndSettle();
    expect(find.text('Imported by (1)'), findsOneWidget);
    expect(find.text('lib/main.dart'), findsOneWidget);
    await tearDownApp(tester, db);
  });
}
