/// Language detection from a file name. Detection is a hint: the user can
/// change it, and an unknown language still works in plain-text mode.
library;

enum FileCategory { code, docs, config, text }

/// How fragments are found in a file.
enum SyntaxFamily { braces, indentation, markup, config, plain }

class Language {
  const Language(this.id, this.label, this.category, this.family);

  final String id;
  final String label;
  final FileCategory category;
  final SyntaxFamily family;

  @override
  bool operator ==(Object other) => other is Language && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

const plainText = Language(
  'text',
  'Text',
  FileCategory.text,
  SyntaxFamily.plain,
);

const _c = FileCategory.code;
const _d = FileCategory.docs;
const _k = FileCategory.config;
const _b = SyntaxFamily.braces;
const _i = SyntaxFamily.indentation;
const _m = SyntaxFamily.markup;
const _f = SyntaxFamily.config;
const _p = SyntaxFamily.plain;

const languages = <Language>[
  Language('dart', 'Dart', _c, _b),
  Language('python', 'Python', _c, _i),
  Language('javascript', 'JavaScript', _c, _b),
  Language('typescript', 'TypeScript', _c, _b),
  Language('java', 'Java', _c, _b),
  Language('kotlin', 'Kotlin', _c, _b),
  Language('swift', 'Swift', _c, _b),
  Language('go', 'Go', _c, _b),
  Language('rust', 'Rust', _c, _b),
  Language('c', 'C', _c, _b),
  Language('cpp', 'C++', _c, _b),
  Language('csharp', 'C#', _c, _b),
  Language('php', 'PHP', _c, _b),
  Language('scala', 'Scala', _c, _b),
  Language('groovy', 'Groovy', _c, _b),
  Language('ruby', 'Ruby', _c, _p),
  Language('lua', 'Lua', _c, _p),
  Language('r', 'R', _c, _b),
  Language('shell', 'Shell', _c, _b),
  Language('powershell', 'PowerShell', _c, _b),
  Language('sql', 'SQL', _c, _p),
  Language('html', 'HTML', _c, _p),
  Language('css', 'CSS', _c, _b),
  Language('elixir', 'Elixir', _c, _p),
  Language('haskell', 'Haskell', _c, _p),
  Language('markdown', 'Markdown', _d, _m),
  Language('rst', 'reStructuredText', _d, _m),
  Language('asciidoc', 'AsciiDoc', _d, _m),
  Language('yaml', 'YAML', _k, _f),
  Language('json', 'JSON', _k, _f),
  Language('toml', 'TOML', _k, _f),
  Language('ini', 'INI', _k, _f),
  Language('xml', 'XML', _k, _f),
  Language('properties', 'Properties', _k, _f),
  Language('ignore', 'Ignore rules', _k, _f),
  Language('make', 'Makefile', _k, _p),
  Language('docker', 'Dockerfile', _k, _p),
  Language('gradle', 'Gradle', _k, _b),
  plainText,
];

Language languageById(String id) =>
    languages.firstWhere((l) => l.id == id, orElse: () => plainText);

const _byExtension = <String, String>{
  'dart': 'dart',
  'py': 'python',
  'pyi': 'python',
  'pyw': 'python',
  'js': 'javascript',
  'mjs': 'javascript',
  'cjs': 'javascript',
  'jsx': 'javascript',
  'vue': 'javascript',
  'svelte': 'javascript',
  'ts': 'typescript',
  'tsx': 'typescript',
  'mts': 'typescript',
  'cts': 'typescript',
  'java': 'java',
  'kt': 'kotlin',
  'kts': 'kotlin',
  'swift': 'swift',
  'go': 'go',
  'rs': 'rust',
  'c': 'c',
  'h': 'c',
  'cc': 'cpp',
  'cpp': 'cpp',
  'cxx': 'cpp',
  'hpp': 'cpp',
  'hh': 'cpp',
  'hxx': 'cpp',
  'm': 'c',
  'mm': 'cpp',
  'cs': 'csharp',
  'php': 'php',
  'scala': 'scala',
  'sc': 'scala',
  'groovy': 'groovy',
  'gradle': 'gradle',
  'rb': 'ruby',
  'rake': 'ruby',
  'lua': 'lua',
  'r': 'r',
  'sh': 'shell',
  'bash': 'shell',
  'zsh': 'shell',
  'fish': 'shell',
  'ps1': 'powershell',
  'sql': 'sql',
  'html': 'html',
  'htm': 'html',
  'css': 'css',
  'scss': 'css',
  'less': 'css',
  'ex': 'elixir',
  'exs': 'elixir',
  'hs': 'haskell',
  'md': 'markdown',
  'markdown': 'markdown',
  'mdx': 'markdown',
  'rst': 'rst',
  'adoc': 'asciidoc',
  'yaml': 'yaml',
  'yml': 'yaml',
  'json': 'json',
  'jsonc': 'json',
  'json5': 'json',
  'toml': 'toml',
  'ini': 'ini',
  'cfg': 'ini',
  'conf': 'ini',
  'editorconfig': 'ini',
  'xml': 'xml',
  'plist': 'xml',
  'xsd': 'xml',
  'svg': 'xml',
  'properties': 'properties',
  'env': 'properties',
  'gitignore': 'ignore',
  'dockerignore': 'ignore',
  'gitattributes': 'ignore',
  'npmignore': 'ignore',
  'mk': 'make',
  'txt': 'text',
  'text': 'text',
};

const _byName = <String, String>{
  'makefile': 'make',
  'gnumakefile': 'make',
  'dockerfile': 'docker',
  'containerfile': 'docker',
  'rakefile': 'ruby',
  'gemfile': 'ruby',
  'license': 'text',
  'copying': 'text',
  'readme': 'markdown',
  'authors': 'text',
  'changelog': 'markdown',
  'cmakelists.txt': 'make',
  'jenkinsfile': 'groovy',
  'vagrantfile': 'ruby',
};

/// Guesses the language from the last path segment.
Language detectLanguage(String path) {
  final name = path.substring(path.lastIndexOf('/') + 1).toLowerCase();
  final byName = _byName[name];
  if (byName != null) return languageById(byName);
  if (name.startsWith('dockerfile')) return languageById('docker');
  final dot = name.lastIndexOf('.');
  if (dot < 0) return plainText;
  final ext = name.substring(dot + 1);
  final id = _byExtension[ext];
  return id == null ? plainText : languageById(id);
}
