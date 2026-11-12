import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:esp32_setup/models/esp_device.dart';
import 'package:esp32_setup/services/real_baby_cry_device_adapter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Wi-Fi confirmation must match the request and device', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final adapter = RealBabyCryDeviceAdapter(
      brokerUri: server.address.address,
      brokerPort: server.port,
    );
    addTearDown(() async {
      adapter.dispose();
      await server.close();
    });
    final socket = await server.first;
    addTearDown(socket.destroy);
    final subscribed = Completer<void>();
    final commands = StreamController<Map<String, dynamic>>();
    addTearDown(commands.close);
    final bytes = <int>[];
    socket.listen((chunk) {
      bytes.addAll(chunk);
      while (bytes.length >= 2) {
        var size = 0;
        var multiplier = 1;
        var offset = 1;
        int digit;
        do {
          if (offset == bytes.length) return;
          digit = bytes[offset++];
          size += (digit & 127) * multiplier;
          multiplier *= 128;
        } while ((digit & 128) != 0);
        if (bytes.length < offset + size) return;

        final type = bytes.first >> 4;
        final body = bytes.sublist(offset, offset + size);
        bytes.removeRange(0, offset + size);
        switch (type) {
          case 1:
            socket.add([0x20, 2, 0, 0]);
          case 8:
            socket.add([0x90, 3, body[0], body[1], 1]);
            if (utf8.decode(body.sublist(4, body.length - 1)) ==
                'smartcry/+/config/result') {
              subscribed.complete();
            }
          case 3:
            final topicLength = body[0] * 256 + body[1];
            final packetId = topicLength + 2;
            socket.add([0x40, 2, body[packetId], body[packetId + 1]]);
            commands.add(
              jsonDecode(utf8.decode(body.sublist(packetId + 2)))
                  as Map<String, dynamic>,
            );
        }
      }
    });

    void publish(String topic, Map<String, dynamic> payload) {
      final topicBytes = utf8.encode(topic);
      final data = [
        0,
        topicBytes.length,
        ...topicBytes,
        ...utf8.encode(jsonEncode(payload)),
      ];
      socket.add([0x30, data.length, ...data]);
    }

    await subscribed.future;
    await adapter.connect(
      const EspDevice(id: 'SmartCry-01', name: 'SmartCry', rssi: -50),
    );
    final commandStream = StreamIterator(commands.stream);
    addTearDown(commandStream.cancel);
    final attempt = adapter.provisionWifi(
      ssid: 'Wi-Fi mới',
      password: ' pass ',
    );
    var completed = false;
    final observed = attempt.then((ip) {
      completed = true;
      return ip;
    });
    expect(await commandStream.moveNext(), isTrue);
    final request = commandStream.current;
    expect(request['ssid'], 'Wi-Fi mới');
    expect(request['pass'], ' pass ');
    final id = request['request_id'] as String;

    publish('smartcry/SmartCry-01/status', {'ip': '192.168.1.10'});
    publish('smartcry/SmartCry-01/config/result', {
      'request_id': 'older-request',
      'success': true,
      'ip': '192.168.1.11',
    });
    publish('smartcry/another-device/config/result', {
      'request_id': id,
      'success': true,
      'ip': '192.168.1.12',
    });
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(completed, isFalse);

    publish('smartcry/SmartCry-01/config/result', {
      'request_id': id,
      'success': true,
      'ip': '192.168.1.27',
    });
    expect(await observed, '192.168.1.27');
  });
}
