import '../../core/hash.dart';
import '../projects/data/library_repository.dart';
import '../projects/domain/repo_models.dart';
import '../study/data/card_repository.dart';

/// Id of the built-in example. GitHub ids are positive, so it cannot clash.
const sampleRepoId = -1;

const sampleMetadata = RepoMetadata(
  id: sampleRepoId,
  owner: 'explainmycode',
  name: 'example',
  defaultBranch: 'main',
  description:
      'Short synthetic files bundled with the app for offline practice.',
  language: 'Dart',
);

/// Synthetic files written for the app. They are not taken from any
/// existing project.
const sampleFiles = <String, String>{
  'lib/main.dart': r'''
import 'shopping_list.dart';

void main() {
  final list = ShoppingList()
    ..add('Apples', quantity: 3)
    ..add('bread')
    ..add('apples');
  list.remove('Bread');
  for (final name in list.sortedNames()) {
    print(name);
  }
  print('Total: ${list.totalItems}');
}
''',
  'lib/shopping_list.dart': r'''
/// A small shopping list with quantities.
class ShoppingList {
  final Map<String, int> _items = {};

  int get totalItems => _items.values.fold(0, (sum, n) => sum + n);

  void add(String name, {int quantity = 1}) {
    if (quantity <= 0) {
      throw ArgumentError.value(quantity, 'quantity', 'must be positive');
    }
    final key = name.trim().toLowerCase();
    _items[key] = (_items[key] ?? 0) + quantity;
  }

  bool remove(String name, {int quantity = 1}) {
    final key = name.trim().toLowerCase();
    final current = _items[key];
    if (current == null) return false;
    if (current <= quantity) {
      _items.remove(key);
    } else {
      _items[key] = current - quantity;
    }
    return true;
  }

  List<String> sortedNames() {
    final names = _items.keys.toList();
    names.sort((a, b) {
      final byCount = _items[b]!.compareTo(_items[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
    return names;
  }
}
''',
  'tools/weekly_report.py': r'''
"""Summarise daily step counts into a weekly report."""

from statistics import mean


def weekly_average(days):
    if not days:
        return 0
    return round(mean(days), 1)


def best_day(days, names):
    best_index = 0
    for index, value in enumerate(days):
        if value > days[best_index]:
            best_index = index
    return names[best_index]


def report(days, names, goal=8000):
    lines = []
    for name, value in zip(names, days):
        mark = "ok" if value >= goal else "below goal"
        lines.append(f"{name}: {value} ({mark})")
    lines.append(f"Average: {weekly_average(days)}")
    lines.append(f"Best day: {best_day(days, names)}")
    return "\n".join(lines)
''',
  'docs/GUIDE.md': '''
# Example project

This project exists only to practise with ExplainMyCode without a network.

## Shopping list

The `ShoppingList` class keeps item names in lower case and adds up
quantities. Removing more items than stored deletes the entry.

## Weekly report

The report marks every day below the goal and prints the average and the
best day. An empty week has an average of zero.

## How to study

Open a card, answer in your head or out loud, then reveal the source.
Rate yourself honestly: the next review date depends on it.
''',
};

String get _sampleCommit => fnv64(sampleFiles.values.join()).padRight(40, '0');

/// Installs the example project once and generates its cards. Returns the
/// repository id.
Future<int> installSampleProject(
  LibraryRepository library,
  CardRepository cards,
) async {
  final existing = await library.repository(sampleRepoId);
  final commit = _sampleCommit;
  if (existing?.activeCommit == commit) return sampleRepoId;
  final files = [
    for (final MapEntry(:key, :value) in sampleFiles.entries)
      DownloadedSource(key, fnv64(value).padRight(40, '0'), value.trimLeft()),
  ];
  await library.saveSnapshot(
    metadata: sampleMetadata,
    head: RepoHead(commitSha: commit, treeSha: commit),
    entries: [
      for (final f in files)
        TreeEntry(
          path: f.path,
          type: TreeEntryType.blob,
          mode: '100644',
          sha: f.blobSha,
          size: f.text.length,
        ),
    ],
    complete: true,
    builtIn: true,
  );
  await library.saveSources(sampleRepoId, files);
  await library.activate(sampleRepoId, commit);
  await cards.syncProject(sampleRepoId);
  return sampleRepoId;
}
