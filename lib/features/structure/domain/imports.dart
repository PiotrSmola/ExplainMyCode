/// Heuristic import detection. It reads text only and never runs code.
library;

import '../../source/domain/language.dart';

enum ImportKind { import, export, part, include, require, use }

enum ImportResolution {
  /// A file of the same repository version.
  internal,

  /// A package, SDK library or system header.
  external,

  /// Looks local, but no such file exists in the stored tree.
  unresolved,
}

class ImportEdge {
  const ImportEdge({
    required this.source,
    required this.spec,
    required this.kind,
    required this.line,
    required this.resolution,
    this.target,
  });

  final String source;

  /// Text written in the file, e.g. `package:foo/bar.dart` or `./utils`.
  final String spec;

  /// Path in the repository for internal edges.
  final String? target;
  final ImportKind kind;

  /// 1-based line number.
  final int line;
  final ImportResolution resolution;
}

/// What is known about the repository when resolving imports.
class ImportContext {
  const ImportContext({required this.files, this.dartPackage});

  /// All file paths of the stored version.
  final Set<String> files;

  /// Name from pubspec.yaml, used for `package:` imports of the project.
  final String? dartPackage;
}

/// Languages whose imports are recognised.
bool supportsImports(Language language) => _parsers.containsKey(language.id);

List<ImportEdge> findImports(
  String path,
  List<String> lines,
  Language language,
  ImportContext context,
) {
  final parser = _parsers[language.id];
  if (parser == null) return const [];
  final edges = <ImportEdge>[];
  final seen = <String>{};
  var inBlockComment = false;
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    if (language.family == SyntaxFamily.braces) {
      // Skip /* ... */ blocks so commented-out imports are ignored.
      if (inBlockComment) {
        final end = line.indexOf('*/');
        if (end < 0) continue;
        line = line.substring(end + 2);
        inBlockComment = false;
      }
      final start = line.indexOf('/*');
      if (start >= 0 && !line.contains('*/', start)) {
        inBlockComment = true;
        line = line.substring(0, start);
      }
    }
    for (final (kind, spec) in parser(line.trim())) {
      if (spec.isEmpty || !seen.add('${kind.name}|$spec')) continue;
      final (resolution, target) = _resolve(language.id, path, spec, context);
      edges.add(
        ImportEdge(
          source: path,
          spec: spec,
          kind: kind,
          line: i + 1,
          resolution: resolution,
          target: target,
        ),
      );
    }
  }
  return edges;
}

typedef _Parser = Iterable<(ImportKind, String)> Function(String line);

Iterable<(ImportKind, String)> _dart(String line) sync* {
  final m = RegExp(r'''^(import|export|part)\s+['"]([^'"]+)['"]''')
      .firstMatch(line);
  if (m == null) return;
  final kind = switch (m[1]) {
    'export' => ImportKind.export,
    'part' => ImportKind.part,
    _ => ImportKind.import,
  };
  yield (kind, m[2]!);
}

Iterable<(ImportKind, String)> _js(String line) sync* {
  if (line.startsWith('//')) return;
  final from = RegExp(r'''^(import|export)\b.*?\bfrom\s+['"]([^'"]+)['"]''')
      .firstMatch(line);
  if (from != null) {
    yield (
      from[1] == 'export' ? ImportKind.export : ImportKind.import,
      from[2]!,
    );
    return;
  }
  final bare = RegExp(r'''^import\s+['"]([^'"]+)['"]''').firstMatch(line);
  if (bare != null) {
    yield (ImportKind.import, bare[1]!);
    return;
  }
  for (final m in RegExp(
    r'''\b(require|import)\s*\(\s*['"]([^'"]+)['"]\s*\)''',
  ).allMatches(line)) {
    yield (m[1] == 'require' ? ImportKind.require : ImportKind.import, m[2]!);
  }
}

Iterable<(ImportKind, String)> _python(String line) sync* {
  final from = RegExp(r'^from\s+(\.*[\w.]*)\s+import\s+(.+)$').firstMatch(line);
  if (from != null) {
    final module = from[1]!;
    if (RegExp(r'^\.+$').hasMatch(module)) {
      // `from . import a, b` names sibling modules.
      for (final name in from[2]!.replaceAll(RegExp(r'[()]'), '').split(',')) {
        final n = name.trim().split(RegExp(r'\s+')).first;
        if (RegExp(r'^\w+$').hasMatch(n)) {
          yield (ImportKind.import, '$module$n');
        }
      }
    } else {
      yield (ImportKind.import, module);
    }
    return;
  }
  final plain = RegExp(r'^import\s+(.+)$').firstMatch(line);
  if (plain == null) return;
  for (final part in plain[1]!.split(',')) {
    final name = part.trim().split(RegExp(r'\s+')).first;
    if (RegExp(r'^[\w.]+$').hasMatch(name)) yield (ImportKind.import, name);
  }
}

