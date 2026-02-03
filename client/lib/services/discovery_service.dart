import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/models.dart';

/// UDP 发现服务 - 自动发现局域网内的电脑
class DiscoveryService {
  static const int discoveryPort = 19520;
  static const String discoveryMessage = 'BYSIDE_DISCOVER';
  static const Duration timeout = Duration(seconds: 3);

  RawDatagramSocket? _socket;
  final StreamController<DiscoveredDevice> _deviceController =
      StreamController<DiscoveredDevice>.broadcast();

  /// 发现的设备流
  Stream<DiscoveredDevice> get deviceStream => _deviceController.stream;

  /// 开始发现设备
  Future<List<DiscoveredDevice>> discoverDevices() async {
    final devices = <DiscoveredDevice>[];
    final completer = Completer<List<DiscoveredDevice>>();

    try {
      // 绑定到任意可用端口
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      _socket!.broadcastEnabled = true;

      // 监听响应
      _socket!.listen((event) {
        if (event == RawSocketEvent.read) {
          final datagram = _socket!.receive();
          if (datagram != null) {
            try {
              final message = utf8.decode(datagram.data);
              final json = jsonDecode(message) as Map<String, dynamic>;

              if (json['type'] == 'BYSIDE_RESPONSE') {
                final device = DiscoveredDevice.fromJson(json);
                // 避免重复
                if (!devices.any((d) => d.ip == device.ip)) {
                  devices.add(device);
                  _deviceController.add(device);
                }
              }
            } catch (e) {
              // 忽略无效响应
            }
          }
        }
      });

      // 发送广播
      final broadcastAddress = InternetAddress('255.255.255.255');
      final data = utf8.encode(discoveryMessage);
      _socket!.send(data, broadcastAddress, discoveryPort);

      // 等待响应
      await Future.delayed(timeout);

      // 关闭 socket
      _socket?.close();
      _socket = null;

      if (!completer.isCompleted) {
        completer.complete(devices);
      }
    } catch (e) {
      _socket?.close();
      _socket = null;
      if (!completer.isCompleted) {
        completer.complete(devices);
      }
    }

    return completer.future;
  }

  /// 停止发现
  void stop() {
    _socket?.close();
    _socket = null;
  }

  void dispose() {
    stop();
    _deviceController.close();
  }
}
