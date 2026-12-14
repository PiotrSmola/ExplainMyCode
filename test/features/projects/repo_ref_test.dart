import 'package:explain_my_code/features/projects/domain/repo_ref.dart';
import 'package:flutter_test/flutter_test.dart';

RepoRef ok(String input) {
  final result = parseRepoLink(input);
  expect(result, isA<RepoLinkAccepted>(), reason: input);
  return (result as RepoLinkAccepted).ref;
}

RepoLinkProblem rejected(String input) {
  final result = parseRepoLink(input);
  expect(result, isA<RepoLinkRejected>(), reason: input);
  return (result as RepoLinkRejected).problem;
}

void main() {
  group('accepted links', () {
    test('organization and user repositories', () {
      expect(
        ok('https://github.com/pallets/flask'),
        const RepoRef('pallets', 'flask'),
      );
      expect(
        ok('https://github.com/some-user/my.repo_name-2'),
        const RepoRef('some-user', 'my.repo_name-2'),
      );
    });

    test('trailing slash, .git, fragment and share parameters', () {
      expect(
        ok('https://github.com/pallets/flask/'),
        const RepoRef('pallets', 'flask'),
      );
      expect(
        ok('https://github.com/pallets/flask.git'),
        const RepoRef('pallets', 'flask'),
      );
      expect(
        ok('https://github.com/pallets/flask.GIT/'),
        const RepoRef('pallets', 'flask'),
      );
      expect(
        ok('https://github.com/pallets/flask#readme'),
        const RepoRef('pallets', 'flask'),
      );
      expect(
        ok('https://github.com/pallets/flask?tab=readme-ov-file'),
        const RepoRef('pallets', 'flask'),
      );
    });

    test('without scheme, with www, mixed case host and whitespace', () {
      expect(ok('github.com/pallets/flask'), const RepoRef('pallets', 'flask'));
      expect(
        ok('  https://www.GitHub.com/Pallets/Flask \n'),
        const RepoRef('Pallets', 'Flask'),
      );
      expect(
        ok('http://github.com/pallets/flask'),
        const RepoRef('pallets', 'flask'),
      );
    });

    test('identity ignores letter case', () {
      expect(
        ok('https://github.com/Pallets/FLASK'),
        ok('github.com/pallets/flask'),
      );
      expect(
        ok('https://github.com/Pallets/FLASK').hashCode,
        ok('github.com/pallets/flask').hashCode,
      );
    });

    test('deep links open the repository root on the default branch', () {
      final result = parseRepoLink(
        'https://github.com/pallets/flask/blob/feature/with/slashes/src/app.py#L10',
      );
      expect(result, isA<RepoLinkAccepted>());
      final accepted = result as RepoLinkAccepted;
      expect(accepted.ref, const RepoRef('pallets', 'flask'));
      expect(accepted.pointedInside, isTrue);
      expect(
        ok('https://github.com/pallets/flask/tree/main'),
        const RepoRef('pallets', 'flask'),
      );
      expect(
        (parseRepoLink('github.com/a/b') as RepoLinkAccepted).pointedInside,
        isFalse,
      );
    });

    test('a link to a file names its path on the default branch', () {
      String? linked(String link, String defaultBranch) => linkedFilePath(
        (parseRepoLink(link) as RepoLinkAccepted).linkedBlob,
        defaultBranch,
      );

      const base = 'https://github.com/pallets/flask';
      expect(linked('$base/blob/main/src/app.py#L10', 'main'), 'src/app.py');
      expect(linked('$base/blob/main/README.md?plain=1', 'main'), 'README.md');
      expect(
        linked('$base/blob/release/2.x/src/my%20app.py', 'release/2.x'),
        'src/my app.py',
      );
      expect(
        linked('$base/blob/feature/main/src/app.py', 'main'),
        isNull,
        reason: 'another branch',
      );
      expect(linked('$base/blob/3a9f0c1/src/app.py', 'main'), isNull);
      expect(linked('$base/blob/mainline/app.py', 'main'), isNull);
      expect(linked('$base/blob/main', 'main'), isNull);
      expect(linked('$base/tree/main/src', 'main'), isNull);
      expect(linked('$base/issues/1', 'main'), isNull);
      expect(linked(base, 'main'), isNull);
    });

    test('an @ in the path, query or fragment is not a credential', () {
      expect(
        ok('https://github.com/withastro/astro/releases/tag/astro@4.0.0'),
        const RepoRef('withastro', 'astro'),
      );
      expect(
        ok(
          'https://github.com/octo-org/sample.app/tree/main/packages/@scope/pkg',
        ),
        const RepoRef('octo-org', 'sample.app'),
      );
      expect(
        ok('https://github.com/octo-org/sample.app/issues?q=author%3A@me'),
        const RepoRef('octo-org', 'sample.app'),
      );
      expect(
        ok('github.com/octo-org/sample.app#@scope'),
        const RepoRef('octo-org', 'sample.app'),
      );
    });
  });

  group('rejected links', () {
    test('empty input', () {
      expect(rejected(''), RepoLinkProblem.empty);
      expect(rejected('   '), RepoLinkProblem.empty);
    });

    test('foreign hosts, lookalikes and enterprise instances', () {
      expect(rejected('https://gitlab.com/a/b'), RepoLinkProblem.notGitHub);
      expect(
        rejected('https://github.com.evil.example/a/b'),
        RepoLinkProblem.notGitHub,
      );
      expect(rejected('https://evilgithub.com/a/b'), RepoLinkProblem.notGitHub);
      expect(
        rejected('https://gist.github.com/a/b'),
        RepoLinkProblem.notGitHub,
      );
      expect(
        rejected('https://github.mycompany.com/a/b'),
        RepoLinkProblem.notGitHub,
      );
      expect(rejected('ftp://github.com/a/b'), RepoLinkProblem.notGitHub);
      expect(rejected('pallets/flask'), RepoLinkProblem.notGitHub);
    });

    test('credentials and unusual ports', () {
      expect(
        rejected('https://user:secret@github.com/a/b'),
        RepoLinkProblem.credentials,
      );
      expect(
        rejected('https://token@github.com/a/b'),
        RepoLinkProblem.credentials,
      );
      expect(
        rejected('https://token@github.com/a/b/releases/tag/v@1'),
        RepoLinkProblem.credentials,
      );
      expect(rejected('https://@github.com/a/b'), RepoLinkProblem.credentials);
      expect(rejected('https://:@github.com/a/b'), RepoLinkProblem.credentials);
      expect(
        rejected(r'https://github.com\@evil.example/a/b'),
        RepoLinkProblem.credentials,
      );
      expect(rejected('https://github.com:8443/a/b'), RepoLinkProblem.port);
    });

    test('profile pages and GitHub sections', () {
      expect(rejected('https://github.com/pallets'), RepoLinkProblem.profile);
      expect(rejected('https://github.com/'), RepoLinkProblem.profile);
      expect(
        rejected('https://github.com/orgs/pallets/repositories'),
        RepoLinkProblem.notRepository,
      );
      expect(
        rejected('https://github.com/settings/profile'),
        RepoLinkProblem.notRepository,
      );
    });

    test('control characters, escapes and invalid names', () {
      expect(rejected('https://github.com/a/b\u0000'), RepoLinkProblem.invalid);
      expect(
        rejected('https://github.com/a/b\u0007c'),
        RepoLinkProblem.invalid,
      );
      expect(rejected('https://github.com/a/%2E%2E'), RepoLinkProblem.invalid);
      expect(rejected('https://github.com/a/..'), RepoLinkProblem.invalid);
      expect(rejected('https://github.com/a%2Fb/c'), RepoLinkProblem.invalid);
      expect(rejected('https://github.com/-bad/repo'), RepoLinkProblem.invalid);
      expect(rejected('https://github.com/a/b c'), RepoLinkProblem.invalid);
      expect(rejected('https://github.com/a/.git'), RepoLinkProblem.invalid);
    });
  });

  test('API paths are built from separately encoded segments', () {
    const ref = RepoRef('pallets', 'flask');
    expect(
      ref.apiPath(['git', 'trees', 'abc']),
      '/repos/pallets/flask/git/trees/abc',
    );
    expect(ref.webUrl, 'https://github.com/pallets/flask');
    expect(
      ref.blobUrl('0123abc', 'src/my file#1.py', startLine: 3, endLine: 9),
      'https://github.com/pallets/flask/blob/0123abc/src/my%20file%231.py#L3-L9',
    );
  });
}
