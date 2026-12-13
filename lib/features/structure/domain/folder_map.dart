import '../../source/domain/language.dart';

class FolderFile {
  const FolderFile({required this.path, this.size});

  final String path;
  final int? size;

  String get name => path.substring(path.lastIndexOf('/') + 1);
}

/// One directory of the stored tree with totals of everything below it.
class FolderNode {
  FolderNode(this.path);

  final String path;
  final dirs = <String, FolderNode>{};
  final files = <FolderFile>[];
  int fileCount = 0;
  int bytes = 0;
  final languages = <String, int>{};

  String get name =>
      path.isEmpty ? '' : path.substring(path.lastIndexOf('/') + 1);

  List<FolderNode> get sortedDirs =>
      dirs.values.toList()..sort((a, b) => a.name.compareTo(b.name));

  List<FolderFile> get sortedFiles =>
      [...files]..sort((a, b) => a.name.compareTo(b.name));

  /// Most common code or documentation languages below this folder.
  List<String> topLanguages([int count = 3]) {
    final list = languages.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in list.take(count)) e.key];
  }

  FolderNode? find(String dirPath) {
    if (dirPath.isEmpty) return this;
    var node = this;
    for (final part in dirPath.split('/')) {
      final next = node.dirs[part];
      if (next == null) return null;
      node = next;
    }
    return node;
  }
}

FolderNode buildFolderMap(Iterable<FolderFile> files) {
  final root = FolderNode('');
  for (final f in files) {
    final parts = f.path.split('/');
    final language = detectLanguage(f.path);
    final counted =
        language.category == FileCategory.code ||
        language.category == FileCategory.docs;
    var node = root;
    void add(FolderNode n) {
      n.fileCount++;
      n.bytes += f.size ?? 0;
      if (counted) {
        n.languages[language.label] = (n.languages[language.label] ?? 0) + 1;
      }
    }

    add(node);
    for (var i = 0; i < parts.length - 1; i++) {
      final path = parts.take(i + 1).join('/');
      node = node.dirs.putIfAbsent(parts[i], () => FolderNode(path));
      add(node);
    }
    node.files.add(f);
  }
  return root;
}
