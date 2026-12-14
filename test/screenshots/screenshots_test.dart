// Clicks through the main screens and saves screenshots for the README and
// for visual review: phone in light and dark, Polish, 200% text, phone in
// landscape, the Galaxy Z Fold cover screen and the unfolded Fold with a
// hinge, and a tablet. Runs only with SCREENSHOTS=1, so the regular suite
// stays fast:
//
//   SCREENSHOTS=1 flutter test test/screenshots
//
// Images go to build/screenshots. Text uses Roboto and the Material icons
// from the Flutter SDK and a monospace font of the system, when one is found.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:explain_my_code/core/clock.dart';
import 'package:explain_my_code/core/db/database.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_repo_source.dart';
import '../helpers/test_app.dart';

final bool _enabled = Platform.environment['SCREENSHOTS'] == '1';

/// A window in logical pixels; [ratio] is the pixel ratio of the image.
class _Window {
  const _Window(this.size, {this.ratio = 2, this.hinge = false});

  final Size size;
  final double ratio;

  /// A half-open vertical fold in the middle of the window.
  final bool hinge;
}

const _phone = _Window(Size(393, 852));
const _landscape = _Window(Size(852, 393));
const _cover = _Window(Size(344, 882));
const _fold = _Window(Size(690, 830), hinge: true);
const _tablet = _Window(Size(1280, 800), ratio: 1.5);

Directory? _materialFonts() {
  final root = Platform.environment['FLUTTER_ROOT'];
  // flutter_tester runs from bin/cache/artifacts/engine/<platform>/.
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  for (final path in [
    if (root != null) '$root/bin/cache/artifacts/material_fonts',
    '${artifacts.path}/material_fonts',
  ]) {
    final dir = Directory(path);
    if (dir.existsSync()) return dir;
  }
  return null;
}

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final path in files) {
    final bytes = File(path).readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();
}

Future<void> _loadFonts() async {
  final fonts = _materialFonts();
  if (fonts == null) {
    throw StateError('Roboto from the Flutter SDK was not found.');
  }
  final dir = fonts.path;
  await _loadFont('Roboto', [
    '$dir/Roboto-Regular.ttf',
    '$dir/Roboto-Medium.ttf',
    '$dir/Roboto-Bold.ttf',
  ]);
  await _loadFont('MaterialIcons', ['$dir/MaterialIcons-Regular.otf']);
  const mono = [
    '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',
    '/usr/share/fonts/truetype/noto/NotoSansMono-Regular.ttf',
    '/Library/Fonts/Courier New.ttf',
    r'C:\Windows\Fonts\consola.ttf',
  ];
  for (final path in mono) {
    if (File(path).existsSync()) {
      await _loadFont('monospace', [path]);
      break;
    }
  }
}

/// Starts the app with the built-in example available offline.
Future<AppDatabase> _start(
  WidgetTester tester,
  _Window window, {
  bool dark = false,
  String locale = 'en',
  double text = 1,
}) async {
  tester.view.devicePixelRatio = window.ratio;
  tester.view.physicalSize = window.size * window.ratio;
  tester.view.displayFeatures = [
    if (window.hinge)
      ui.DisplayFeature(
        bounds: Rect.fromLTWH(window.size.width / 2, 0, 0, window.size.height),
        type: ui.DisplayFeatureType.fold,
        state: ui.DisplayFeatureState.postureHalfOpened,
      ),
  ];
  tester.platformDispatcher.localesTestValue = [Locale(locale)];
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final db = memoryDatabase();
  if (dark) {
    await tester.runAsync(
      () => db
          .into(db.preferences)
          .insert(PreferencesCompanion.insert(key: 'theme', value: 'dark')),
    );
  }
  await pumpTestApp(
    tester,
    source: FakeRepoSource(
      error: const RepoSourceException(RepoErrorKind.network),
    ),
    db: db,
    clock: _clock = FixedClock(DateTime(2026, 6, 1, 18)),
  );
  return db;
}

