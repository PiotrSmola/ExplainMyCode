/// Decides which files of a tree can be studied as text.
library;

import '../../projects/domain/repo_models.dart';
import 'language.dart';

enum SkipReason {
  symlink,
  submodule,
  binary,
  minified,
  lockfile,
  secret,
  generated,
  tooLarge,
  empty,
}

/// Directory groups hidden by default. Each is an explicit filter.
enum DirectoryGroup { vendor, build, generated, tests }

class FileInfo {
  const FileInfo({
    required this.entry,
    required this.language,
    this.skip,
    this.groups = const {},
  });

  final TreeEntry entry;
  final Language language;
  final SkipReason? skip;
  final Set<DirectoryGroup> groups;

  String get path => entry.path;
  int get size => entry.size ?? 0;
  bool get selectable => skip == null;
}

const defaultMaxFileBytes = 256 * 1024;

const _binaryExtensions = {
  'png',
  'jpg',
  'jpeg',
  'gif',
  'bmp',
  'ico',
  'webp',
  'avif',
  'heic',
  'tif',
  'tiff',
  'psd',
  'pdf',
  'zip',
  'gz',
  'tgz',
  'bz2',
  'xz',
  '7z',
  'rar',
  'jar',
  'war',
  'aar',
  'apk',
  'aab',
  'ipa',
  'exe',
  'dll',
  'so',
  'dylib',
  'a',
  'o',
  'obj',
  'class',
  'pyc',
  'pyo',
  'wasm',
  'bin',
  'dat',
  'db',
  'sqlite',
  'sqlite3',
  'woff',
  'woff2',
  'ttf',
  'otf',
  'eot',
  'mp3',
  'mp4',
  'm4a',
  'wav',
  'ogg',
  'flac',
  'avi',
  'mov',
  'mkv',
  'webm',
  'doc',
  'docx',
  'xls',
  'xlsx',
  'ppt',
  'pptx',
  'odt',
  'keystore',
  'jks',
  'der',
  'p12',
  'pfx',
  'pem',
  'key',
  'crt',
  'cer',
  'gpg',
  'ttc',
  'swf',
  'blend',
  'fbx',
  'glb',
  'parquet',
  'npy',
  'pkl',
  'h5',
  'onnx',
  'pt',
  'ckpt',
  'lockb',
};

const _lockfiles = {
  'package-lock.json',
  'yarn.lock',
  'pnpm-lock.yaml',
  'pubspec.lock',
  'cargo.lock',
  'poetry.lock',
  'pipfile.lock',
  'composer.lock',
  'gemfile.lock',
  'go.sum',
  'podfile.lock',
  'mix.lock',
  'flake.lock',
  'uv.lock',
  'bun.lock',
  'packages.lock.json',
  'gradle.lockfile',
};

final _secretName = RegExp(
  r'^(\.env(\..*)?|.*\.env|id_rsa.*|id_ed25519.*|id_dsa.*|\.netrc|\.npmrc|'
  r'\.pypirc|credentials(\.json)?|secrets?\.(json|ya?ml|toml)|'
  r'service[-_]account.*\.json|.*\.(pem|key|p12|pfx|keystore|jks))$',
);

final _generatedName = RegExp(
  r'(\.g\.dart|\.freezed\.dart|\.gr\.dart|\.mocks\.dart|\.pb\.go|_pb2\.py|'
  r'\.pb\.(h|cc)|\.designer\.cs|\.generated\.\w+|\.bundle\.js|\.chunk\.js|'
  r'\.map)$',
);

final _minifiedName = RegExp(r'[.-]min\.(js|css|mjs)$');

