import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/cancel.dart';
import '../../../core/net/http_transport.dart';
import '../data/github_rest_source.dart';
import '../data/repo_source.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';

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
