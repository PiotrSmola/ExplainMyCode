import 'dart:async';

import 'package:explain_my_code/core/cancel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a listener runs once, after cancel returns', () async {
    final token = CancelToken();
    var calls = 0;
    token.onCancel(() => calls++);
    expect(token.listenerCount, 1);

    token.cancel();
    expect(calls, 0, reason: 'like a callback on whenCancelled');
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    expect(token.listenerCount, 0);

    token.cancel();
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
  });

  test('a listener taken back is neither called nor kept', () async {
    final token = CancelToken();
    final calls = <String>[];
    final remove = token.onCancel(() => calls.add('removed'));
    token.onCancel(() => calls.add('kept'));
    remove();
    expect(token.listenerCount, 1);

    token.cancel();
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['kept']);
  });

  test('a listener added after the cancel still runs', () async {
    final token = CancelToken()..cancel();
    var calls = 0;
    token.onCancel(() => calls++);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    expect(token.listenerCount, 0);
  });

  test('a listener that throws does not stop the others', () async {
    final token = CancelToken();
    final errors = <Object>[];
    var calls = 0;
    runZonedGuarded(
      () => token.onCancel(() => throw StateError('failed')),
      (error, _) => errors.add(error),
    );
    token.onCancel(() => calls++);

    token.cancel();
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    expect(errors, [isA<StateError>()]);
  });
}
