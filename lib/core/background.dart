import 'dart:isolate';

/// Runs a pure computation and returns its result. The computation may run in
/// another isolate, so it must capture only plain data (strings, numbers,
/// lists, maps and simple objects), never a database or a provider.
typedef BackgroundRunner = Future<R> Function<R>(R Function() task);

/// Runs [task] in a short-lived isolate, so the UI isolate keeps drawing.
Future<R> runInIsolate<R>(R Function() task) => Isolate.run(task);

/// Runs [task] with [runner] when [size] is above [threshold], otherwise at
/// once on the calling isolate. Small inputs gain nothing from another
/// isolate, and widget tests run in a fake event loop in which a reply from
/// another isolate never arrives.
Future<R> runSized<R>(
  BackgroundRunner runner,
  R Function() task, {
  required int size,
  required int threshold,
}) => size > threshold ? runner(task) : Future.sync(task);
