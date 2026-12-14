import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:explain_my_code/core/cancel.dart';
import 'package:explain_my_code/core/net/http_transport.dart';
import 'package:explain_my_code/features/projects/data/github_rest_source.dart';
import 'package:explain_my_code/features/projects/data/repo_source.dart';
import 'package:explain_my_code/features/projects/domain/repo_models.dart';
import 'package:explain_my_code/features/projects/domain/repo_ref.dart';
import 'package:flutter_test/flutter_test.dart';

class Reply {
  Reply(this.status, Object? body, {this.headers = const {}})
    : body = body is Uint8List
          ? body
          : utf8.encode(body is String ? body : jsonEncode(body));

  final int status;
  final Uint8List body;
  final Map<String, String> headers;
}

class FakeTransport implements HttpTransport {
  final routes = <String, List<Reply>>{};
  final requests = <(Uri, Map<String, String>)>[];
  TransportFailure? failure;

  void on(String url, Reply reply) =>
      routes.putIfAbsent(url, () => []).add(reply);

  @override
  Future<TransportResponse> get(
    Uri uri,
    Map<String, String> headers, {
    required int maxBytes,
    CancelToken? cancel,
  }) async {
    requests.add((uri, headers));
    await Future<void>.delayed(Duration.zero);
    if (failure != null) throw TransportException(failure!);
    final list = routes[uri.toString()];
    if (list == null || list.isEmpty) throw StateError('No route for $uri');
    final reply = list.length > 1 ? list.removeAt(0) : list.first;
    if (reply.body.length > maxBytes) {
      throw const TransportException(TransportFailure.tooLarge);
    }
    return TransportResponse(reply.status, reply.headers, reply.body);
  }

  @override
  void close() {}
}

/// Answers only after [release], and honours cancellation like the real
/// transport.
class SlowTransport implements HttpTransport {
  final release = Completer<void>();
  var calls = 0;
  var cancelled = 0;

  @override
  Future<TransportResponse> get(
    Uri uri,
    Map<String, String> headers, {
    required int maxBytes,
    CancelToken? cancel,
  }) async {
    calls++;
    await Future.any([release.future, ?cancel?.whenCancelled]);
    if (cancel?.isCancelled ?? false) {
      cancelled++;
      throw const TransportException(TransportFailure.cancelled);
    }
    return TransportResponse(
      200,
      const {},
      utf8.encode(jsonEncode(repoJson())),
    );
  }

  @override
  void close() {}
}

/// A token that counts the callbacks waiting on it: listeners added with
/// `onCancel` until they are taken back, and callbacks on `whenCancelled`,
/// which cannot be taken back and stay until the token is cancelled.
class CountedToken extends CancelToken {
  var _whenCancelledCallbacks = 0;

  @override
  Future<void> get whenCancelled {
    _whenCancelledCallbacks++;
    return super.whenCancelled;
  }

  int get waiting =>
      listenerCount + (isCancelled ? 0 : _whenCancelledCallbacks);
}

const repo = RepoRef('octo-org', 'sample.app');
const base = 'https://api.github.com/repos/octo-org/sample.app';
const commitSha = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const treeSha = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const blobSha = 'cccccccccccccccccccccccccccccccccccccccc';

Map<String, Object?> repoJson({bool private = false}) => {
  'id': 7,
  'name': 'sample.app',
  'owner': {'login': 'octo-org'},
  'default_branch': 'trunk',
  'private': private,
  'archived': true,
  'fork': false,
  'description': 'Synthetic',
  'license': {'spdx_id': 'Apache-2.0', 'name': 'Apache License 2.0'},
  'language': 'Dart',
  'size': 12,
};