const _vendorDirs = {
  'vendor',
  'node_modules',
  'third_party',
  'third-party',
  'thirdparty',
  'external',
  'bower_components',
  'pods',
  '.yarn',
  'site-packages',
  'deps',
};
const _buildDirs = {
  'build',
  'dist',
  'out',
  'target',
  'bin',
  'obj',
  '.next',
  '.nuxt',
  '__pycache__',
  '.dart_tool',
  '.gradle',
  'coverage',
  '.venv',
  'venv',
  '.tox',
  '.cache',
  '.idea',
  '.vscode',
  '.git',
};
const _generatedDirs = {'generated', 'gen', '__generated__', 'autogen'};
const _testDirs = {
  'test',
  'tests',
  '__tests__',
  'spec',
  'specs',
  'testing',
  'integration_test',
  'e2e',
  'testdata',
  'fixtures',
  '__mocks__',
};

final _testName = RegExp(
  r'(^test_.*\.py$|_test\.\w+$|\.test\.\w+$|\.spec\.\w+$|Test\.(java|kt)$|'
  r'Tests\.(swift|cs)$)',
);

FileInfo classifyEntry(TreeEntry entry, {int maxBytes = defaultMaxFileBytes}) {
  final language = detectLanguage(entry.path);
  final parts = entry.path.split('/');
  final dirs = parts.take(parts.length - 1).map((d) => d.toLowerCase());
  final name = parts.last;
  final lowerName = name.toLowerCase();
  final groups = <DirectoryGroup>{
    if (dirs.any(_vendorDirs.contains)) DirectoryGroup.vendor,
    if (dirs.any(_buildDirs.contains)) DirectoryGroup.build,
    if (dirs.any(_generatedDirs.contains)) DirectoryGroup.generated,
    if (dirs.any(_testDirs.contains) || _testName.hasMatch(name))
      DirectoryGroup.tests,
  };

  SkipReason? skip;
  final ext = lowerName.contains('.')
      ? lowerName.substring(lowerName.lastIndexOf('.') + 1)
      : '';
  if (entry.type == TreeEntryType.submodule) {
    skip = SkipReason.submodule;
  } else if (entry.isSymlink) {
    skip = SkipReason.symlink;
  } else if (_secretName.hasMatch(lowerName)) {
    skip = SkipReason.secret;
  } else if (_binaryExtensions.contains(ext)) {
    skip = SkipReason.binary;
  } else if (_lockfiles.contains(lowerName)) {
    skip = SkipReason.lockfile;
  } else if (_minifiedName.hasMatch(lowerName)) {
    skip = SkipReason.minified;
  } else if (_generatedName.hasMatch(lowerName)) {
    skip = SkipReason.generated;
  } else if (!entry.isRegularFile) {
    skip = SkipReason.binary;
  } else if (entry.size == 0) {
    skip = SkipReason.empty;
  } else if ((entry.size ?? 0) > maxBytes) {
    skip = SkipReason.tooLarge;
  }
  return FileInfo(entry: entry, language: language, skip: skip, groups: groups);
}

/// Code that sets up tools rather than doing the work of the project:
/// `setup.py`, `conftest.py`, `gulpfile.js`, and configs like
/// `webpack.config.js` or `karma.conf.js`.
const _toolScripts = {
  'conf',
  'conftest',
  'setup',
  'noxfile',
  'fabfile',
  'manage',
  'gulpfile',
  'gruntfile',
};

bool _isToolScript(String name) {
  final dot = name.indexOf('.');
  if (dot < 0) return false;
  if (dot == name.lastIndexOf('.') &&
      _toolScripts.contains(name.substring(0, dot))) {
    return true;
  }
  return name.contains('.conf') &&
      (name.endsWith('js') || name.endsWith('ts')) &&
      name.lastIndexOf('.') > name.indexOf('.conf');
}

/// Tests that the directory groups do not catch, like `test.js`.
final _testLikeName = RegExp(
  r'^(tests?|specs?)\.[\w.]+$|^tests?[-_]|_spec\.\w+$|\.test-d\.\w+$',
);

