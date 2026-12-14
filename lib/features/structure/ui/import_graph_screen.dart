import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../projects/ui/project_screen.dart';
import '../application/structure_providers.dart';
import '../domain/imports.dart';

/// One file with the files it imports and the stored files that import it.
///
/// Graphs and sources link to each other, so following the links could stack
/// screens without end. A navigator keeps one graph per file: opening it
/// again closes the older one with the screens above it, as if the user had
/// gone back to it.
class ImportGraphScreen extends ConsumerStatefulWidget {
  const ImportGraphScreen({
    super.key,
    required this.repoId,
    required this.path,
  });

  final int repoId;
  final String path;

  @override
  ConsumerState<ImportGraphScreen> createState() => _ImportGraphScreenState();
}

class _ImportGraphScreenState extends ConsumerState<ImportGraphScreen> {
  /// Routes of the graphs that are open, with their files.
  static final _open = <ModalRoute<Object?>, (int, String)>{};

  ModalRoute<Object?>? _route;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_route != null) return;
    final route = _route = ModalRoute.of(context);
    if (route == null) return;
    _open[route] = (widget.repoId, widget.path);
    final animation = route.animation;
    if (animation == null || animation.isCompleted) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _closeOlderCopy());
    } else {
      // The screen below stays visible until this one has come in.
      animation.addStatusListener(_onTransition);
    }
  }

  void _onTransition(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _route?.animation?.removeStatusListener(_onTransition);
    WidgetsBinding.instance.addPostFrameCallback((_) => _closeOlderCopy());
  }

  void _closeOlderCopy() {
    final route = _route;
    if (!mounted || route == null || !route.isCurrent) return;
    final navigator = route.navigator!;
    final file = _open[route];
    final older = [
      for (final MapEntry(key: other, value: f) in _open.entries)
        if (other != route &&
            f == file &&
            other.isActive &&
            other.navigator == navigator)
          other,
    ];
    if (older.isEmpty) return;
    // Removes the screens right below this one down to the older graph.
    for (var i = 0; i < 100 && older.first.isActive; i++) {
      navigator.removeRouteBelow(route);
    }
  }

  @override
  void dispose() {
    _route?.animation?.removeStatusListener(_onTransition);
    _open.remove(_route);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Strings.of(context)!;
    final repoId = widget.repoId;
    final graph = ref.watch(importGraphProvider((repoId, widget.path)));
    final tree = ref.watch(projectTreeProvider(repoId)).value;
    return Scaffold(
      appBar: AppBar(title: Text(t.dependencies)),
      body: ReadableWidth(
        maxWidth: ReadableWidth.list,
        child: switch (graph) {
          AsyncData(value: final g?) => _GraphBody(
            graph: g,
            tree: tree,
            repoId: repoId,
          ),
          AsyncData() || AsyncError() => Center(child: Text(t.cardUnavailable)),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _GraphBody extends ConsumerWidget {
  const _GraphBody({
    required this.graph,
    required this.tree,
    required this.repoId,
  });

  final ImportGraph graph;
  final ProjectTree? tree;
  final int repoId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final theme = Theme.of(context);
    final internal = graph.outgoing
        .where((e) => e.resolution == ImportResolution.internal)
        .toList();

    void open(String target) {
      final tree = this.tree;
      if (tree == null) return;
      if (tree.available.contains(target)) {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ImportGraphScreen(repoId: repoId, path: target),
          ),
        );
      } else if (!tree.repo.builtIn) {
        openAddFiles(context, ref, tree.repo, preselect: target);
      }
    }

    /// A button that opens [file] at the line of an import.
    Widget? showLine(String file, int line) {
      final tree = this.tree;
      if (tree == null) return null;
      return IconButton(
        tooltip: t.showLine(line),
        icon: const Icon(Icons.code),
        onPressed: () =>
            openStudyFile(context, ref, tree.repo, file, line: line),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(graph.path, style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (tree != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('open-source'),
              icon: const Icon(Icons.code),
              label: Text(t.showSource),
              onPressed: () =>
                  openStudyFile(context, ref, tree!.repo, graph.path),
            ),
          ),
        if (!graph.supported)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(t.importsUnsupported),
          )
        else ...[
          if (internal.isNotEmpty || graph.incoming.isNotEmpty)
            _Diagram(
              center: graph.path,
              left: {for (final e in graph.incoming) e.source}.toList(),
              right: {for (final e in internal) e.target!}.toList(),
              cycles: graph.cycles,
              onOpen: open,
            ),
          const SizedBox(height: 16),
          Text(
            t.importsCount(graph.outgoing.length),
            style: theme.textTheme.titleMedium,
          ),
          if (graph.outgoing.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(t.noImports),
            ),
          for (final e in graph.outgoing)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(_icon(e.resolution), semanticLabel: null),
              title: Text(e.target ?? e.spec),
              subtitle: Text(
                [
                  t.lineNumber(e.line),
                  _resolutionLabel(t, e.resolution),
                  if (e.target != null && e.target != e.spec) e.spec,
                  if (graph.cycles.contains(e.target)) t.importCycle,
                ].join(' • '),
              ),
              trailing: showLine(graph.path, e.line),
              onTap: e.target == null ? null : () => open(e.target!),
            ),
          const SizedBox(height: 16),
          Text(
            t.importedBy(graph.incoming.length),
            style: theme.textTheme.titleMedium,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              t.importedByNote(graph.scannedFiles),
              style: theme.textTheme.bodySmall,
            ),
          ),
          if (graph.incoming.isEmpty && graph.scannedFiles > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(t.notImported),
            ),
          for (final e in graph.incoming)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.call_received),
              title: Text(e.source),
              subtitle: Text(t.lineNumber(e.line)),
              trailing: showLine(e.source, e.line),
              onTap: () => open(e.source),
            ),
          if (graph.truncated) Text(t.graphTruncated(maxGraphNeighbours)),
        ],
      ],
    );
  }

  static IconData _icon(ImportResolution r) => switch (r) {
    ImportResolution.internal => Icons.description_outlined,
    ImportResolution.external => Icons.inventory_2_outlined,
    ImportResolution.unresolved => Icons.help_outline,
  };

  static String _resolutionLabel(Strings t, ImportResolution r) => switch (r) {
    ImportResolution.internal => t.importInternal,
    ImportResolution.external => t.importExternal,
    ImportResolution.unresolved => t.importUnresolved,
  };
}

