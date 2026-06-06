import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

/// WebSocket 服务 - 与 PC 端通讯
class WebSocketService {
  WebSocketChannel? _channel;
  final StreamController<Map<String, dynamic>> _messageController =
      StreamController<Map<String, dynamic>>.broadcast();

  final Map<String, Completer<Map<String, dynamic>>> _pendingRequests = {};
  int _requestId = 0;

  bool _isConnected = false;
  String? _currentUrl;
  bool _isActivelyDisconnecting = false;

  /// 是否已连接
  bool get isConnected => _isConnected;

  /// 当前连接的 URL
  String? get currentUrl => _currentUrl;

  /// 消息流
  Stream<Map<String, dynamic>> get messageStream => _messageController.stream;

  /// 连接到服务器
  Future<bool> connect(String url) async {
    try {
      disconnect();

      _channel = WebSocketChannel.connect(Uri.parse(url));

      // 等待连接建立
      await _channel!.ready;

      _isConnected = true;
      _currentUrl = url;

      // 监听消息
      _channel!.stream.listen(
        (data) {
          try {
            final message = jsonDecode(data as String) as Map<String, dynamic>;
            _handleMessage(message);
          } catch (e) {
            print('[WebSocket] 解析消息失败: $e');
          }
        },
        onError: (error) {
          print('[WebSocket] 错误: $error');
          _isConnected = false;
          if (!_isActivelyDisconnecting) {
            _messageController.add({'action': 'connection_closed'});
          }
        },
        onDone: () {
          print('[WebSocket] 连接关闭');
          _isConnected = false;
          if (!_isActivelyDisconnecting) {
            _messageController.add({'action': 'connection_closed'});
          }
        },
      );

      print('[WebSocket] 已连接到: $url');
      return true;
    } catch (e) {
      print('[WebSocket] 连接失败: $e');
      _isConnected = false;
      return false;
    }
  }

  /// 断开连接
  void disconnect() {
    _isActivelyDisconnecting = true;
    _channel?.sink.close();
    _channel = null;
    _isConnected = false;
    _currentUrl = null;
    _isActivelyDisconnecting = false;

    // 清理待处理的请求
    for (final completer in _pendingRequests.values) {
      if (!completer.isCompleted) {
        completer.completeError('Connection closed');
      }
    }
    _pendingRequests.clear();
  }

  /// 处理收到的消息
  void _handleMessage(Map<String, dynamic> message) {
    final id = message['id'] as String?;

    // 如果有对应的待处理请求，完成它
    if (id != null && _pendingRequests.containsKey(id)) {
      final completer = _pendingRequests.remove(id)!;
      if (!completer.isCompleted) {
        completer.complete(message);
      }
    }

    // 广播消息
    _messageController.add(message);
  }

  /// 发送请求并等待响应
  Future<Map<String, dynamic>> request(
    String action, {
    Map<String, dynamic>? payload,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    if (!_isConnected || _channel == null) {
      throw Exception('Not connected');
    }

    final id = 'req-${++_requestId}';
    final completer = Completer<Map<String, dynamic>>();
    _pendingRequests[id] = completer;

    final message = {
      'action': action,
      'id': id,
      if (payload != null) 'payload': payload,
    };

    _channel!.sink.add(jsonEncode(message));

    // 超时处理
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pendingRequests.remove(id);
        throw TimeoutException('Request timeout: $action');
      },
    );
  }

  /// 发送消息（不等待响应）
  void send(String action, {Map<String, dynamic>? payload}) {
    if (!_isConnected || _channel == null) return;

    final message = {'action': action, if (payload != null) 'payload': payload};

    _channel!.sink.add(jsonEncode(message));
  }

  void dispose() {
    disconnect();
    _messageController.close();
  }
}
