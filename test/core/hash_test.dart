import 'package:explain_my_code/core/hash.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('fnv64 matches reference values and is always 16 hex digits', () {
    expect(fnv64(''), 'cbf29ce484222325');
    expect(fnv64('a'), 'af63dc4c8601ec8c');
    for (var i = 0; i < 2000; i++) {
      expect(fnv64('key $i'), matches(RegExp(r'^[0-9a-f]{16}$')));
    }
  });

  test('seeded random is reproducible', () {
    expect(
      SeededRandom('x').shuffled([1, 2, 3, 4, 5]),
      SeededRandom('x').shuffled([1, 2, 3, 4, 5]),
    );
    for (var i = 0; i < 500; i++) {
      SeededRandom('seed $i').nextInt(7);
    }
  });
}
