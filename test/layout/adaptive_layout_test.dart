import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/core/layout/list_detail_layout.dart';
import 'package:explain_my_code/core/layout/pane_split.dart';
import 'package:explain_my_code/core/layout/readable_width.dart';
import 'package:explain_my_code/core/layout/snack_bars.dart';
import 'package:explain_my_code/features/demo/sample_project.dart'
    show sampleRepoId;
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/ui/project_screen.dart';
import 'package:explain_my_code/features/structure/ui/import_graph_screen.dart';
import 'package:explain_my_code/features/study/ui/card_browser_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_repo_source.dart';
import '../helpers/test_app.dart';

/// A window the app runs in, in logical pixels.
class _Device {
  const _Device(this.name, this.size, {this.fold});

  final String name;
  final Size size;

  /// Posture of a vertical fold in the middle of the window, if any.
  final DisplayFeatureState? fold;

  bool get compact => size.width < 600;

  bool get halfOpen => fold == DisplayFeatureState.postureHalfOpened;

  /// Whether lists show the chosen item beside them: in windows wide and
  /// tall enough, or divided by a fold.
  bool get split => (size.width >= 840 && size.height >= 480) || halfOpen;
}

const _devices = [
  _Device('small phone', Size(360, 640)),
  _Device('phone', Size(393, 852)),
  _Device('phone in landscape', Size(852, 393)),
  _Device('Galaxy Z Fold cover screen', Size(344, 882)),
  _Device(
    'Galaxy Z Fold opened flat',
    Size(690, 830),
    fold: DisplayFeatureState.postureFlat,
  ),
  _Device(
    'Galaxy Z Fold half open',
    Size(690, 830),
    fold: DisplayFeatureState.postureHalfOpened,
  ),
  _Device('tablet in portrait', Size(800, 1280)),
  _Device('tablet in landscape', Size(1280, 800)),
];

void _useWindow(WidgetTester tester, Size size, {DisplayFeatureState? fold}) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  tester.view.displayFeatures = [
    if (fold != null)
      DisplayFeature(
        bounds: Rect.fromLTWH(size.width / 2, 0, 0, size.height),
        type: DisplayFeatureType.fold,
        state: fold,
      ),
  ];
}

final _offline = FakeRepoSource(
  error: const RepoSourceException(RepoErrorKind.network),
);

Finder _vertical() => find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: _vertical().last);
    await tester.pumpAndSettle();
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, String key) =>
    _tap(tester, find.byKey(ValueKey(key)));

/// Taps the widget with [key] in whichever scrolling pane holds it.
Future<void> _tapInPane(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key), skipOffstage: false));
  await tester.pumpAndSettle();
  await _tapKey(tester, key);
}

Future<void> _back(WidgetTester tester) async {
  tester.state<NavigatorState>(find.byType(Navigator)).pop();
  await tester.pumpAndSettle();
}

Future<void> _home(WidgetTester tester) async {
  tester
      .state<NavigatorState>(find.byType(Navigator))
      .popUntil((route) => route.isFirst);
  await tester.pumpAndSettle();
}

/// The pane, or the screen, that holds the widget with [key], which may be
/// scrolled out of sight.
Finder _paneWith(String key) => find
    .ancestor(
      of: find.byKey(ValueKey(key), skipOffstage: false),
      matching: find.byType(Scaffold),
    )
    .first;

/// Card tiles, also those just outside the visible part of the list.
final _cardTiles = find.byWidgetPredicate(
  (w) =>
      w is ListTile &&
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith('card-tile-'),
  skipOffstage: false,
);

String _cardIdOf(ListTile tile) =>
    (tile.key! as ValueKey<String>).value.substring('card-tile-'.length);

int _shownProject(WidgetTester tester) =>
    tester.widget<ProjectScreen>(find.byType(ProjectScreen)).repoId;

/// Checks that [list] and [detail] sit side by side as [PaneSplit] puts
/// them: at the fold of a half-open device, otherwise with the list taking
/// its share of the layout.
void _expectPanes(
  WidgetTester tester,
  _Device device,
  Finder list,
  Finder detail,
) {
  final listRect = tester.getRect(list);
  final detailRect = tester.getRect(detail);
  expect(detailRect.right, device.size.width);
  if (device.halfOpen) {
    final fold = device.size.width / 2;
    expect(listRect.right, fold);
    // A thin divider follows the fold.
    expect(detailRect.left, fold + 1);
  } else {
    final width = device.size.width - listRect.left;
    final share = (width * PaneSplit.listFraction).clamp(
      PaneSplit.minList,
      PaneSplit.maxList,
    );
    expect(listRect.width, moreOrLessEquals(share));
    expect(detailRect.left, moreOrLessEquals(listRect.right + 1));
  }
}