Iterable<(ImportKind, String)> _cFamily(String line) sync* {
  final m = RegExp(r'^#\s*include\s*([<"])([^>"]+)[>"]').firstMatch(line);
  if (m == null) return;
  // System headers are marked with a leading '<'.
  yield (ImportKind.include, m[1] == '<' ? '<${m[2]}>' : m[2]!);
}

Iterable<(ImportKind, String)> _go(String line) sync* {
  final single = RegExp(r'^import\s+(?:\w+\s+)?"([^"]+)"').firstMatch(line);
  if (single != null) {
    yield (ImportKind.import, single[1]!);
    return;
  }
  // Lines inside an import ( ... ) block.
  final inner = RegExp(r'^(?:[\w.]+\s+)?"([\w./-]+)"$').firstMatch(line);
  if (inner != null) yield (ImportKind.import, inner[1]!);
}

Iterable<(ImportKind, String)> _jvm(String line) sync* {
  final m = RegExp(r'^import\s+(?:static\s+)?([\w.]+(?:\.\*)?)\s*;?')
      .firstMatch(line);
  if (m != null) yield (ImportKind.import, m[1]!);
}

Iterable<(ImportKind, String)> _rust(String line) sync* {
  final use = RegExp(r'^(?:pub\s+)?use\s+([\w:]+)').firstMatch(line);
  if (use != null) {
    yield (ImportKind.use, use[1]!);
    return;
  }
  final mod = RegExp(r'^(?:pub\s+)?mod\s+(\w+)\s*;').firstMatch(line);
  if (mod != null) yield (ImportKind.part, mod[1]!);
}

Iterable<(ImportKind, String)> _csharp(String line) sync* {
  final m = RegExp(r'^using\s+(?:static\s+)?([\w.]+)\s*;').firstMatch(line);
  if (m != null) yield (ImportKind.use, m[1]!);
}

Iterable<(ImportKind, String)> _php(String line) sync* {
  final req = RegExp(
    r'''^(?:require|include)(?:_once)?\s*\(?\s*(?:__DIR__\s*\.\s*)?['"]([^'"]+)['"]''',
  ).firstMatch(line);
  if (req != null) {
    yield (ImportKind.require, req[1]!.replaceFirst(RegExp(r'^/'), './'));
    return;
  }
  final use = RegExp(r'^use\s+([\w\\]+)').firstMatch(line);
  if (use != null) yield (ImportKind.use, use[1]!);
}

Iterable<(ImportKind, String)> _ruby(String line) sync* {
  final m = RegExp(r'''^(require_relative|require)\s*\(?\s*['"]([^'"]+)['"]''')
      .firstMatch(line);
  if (m == null) return;
  yield (ImportKind.require, m[1] == 'require_relative' ? './${m[2]}' : m[2]!);
}

Iterable<(ImportKind, String)> _markdown(String line) sync* {
  for (final m in RegExp(r'\]\(([^)\s]+)\)').allMatches(line)) {
    final link = m[1]!;
    if (link.contains('://') ||
        link.startsWith('#') ||
        link.startsWith('mailto:')) {
      continue;
    }
    yield (ImportKind.include, link.split('#').first);
  }
}

final Map<String, _Parser> _parsers = {
  'dart': _dart,
  'javascript': _js,
  'typescript': _js,
  'python': _python,
  'c': _cFamily,
  'cpp': _cFamily,
  'go': _go,
  'java': _jvm,
  'kotlin': _jvm,
  'scala': _jvm,
  'groovy': _jvm,
  'rust': _rust,
  'csharp': _csharp,
  'php': _php,
  'ruby': _ruby,
  'markdown': _markdown,
};

// Resolution

String _dir(String path) {
  final i = path.lastIndexOf('/');
  return i < 0 ? '' : path.substring(0, i);
}

