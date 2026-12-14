import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../study/ui/card_view.dart' show codeScaleProvider, codeWrapProvider;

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

  (int, int)? get _selection {
    if (_selStart == null) return null;
    final end = _selEnd ?? _selStart!;
    return _selStart! <= end ? (_selStart!, end) : (end, _selStart!);
  }

  void _tapLine(int number) {
    if (widget.onCreateCards == null) return;
    setState(() {
      if (_selStart == null || _selEnd != null) {
        _selStart = number;
        _selEnd = null;
      } else {
        _selEnd = number;
      }
    });
  }

  Future<void> _create() async {
    final t = Strings.of(context)!;
    final (start, end) = _selection!;
    final messenger = ScaffoldMessenger.of(context);
    if (end - start + 1 < 2 || end - start + 1 > 30) {
      messenger.showSnackBar(SnackBar(content: Text(t.selectionSize)));
      return;
    }
    final (:created, :existing) = await widget.onCreateCards!(start, end);
    if (!mounted) return;
    setState(() {
      _selStart = null;
      _selEnd = null;
    });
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
  }

  late final ScrollController _controller;

  @override
  void initState() {
    super.initState();
    _wrap = ref.read(codeWrapProvider);
    _controller = ScrollController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final style = codeStyle(context, scale: ref.watch(codeScaleProvider));
    final scheme = Theme.of(context).colorScheme;
    final lineHeight =
        (style.fontSize ?? 14) *
        (style.height ?? 1.4) *
        MediaQuery.textScalerOf(context).scale(1);
    final digits = '${widget.lines.length}'.length;
    final charWidth =
        (style.fontSize ?? 14) *
        0.62 *
        MediaQuery.textScalerOf(context).scale(1);
    final gutter = (digits + 1) * charWidth + 8;
    final longest = widget.lines.fold<int>(
      0,
      (m, l) => l.length > m ? l.length : m,
    );

    if (widget.initialLine != null && !_wrap) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_controller.hasClients && _controller.offset == 0) {
          final target = (widget.initialLine! - 3) * lineHeight;
          _controller.jumpTo(
            target.clamp(0, _controller.position.maxScrollExtent),
          );
        }
      });
    }

    Widget line(int index) {
      final number = index + 1;
      final range = _selection ?? widget.highlight;
      final highlighted =
          range != null && number >= range.$1 && number <= range.$2;
      final text = widget.lines[index];
      return GestureDetector(
        key: ValueKey('line-$number'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onCreateCards == null ? null : () => _tapLine(number),
        child: Container(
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
        ),
      );
    }

    final list = ListView.builder(
      controller: _controller,
      itemCount: widget.lines.length,
      itemExtent: _wrap ? null : lineHeight,
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemBuilder: (context, index) => line(index),
    );

    final selection = _selection;
    return Scaffold(
      bottomNavigationBar: widget.onCreateCards == null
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
                        child: Text(
                          selection == null
                              ? t.selectLinesHint
                              : t.lineRange(selection.$1, selection.$2),
                        ),
                      ),
                      if (selection != null)
                        FilledButton(
                          key: const ValueKey('create-cards'),
                          onPressed: _create,
                          child: Text(t.createCards),
                        ),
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
                style: Theme.of(context).textTheme.bodySmall,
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
                  final width = gutter + 36 + longest * charWidth;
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
    );
  }
}
