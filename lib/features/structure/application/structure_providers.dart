import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/background.dart';
import '../../../core/cancel.dart';
import '../../../core/db/database.dart';
import '../../../core/providers.dart';
import '../../projects/application/providers.dart';
import '../../projects/data/library_repository.dart';
import '../../projects/domain/repo_ref.dart';
import '../../source/domain/language.dart';
import '../../source/domain/source_text.dart';
import '../domain/folder_map.dart';
import '../domain/imports.dart';

/// The stored version of a project as a folder tree.
class ProjectTree {
  const ProjectTree({
    required this.repo,
    required this.root,
    required this.blobs,
    required this.available,
    required this.studied,
    required this.complete,
  });

  final Repository repo;
  final FolderNode root;

  /// Path → blob sha of every regular file.
  final Map<String, String> blobs;

  /// Paths whose text is stored on the device.
  final Set<String> available;

  /// Paths added to study.
  final Set<String> studied;

  /// False when only a part of the tree was listed.
  final bool complete;
}

/// Folder tree and blob shas of one stored version. They depend only on the
/// commit, so they are built once for each version and kept while study
/// files and stored texts change.
class VersionTree {
  const VersionTree({
    required this.root,
    required this.blobs,
    required this.complete,
  });

  final FolderNode root;
  final Map<String, String> blobs;
  final bool complete;
}

/// Versions with more files than this are mapped away from the UI isolate.
const backgroundTreeFiles = 5000;

final versionTreeProvider = FutureProvider.autoDispose
    .family<VersionTree, (int, String)>((ref, key) async {
      final (repoId, commit) = key;
      final library = ref.watch(libraryProvider);
      final runner = ref.watch(backgroundRunnerProvider);
      final entries = await library.entries(repoId, commit);
      final snapshot = await library.snapshot(repoId, commit);
      final regular = entries.where((e) => e.type == 'blob').toList();
      final job = _TreeJob(
        paths: [for (final e in regular) e.path],
        sizes: [for (final e in regular) e.size],
        blobShas: [for (final e in regular) e.blobSha],
      );
      final (root, blobs) = await runSized(
        runner,
        job.run,
        size: regular.length,
        threshold: backgroundTreeFiles,
      );
      return VersionTree(
        root: root,
        blobs: blobs,
        complete: snapshot?.completeScope ?? false,
      );
    });

/// Plain data of one version, safe to send to another isolate.
class _TreeJob {
  const _TreeJob({
    required this.paths,
    required this.sizes,
    required this.blobShas,
  });

  final List<String> paths;
  final List<int?> sizes;
  final List<String> blobShas;

  (FolderNode, Map<String, String>) run() => (
    buildFolderMap([
      for (var i = 0; i < paths.length; i++)
        FolderFile(path: paths[i], size: sizes[i]),
    ]),
    {for (var i = 0; i < paths.length; i++) paths[i]: blobShas[i]},
  );
}

final projectTreeProvider = FutureProvider.autoDispose
    .family<ProjectTree?, int>((ref, repoId) async {
      // Providers are watched before the first await where possible: one
      // watched only after an await is released at the next rebuild, and the
      // version tree would be built again on every change of study files.
      final files = ref.watch(studyFilesProvider(repoId).future);
      final project = ref.watch(projectProvider(repoId));
      final repo = project.hasValue
          ? project.value
          : await ref.watch(projectProvider(repoId).future);
      final commit = repo?.activeCommit;
      if (repo == null || commit == null) return null;
      final version = ref.watch(versionTreeProvider((repoId, commit)).future);
      final studied = await files;
      final tree = await version;
      return ProjectTree(
        repo: repo,
        root: tree.root,
        blobs: tree.blobs,
        available: {
          for (final f in studied)
            if (f.available) f.path,
        },
        studied: {for (final f in studied) f.path},
        complete: tree.complete,
      );
    });

/// Imports of one file and the stored files that import it.
class ImportGraph {
  const ImportGraph({
    required this.path,
    required this.supported,
    required this.outgoing,
    required this.incoming,
    required this.cycles,
    required this.scannedFiles,
    this.truncated = false,
  });

