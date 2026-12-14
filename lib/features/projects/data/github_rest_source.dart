import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import '../../../core/cancel.dart';
import '../../../core/net/http_transport.dart';
import '../domain/repo_models.dart';
import '../domain/repo_ref.dart';
import 'repo_source.dart';

/// Size limits of the anonymous client. Starting values, to be tuned after
/// profiling on a device.
class GitHubLimits {
  const GitHubLimits({
    this.metadataBytes = 1024 * 1024,
    this.treeBytes = 8 * 1024 * 1024,
    this.treeEntries = 100000,
    this.blobBytes = 256 * 1024,
    this.commitBytes = 4 * 1024 * 1024,
    this.maxRedirects = 3,
  });

  final int metadataBytes;
  final int treeBytes;
  final int treeEntries;

  /// Decoded size of a single source file.
  final int blobBytes;
  final int commitBytes;
  final int maxRedirects;
}

const apiHost = 'api.github.com';
const apiVersion = '2022-11-28';
const userAgent =
    'ExplainMyCode-Android (+https://github.com/PiotrSmola/ExplainMyCode)';

/// Anonymous, read-only client of the public GitHub REST API. Requests go
/// only to [apiHost] over HTTPS and never carry credentials or cookies.
class GitHubRestSource implements RepoSource {
  GitHubRestSource(
    this._transport, {
    this.limits = const GitHubLimits(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final HttpTransport _transport;
  final GitHubLimits limits;
  final DateTime Function() _now;

  final _inFlight = <String, _SharedRequest>{};
  final _etags = <String, (String, TransportResponse)>{};
  final _blobs = <String, Uint8List>{};
  RateLimitStatus? _rateLimit;

  /// Number of HTTP requests sent, for the in-app counter.
  int requestCount = 0;

  @override
  RateLimitStatus? get rateLimit => _rateLimit;

  @override
  Future<RepoMetadata> metadata(RepoRef ref, {CancelToken? cancel}) async {
    final json = await _getJson(
      ref.apiPath(),
      maxBytes: limits.metadataBytes,
      cancel: cancel,
      conditional: true,
    );
    return _parseMetadata(json);
  }

  @override
  Future<RepoHead?> head(
    RepoRef ref, {
    String? branch,
    CancelToken? cancel,
  }) async {
    final Object? json;
    try {
      json = await _getJson(
        ref.apiPath(['commits']),
        query: {'per_page': '1', 'sha': ?branch},
        maxBytes: limits.metadataBytes,
        cancel: cancel,
        conditional: true,
      );
    } on _EmptyRepository {
      return null;
    }
    if (json is! List) {
      throw const RepoSourceException(RepoErrorKind.invalidResponse);
    }
    if (json.isEmpty) return null;
    final first = _map(json.first);
    final commit = _map(first['commit']);
    final tree = _map(commit['tree']);
    final committer = commit['committer'];
    return RepoHead(
      commitSha: _sha(first['sha']),
      treeSha: _sha(tree['sha']),
      committedAt: committer is Map
          ? DateTime.tryParse('${committer['date']}')
          : null,
      message: _firstLine(commit['message']),
    );
  }

  @override
  Future<RepoTree> tree(
    RepoRef ref,
    String treeSha, {
    bool recursive = true,
    String prefix = '',
    CancelToken? cancel,
  }) async {
    final path = ref.apiPath(['git', 'trees', _sha(treeSha)]);
    final TransportResponse response;
    try {
      response = await _send(
        path,
        query: recursive ? const {'recursive': '1'} : const {},
        maxBytes: limits.treeBytes,
        cancel: cancel,
      );
    } on RepoSourceException catch (error) {
      if (error.kind == RepoErrorKind.tooLarge && recursive) {
        // The caller falls back to browsing single directories.
        return RepoTree(sha: treeSha, entries: const [], truncated: true);
      }
      rethrow;
    }
    final body = response.body;
    final maxEntries = limits.treeEntries;
    final parsed = body.length > 256 * 1024
        ? await Isolate.run(() => _parseTree(body, prefix, maxEntries))
        : _parseTree(body, prefix, maxEntries);
    return RepoTree(sha: treeSha, entries: parsed.$1, truncated: parsed.$2);
  }

  @override
  Future<List<int>> blob(
    RepoRef ref,
    String blobSha, {
    CancelToken? cancel,
  }) async {
    final sha = _sha(blobSha);
    final cached = _blobs[sha];
    if (cached != null) return cached;
    // Base64 inflates content by a third, plus JSON framing.
    final json = _map(
      await _getJson(
        ref.apiPath(['git', 'blobs', sha]),
        maxBytes: limits.blobBytes * 4 ~/ 3 + 16 * 1024,
        cancel: cancel,
      ),
    );
    final encoding = json['encoding'];
    final content = json['content'];
    if (content is! String) {
      throw const RepoSourceException(RepoErrorKind.invalidResponse);
    }
    final Uint8List bytes;
    if (encoding == 'base64') {
      try {
        bytes = base64.decode(content.replaceAll(RegExp(r'\s'), ''));
      } on FormatException {
        throw const RepoSourceException(RepoErrorKind.invalidResponse);
      }
    } else if (encoding == 'utf-8') {
      bytes = utf8.encode(content);
    } else {
      throw const RepoSourceException(RepoErrorKind.invalidResponse);
    }
    if (bytes.length > limits.blobBytes) {
      throw const RepoSourceException(RepoErrorKind.tooLarge);
    }
    if (_blobs.length >= 24) _blobs.remove(_blobs.keys.first);
    _blobs[sha] = bytes;
    return bytes;
  }

  @override
  Future<CommitDetail> commit(
    RepoRef ref,
    String sha, {
    CancelToken? cancel,
  }) async {
    final response = await _send(
      ref.apiPath(['commits', _sha(sha)]),
      query: const {'per_page': '100'},
      maxBytes: limits.commitBytes,
      cancel: cancel,
    );
    final json = _map(_decode(response.body));
    final commit = _map(json['commit']);
    final committer = commit['committer'];
    final parents = (json['parents'] as List? ?? const [])
        .map((p) => _sha(_map(p)['sha']))
        .toList();
    final files = (json['files'] as List? ?? const []).map((f) {
      final file = _map(f);
      return CommitFile(
        filename: '${file['filename']}',
        status: '${file['status']}',
        previousFilename: file['previous_filename'] as String?,
        additions: (file['additions'] as num?)?.toInt() ?? 0,
        deletions: (file['deletions'] as num?)?.toInt() ?? 0,
        patch: file['patch'] as String?,
      );
    }).toList();
    final link = response.headers['link'] ?? '';
    return CommitDetail(
      sha: _sha(json['sha']),
      parents: parents,
      files: files,
      filesComplete: !link.contains('rel="next"'),
      message: _firstLine(commit['message']),
      committedAt: committer is Map
          ? DateTime.tryParse('${committer['date']}')
          : null,
    );
  }

  @override
  void close() => _transport.close();

  Future<Object?> _getJson(
    String path, {
    Map<String, String> query = const {},
    required int maxBytes,
    CancelToken? cancel,
    bool conditional = false,
  }) async {
    final response = await _send(
      path,
      query: query,
      maxBytes: maxBytes,
      cancel: cancel,
      conditional: conditional,
    );
    return _decode(response.body);
  }

  /// Sends one request, sharing identical requests that are already running.
  Future<TransportResponse> _send(
    String path, {
    Map<String, String> query = const {},
    required int maxBytes,
    CancelToken? cancel,
    bool conditional = false,
  }) {
    if (cancel?.isCancelled ?? false) {
      return Future.error(const RepoSourceException(RepoErrorKind.cancelled));
    }
    final uri = Uri.https(apiHost, path, query.isEmpty ? null : query);
    final key = uri.toString();
    var shared = _inFlight[key];
    if (shared == null || shared.cancel.isCancelled) {
      final created = shared = _SharedRequest();
      created.response = _sendFollowingRedirects(
        uri,
        maxBytes,
        created.cancel,
        conditional,
      );
      _inFlight[key] = created;
      created.response.whenComplete(() {
        if (identical(_inFlight[key], created)) _inFlight.remove(key);
      }).ignore();
    }
    return shared.join(cancel);
  }

  Future<TransportResponse> _sendFollowingRedirects(
    Uri uri,
    int maxBytes,
    CancelToken? cancel,
    bool conditional,
  ) async {
    var current = uri;
    for (var hop = 0; hop <= limits.maxRedirects; hop++) {
      final key = current.toString();
      final cached = conditional ? _etags[key] : null;
      final headers = {
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': apiVersion,
        'User-Agent': userAgent,
        if (cached != null) 'If-None-Match': cached.$1,
      };
      final TransportResponse response;
      try {
        requestCount++;
        response = await _transport.get(
          current,
          headers,
          maxBytes: maxBytes,
          cancel: cancel,
        );
      } on TransportException catch (error) {
        throw RepoSourceException(switch (error.failure) {
          TransportFailure.network => RepoErrorKind.network,
          TransportFailure.timeout => RepoErrorKind.timeout,
          TransportFailure.tooLarge => RepoErrorKind.tooLarge,
          TransportFailure.cancelled => RepoErrorKind.cancelled,
        });
      }
      _readRateLimit(response.headers);
      final status = response.status;
      if (status == 304 && cached != null) return cached.$2;
      if (status >= 200 && status < 300) {
        final etag = response.headers['etag'];
        if (conditional && etag != null) _etags[key] = (etag, response);
        return response;
      }
      if (const {301, 302, 307, 308}.contains(status)) {
        final location = response.headers['location'];
        final next = location == null ? null : Uri.tryParse(location);
        final resolved = next == null ? null : current.resolveUri(next);
        if (resolved == null ||
            resolved.scheme != 'https' ||
            resolved.host != apiHost ||
            resolved.userInfo.isNotEmpty ||
            (resolved.hasPort && resolved.port != 443)) {
          throw RepoSourceException(
            RepoErrorKind.invalidResponse,
            status: status,
          );
        }
        current = resolved;
        continue;
      }
      throw _errorFor(status, response.headers, response.body);
    }
    throw const RepoSourceException(RepoErrorKind.invalidResponse);
  }

  Exception _errorFor(int status, Map<String, String> headers, List<int> body) {
    final retryAt = _retryAt(headers);
    if (status == 409) return const _EmptyRepository();
    if (status == 404) {
      return RepoSourceException(RepoErrorKind.notFound, status: status);
    }
    if (status == 429 ||
        (status == 403 &&
            (headers['x-ratelimit-remaining'] == '0' ||
                headers.containsKey('retry-after')))) {
      return RepoSourceException(
        RepoErrorKind.rateLimited,
        status: status,
        retryAt: retryAt,
      );
    }
    if (status == 403 && _mentionsRateLimit(body)) {
      // A secondary rate limit can come with requests left and no
      // retry-after; GitHub then asks to wait at least a minute.
      return RepoSourceException(
        RepoErrorKind.rateLimited,
        status: status,
        retryAt: _now().add(const Duration(minutes: 1)),
      );
    }
    if (status == 401 || status == 403 || status == 451) {
      return RepoSourceException(RepoErrorKind.forbidden, status: status);
    }
    if (status >= 500) {
      return RepoSourceException(RepoErrorKind.server, status: status);
    }
    return RepoSourceException(RepoErrorKind.invalidResponse, status: status);
  }

  DateTime? _retryAt(Map<String, String> headers) {
    final retryAfter = int.tryParse(headers['retry-after'] ?? '');
    if (retryAfter != null) return _now().add(Duration(seconds: retryAfter));
    final reset = int.tryParse(headers['x-ratelimit-reset'] ?? '');
    if (reset != null) {
      return DateTime.fromMillisecondsSinceEpoch(reset * 1000, isUtc: true);
    }
    return null;
  }

  void _readRateLimit(Map<String, String> headers) {
    final limit = int.tryParse(headers['x-ratelimit-limit'] ?? '');
    final remaining = int.tryParse(headers['x-ratelimit-remaining'] ?? '');
    final reset = int.tryParse(headers['x-ratelimit-reset'] ?? '');
    if (limit == null || remaining == null || reset == null) return;
    _rateLimit = RateLimitStatus(
      limit: limit,
      remaining: remaining,
      resetAt: DateTime.fromMillisecondsSinceEpoch(reset * 1000, isUtc: true),
    );
  }
}

/// A running request shared by every caller of the same URL. It has its own
/// token: a caller that cancels stops only its own wait, and the request is
/// cancelled once no caller waits for it any more.
class _SharedRequest {
  final cancel = CancelToken();
  late final Future<TransportResponse> response;

  /// Callers with a token that still wait.
  var _waiting = 0;

  /// Whether a caller without a token waits; it never leaves.
  var _kept = false;

  Future<TransportResponse> join(CancelToken? token) {
    if (token == null) {
      _kept = true;
      return response;
    }
    _waiting++;
    final result = Completer<TransportResponse>();
    // Taken back when the request ends: a token can outlive many requests,
    // and its listener would keep this request and its response in memory.
    final stopListening = token.onCancel(() {
      if (result.isCompleted) return;
      result.completeError(const RepoSourceException(RepoErrorKind.cancelled));
      _waiting--;
      if (_waiting == 0 && !_kept) cancel.cancel();
    });
    response.then(
      (value) {
        stopListening();
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object error, StackTrace stack) {
        stopListening();
        if (!result.isCompleted) result.completeError(error, stack);
      },
    );
    return result.future;
  }
}

class _EmptyRepository implements Exception {
  const _EmptyRepository();
}

Object? _decode(List<int> body) {
  try {
    return jsonDecode(utf8.decode(body));
  } on FormatException {
    throw const RepoSourceException(RepoErrorKind.invalidResponse);
  }
}

/// Whether a small JSON error body says that a rate limit was hit. The
/// message is only searched, never kept or logged.
bool _mentionsRateLimit(List<int> body) {
  if (body.length > 4096) return false;
  try {
    final json = jsonDecode(utf8.decode(body));
    final message = json is Map ? json['message'] : null;
    return message is String && message.toLowerCase().contains('rate limit');
  } on FormatException {
    return false;
  }
}

Map<String, Object?> _map(Object? value) {
  if (value is Map<String, Object?>) return value;
  throw const RepoSourceException(RepoErrorKind.invalidResponse);
}

final _shaPattern = RegExp(r'^[0-9a-fA-F]{4,64}$');

String _sha(Object? value) {
  if (value is String && _shaPattern.hasMatch(value)) return value;
  throw const RepoSourceException(RepoErrorKind.invalidResponse);
}

String? _firstLine(Object? value) {
  if (value is! String) return null;
  final line = value.split('\n').first.trim();
  return line.length > 200 ? '${line.substring(0, 200)}…' : line;
}

RepoMetadata _parseMetadata(Object? value) {
  final json = _map(value);
  final owner = _map(json['owner']);
  final license = json['license'];
  String? spdx;
  String? licenseName;
  if (license is Map) {
    spdx = license['spdx_id'] as String?;
    licenseName = license['name'] as String?;
    if (spdx == 'NOASSERTION') spdx = null;
  }
  final id = json['id'];
  final name = json['name'];
  final login = owner['login'];
  final branch = json['default_branch'];
  if (id is! int || name is! String || login is! String || branch is! String) {
    throw const RepoSourceException(RepoErrorKind.invalidResponse);
  }
  return RepoMetadata(
    id: id,
    owner: login,
    name: name,
    defaultBranch: branch,
    isPrivate: json['private'] == true || json['visibility'] == 'private',
    archived: json['archived'] == true,
    fork: json['fork'] == true,
    description: json['description'] as String?,
    licenseSpdx: spdx,
    licenseName: licenseName,
    language: json['language'] as String?,
    sizeKb: (json['size'] as num?)?.toInt() ?? 0,
  );
}

(List<TreeEntry>, bool) _parseTree(
  Uint8List body,
  String prefix,
  int maxEntries,
) {
  final json = _map(_decode(body));
  final raw = json['tree'];
  if (raw is! List) {
    throw const RepoSourceException(RepoErrorKind.invalidResponse);
  }
  var truncated = json['truncated'] == true;
  final entries = <TreeEntry>[];
  for (final item in raw) {
    final entry = _map(item);
    final path = entry['path'];
    final sha = entry['sha'];
    if (path is! String || sha is! String || path.isEmpty) continue;
    if (path.split('/').any((s) => s.isEmpty || s == '.' || s == '..')) {
      continue;
    }
    if (entries.length >= maxEntries) {
      truncated = true;
      break;
    }
    entries.add(
      TreeEntry(
        path: '$prefix$path',
        type: switch (entry['type']) {
          'blob' => TreeEntryType.blob,
          'tree' => TreeEntryType.tree,
          'commit' => TreeEntryType.submodule,
          _ => TreeEntryType.other,
        },
        mode: '${entry['mode']}',
        sha: sha,
        size: (entry['size'] as num?)?.toInt(),
      ),
    );
  }
  return (entries, truncated);
}