/// The clock of the app started by the current test.
late FixedClock _clock;

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final view = tester.binding.renderViews.first;
  await tester.runAsync(() async {
    final layer = view.debugLayer! as OffsetLayer;
    final image = await layer.toImage(view.paintBounds);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    File('build/screenshots/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Finder _vertical() => find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<void> _tap(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: _vertical().last);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder.hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _home(WidgetTester tester) async {
  tester
      .state<NavigatorState>(find.byType(Navigator).first)
      .popUntil((route) => route.isFirst);
  await tester.pumpAndSettle();
}

/// The first card tile of the card browser.
Finder _firstCard() => find
    .byWidgetPredicate(
      (w) =>
          w is ListTile &&
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('card-tile-'),
    )
    .first;

/// Answers the whole session, saving the question and the answer of each
/// card as `<prefix>_session_<n>_question` and `..._answer`.
Future<void> _session(WidgetTester tester, String prefix) async {
  await _tap(tester, 'tab-study');
  await _tap(tester, 'start-session');
  var n = 0;
  while (find.byKey(const ValueKey('reveal')).evaluate().isNotEmpty && n < 12) {
    n++;
    await _shot(tester, '${prefix}_session_${n}_question');
    // About 40 seconds per card, so the summary shows a realistic time.
    _clock.advance(const Duration(seconds: 40));
    await _tap(tester, 'reveal');
    await _shot(tester, '${prefix}_session_${n}_answer');
    await _tap(tester, n == 2 ? 'grade-again' : 'grade-good');
  }
  await _shot(tester, '${prefix}_session_summary');
  await _tap(tester, 'finish');
  await _home(tester);
}

void main() {
  setUpAll(() async {
    if (_enabled) await _loadFonts();
  });

  testWidgets('phone in English', skip: !_enabled, (tester) async {
    final db = await _start(tester, _phone);
    await _shot(tester, 'phone_en_01_projects_empty');
    await _tap(tester, 'try-example');
    await _shot(tester, 'phone_en_02_project');
    await _tap(tester, 'browse-cards');
    await _shot(tester, 'phone_en_03_cards');
    await tester.tap(_firstCard());
    await tester.pumpAndSettle();
    await _shot(tester, 'phone_en_04_card_preview');
    await _home(tester);
    await _tap(tester, 'project--1');
    await _tap(tester, 'folder-map');
    await _shot(tester, 'phone_en_05_folder_map');
    await _tap(tester, 'dir-lib');
    await _tap(tester, 'map-file-lib/shopping_list.dart');
    await _shot(tester, 'phone_en_06_source');
    await _tap(tester, 'show-imports');
    await _shot(tester, 'phone_en_07_imports');
    await _home(tester);
    await _shot(tester, 'phone_en_08_projects');
    await _session(tester, 'phone_en');
    await _tap(tester, 'tab-study');
    await _shot(tester, 'phone_en_09_study');
    await _tap(tester, 'tab-progress');
    await _shot(tester, 'phone_en_10_progress');
    await _tap(tester, 'open-settings');
    await _shot(tester, 'phone_en_11_settings');
    await _tap(tester, 'open-export');
    await _shot(tester, 'phone_en_12_export');
    await tearDownApp(tester, db);
  });

  testWidgets('phone in dark mode', skip: !_enabled, (tester) async {
    final db = await _start(tester, _phone, dark: true);
    await _tap(tester, 'try-example');
    await _shot(tester, 'phone_dark_01_project');
    await _home(tester);
    await _session(tester, 'phone_dark');
    await _tap(tester, 'tab-progress');
    await _shot(tester, 'phone_dark_02_progress');
    await tearDownApp(tester, db);
  });

  testWidgets('phone in Polish', skip: !_enabled, (tester) async {
    final db = await _start(tester, _phone, locale: 'pl');
    await _shot(tester, 'phone_pl_01_projects_empty');
    await _tap(tester, 'try-example');
    await _shot(tester, 'phone_pl_02_project');
    await _home(tester);
    await _session(tester, 'phone_pl');
    await _tap(tester, 'tab-study');
    await _shot(tester, 'phone_pl_03_study');
    await tearDownApp(tester, db);
  });

  testWidgets('phone with 200% text', skip: !_enabled, (tester) async {
    final db = await _start(tester, _phone, text: 2);
    await _tap(tester, 'try-example');
    await _shot(tester, 'phone_text200_01_project');
    await _home(tester);
    await _session(tester, 'phone_text200');
    await tearDownApp(tester, db);
  });

  testWidgets('phone in landscape', skip: !_enabled, (tester) async {
    final db = await _start(tester, _landscape);
    await _tap(tester, 'try-example');
    await _shot(tester, 'landscape_01_project');
    await _home(tester);
    await _session(tester, 'landscape');
    await tearDownApp(tester, db);
  });

  testWidgets('Galaxy Z Fold cover screen', skip: !_enabled, (tester) async {
    final db = await _start(tester, _cover);
    await _tap(tester, 'try-example');
    await _shot(tester, 'cover_01_project');
    await _home(tester);
    await _session(tester, 'cover');
    await tearDownApp(tester, db);
  });

  testWidgets('Galaxy Z Fold half open', skip: !_enabled, (tester) async {
    final db = await _start(tester, _fold);
    await _tap(tester, 'try-example');
    await _shot(tester, 'fold_01_project');
    await _tap(tester, 'browse-cards');
    await tester.tap(_firstCard());
    await tester.pumpAndSettle();
    await _shot(tester, 'fold_02_cards');
    await _home(tester);
    await _session(tester, 'fold');
    await tearDownApp(tester, db);
  });

  testWidgets('tablet in landscape', skip: !_enabled, (tester) async {
    final db = await _start(tester, _tablet, dark: true);
    await _tap(tester, 'try-example');
    await _shot(tester, 'tablet_01_project');
    await _tap(tester, 'browse-cards');
    await tester.tap(_firstCard());
    await tester.pumpAndSettle();
    await _shot(tester, 'tablet_02_cards');
    await _home(tester);
    await _session(tester, 'tablet');
    await _tap(tester, 'tab-progress');
    await _shot(tester, 'tablet_03_progress');
    await tearDownApp(tester, db);
  });
}
