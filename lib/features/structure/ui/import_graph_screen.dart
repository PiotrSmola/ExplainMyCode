import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/layout/readable_width.dart';
import '../../../l10n/strings.dart';
import '../../projects/ui/project_screen.dart';
import '../application/structure_providers.dart';
import '../domain/imports.dart';

/// One file with the files it imports and the stored files that import it.
class ImportGraphScreen extends ConsumerWidget {
  const ImportGraphScreen({
    super.key,
    required this.repoId,
    required this.path,
  });

  final int repoId;
  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Strings.of(context)!;
    final graph = ref.watch(importGraphProvider((repoId, path)));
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
              left: [for (final e in graph.incoming) e.source],
              right: [for (final e in internal) e.target!],
              cycles: graph.cycles,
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

/// Simple picture: importers on the left, the file in the middle, imported
/// files on the right. The lists below carry the same information for
/// screen readers, so the picture is excluded from semantics.
class _Diagram extends StatelessWidget {
  const _Diagram({
    required this.center,
    required this.left,
    required this.right,
    required this.cycles,
  });

  final String center;
  final List<String> left;
  final List<String> right;
  final Set<String> cycles;

  static const _slots = 7;
  static const _slot = 36.0;
  static const _gap = 40.0;

  /// Visible labels; the last slot shows "+n" when there are more.
  static List<String> _fit(List<String> items) => items.length <= _slots
      ? items
      : [...items.take(_slots - 1), '+${items.length - _slots + 1}'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l = _fit(left);
    final r = _fit(right);
    final rows = math.max(1, math.max(l.length, r.length));
    return ExcludeSemantics(
      child: SizedBox(
        height: rows * _slot + 8,
        child: CustomPaint(
          painter: _EdgePainter(
            left: l.length,
            right: r.length,
            slot: _slot,
            gap: _gap,
            color: theme.colorScheme.outline,
          ),
          child: Row(
            children: [
              Expanded(
                child: _column(context, l, AlignmentDirectional.centerEnd),
              ),
              const SizedBox(width: _gap),
              Expanded(
                child: Center(child: _node(context, center, primary: true)),
              ),
              const SizedBox(width: _gap),
              Expanded(
                child: _column(context, r, AlignmentDirectional.centerStart),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _column(
    BuildContext context,
    List<String> items,
    AlignmentDirectional align,
  ) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (final p in items)
        SizedBox(
          height: _slot,
          child: Align(
            alignment: align,
            child: _node(context, p, cycle: cycles.contains(p)),
          ),
        ),
    ],
  );

  Widget _node(
    BuildContext context,
    String path, {
    bool primary = false,
    bool cycle = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: primary ? scheme.primaryContainer : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
        border: cycle ? Border.all(color: scheme.error, width: 2) : null,
      ),
      child: Text(
        path.split('/').last,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelMedium,
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  _EdgePainter({
    required this.left,
    required this.right,
    required this.slot,
    required this.gap,
    required this.color,
  });

  final int left;
  final int right;
  final double slot;
  final double gap;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;
    final column = (size.width - 2 * gap) / 3;
    final mid = size.height / 2;
    double y(int i, int count) => mid + (i - (count - 1) / 2) * slot;
    void arrow(Offset from, Offset to) {
      canvas.drawLine(from, to, paint);
      final d = to - from;
      final unit = d / d.distance;
      final normal = Offset(-unit.dy, unit.dx);
      canvas.drawLine(to, to - unit * 7 + normal * 4, paint);
      canvas.drawLine(to, to - unit * 7 - normal * 4, paint);
    }

    // Importer → file.
    for (var i = 0; i < left; i++) {
      arrow(Offset(column + 2, y(i, left)), Offset(column + gap - 2, mid));
    }
    // File → imported file.
    for (var i = 0; i < right; i++) {
      arrow(
        Offset(2 * column + gap + 2, mid),
        Offset(2 * column + 2 * gap - 2, y(i, right)),
      );
    }
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.left != left || old.right != right || old.color != color;
}