void main() {
  late FakeTransport transport;
  late GitHubRestSource source;

  setUp(() {
    transport = FakeTransport();
    source = GitHubRestSource(
      transport,
      limits: const GitHubLimits(
        treeBytes: 4096,
        blobBytes: 64,
        treeEntries: 3,
      ),
      now: () => DateTime.utc(2026, 1, 1, 12),
    );
  });

  test('metadata uses anonymous JSON requests to api.github.com', () async {
    transport.on(
      base,
      Reply(
        200,
        repoJson(),
        headers: {
          'x-ratelimit-limit': '60',
          'x-ratelimit-remaining': '57',
          'x-ratelimit-reset': '1767272400',
        },
      ),
    );
    final meta = await source.metadata(repo);
    expect(meta.id, 7);
    expect(meta.defaultBranch, 'trunk');
    expect(meta.archived, isTrue);
    expect(meta.licenseSpdx, 'Apache-2.0');
    final (uri, headers) = transport.requests.single;
    expect(uri.scheme, 'https');
    expect(uri.host, 'api.github.com');
    expect(headers['Accept'], 'application/vnd.github+json');
    expect(headers['X-GitHub-Api-Version'], apiVersion);
    expect(headers['User-Agent'], contains('ExplainMyCode'));
    expect(
      headers.keys.map((k) => k.toLowerCase()),
      isNot(anyOf(contains('authorization'), contains('cookie'))),
    );
    expect(source.rateLimit!.remaining, 57);
  });

  test('ETag is sent on repeated requests and 304 reuses the body', () async {
    transport.on(base, Reply(200, repoJson(), headers: {'etag': '"v1"'}));
    transport.on(base, Reply(304, ''));
    await source.metadata(repo);
    final again = await source.metadata(repo);
    expect(again.name, 'sample.app');
    expect(transport.requests.last.$2['If-None-Match'], '"v1"');
  });

  test('identical concurrent requests are merged', () async {
    transport.on(base, Reply(200, repoJson()));
    await Future.wait([source.metadata(repo), source.metadata(repo)]);
    expect(transport.requests, hasLength(1));
  });

  group('a merged request', () {
    final cancelled = throwsA(
      isA<RepoSourceException>().having(
        (e) => e.kind,
        'kind',
        RepoErrorKind.cancelled,
      ),
    );

    test('keeps running for callers that did not cancel', () async {
      final slow = SlowTransport();
      final shared = GitHubRestSource(slow);
      final first = CancelToken();
      final a = shared.metadata(repo, cancel: first);
      final b = shared.metadata(repo);
      final c = shared.metadata(repo, cancel: CancelToken());
      await Future<void>.delayed(Duration.zero);
      expect(slow.calls, 1);

      first.cancel();
      await expectLater(a, cancelled);
      slow.release.complete();
      expect((await b).name, 'sample.app');
      expect((await c).name, 'sample.app');
      expect(slow.cancelled, 0);
    });

    test('is cancelled once every caller has cancelled', () async {
      final slow = SlowTransport();
      final shared = GitHubRestSource(slow);
      final first = CancelToken();
      final second = CancelToken();
      final a = shared.metadata(repo, cancel: first);
      final b = shared.metadata(repo, cancel: second);
      await Future<void>.delayed(Duration.zero);

      // The second caller's own token ends its wait at once.
      second.cancel();
      await expectLater(b.timeout(const Duration(seconds: 1)), cancelled);
      expect(slow.cancelled, 0);
      first.cancel();
      await expectLater(a, cancelled);
      await Future<void>.delayed(Duration.zero);
      expect(slow.cancelled, 1);

      // A later caller starts the request again.
      final c = shared.metadata(repo);
      slow.release.complete();
      expect((await c).name, 'sample.app');
      expect(slow.calls, 2);
    });

    test('lets go of the callers\' tokens once it is answered', () async {
      final slow = SlowTransport();
      final shared = GitHubRestSource(slow);
      // Tokens that outlive the request, like one for a whole screen.
      final first = CountedToken();
      final second = CountedToken();
      final a = shared.metadata(repo, cancel: first);
      final b = shared.metadata(repo, cancel: second);
      await Future<void>.delayed(Duration.zero);
      expect([first.waiting, second.waiting], [1, 1]);

      slow.release.complete();
      await Future.wait([a, b]);
      expect([first.waiting, second.waiting], [0, 0]);
    });

    test('lets go of the callers\' tokens once it fails', () async {
      transport.on(base, Reply(404, {}));
      final token = CountedToken();
      await expectLater(
        source.metadata(repo, cancel: token),
        throwsA(isA<RepoSourceException>()),
      );
      expect(token.waiting, 0);
    });

    test('lets go of the token of a caller that cancelled', () async {
      final slow = SlowTransport();
      final shared = GitHubRestSource(slow);
      final leaving = CountedToken();
      final staying = CountedToken();
      final a = shared.metadata(repo, cancel: leaving);
      final b = shared.metadata(repo, cancel: staying);
      await Future<void>.delayed(Duration.zero);

      leaving.cancel();
      await expectLater(a, cancelled);
      expect(leaving.waiting, 0);
      slow.release.complete();
      await b;
      expect(staying.waiting, 0);
    });
  });

  test(
    'head reads commit and tree SHA, empty repositories return null',
    () async {
      transport.on(
        '$base/commits?per_page=1',
        Reply(200, [
          {
            'sha': commitSha,
            'commit': {
              'tree': {'sha': treeSha},
              'message': 'Fix it\n\nDetails',
              'committer': {'date': '2026-01-01T10:00:00Z'},
            },
          },
        ]),
      );
      final head = await source.head(repo);
      expect(head!.commitSha, commitSha);
      expect(head.treeSha, treeSha);
      expect(head.message, 'Fix it');

      transport.routes.clear();
      transport.on(
        '$base/commits?per_page=1',
        Reply(409, {'message': 'Git Repository is empty.'}),
      );
      expect(await source.head(repo), isNull);
      transport.routes.clear();
      transport.on('$base/commits?per_page=1', Reply(200, []));
      expect(await source.head(repo), isNull);
    },
  );

  test('tree keeps type, mode, SHA and size and applies a prefix', () async {
    transport.on(
      '$base/git/trees/$treeSha',
      Reply(200, {
        'sha': treeSha,
        'truncated': false,
        'tree': [
          {
            'path': 'app.py',
            'type': 'blob',
            'mode': '100644',
            'sha': blobSha,
            'size': 10,
          },
          {'path': 'lib', 'type': 'tree', 'mode': '040000', 'sha': treeSha},
          {
            'path': 'vendor/x',
            'type': 'commit',
            'mode': '160000',
            'sha': commitSha,
          },
          {
            'path': '../escape',
            'type': 'blob',
            'mode': '100644',
            'sha': blobSha,
          },
        ],
      }),
    );
    final tree = await source.tree(
      repo,
      treeSha,
      recursive: false,
      prefix: 'src/',
    );
    expect(tree.truncated, isFalse);
    expect(tree.entries.map((e) => e.path), [
      'src/app.py',
      'src/lib',
      'src/vendor/x',
    ]);
    expect(tree.entries.first.isRegularFile, isTrue);
    expect(tree.entries[2].type, TreeEntryType.submodule);
  });

  test(
    'a truncated, too long or too large tree is reported as partial',
    () async {
      transport.on(
        '$base/git/trees/$treeSha?recursive=1',
        Reply(200, {
          'sha': treeSha,
          'truncated': false,
          'tree': [
            for (var i = 0; i < 5; i++)
              {'path': 'f$i', 'type': 'blob', 'mode': '100644', 'sha': blobSha},
          ],
        }),
      );
      final limited = await source.tree(repo, treeSha);
      expect(limited.truncated, isTrue);
      expect(limited.entries, hasLength(3));

      transport.routes.clear();
      transport.on(
        '$base/git/trees/$treeSha?recursive=1',
        Reply(200, {'sha': treeSha, 'truncated': true, 'tree': []}),
      );
      expect((await source.tree(repo, treeSha)).truncated, isTrue);

      transport.routes.clear();
      transport.on(
        '$base/git/trees/$treeSha?recursive=1',
        Reply(200, {'sha': treeSha, 'tree': [], 'pad': 'x' * 5000}),
      );
      final big = await source.tree(repo, treeSha);
      expect(big.truncated, isTrue);
      expect(big.entries, isEmpty);
    },
  );

  test(
    'blob decodes Base64 with line breaks and enforces the file limit',
    () async {
      final encoded = base64.encode(utf8.encode('print("hi")\n'));
      transport.on(
        '$base/git/blobs/$blobSha',
        Reply(200, {
          'encoding': 'base64',
          'content': '${encoded.substring(0, 6)}\n${encoded.substring(6)}\n',
        }),
      );
      expect(utf8.decode(await source.blob(repo, blobSha)), 'print("hi")\n');
      await source.blob(repo, blobSha);
      expect(transport.requests, hasLength(1), reason: 'cached by SHA');

      const other = 'dddddddddddddddddddddddddddddddddddddddd';
      transport.on(
        '$base/git/blobs/$other',
        Reply(200, {
          'encoding': 'base64',
          'content': base64.encode(List.filled(80, 65)),
        }),
      );
      await expectLater(
        source.blob(repo, other),
        throwsA(
          isA<RepoSourceException>().having(
            (e) => e.kind,
            'kind',
            RepoErrorKind.tooLarge,
          ),
        ),
      );
    },
  );

  test('status codes map to distinct errors', () async {
    Future<RepoErrorKind> kindFor(Reply reply) async {
      transport.routes.clear();
      transport.on(base, reply);
      try {
        await source.metadata(repo);
      } on RepoSourceException catch (e) {
        return e.kind;
      }
      fail('no error');
    }

    expect(await kindFor(Reply(404, {})), RepoErrorKind.notFound);
    expect(await kindFor(Reply(403, {})), RepoErrorKind.forbidden);
    expect(await kindFor(Reply(503, {})), RepoErrorKind.server);
    expect(
      await kindFor(
        Reply(
          403,
          {},
          headers: {
            'x-ratelimit-remaining': '0',
            'x-ratelimit-reset': '1767272400',
          },
        ),
      ),
      RepoErrorKind.rateLimited,
    );
    expect(
      await kindFor(Reply(429, {}, headers: {'retry-after': '30'})),
      RepoErrorKind.rateLimited,
    );
    expect(
      await kindFor(Reply(200, 'not json')),
      RepoErrorKind.invalidResponse,
    );
  });

  test('rate limit errors carry the retry time', () async {
    transport.on(base, Reply(429, {}, headers: {'retry-after': '90'}));
    await expectLater(
      source.metadata(repo),
      throwsA(
        isA<RepoSourceException>().having(
          (e) => e.retryAt,
          'retryAt',
          DateTime.utc(2026, 1, 1, 12, 1, 30),
        ),
      ),
    );
  });

  test('a secondary rate limit in a 403 body is a rate limit', () async {
    Future<RepoSourceException> errorFor(Reply reply) async {
      transport.routes.clear();
      transport.on(base, reply);
      try {
        await source.metadata(repo);
      } on RepoSourceException catch (e) {
        return e;
      }
      fail('no error');
    }

    final limited = await errorFor(
      Reply(
        403,
        {
          'message':
              'You have exceeded a secondary rate limit. Please wait a few '
              'minutes before you try again.',
          'documentation_url': 'https://docs.github.com/rest',
        },
        headers: {
          'x-ratelimit-limit': '60',
          'x-ratelimit-remaining': '41',
          'x-ratelimit-reset': '1790000000',
        },
      ),
    );
    expect(limited.kind, RepoErrorKind.rateLimited);
    expect(limited.retryAt, DateTime.utc(2026, 1, 1, 12, 1));

    // Other refusals stay forbidden.
    final blocked = await errorFor(
      Reply(403, {'message': 'Repository access blocked'}),
    );
    expect(blocked.kind, RepoErrorKind.forbidden);
    final page = await errorFor(Reply(403, '<p>rate limit</p>'));
    expect(page.kind, RepoErrorKind.forbidden);
  });

  test(
    'network failures, timeouts and cancellation are distinguished',
    () async {
      for (final (failure, kind) in [
        (TransportFailure.network, RepoErrorKind.network),
        (TransportFailure.timeout, RepoErrorKind.timeout),
        (TransportFailure.cancelled, RepoErrorKind.cancelled),
      ]) {
        transport.failure = failure;
        await expectLater(
          source.metadata(repo),
          throwsA(
            isA<RepoSourceException>().having((e) => e.kind, 'kind', kind),
          ),
        );
      }
    },
  );

  test('redirects are followed only within api.github.com', () async {
    transport.on(
      base,
      Reply(
        301,
        '',
        headers: {'location': 'https://api.github.com/repositories/7'},
      ),
    );
    transport.on(
      'https://api.github.com/repositories/7',
      Reply(200, repoJson()),
    );
    expect((await source.metadata(repo)).id, 7);

    transport.routes.clear();
    transport.on(
      base,
      Reply(302, '', headers: {'location': 'https://evil.example/repos/x'}),
    );
    await expectLater(
      source.metadata(repo),
      throwsA(isA<RepoSourceException>()),
    );

    transport.routes.clear();
    transport.on(base, Reply(301, '', headers: {'location': base}));
    await expectLater(
      source.metadata(repo),
      throwsA(isA<RepoSourceException>()),
    );
  });

  test('commit detail reports pagination and missing patches', () async {
    transport.on(
      '$base/commits/$commitSha?per_page=100',
      Reply(
        200,
        {
          'sha': commitSha,
          'parents': [
            {'sha': treeSha},
            {'sha': blobSha},
          ],
          'commit': {'message': 'Merge'},
          'files': [
            {
              'filename': 'a.py',
              'status': 'modified',
              'patch': '@@ -1 +1 @@\n-a\n+b',
            },
            {'filename': 'logo.png', 'status': 'added'},
          ],
        },
        headers: {'link': '<$base/commits/$commitSha?page=2>; rel="next"'},
      ),
    );
    final detail = await source.commit(repo, commitSha);
    expect(detail.isMerge, isTrue);
    expect(detail.filesComplete, isFalse);
    expect(detail.files[1].patch, isNull);
  });
}
