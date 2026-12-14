import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cancel.dart';
import '../../../core/db/database.dart';
import '../../../core/net/http_transport.dart';
import '../../../core/providers.dart';
import '../data/github_rest_source.dart';
import '../data/library_repository.dart';
import '../data/repo_source.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';
import '../../interview/application/providers.dart';
import '../../settings/settings.dart';
import '../../study/application/providers.dart';
import 'project_importer.dart';

/// The only gateway to the network. Tests override it with a fake.
final repoSourceProvider = Provider<RepoSource>((ref) {
  final source = GitHubRestSource(IoHttpTransport());
  ref.onDispose(source.close);
  return source;
});

/// Metadata of one repository. Leaving the screen cancels the request.
final repoMetadataProvider = FutureProvider.autoDispose
    .family<RepoMetadata, RepoRef>((ref, repo) async {
      final cancel = CancelToken();
      ref.onDispose(cancel.cancel);
      final metadata = await ref
          .watch(repoSourceProvider)
          .metadata(repo, cancel: cancel);
      if (metadata.isPrivate) {
        throw const RepoSourceException(RepoErrorKind.notPublic);
      }
      return metadata;
    });

final libraryProvider = Provider<LibraryRepository>(
  (ref) => LibraryRepository(
    ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    deleteRecordings: ref.watch(recordingStoreProvider).deleteFiles,
  ),
);

/// Generates cards after files are stored.
final afterImportProvider = Provider<AfterImport?>(
  (ref) => (repoId, commitSha) async {
    await ref.read(cardRepositoryProvider).syncProject(repoId);
    final limit = ref.read(settingsProvider).cacheLimitBytes;
    final keep = await ref.read(sessionRepositoryProvider).activeBlobs();
    await ref.read(libraryProvider).enforceCacheLimit(limit, keepBlobs: keep);
  },
);

final importerProvider = Provider<ProjectImporter>(
  (ref) => ProjectImporter(
    ref.watch(repoSourceProvider),
    ref.watch(libraryProvider),
    afterImport: ref.watch(afterImportProvider),
  ),
);

final projectsProvider = StreamProvider<List<ProjectSummary>>(
  (ref) => ref.watch(libraryProvider).watchProjects(),
);

final projectProvider = StreamProvider.family<Repository?, int>(
  (ref, repoId) => ref.watch(libraryProvider).watchRepository(repoId),
);

final studyFilesProvider = StreamProvider.family<List<StudyFileView>, int>(
  (ref, repoId) => ref.watch(libraryProvider).watchStudyFiles(repoId),
);

RepoMetadata metadataFromRow(Repository row) => RepoMetadata(
  id: row.repoId,
  owner: row.owner,
  name: row.name,
  defaultBranch: row.defaultBranch,
  description: row.description,
  licenseSpdx: row.licenseSpdx,
  licenseName: row.licenseName,
  language: row.language,
  archived: row.archived,
  fork: row.fork,
);