/// Importers on the left, the file in the middle and the files it imports on
/// the right. Each node is as wide as its name, as far as the width allows,
/// and a tap on a node opens it like the rows below. The rows carry the same
/// information for screen readers, so the picture is excluded from
/// semantics.
class _Diagram extends StatelessWidget {
  const _Diagram({
    required this.center,
    required this.left,
    required this.right,
    required this.cycles,
    required this.onOpen,
  });

  final String center;
  final List<String> left;
  final List<String> right;
  final Set<String> cycles;
  final ValueChanged<String> onOpen;

  static const _slots = 7;

  /// Visible nodes; the last slot shows "+n" when there are more.
  List<_Node> _fit(List<String> paths, _Side side) => [
    for (final p in paths.length <= _slots ? paths : paths.take(_slots - 1))
      _Node(p.split('/').last, side, path: p, cycle: cycles.contains(p)),
    if (paths.length > _slots) _Node('+${paths.length - _slots + 1}', side),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.labelMedium!;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final nodes = [
            ..._fit(left, _Side.importer),
            _Node(center.split('/').last, _Side.center),
            ..._fit(right, _Side.imported),
          ];
          for (final n in nodes) {
            final painter = TextPainter(
              text: TextSpan(text: n.label, style: style),
              textDirection: direction,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            n.textSize = Size(
              painter.width.ceilToDouble(),
              painter.height.ceilToDouble(),
            );
            painter.dispose();
          }
          final height = _place(
            nodes,
            constraints.maxWidth,
            rtl: direction == TextDirection.rtl,
          );
          return SizedBox(
            height: height,
            child: CustomPaint(
              painter: _EdgePainter(nodes, color: theme.colorScheme.outline),
              child: Stack(
                children: [
                  for (final n in nodes)
                    Positioned.fromRect(
                      rect: n.rect,
                      child: _chip(context, n, style),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _chip(BuildContext context, _Node node, TextStyle style) {
    final scheme = Theme.of(context).colorScheme;
    final path = node.path;
    final border = node.border;
    return Material(
      key: ValueKey(switch (node.side) {
        _Side.center => 'graph-center',
        _Side.importer => 'graph-in-${path ?? '+'}',
        _Side.imported => 'graph-out-${path ?? '+'}',
      }),
      color: node.side == _Side.center
          ? scheme.primaryContainer
          : scheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: node.cycle
            ? BorderSide(color: scheme.error, width: border)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: path == null ? null : () => onOpen(path),
        child: Padding(
          padding: _Node.padding + EdgeInsets.all(border),
          child: Text(
            node.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ),
    );
  }
}

enum _Side { importer, center, imported }

class _Node {
  _Node(this.label, this.side, {this.path, this.cycle = false});

  static const padding = EdgeInsets.symmetric(horizontal: 8, vertical: 4);

  final String label;
  final _Side side;

  /// The file a tap opens; none for the file itself and for "+n".
  final String? path;
  final bool cycle;

  double get border => cycle ? 2 : 0;

  Size textSize = Size.zero;
  Rect rect = Rect.zero;

  Size get naturalSize => Size(
    textSize.width + padding.horizontal + 2 * border,
    textSize.height + padding.vertical + 2 * border,
  );
}

/// Sets [_Node.rect] of every node and returns the height of the picture.
///
/// Columns are as wide as their widest node, and the group is centred. When
/// the names do not fit, the gaps narrow first; then the file in the middle
/// keeps its whole name if it can, and the side columns share the rest and
/// shorten their names.
double _place(List<_Node> nodes, double width, {bool rtl = false}) {
  const wideGap = 40.0;
  const narrowGap = 24.0;
  const minSide = 64.0;
  const minSlot = 36.0;

  final left = nodes.where((n) => n.side == _Side.importer).toList();
  final right = nodes.where((n) => n.side == _Side.imported).toList();
  final center = nodes.firstWhere((n) => n.side == _Side.center);
  double widest(List<_Node> column) =>
      column.fold(0, (w, n) => math.max(w, n.naturalSize.width));

  final sides = [if (left.isNotEmpty) left, if (right.isNotEmpty) right];
  var leftWidth = widest(left);
  var rightWidth = widest(right);
  var centerWidth = center.naturalSize.width;
  var gap = wideGap;
  if (leftWidth + centerWidth + rightWidth + sides.length * gap > width) {
    gap = narrowGap;
    final room = math.max(0.0, width - sides.length * gap);
    final leftMin = math.min(leftWidth, minSide);
    final rightMin = math.min(rightWidth, minSide);
    centerWidth = math.min(
      centerWidth,
      math.max(minSide, room - leftMin - rightMin),
    );
    final rest = math.max(0.0, room - centerWidth);
    if (left.isNotEmpty && right.isNotEmpty) {
      // The narrower side takes what it needs; the other one the rest.
      if (leftWidth <= rightWidth) {
        leftWidth = math.min(leftWidth, rest / 2);
        rightWidth = math.min(rightWidth, rest - leftWidth);
      } else {
        rightWidth = math.min(rightWidth, rest / 2);
        leftWidth = math.min(leftWidth, rest - rightWidth);
      }
    } else {
      leftWidth = math.min(leftWidth, rest);
      rightWidth = math.min(rightWidth, rest);
    }
  }

  final slot = math.max(
    minSlot,
    nodes.fold(0.0, (h, n) => math.max(h, n.naturalSize.height)) + 8,
  );
  final rows = math.max(left.length, right.length).clamp(1, _Diagram._slots);
  final height = rows * slot + 8;
  final group =
      centerWidth +
      (left.isEmpty ? 0 : leftWidth + gap) +
      (right.isEmpty ? 0 : rightWidth + gap);
  final start = math.max(0.0, (width - group) / 2);
  final centerLeft = start + (left.isEmpty ? 0 : leftWidth + gap);

  Rect box(double x, double y, double w, double h) {
    final r = Rect.fromLTWH(x, y - h / 2, w, h);
    return rtl
        ? Rect.fromLTRB(width - r.right, r.top, width - r.left, r.bottom)
        : r;
  }

  void column(
    List<_Node> items,
    double x,
    double columnWidth, {
    required bool alignEnd,
  }) {
    for (var i = 0; i < items.length; i++) {
      final n = items[i];
      final w = math.min(n.naturalSize.width, columnWidth);
      final y = height / 2 + (i - (items.length - 1) / 2) * slot;
      n.rect = box(
        alignEnd ? x + columnWidth - w : x,
        y,
        w,
        n.naturalSize.height,
      );
    }
  }

  column(left, start, leftWidth, alignEnd: true);
  center.rect = box(
    centerLeft,
    height / 2,
    centerWidth,
    center.naturalSize.height,
  );
  column(right, centerLeft + centerWidth + gap, rightWidth, alignEnd: false);
  return height;
}

/// Arrows from each importer to the file and from the file to each file it
/// imports, between the edges of the nodes.
class _EdgePainter extends CustomPainter {
  _EdgePainter(this.nodes, {required this.color});

  final List<_Node> nodes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    void arrow(Rect from, Rect to) {
      final forward = from.center.dx < to.center.dx;
      final start = Offset(
        forward ? from.right + 2 : from.left - 2,
        from.center.dy,
      );
      final end = Offset(forward ? to.left - 2 : to.right + 2, to.center.dy);
      final d = end - start;
      if (d.distance < 1) return;
      canvas.drawLine(start, end, paint);
      final unit = d / d.distance;
      final normal = Offset(-unit.dy, unit.dx);
      canvas.drawLine(end, end - unit * 7 + normal * 4, paint);
      canvas.drawLine(end, end - unit * 7 - normal * 4, paint);
    }

    final center = nodes.firstWhere((n) => n.side == _Side.center).rect;
    for (final n in nodes) {
      switch (n.side) {
        case _Side.importer:
          arrow(n.rect, center);
        case _Side.imported:
          arrow(center, n.rect);
        case _Side.center:
          break;
      }
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) => true;
}
