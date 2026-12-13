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
  }) : _client = HttpClient()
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
    HttpClientRequest? request;
    var cancelled = false;
    final sub = cancel?.whenCancelled.asStream().listen((_) {
      cancelled = true;
      request?.abort(const CancelledException());
    });
    try {
      return await _perform(uri, headers, maxBytes, (r) => request = r).timeout(
        totalTimeout,
        onTimeout: () {
          request?.abort(TimeoutException('total'));
          throw const TransportException(TransportFailure.timeout);
        },
      );
    } on TransportException {
      rethrow;
    } on Object catch (error) {
      if (cancelled) {
        throw const TransportException(TransportFailure.cancelled);
      }
      if (error is TimeoutException) {
        throw const TransportException(TransportFailure.timeout);
      }
      throw const TransportException(TransportFailure.network);
    } finally {
      await sub?.cancel();
    }
  }

  Future<TransportResponse> _perform(
    Uri uri,
    Map<String, String> headers,
    int maxBytes,
    void Function(HttpClientRequest) onRequest,
  ) async {
    final request = await _client.getUrl(uri);
    onRequest(request);
    request.followRedirects = false;
    request.persistentConnection = true;
    headers.forEach(request.headers.set);
    final response = await request.close();
    final declared = response.contentLength;
    if (declared > maxBytes &&
        response.compressionState !=
            HttpClientResponseCompressionState.decompressed) {
      request.abort();
      throw const TransportException(TransportFailure.tooLarge);
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (builder.length + chunk.length > maxBytes) {
        request.abort();
        throw const TransportException(TransportFailure.tooLarge);
      }
      builder.add(chunk);
    }
    final lowerHeaders = <String, String>{};
    response.headers.forEach((name, values) {
      lowerHeaders[name.toLowerCase()] = values.join(', ');
    });
    return TransportResponse(
      response.statusCode,
      lowerHeaders,
      builder.takeBytes(),
    );
  }

  @override
  void close() => _client.close(force: true);
}