/// Points for [size] in bytes: moderate files make the best cards, tiny
/// ones say little.
int _sizeScore(int size) => switch (size) {
  < 300 => -20,
  < 800 => 5,
  < 2000 => 15,
  < 4000 => 20,
  <= 20000 => 25,
  <= 40000 => 15,
  <= 60000 => 8,
  _ => 0,
};

/// Proposes up to [count] files that are likely to make good cards: main
/// source or documentation of moderate size, outside tests, vendored code
/// and repository settings. Files from different directories are preferred
/// when they are nearly as good, so that a tiny file elsewhere does not
/// push out the main code.
List<FileInfo> suggestFiles(Iterable<FileInfo> files, {int count = 3}) {
  int score(FileInfo f) {
    final lower = f.path.toLowerCase();
    final slash = lower.lastIndexOf('/');
    final name = slash < 0 ? lower : lower.substring(slash + 1);
    final size = f.size;
    final category = f.language.category;
    var s = switch (category) {
      FileCategory.code => 40,
      FileCategory.docs => 18,
      FileCategory.config => 6,
      FileCategory.text => 2,
    };
    s += _sizeScore(size);
    // At most one folder deep, or in src/ or lib/.
    if (lower.indexOf('/') == slash ||
        lower.startsWith('src/') ||
        lower.startsWith('lib/')) {
      s += 8;
    }
    if (slash < 0 && name == 'readme.md') s += 12;
    if (lower.contains('example') || lower.contains('sample')) s -= 5;
    if (lower.contains('/internal/') || lower.contains('benchmark')) s -= 4;
    // Settings of the repository and its tools: .github, .editorconfig.
    if (lower.startsWith('.') || lower.contains('/.')) s -= 25;
    if (category == FileCategory.code &&
        (lower.startsWith('docs/') ||
            lower.startsWith('doc/') ||
            lower.contains('/docs/') ||
            lower.contains('/doc/') ||
            _isToolScript(name))) {
      s -= 25;
    }
    // Declarations only; the implementation next to them says more.
    if (name.endsWith('.d.ts') ||
        name.endsWith('.d.mts') ||
        name.endsWith('.d.cts') ||
        name.endsWith('.pyi')) {
      s -= 10;
    }
    // Package markers mostly re-export names from the other modules.
    if (name == '__init__.py' && size < 4000) s -= 20;
    if ((name.contains('test') || name.contains('spec')) &&
        _testLikeName.hasMatch(name)) {
      s -= 20;
    }
    return s;
  }

  // Each file is scored once: a complete tree can hold 100k files.
  final ranked =
      [
        for (final f in files)
          if (f.selectable && f.groups.isEmpty && f.entry.isRegularFile)
            (file: f, score: score(f)),
      ]..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        return byScore != 0 ? byScore : a.file.path.compareTo(b.file.path);
      });

  // A file from a new directory wins over a better one from a directory
  // that already has a pick only within this many points.
  const spread = 15;
  String dirOf(FileInfo f) =>
      f.path.contains('/') ? f.path.substring(0, f.path.lastIndexOf('/')) : '';
  final picked = <FileInfo>[];
  final usedDirs = <String>{};
  // Files passed over because their directory has a pick, best first.
  final passed = <({FileInfo file, int score})>[];
  var next = 0;
  var nextPassed = 0;
  while (picked.length < count) {
    while (next < ranked.length &&
        usedDirs.contains(dirOf(ranked[next].file))) {
      passed.add(ranked[next++]);
    }
    final fresh = next < ranked.length ? ranked[next] : null;
    final repeat = nextPassed < passed.length ? passed[nextPassed] : null;
    if (fresh != null &&
        (repeat == null || fresh.score >= repeat.score - spread)) {
      picked.add(fresh.file);
      usedDirs.add(dirOf(fresh.file));
      next++;
    } else if (repeat != null) {
      picked.add(repeat.file);
      nextPassed++;
    } else {
      break;
    }
  }
  return picked;
}
