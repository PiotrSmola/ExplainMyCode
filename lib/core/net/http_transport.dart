import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../cancel.dart';

class TransportResponse {
  const TransportResponse(this.status, this.headers, this.body);

  final int status;

  /// Header names in lower case.
  final Map<String, String> headers;
  final Uint8List body;
}

enum TransportFailure { network, timeout, tooLarge, cancelled }

class TransportException implements Exception {
  const TransportException(this.failure);

  final TransportFailure failure;

  @override
  String toString() => 'TransportException($failure)';
}

/// Minimal GET-only HTTP boundary, replaced by a fake in tests.
abstract interface class HttpTransport {
  /// Performs one GET without following redirects. Fails with
  /// [TransportException] when the body exceeds [maxBytes] after
  /// decompression, on timeout, cancellation or network errors.
  Future<TransportResponse> get(
    Uri uri,
    Map<String, String> headers, {
    required int maxBytes,
    CancelToken? cancel,
  });

  void close();
}

class IoHttpTransport implements HttpTransport {
  IoHttpTransport({
    this.connectTimeout = const Duration(seconds: 15),
    this.totalTimeout = const Duration(seconds: 45),
    HttpClient? client,
  }) : _client = (client ?? HttpClient())
         ..connectionTimeout = connectTimeout
         ..idleTimeout = const Duration(seconds: 15)
         ..autoUncompress = true;

  final Duration connectTimeout;
  final Duration totalTimeout;
  final HttpClient _client;

  @override
  Future<TransportResponse> get(
    Uri uri,
    Map<String, String> headers, {
    required int maxBytes,
    CancelToken? cancel,
  }) async {
    if (cancel?.isCancelled ?? false) {
      throw const TransportException(TransportFailure.cancelled);
    }
    final attempt = _Attempt();
    final sub = cancel?.whenCancelled.asStream().listen(
      (_) => attempt.stop(TransportFailure.cancelled),
    );
    final deadline = Timer(
      totalTimeout,
      () => attempt.stop(TransportFailure.timeout),
    );
    try {
      // A cancel or the deadline ends the call at once, also while the
      // connection is still being made and there is no request to abort.
      return await Future.any([
        _perform(uri, headers, maxBytes, attempt),
        attempt.stopped,
      ]);
    } on TransportException {
      rethrow;
    } on Object catch (error) {
      if (attempt.failure case final failure?) {
        throw TransportException(failure);
      }
      if (error is TimeoutException) {
        throw const TransportException(TransportFailure.timeout);
      }
      throw const TransportException(TransportFailure.network);
    } finally {
      deadline.cancel();
      await sub?.cancel();
    }
  }

  Future<TransportResponse> _perform(
    Uri uri,
    Map<String, String> headers,
    int maxBytes,
    _Attempt attempt,
  ) async {
    final request = await _client.getUrl(uri);
    // Stopped while connecting: nothing is sent.
    attempt.attach(request);
    request.followRedirects = false;
    request.persistentConnection = true;
    headers.forEach(request.headers.set);
    final response = await request.close();
    final body = await attempt.read(response, maxBytes);
    final lowerHeaders = <String, String>{};
    response.headers.forEach((name, values) {
      lowerHeaders[name.toLowerCase()] = values.join(', ');
    });
    return TransportResponse(response.statusCode, lowerHeaders, body);
  }

  @override
  void close() => _client.close(force: true);
}

/// One GET that a cancel or the deadline can stop at any point.
class _Attempt {
  final _stopped = Completer<Never>();
  HttpClientRequest? _request;

  /// Why the request was stopped, if it was.
  TransportFailure? failure;

  /// Fails as soon as the request is stopped.
  Future<Never> get stopped => _stopped.future;

  void stop(TransportFailure reason) {
    if (failure != null) return;
    failure = reason;
    _request?.abort(TransportException(reason));
    _stopped.completeError(TransportException(reason));
  }

  /// Keeps [request] so that a later stop aborts it; aborts it at once
  /// when the request was stopped while connecting.
  void attach(HttpClientRequest request) {
    _request = request;
    check();
  }

  /// Throws, after aborting the request, when the request was stopped.
  void check() {
    final reason = failure;
    if (reason == null) return;
    _request?.abort(TransportException(reason));
    throw TransportException(reason);
  }

  /// Reads the body of [response], at most [maxBytes].
  ///
  /// Once the response has arrived, aborting the request no longer closes
  /// the connection; only cancelling the body subscription does. So the body
  /// is listened to at once, and a stop cancels the read without waiting for
  /// the next chunk, also when the body stalls.
  Future<Uint8List> read(HttpClientResponse response, int maxBytes) async {
    final builder = BytesBuilder(copy: false);
    final done = Completer<void>();
    void fail(Object error, [StackTrace? stack]) {
      if (!done.isCompleted) done.completeError(error, stack);
    }

    final body = response.listen(
      (chunk) {
        if (builder.length + chunk.length > maxBytes) {
          fail(const TransportException(TransportFailure.tooLarge));
        } else {
          builder.add(chunk);
        }
      },
      onError: fail,
      onDone: () {
        if (!done.isCompleted) done.complete();
      },
      cancelOnError: true,
    );
    try {
      check();
      if (response.contentLength > maxBytes &&
          response.compressionState !=
              HttpClientResponseCompressionState.decompressed) {
        throw const TransportException(TransportFailure.tooLarge);
      }
      await Future.any([done.future, stopped]);
      return builder.takeBytes();
    } finally {
      // Closes the connection unless the whole body was read.
      unawaited(body.cancel());
    }
  }
}