/// Joins [relative] to [base] and removes `.` and `..`. Returns null when the
/// path would leave the repository.
String? joinPath(String base, String relative) {
  final parts = <String>[
    if (base.isNotEmpty) ...base.split('/'),
    ...relative.split('/'),
  ];
  final out = <String>[];
  for (final p in parts) {
    if (p.isEmpty || p == '.') continue;
    if (p == '..') {
      if (out.isEmpty) return null;
      out.removeLast();
    } else {
      out.add(p);
    }
  }
  return out.join('/');
}

(ImportResolution, String?) _firstExisting(
  Iterable<String?> candidates,
  ImportContext c,
) {
  for (final p in candidates) {
    if (p != null && c.files.contains(p)) return (ImportResolution.internal, p);
  }
  return (ImportResolution.unresolved, null);
}

const _external = (ImportResolution.external, null);

(ImportResolution, String?) _resolve(
  String language,
  String source,
  String spec,
  ImportContext c,
) {
  final dir = _dir(source);
  switch (language) {
    case 'dart':
      if (spec.startsWith('dart:')) return _external;
      if (spec.startsWith('package:')) {
        final rest = spec.substring('package:'.length);
        final slash = rest.indexOf('/');
        if (slash < 0) return _external;
        final package = rest.substring(0, slash);
        if (package != c.dartPackage) return _external;
        // Packages in a monorepo keep lib/ next to their pubspec.
        final inLib = 'lib/${rest.substring(slash + 1)}';
        final root = source.contains('/lib/')
            ? source.substring(0, source.indexOf('/lib/') + 1)
            : '';
        return _firstExisting(['$root$inLib', inLib], c);
      }
      return _firstExisting([joinPath(dir, spec)], c);
    case 'javascript' || 'typescript':
      if (!spec.startsWith('.') && !spec.startsWith('/')) return _external;
      final base = joinPath(spec.startsWith('/') ? '' : dir, spec);
      if (base == null) return (ImportResolution.unresolved, null);
      const exts = ['.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs', '.json'];
      return _firstExisting([
        base,
        for (final e in exts) '$base$e',
        for (final e in exts) '$base/index$e',
        if (base.endsWith('.js')) '${base.substring(0, base.length - 3)}.ts',
      ], c);
    case 'python':
      final dots = RegExp(r'^\.*').firstMatch(spec)![0]!.length;
      final module = spec.substring(dots).replaceAll('.', '/');
      if (dots > 0) {
        var base = dir;
        for (var i = 1; i < dots; i++) {
          base = _dir(base);
        }
        final p = module.isEmpty ? base : joinPath(base, module);
        if (p == null) return (ImportResolution.unresolved, null);
        return _firstExisting(['$p.py', '$p/__init__.py'], c);
      }
      final found = _firstExisting([
        for (final root in ['', 'src/', '$dir/'])
          for (final suffix in ['.py', '/__init__.py'])
            '${root == '/' ? '' : root}$module$suffix',
      ], c);
      return found.$1 == ImportResolution.internal ? found : _external;
    case 'c' || 'cpp':
      if (spec.startsWith('<')) return _external;
      final found = _firstExisting([
        joinPath(dir, spec),
        spec,
        'include/$spec',
        'src/$spec',
      ], c);
      return found;
    case 'ruby':
      if (!spec.startsWith('./')) return _external;
      final p = joinPath(dir, spec.substring(2));
      return _firstExisting([p, if (p != null) '$p.rb'], c);
    case 'php':
      if (!spec.startsWith('.')) return _external;
      return _firstExisting([joinPath(dir, spec)], c);
    case 'rust':
      if (!spec.startsWith('crate::') && !spec.startsWith('self::')) {
        // `mod name;` declares a file next to the current one.
        if (!spec.contains('::')) {
          return _firstExisting([
            joinPath(dir, '$spec.rs'),
            joinPath(dir, '$spec/mod.rs'),
          ], c);
        }
        return _external;
      }
      return (ImportResolution.unresolved, null);
    case 'markdown':
      final p = joinPath(spec.startsWith('/') ? '' : dir, spec);
      return _firstExisting([p], c);
    default:
      // Package-based languages (Go, JVM, C#) need a build system to map
      // packages to files, so they are shown without a target.
      return _external;
  }
}

/// `name:` from pubspec.yaml.
String? dartPackageName(String pubspec) {
  for (final line in pubspec.split('\n')) {
    final m = RegExp(r'^name:\s*([a-z_][a-z0-9_]*)\s*$').firstMatch(line);
    if (m != null) return m[1];
  }
  return null;
}