/// Visits the main screens of the example, as the accessibility test does,
/// and checks each of them in [device].
Future<void> _walk(WidgetTester tester, _Device device) async {
  Future<void> check(String screen) async {
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: screen);
    // Lines, fields and buttons do not stretch across wide windows.
    final wide = find.byWidgetPredicate(
      (w) => w is ListTile || w is ButtonStyleButton || w is TextField,
    );
    final count = wide.evaluate().length;
    for (var i = 0; i < count; i++) {
      expect(
        tester.getSize(wide.at(i)).width,
        lessThanOrEqualTo(ReadableWidth.list),
        reason: '$screen: ${wide.at(i).evaluate().single.widget}',
      );
    }
    // Messages stay inside the pane that shows them.
    final bars = find.byType(SnackBar);
    for (var i = 0; i < bars.evaluate().length; i++) {
      final bar = tester.getRect(
        find.descendant(of: bars.at(i), matching: find.byType(Material)).first,
      );
      final pane = tester.getRect(
        find.ancestor(of: bars.at(i), matching: find.byType(Scaffold)).first,
      );
      expect(bar.left, greaterThanOrEqualTo(pane.left), reason: screen);
      expect(bar.right, lessThanOrEqualTo(pane.right), reason: screen);
      if (!device.compact) {
        expect(
          bar.width,
          lessThanOrEqualTo(ReadableSnackBars.maxWidth),
          reason: screen,
        );
      }
    }
  }

  void expectNavigation() {
    expect(
      find.byType(NavigationBar),
      device.compact ? findsOneWidget : findsNothing,
    );
    expect(
      find.byType(NavigationRail),
      device.compact ? findsNothing : findsOneWidget,
    );
  }

  await check('projects (empty)');
  expectNavigation();

  await _tapKey(tester, 'try-example');
  await check('project');
  if (device.split) {
    // The project opens beside the list, without a screen of its own.
    expect(find.byType(BackButton), findsNothing);
    _expectPanes(
      tester,
      device,
      _paneWith('try-example'),
      find.byType(ProjectScreen),
    );
  } else {
    expect(find.byType(BackButton), findsOneWidget);
  }

  await _tapKey(tester, 'folder-map');
  await check('folder map');
  await _back(tester);

  await _tapKey(tester, 'browse-cards');
  await check('card browser');
  final cardList = _paneWith('card-search');
  if (device.split) {
    _expectPanes(tester, device, cardList, find.byType(DetailPlaceholder));
  }
  while (_cardTiles.evaluate().isEmpty) {
    await tester.drag(_vertical().last, const Offset(0, -200));
    await tester.pumpAndSettle();
  }
  await _tap(tester, _cardTiles.first);
  await check('card preview');
  if (device.split) {
    _expectPanes(tester, device, cardList, find.byType(CardPreviewScreen));
    expect(tester.widget<ListTile>(_cardTiles.first).selected, isTrue);
    // Moving on in the preview selects the next card in the list.
    await _tapKey(tester, 'next-card');
    expect(tester.widget<ListTile>(_cardTiles.first).selected, isFalse);
    final next = tester.widget<ListTile>(_cardTiles.at(1));
    expect(next.selected, isTrue);
    final tile = find.byKey(
      ValueKey('card-tile-${_cardIdOf(next)}'),
      skipOffstage: false,
    );

    // A card flagged beside the list is marked as reported there ...
    await _tapKey(tester, 'flag-card');
    expect(
      find.byKey(ValueKey('restore-${_cardIdOf(next)}'), skipOffstage: false),
      findsOneWidget,
    );
    await _tapInPane(tester, 'filter-flagged');
    expect(tile, findsOneWidget);
    await check('reported cards');
    // ... and restoring it there updates the preview.
    await _tapInPane(tester, 'restore-${_cardIdOf(next)}');
    expect(tile, findsNothing);
    expect(find.byKey(const ValueKey('flag-card')), findsOneWidget);
    await check('restored card');
  } else {
    await _back(tester);
  }
  await _back(tester);

  await _tapKey(tester, 'study-project');
  await check('session question');
  await _tapKey(tester, 'reveal');
  await check('session answer');
  // Grading stays in reach below the card, also on short windows.
  final grade = tester.getRect(find.byKey(const ValueKey('grade-good')));
  expect(grade.bottom, lessThanOrEqualTo(device.size.height));
  await _tapKey(tester, 'grade-good');

  // Leaving the session marks the study destination.
  await _home(tester);
  await check('session left unfinished');
  expectNavigation();
  expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isTrue);
  await _tapKey(tester, 'tab-study');
  await check('study tab');
  await _tapKey(tester, 'resume-session');
  for (var i = 1; i < 5; i++) {
    await _tapKey(tester, 'reveal');
    await _tapKey(tester, 'grade-good');
  }
  await check('session summary');
  await _tapKey(tester, 'finish');

  await _tapKey(tester, 'tab-progress');
  await check('progress tab');
  expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, isFalse);
  await _tapKey(tester, 'tab-projects');
  await check('projects tab');
  if (device.split) {
    // The project is still beside the list after the other screens.
    expect(_shownProject(tester), sampleRepoId);
    _expectPanes(
      tester,
      device,
      _paneWith('try-example'),
      find.byType(ProjectScreen),
    );
  }
  await _tapKey(tester, 'open-settings');
  await check('settings');
  await _tapKey(tester, 'open-export');
  await check('export');
}

