import 'dart:ui';

import 'package:explain_my_code/core/layout/pane_split.dart';
import 'package:explain_my_code/core/layout/window_class.dart';
import 'package:flutter_test/flutter_test.dart';

DisplayFeature _feature(
  Rect bounds, {
  DisplayFeatureType type = DisplayFeatureType.fold,
  DisplayFeatureState? state,
}) => DisplayFeature(
  bounds: bounds,
  type: type,
  state:
      state ??
      (type == DisplayFeatureType.cutout
          ? DisplayFeatureState.unknown
          : DisplayFeatureState.postureHalfOpened),
);

/// Unfolded Galaxy Z Fold in portrait with its fold in the middle.
const _fold = Size(690, 830);
final _foldLine = _feature(const Rect.fromLTWH(345, 0, 0, 830));

void main() {
  test('window classes follow Material 3 widths', () {
    expect(WindowClass.forWidth(344), WindowClass.compact);
    expect(WindowClass.forWidth(599), WindowClass.compact);
    expect(WindowClass.forWidth(600), WindowClass.medium);
    expect(WindowClass.forWidth(839), WindowClass.medium);
    expect(WindowClass.forWidth(840), WindowClass.expanded);
    expect(WindowClass.forWidth(1280), WindowClass.expanded);
  });

  test('expanded windows and windows divided by a fold show both panes', () {
    expect(PaneSplit.splits(const Size(800, 1280), const []), isFalse);
    expect(PaneSplit.splits(_fold, const []), isFalse);
    // A phone in landscape is too short for two panes.
    expect(PaneSplit.splits(const Size(852, 393), const []), isFalse);
    expect(PaneSplit.splits(const Size(900, 480), const []), isTrue);
    expect(PaneSplit.splits(const Size(1280, 800), const []), isTrue);
    expect(PaneSplit.splits(_fold, [_foldLine]), isTrue);
  });

  test('cutouts, flat, horizontal and near-edge folds are ignored', () {
    for (final feature in [
      _feature(
        const Rect.fromLTWH(320, 0, 50, 30),
        type: DisplayFeatureType.cutout,
      ),
      _feature(
        const Rect.fromLTWH(345, 0, 0, 830),
        state: DisplayFeatureState.postureFlat,
      ),
      _feature(const Rect.fromLTWH(0, 415, 690, 0)),
      _feature(const Rect.fromLTWH(200, 0, 0, 830)),
      _feature(const Rect.fromLTWH(500, 0, 0, 830)),
    ]) {
      expect(PaneSplit.hinge(_fold, [feature]), isNull, reason: '$feature');
      expect(PaneSplit.splits(_fold, [feature]), isFalse);
    }
  });

  test('without a hinge the list takes 40% within limits', () {
    PaneSplit split(double width) =>
        PaneSplit.compute(width: width, left: 0, window: _fold, features: []);
    expect(split(1000).listWidth, 400);
    expect(split(771).listWidth, PaneSplit.minList);
    expect(split(1199).listWidth, PaneSplit.maxList);
    expect(split(1000).atHinge, isFalse);
  });

  test('the panes meet at the fold, also beside a navigation rail', () {
    final full = PaneSplit.compute(
      width: 690,
      left: 0,
      window: _fold,
      features: [_foldLine],
    );
    expect(full.listWidth, 345);
    expect(full.gap, 0);
    expect(full.atHinge, isTrue);

    final besideRail = PaneSplit.compute(
      width: 609,
      left: 81,
      window: _fold,
      features: [_foldLine],
    );
    expect(besideRail.listWidth, 264);
    expect(besideRail.atHinge, isTrue);
  });

  test('a hinge with a width keeps it between the panes', () {
    final split = PaneSplit.compute(
      width: 1114,
      left: 0,
      window: const Size(1114, 720),
      features: [
        _feature(
          const Rect.fromLTWH(540, 0, 34, 720),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureFlat,
        ),
      ],
    );
    expect(split.listWidth, 540);
    expect(split.gap, 34);
  });
}
