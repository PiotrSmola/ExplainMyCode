import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../study/ui/card_view.dart' show codeScaleProvider, codeWrapProvider;
import '../domain/tabs.dart';

/// Fewest and most lines a selection may have to become cards.
const _minSelectedLines = 2;
const _maxSelectedLines = 30;

/// Turns lines [startLine]–[endLine] into cards. Returns how many cards are
/// new and how many the lines already had.
typedef CreateCards = Future<({int created, int existing})> Function(
  int startLine,
  int endLine,
);

/// Full file listing with original line numbers, built lazily so that large
/// files stay responsive. Code follows the text size and line wrapping set
/// in the settings.
class SourceViewerScreen extends ConsumerStatefulWidget {
  const SourceViewerScreen({
    super.key,
    required this.title,
    required this.lines,
    this.subtitle,
    this.initialLine,
    this.highlight,
    this.actions = const [],
    this.onCreateCards,
  });

  final String title;
  final String? subtitle;
  final List<String> lines;

  /// 1-based line to scroll to.
  final int? initialLine;

  /// 1-based inclusive range to highlight.
  final (int, int)? highlight;
  final List<Widget> actions;

  /// When set, the user can select a range of 2–30 lines and turn it into
  /// cards.
  final CreateCards? onCreateCards;

  @override
  ConsumerState<SourceViewerScreen> createState() => _SourceViewerScreenState();
}

class _SourceViewerScreenState extends ConsumerState<SourceViewerScreen> {
  /// Starts as set in the settings; the app bar button changes it for this
  /// screen only.
  late bool _wrap;
  int? _selStart;
  int? _selEnd;
  bool _creating = false;
  late final ScrollController _controller;

  /// Length of the longest line, for the width of unwrapped code.
  late final int _longest = widget.lines.fold<int>(
    0,
    (m, l) => math.max(m, expandedLength(l)),
  );

  /// Lets a drag find the line under the finger.
  final _listKey = GlobalKey();

  /// Marks [SourceViewerScreen.initialLine] to bring it into view.
  final _initialLineKey = GlobalKey();

  /// Height of one unwrapped line, from the last build.
  double _lineHeight = 0;

  (int, int)? get _selection {
    if (_selStart == null) return null;
    final end = _selEnd ?? _selStart!;
    return _selStart! <= end ? (_selStart!, end) : (end, _selStart!);
  }

  bool get _sizeFits {
    final selection = _selection;
    if (selection == null) return false;
    final count = selection.$2 - selection.$1 + 1;
    return count >= _minSelectedLines && count <= _maxSelectedLines;
  }

  @override
  void initState() {
    super.initState();
    _wrap = ref.read(codeWrapProvider);
    _controller = ScrollController();
    final line = widget.initialLine;
    if (line != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(line));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Scrolls so that [line] shows a little below the top. Wrapped lines
  /// differ in height: the listing then moves on until the line is built.
  void _reveal(int line, {int step = 0}) {
    if (!mounted || !_controller.hasClients) return;
    final position = _controller.position;
    final index = (line - 1).clamp(0, widget.lines.length - 1);
    if (!_wrap) {
      position.jumpTo(
        ((index - 2) * _lineHeight).clamp(0.0, position.maxScrollExtent),
      );
      return;
    }
    final row = _initialLineKey.currentContext;
    if (row != null) {
      Scrollable.ensureVisible(row, alignment: 0.1);
      return;
    }
    if (step > 200 || position.pixels >= position.maxScrollExtent) return;
    // No line is lower than an unwrapped one, so the first jump stops short
    // of the line; then a screen at a time.
    final next = step == 0
        ? index * _lineHeight
        : position.pixels + position.viewportDimension;
    position.jumpTo(next.clamp(0.0, position.maxScrollExtent));
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _reveal(line, step: step + 1),
    );
  }

  void _clearSelection() => setState(() {
    _selStart = null;
    _selEnd = null;
  });

  void _tapLine(int number) {
    setState(() {
      if (_selStart == null || _selEnd != null) {
        _selStart = number;
        _selEnd = null;
      } else {
        _selEnd = number;
      }
    });
  }

  /// Touch and hold starts a selection; dragging moves its end, so the
  /// right line can be found without hitting a short row exactly.
  void _startDrag(int number) {
    HapticFeedback.selectionClick();
    setState(() {
      _selStart = number;
      _selEnd = number;
    });
  }

  void _drag(Offset globalPosition) {
    final number = _lineAt(globalPosition);
    if (number != null && number != _selEnd) {
      setState(() => _selEnd = number);
    }
  }