void main() {
  for (final device in _devices) {
    for (final dark in [false, true]) {
      testWidgets('${device.name}, ${dark ? 'dark' : 'light'}', (tester) async {
        _useWindow(tester, device.size, fold: device.fold);
        addTearDown(tester.view.reset);
        final db = memoryDatabase();
        if (dark) {
          await db
              .into(db.preferences)
              .insert(PreferencesCompanion.insert(key: 'theme', value: 'dark'));
        }
        await pumpTestApp(
          tester,
          source: _offline,
          db: db,
          clock: FixedClock(DateTime(2026, 6, 1, 18)),
        );
        await _walk(tester, device);
        await tearDownApp(tester, db);
      });
    }
  }

  testWidgets('a narrower window closes the pane and a wider one reopens it', (
    tester,
  ) async {
    _useWindow(tester, const Size(1280, 800));
    addTearDown(tester.view.reset);
    final db = memoryDatabase();
    await pumpTestApp(tester, source: _offline, db: db);
    await _tapKey(tester, 'try-example');
    expect(_shownProject(tester), sampleRepoId);

    // A file opened from the pane stays usable when the window narrows and
    // the pane closes underneath it.
    await _tap(tester, find.text('lib/main.dart'));
    _useWindow(tester, const Size(393, 852));
    await tester.pumpAndSettle();
    expect(find.byType(ProjectScreen, skipOffstage: false), findsNothing);
    await _tap(tester, find.text("import 'shopping_list.dart';"));
    await _tap(tester, find.text('void main() {'));
    await _tapKey(tester, 'create-cards');
    expect(tester.takeException(), isNull);
    expect(find.byType(SnackBar), findsOneWidget);
    // So do the file's dependencies, opened by the file and not the pane.
    await _tapKey(tester, 'show-imports');
    expect(tester.takeException(), isNull);
    expect(find.byType(ImportGraphScreen), findsOneWidget);
    await _back(tester);

    await _back(tester);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('project--1')), findsOneWidget);
    expect(find.byType(ProjectScreen), findsNothing);

    _useWindow(tester, const Size(1280, 800));
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(_shownProject(tester), sampleRepoId);
    expect(tester.takeException(), isNull);
    await tearDownApp(tester, db);
  });

  testWidgets('projects added, found again and deleted beside the list', (
    tester,
  ) async {
    _useWindow(tester, const Size(1280, 800));
    addTearDown(tester.view.reset);
    final db = memoryDatabase();
    await pumpTestApp(
      tester,
      source: FakeRepoSource(
        metadata: {sampleRepo: sampleMetadata},
        files: {'src/app.py': 'def main():\n    return 1\n' * 60},
      ),
      db: db,
    );
    await _tapKey(tester, 'try-example');
    expect(_shownProject(tester), sampleRepoId);

    Future<void> load() async {
      await tester.enterText(
        find.byKey(const ValueKey('repo-link')),
        'github.com/octo-org/sample.app',
      );
      await _tapKey(tester, 'load');
    }

    // A downloaded project opens beside the list.
    await load();
    await _tapKey(tester, 'choose-files');
    await _tapKey(tester, 'download');
    expect(find.byType(BackButton), findsNothing);
    expect(_shownProject(tester), sampleMetadata.id);

    // So does a saved project found again by its link.
    await _tapKey(tester, 'project-$sampleRepoId');
    expect(_shownProject(tester), sampleRepoId);
    await load();
    await _tapKey(tester, 'open-saved');
    expect(find.byType(BackButton), findsNothing);
    expect(_shownProject(tester), sampleMetadata.id);

    // Deleting it clears the pane and keeps the other project.
    await _tapKey(tester, 'project-menu');
    await tester.tap(find.text('Delete project and local data'));
    await tester.pumpAndSettle();
    await _tapKey(tester, 'confirm-delete');
    expect(find.byType(ProjectScreen), findsNothing);
    expect(find.byType(DetailPlaceholder), findsOneWidget);
    expect(find.byKey(ValueKey('project-${sampleMetadata.id}')), findsNothing);
    expect(find.byKey(const ValueKey('project-$sampleRepoId')), findsOneWidget);
    // The message outlives the pane that asked for the deletion.
    expect(find.text('${sampleMetadata.name} was deleted.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tearDownApp(tester, db);
  });
}
