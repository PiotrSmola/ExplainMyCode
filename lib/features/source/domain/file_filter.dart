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

/// Proposes up to [count] files that are likely to make good cards: source
/// or documentation of moderate size, outside tests and vendored code, from
/// different directories when possible.
List<FileInfo> suggestFiles(Iterable<FileInfo> files, {int count = 3}) {
  int score(FileInfo f) {
    var s = 0;
    s += switch (f.language.category) {
      FileCategory.code => 40,
      FileCategory.docs => 18,
      FileCategory.config => 6,
      FileCategory.text => 2,
    };
    final size = f.size;
    if (size >= 800 && size <= 24000) {
      s += 25;
    } else if (size > 200 && size <= 60000) {
      s += 10;
    }
    final depth = f.path.split('/').length;
    final lower = f.path.toLowerCase();
    if (lower.startsWith('src/') || lower.startsWith('lib/') || depth <= 2) {
      s += 8;
    }
    if (lower.endsWith('readme.md') && depth == 1) s += 12;
    if (lower.contains('example') || lower.contains('sample')) s -= 5;
    if (lower.contains('/internal/') || lower.contains('benchmark')) s -= 4;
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
  final candidates = [for (final r in ranked) r.file];

  final picked = <FileInfo>[];
  final usedDirs = <String>{};
  String dirOf(FileInfo f) =>
      f.path.contains('/') ? f.path.substring(0, f.path.lastIndexOf('/')) : '';
  for (final f in candidates) {
    if (picked.length >= count) break;
    if (usedDirs.add(dirOf(f))) picked.add(f);
  }
  for (final f in candidates) {
    if (picked.length >= count) break;
    if (!picked.contains(f)) picked.add(f);
  }
  return picked;
}
