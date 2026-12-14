/// Identifies a public repository on github.com and parses links to it.
library;

/// Owner and name of a repository. Comparison ignores letter case, because
/// GitHub resolves names case-insensitively.
class RepoRef {
  const RepoRef(this.owner, this.repo);

  final String owner;
  final String repo;

  String get fullName => '$owner/$repo';

  String get webUrl => 'https://github.com/${_seg(owner)}/${_seg(repo)}';

  /// Path for the REST API built from separately encoded segments.
  String apiPath([List<String> extra = const []]) =>
      '/${['repos', owner, repo, ...extra].map(_seg).join('/')}';

  /// Link to an exact version of a file, optionally to a line range.
  String blobUrl(
    String commitSha,
    String path, {
    int? startLine,
    int? endLine,
  }) {
    final encodedPath = path.split('/').map(_seg).join('/');
    final buffer = StringBuffer('$webUrl/blob/${_seg(commitSha)}/$encodedPath');
    if (startLine != null) {
      buffer.write('#L$startLine');
      if (endLine != null && endLine != startLine) buffer.write('-L$endLine');
    }
    return buffer.toString();
  }

  String get _key => '${owner.toLowerCase()}/${repo.toLowerCase()}';

  @override
  bool operator ==(Object other) => other is RepoRef && other._key == _key;

  @override
  int get hashCode => _key.hashCode;

  @override
  String toString() => fullName;
}

String _seg(String value) => Uri.encodeComponent(value);

enum RepoLinkProblem {
  empty,
  notGitHub,
  credentials,
  port,
  profile,
  notRepository,
  invalid,
}

sealed class RepoLinkResult {
  const RepoLinkResult();
}

class RepoLinkAccepted extends RepoLinkResult {
  const RepoLinkAccepted(
    this.ref, {
    this.pointedInside = false,
    this.linkedBlob,
  });

  final RepoRef ref;

  /// The link pointed to a branch, file or another subpage. The app opens the
  /// repository root on the default branch instead of guessing branch names.
  final bool pointedInside;

  /// For a link to a file (`.../blob/<branch>/<path>`): `<branch>/<path>`,
  /// decoded. Branch names may contain slashes, so [linkedFilePath] tells the
  /// branch and the path apart once the default branch is known.
  final String? linkedBlob;
}

/// The path of the file a link pointed to, when the link named
/// [defaultBranch]. Null for other branches, tags and commits: the app shows
/// only the latest commit of the default branch.
String? linkedFilePath(String? linkedBlob, String defaultBranch) {
  final prefix = '$defaultBranch/';
  if (linkedBlob == null || !linkedBlob.startsWith(prefix)) return null;
  final path = linkedBlob.substring(prefix.length);
  return path.isEmpty ? null : path;
}

class RepoLinkRejected extends RepoLinkResult {
  const RepoLinkRejected(this.problem);

  final RepoLinkProblem problem;
}

/// First path segments that belong to GitHub itself rather than to an owner.
const _reservedOwners = {
  'about',
  'apps',
  'codespaces',
  'collections',
  'contact',
  'customer-stories',
  'dashboard',
  'enterprise',
  'enterprises',
  'events',
  'explore',
  'features',
  'gist',
  'issues',
  'login',
  'logout',
  'marketplace',
  'new',
  'notifications',
  'organizations',
  'orgs',
  'pricing',
  'pulls',
  'search',
  'security',
  'settings',
  'signup',
  'site',
  'sponsors',
  'topics',
  'trending',
  'users',
};

final _ownerPattern = RegExp(r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,38})$');
final _repoPattern = RegExp(r'^[A-Za-z0-9._-]{1,100}$');
final _controlChars = RegExp(r'[\u0000-\u001f\u007f-\u009f]');

/// `.` or `..` path segments, which [Uri] would silently resolve.
final _dotSegment = RegExp(r'/\.{1,2}(?:[/?#]|$)');

/// The written host part of [link]: from `//` to the first `/`, `?` or `#`.
/// Checked as typed, because [Uri] drops an empty user name before `@` and
/// reads a backslash as the start of the path. An `@` in the path, query or
/// fragment is fine: tags, scoped packages and searches use it.
String _authority(String link) {
  final start = link.indexOf('//');
  if (start < 0) return '';
  final rest = link.substring(start + 2);
  final end = rest.indexOf(RegExp('[/?#]'));
  return end < 0 ? rest : rest.substring(0, end);
}

RepoLinkResult parseRepoLink(String input) {
  final text = input.trim();
  if (text.isEmpty) return const RepoLinkRejected(RepoLinkProblem.empty);
  if (_controlChars.hasMatch(text) ||
      _dotSegment.hasMatch(
        text.replaceAll(RegExp('%2e', caseSensitive: false), '.'),
      )) {
    return const RepoLinkRejected(RepoLinkProblem.invalid);
  }

  final lower = text.toLowerCase();
  final withScheme =
      lower.startsWith('github.com/') || lower.startsWith('www.github.com/')
      ? 'https://$text'
      : text;

  final Uri uri;
  try {
    uri = Uri.parse(withScheme);
  } on FormatException {
    return const RepoLinkRejected(RepoLinkProblem.invalid);
  }

  if (uri.scheme != 'https' && uri.scheme != 'http') {
    return const RepoLinkRejected(RepoLinkProblem.notGitHub);
  }
  final host = uri.host.toLowerCase();
  if (host != 'github.com' && host != 'www.github.com') {
    return const RepoLinkRejected(RepoLinkProblem.notGitHub);
  }
  if (uri.userInfo.isNotEmpty || _authority(withScheme).contains('@')) {
    return const RepoLinkRejected(RepoLinkProblem.credentials);
  }
  if (uri.hasPort && uri.port != (uri.scheme == 'https' ? 443 : 80)) {
    return const RepoLinkRejected(RepoLinkProblem.port);
  }

  final List<String> segments;
  try {
    segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  } on ArgumentError {
    return const RepoLinkRejected(RepoLinkProblem.invalid);
  }
  for (final s in segments) {
    if (s.contains('/') || s.contains('\\') || _controlChars.hasMatch(s)) {
      return const RepoLinkRejected(RepoLinkProblem.invalid);
    }
  }
  if (segments.length < 2) {
    if (segments.isNotEmpty &&
        _reservedOwners.contains(segments.first.toLowerCase())) {
      return const RepoLinkRejected(RepoLinkProblem.notRepository);
    }
    return const RepoLinkRejected(RepoLinkProblem.profile);
  }

  final owner = segments[0];
  var repo = segments[1];
  if (_reservedOwners.contains(owner.toLowerCase())) {
    return const RepoLinkRejected(RepoLinkProblem.notRepository);
  }
  if (repo.toLowerCase().endsWith('.git')) {
    repo = repo.substring(0, repo.length - 4);
  }
  if (!_ownerPattern.hasMatch(owner) ||
      !_repoPattern.hasMatch(repo) ||
      repo == '.' ||
      repo == '..') {
    return const RepoLinkRejected(RepoLinkProblem.invalid);
  }
  return RepoLinkAccepted(
    RepoRef(owner, repo),
    pointedInside: segments.length > 2,
    linkedBlob: segments.length > 4 && segments[2] == 'blob'
        ? segments.skip(3).join('/')
        : null,
  );
}