  final String path;

  /// Whether imports of this language are recognised at all.
  final bool supported;
  final List<ImportEdge> outgoing;

  /// Edges from other stored files to [path].
  final List<ImportEdge> incoming;

  /// Targets that also import [path] back.
  final Set<String> cycles;

  /// How many stored files were searched for incoming edges.
  final int scannedFiles;

  /// True when the node limit cut the lists.
  final bool truncated;
}

const maxGraphNeighbours = 30;

final importGraphProvider = FutureProvider.autoDispose
    .family<ImportGraph?, (int, String)>((ref, key) async {
      final (repoId, path) = key;
      final library = ref.watch(libraryProvider);
      final tree = await ref.watch(projectTreeProvider(repoId).future);
      if (tree == null) return null;
      final text = await _text(library, tree, path);
      if (text == null) return null;
      final files = await ref.watch(studyFilesProvider(repoId).future);
      Language languageOf(String p) {
        final override = files
            .where((f) => f.path == p)
            .map((f) => f.languageOverride)
            .firstOrNull;
        return override != null ? languageById(override) : detectLanguage(p);
      }

      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      final context = ImportContext(
        files: tree.blobs.keys.toSet(),
        dartPackage: await _dartPackage(ref, library, tree, path, cancel),
      );
      final language = languageOf(path);
      final outgoing = findImports(path, splitLines(text), language, context);

      final incoming = <ImportEdge>[];
      final importsBack = <String>{};
      var scanned = 0;
      for (final other in tree.available) {
        if (other == path) continue;
        final otherText = await _text(library, tree, other);
        if (otherText == null) continue;
        scanned++;
        final edges = findImports(
          other,
          splitLines(otherText),
          languageOf(other),
          context,
        ).where((e) => e.target == path).toList();
        if (edges.isEmpty) continue;
        incoming.add(edges.first);
        importsBack.add(other);
      }
      final cycles = {
        for (final e in outgoing)
          if (e.target != null && importsBack.contains(e.target)) e.target!,
      };
      final truncated =
          outgoing.length > maxGraphNeighbours ||
          incoming.length > maxGraphNeighbours;
      incoming.sort((a, b) => a.source.compareTo(b.source));
      return ImportGraph(
        path: path,
        supported: supportsImports(language),
        outgoing: outgoing.take(maxGraphNeighbours).toList(),
        incoming: incoming.take(maxGraphNeighbours).toList(),
        cycles: cycles,
        scannedFiles: scanned,
        truncated: truncated,
      );
    });

Future<String?> _text(
  LibraryRepository library,
  ProjectTree tree,
  String path,
) async {
  final blob = tree.blobs[path];
  if (blob == null) return null;
  return library.sourceText(tree.repo.repoId, blob);
}

/// Package name for `package:` imports: from a stored pubspec.yaml next to
/// the lib/ folder of [path], otherwise downloaded once (a few hundred bytes)
/// and kept as a source without adding it to study.
Future<String?> _dartPackage(
  Ref ref,
  LibraryRepository library,
  ProjectTree tree,
  String path,
  CancelToken cancel,
) async {
  if (!path.endsWith('.dart')) return null;
  final root = path.contains('/lib/')
      ? path.substring(0, path.indexOf('/lib/') + 1)
      : '';
  final pubspec = '${root}pubspec.yaml';
  final blob = tree.blobs[pubspec];
  if (blob == null) return null;
  var text = await library.sourceText(tree.repo.repoId, blob);
  if (text == null && !tree.repo.builtIn) {
    try {
      final bytes = await ref
          .read(repoSourceProvider)
          .blob(RepoRef(tree.repo.owner, tree.repo.name), blob, cancel: cancel);
      if (decodeSource(bytes) case DecodedText(text: final decoded)) {
        text = decoded;
        await library.cacheSource(tree.repo.repoId, blob, decoded);
      }
    } on Object {
      // Offline or limited: package imports stay external.
    }
  }
  return text == null ? null : dartPackageName(text);
}
