import 'dart:async';
import 'dart:io';

import 'package:explain_my_code/core/cancel.dart';
import 'package:explain_my_code/core/net/http_transport.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer server;
  late Uri uri;
  late Completer<void> connected;
  var requests = 0;

  /// A client whose connections are made only once [connected] completes,
  /// like a slow DNS lookup or handshake.
  HttpClient slowClient() =>
      HttpClient()
        ..connectionFactory = (url, proxyHost, proxyPort) async {
          await connected.future;
          return Socket.startConnect(url.host, url.port);
        };

  /// Result of [call], or 'still waiting' when it does not end in time.
  Future<Object> outcome(Future<TransportResponse> call) => call
      .then<Object>((r) => r, onError: (Object e) => e)
      .timeout(const Duration(seconds: 2), onTimeout: () => 'still waiting');

  Matcher fails(TransportFailure failure) =>
      isA<TransportException>().having((e) => e.failure, 'failure', failure);

  setUp(() async {
    requests = 0;
    connected = Completer<void>();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      requests++;
      request.response
        ..headers.contentType = ContentType.json
        ..write('{"ok": true}')
        ..close();
    });
    uri = Uri.parse('http://${server.address.address}:${server.port}/tree');
  });
  tearDown(() async {
    if (!connected.isCompleted) connected.complete();
    await server.close(force: true);
  });

  test('a normal request returns the body', () async {
    final transport = IoHttpTransport();
    addTearDown(transport.close);
    final response = await transport.get(uri, const {}, maxBytes: 1000);
    expect(response.status, 200);
    expect(String.fromCharCodes(response.body), '{"ok": true}');
    expect(requests, 1);
  });

  test('a cancel while connecting ends the call and sends nothing', () async {
    final transport = IoHttpTransport(client: slowClient());
    addTearDown(transport.close);
    final cancel = CancelToken();
    final call = transport.get(uri, const {}, maxBytes: 1000, cancel: cancel);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    cancel.cancel();
    expect(await outcome(call), fails(TransportFailure.cancelled));

    // The connection is made later; the request must not go out.
    connected.complete();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(requests, 0);
  });

  test('the total timeout while connecting sends nothing later', () async {
    final transport = IoHttpTransport(
      client: slowClient(),
      totalTimeout: const Duration(milliseconds: 100),
    );
    addTearDown(transport.close);
    final call = transport.get(uri, const {}, maxBytes: 1000);
    expect(await outcome(call), fails(TransportFailure.timeout));

    connected.complete();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(requests, 0);
  });

  test('a cancel before the call sends nothing', () async {
    final transport = IoHttpTransport();
    addTearDown(transport.close);
    final cancel = CancelToken()..cancel();
    final call = transport.get(uri, const {}, maxBytes: 1000, cancel: cancel);
    expect(await outcome(call), fails(TransportFailure.cancelled));
    expect(requests, 0);
  });

  group('a body that stalls after the headers', () {
    late ServerSocket stalling;
    late Uri stallingUri;
    late Completer<void> answered;
    late Completer<void> closed;

    setUp(() async {
      answered = Completer<void>();
      closed = Completer<void>();
      stalling = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      stalling.listen((socket) {
        void end([Object? _]) {
          if (!closed.isCompleted) closed.complete();
          socket.destroy();
        }

        socket.listen(
          (_) async {
            if (answered.isCompleted) return;
            // Headers and the start of a 1000 byte body, then nothing more.
            socket.write(
              'HTTP/1.1 200 OK\r\n'
              'Content-Type: application/json\r\n'
              'Content-Length: 1000\r\n'
              '\r\n'
              '{"tree": [',
            );
            await socket.flush();
            if (!answered.isCompleted) answered.complete();
          },
          onDone: end,
          onError: end,
        );
      });
      stallingUri = Uri.parse('http://127.0.0.1:${stalling.port}/tree');
    });
    tearDown(() => stalling.close());

    /// Whether the client closes the connection soon.
    Future<String> connection() => closed.future
        .then((_) => 'closed')
        .timeout(const Duration(seconds: 2), onTimeout: () => 'still open');

    /// Gives the client time to read the headers and wait for the body.
    Future<void> headersRead() async {
      await answered.future;
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }

    test('a cancel ends the call and closes the connection', () async {
      final transport = IoHttpTransport();
      addTearDown(transport.close);
      final cancel = CancelToken();
      final call = transport.get(
        stallingUri,
        const {},
        maxBytes: 100000,
        cancel: cancel,
      );
      await headersRead();
      cancel.cancel();
      expect(await outcome(call), fails(TransportFailure.cancelled));
      expect(await connection(), 'closed');
    });

    test('the total timeout ends the call and closes the connection', () async {
      final transport = IoHttpTransport(
        totalTimeout: const Duration(milliseconds: 500),
      );
      addTearDown(transport.close);
      final call = transport.get(stallingUri, const {}, maxBytes: 100000);
      await headersRead();
      expect(await outcome(call), fails(TransportFailure.timeout));
      expect(await connection(), 'closed');
    });

    test('a body declared too large closes the connection', () async {
      final transport = IoHttpTransport();
      addTearDown(transport.close);
      final call = transport.get(stallingUri, const {}, maxBytes: 100);
      expect(await outcome(call), fails(TransportFailure.tooLarge));
      expect(await connection(), 'closed');
    });
  });
}
