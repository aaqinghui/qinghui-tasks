import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:qinghui_tasks/platform/agent_connectivity.dart';

void main() {
  test('connectivity probe checks the configured endpoint host', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final sockets = <Socket>[];
    server.listen((socket) {
      sockets.add(socket);
    });
    addTearDown(() async {
      for (final socket in sockets) {
        socket.destroy();
      }
      await server.close();
    });

    const probe = AgentConnectivityProbe(timeout: Duration(milliseconds: 400));
    expect(
      await probe.isReachable('http://127.0.0.1:${server.port}/v1'),
      isTrue,
    );

    final closedPortServer = await ServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
    );
    final closedPort = closedPortServer.port;
    await closedPortServer.close();
    expect(await probe.isReachable('http://127.0.0.1:$closedPort/v1'), isFalse);
    expect(await probe.isReachable('not a url'), isFalse);
    expect(await probe.isReachable('ftp://example.com'), isFalse);
    expect(await probe.isReachable(''), isFalse);
  });
}
