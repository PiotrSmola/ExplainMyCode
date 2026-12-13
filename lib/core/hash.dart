/// 64-bit FNV-1a over UTF-16 code units, as 16 hex digits. Used for stable
/// identifiers and content deduplication, not for security.
String fnv64(String input) {
  var hash = 0xcbf29ce484222325;
  const prime = 0x100000001b3;
  for (final unit in input.codeUnits) {
    hash ^= unit;
    hash = (hash * prime) & 0xFFFFFFFFFFFFFFFF;
  }
  // Native ints are signed, so print both 32-bit halves separately.
  final high = (hash >> 32) & 0xFFFFFFFF;
  final low = hash & 0xFFFFFFFF;
  return high.toRadixString(16).padLeft(8, '0') +
      low.toRadixString(16).padLeft(8, '0');
}

/// Small deterministic generator for reproducible choices.
class SeededRandom {
  SeededRandom(String seed)
    : _state = int.parse(fnv64(seed).substring(0, 12), radix: 16) | 1;

  int _state;

  int nextInt(int max) {
    _state = (_state * 25214903917 + 11) & 0xFFFFFFFFFFFF;
    return (_state >> 16) % max;
  }

  List<T> shuffled<T>(List<T> items) {
    final copy = [...items];
    for (var i = copy.length - 1; i > 0; i--) {
      final j = nextInt(i + 1);
      final tmp = copy[i];
      copy[i] = copy[j];
      copy[j] = tmp;
    }
    return copy;
  }
}