  /// The line under [globalPosition]. Above or below the listing it is the
  /// first or the last line in view.
  int? _lineAt(Offset globalPosition) {
    final box = _listKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final local = box.globalToLocal(globalPosition);
    final result = BoxHitTestResult();
    box.hitTest(
      result,
      position: Offset(
        local.dx.clamp(0, box.size.width - 1),
        local.dy.clamp(0, box.size.height - 1),
      ),
    );
    for (final entry in result.path) {
      if (entry.target case RenderMetaData(:final int metaData)) {
        return metaData;
      }
    }
    return null;
  }

  Future<void> _create() async {
    final selection = _selection;
    if (selection == null || !_sizeFits || _creating) return;
    final t = Strings.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _creating = true);
    try {
      final (:created, :existing) = await widget.onCreateCards!(
        selection.$1,
        selection.$2,
      );
      if (!mounted) return;
      _clearSelection();
      // The latest result replaces an older one at once.
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              created == 0 && existing > 0
                  ? t.linesHaveCards
                  : t.cardsCreated(created),
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final style = codeStyle(context, scale: ref.watch(codeScaleProvider));
    final scheme = theme.colorScheme;
    final lineHeight = _lineHeight =
        (style.fontSize ?? 14) *
        (style.height ?? 1.4) *
        MediaQuery.textScalerOf(context).scale(1);
    final digits = '${widget.lines.length}'.length;
    final charWidth =
        (style.fontSize ?? 14) *
        0.62 *
        MediaQuery.textScalerOf(context).scale(1);
    final gutter = (digits + 1) * charWidth + 8;
    final selectable = widget.onCreateCards != null;

    Widget line(int index) {
      final number = index + 1;
      final range = _selection ?? widget.highlight;
      final highlighted =
          range != null && number >= range.$1 && number <= range.$2;
      final text = expandTabs(widget.lines[index]);
      Widget row = Container(
        color: highlighted ? scheme.tertiaryContainer : null,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(
              child: SizedBox(
                width: gutter,
                child: Text(
                  '$number',
                  textAlign: TextAlign.right,
                  style: style.copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text.isEmpty ? ' ' : text,
                style: style,
                softWrap: _wrap,
                overflow: _wrap ? null : TextOverflow.visible,
                maxLines: _wrap ? null : 1,
              ),
            ),
          ],
        ),
      );
      if (number == widget.initialLine) {
        row = KeyedSubtree(key: _initialLineKey, child: row);
      }
      return MetaData(
        key: ValueKey('line-$number'),
        metaData: number,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: selectable ? () => _tapLine(number) : null,
          onLongPressStart: selectable ? (_) => _startDrag(number) : null,
          onLongPressMoveUpdate: selectable
              ? (details) => _drag(details.globalPosition)
              : null,
          child: row,
        ),
      );
    }

    final list = ListView.builder(
      key: _listKey,
      controller: _controller,
      itemCount: widget.lines.length,
      itemExtent: _wrap ? null : lineHeight,
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemBuilder: (context, index) => line(index),
    );

    final selection = _selection;
    return PopScope(
      // Back clears a selection before it leaves the file.
      canPop: selection == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _clearSelection();
      },
      child: Scaffold(
        bottomNavigationBar: !selectable
            ? null
            : Material(
                elevation: 3,
                child: ReadableWidth(
                  maxWidth: ReadableWidth.code,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: selection == null
                              ? Text(t.selectLinesHint)
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      selection.$1 == selection.$2
                                          ? t.lineNumber(selection.$1)
                                          : t.lineRange(
                                              selection.$1,
                                              selection.$2,
                                            ),
                                    ),
                                    if (!_sizeFits)
                                      Text(
                                        t.selectionSize,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                  ],
                                ),
                        ),
                        if (selection != null) ...[
                          const SizedBox(width: 12),
                          FilledButton(
                            key: const ValueKey('create-cards'),
                            onPressed: _sizeFits && !_creating ? _create : null,
                            child: Text(t.createCards),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, overflow: TextOverflow.ellipsis),
              if (widget.subtitle != null)
                Text(
                  widget.subtitle!,
                  style: theme.textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
          actions: [
            IconButton(
              key: const ValueKey('wrap-lines'),
              tooltip: t.wrapLines,
              isSelected: _wrap,
              icon: const Icon(Icons.wrap_text),
              // The app bar gives the icon one colour in both states, so
              // the switched-on state gets a filled background.
              style: _wrap
                  ? IconButton.styleFrom(
                      backgroundColor: scheme.secondaryContainer,
                      foregroundColor: scheme.onSecondaryContainer,
                    )
                  : null,
              onPressed: () => setState(() => _wrap = !_wrap),
            ),
            ...widget.actions,
          ],
        ),
        body: ReadableWidth(
          maxWidth: ReadableWidth.code,
          child: _wrap
              ? list
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final width = gutter + 36 + _longest * charWidth;
                    return SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(
                        width: width < constraints.maxWidth
                            ? constraints.maxWidth
                            : width,
                        height: constraints.maxHeight,
                        child: list,
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
