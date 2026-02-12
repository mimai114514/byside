import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:crypto/crypto.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// OBS WebSocket 服务 (v5.x 协议)
class ObsService {
  WebSocketChannel? _channel;

  // 广播所有从服务器收到的消息 (除了 Op 7 RequestResponse)
  final StreamController<Map<String, dynamic>> _eventController =
      StreamController<Map<String, dynamic>>.broadcast();

  // 存储待处理的请求 (RequestId -> Completer)
  final Map<String, Completer<Map<String, dynamic>>> _pendingRequests = {};
  int _requestId = 0;

  bool _isConnected = false;
  bool _isAuthenticated = false;

  bool get isConnected => _isConnected;
  bool get isAuthenticated => _isAuthenticated;

  Stream<Map<String, dynamic>> get eventStream => _eventController.stream;

  /// 连接到 OBS WebSocket
  Future<bool> connect(String host, int port, {String? password}) async {
    final url = 'ws://$host:$port';
    try {
      disconnect();

      log('[OBS] Connecting to $url...');
      _channel = WebSocketChannel.connect(Uri.parse(url));

      await _channel!.ready;
      _isConnected = true;

      _channel!.stream.listen(
        (data) {
          try {
            final message = jsonDecode(data as String) as Map<String, dynamic>;
            _handleMessage(message);
          } catch (e) {
            log('[OBS] Failed to parse message: $e');
          }
        },
        onError: (error) {
          log('[OBS] WebSocket Error: $error');
          _disconnectCleanup();
        },
        onDone: () {
          log('[OBS] WebSocket Closed');
          _disconnectCleanup();
        },
      );

      // 1. 等待 Hello (Op 0)
      final helloCompleter = Completer<Map<String, dynamic>>();
      final subscription = _eventController.stream.listen((msg) {
        if (msg['op'] == 0) {
          helloCompleter.complete(msg);
        }
      });

      final helloMsg = await helloCompleter.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          subscription.cancel();
          throw TimeoutException('Wait for Hello timeout');
        },
      );
      subscription.cancel();

      // 2. 发送 Identify (Op 1) 并等待 Identified (Op 2)
      return await _authenticate(helloMsg['d'], password);
    } catch (e) {
      log('[OBS] Connection failed: $e');
      _disconnectCleanup();
      return false;
    }
  }

  /// 处理认证流程
  Future<bool> _authenticate(
    Map<String, dynamic> helloData,
    String? password,
  ) async {
    final authRequired = helloData['authentication'] != null;
    String? authToken;

    if (authRequired) {
      if (password == null || password.isEmpty) {
        log('[OBS] Authentication required but no password provided');
        return false;
      }

      final authData = helloData['authentication'];
      final challenge = authData['challenge'] as String;
      final salt = authData['salt'] as String;
      authToken = _generateSecret(password, salt, challenge);
    }

    // 准备 Identify 数据
    final identifyData = {
      'rpcVersion': 1,
      if (authToken != null) 'authentication': authToken,
      'eventSubscriptions': 33, // General (1) | Outputs (32) = 33
    };

    // 发送 Identify (Op 1)
    _sendOp(1, identifyData);

    // 等待 Identified (Op 2)
    final identifiedCompleter = Completer<bool>();
    final subscription = _eventController.stream.listen((msg) {
      if (msg['op'] == 2) {
        identifiedCompleter.complete(true);
      }
    });

    try {
      await identifiedCompleter.future.timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          throw TimeoutException('Wait for Identified timeout');
        },
      );
      subscription.cancel();
      _isAuthenticated = true;
      log('[OBS] Authenticated successfully');
      return true;
    } catch (e) {
      subscription.cancel();
      log('[OBS] Authentication failed: $e');
      return false;
    }
  }

  /// 生成认证密钥
  String _generateSecret(String password, String salt, String challenge) {
    // 1. SHA256(password + salt)
    final secretString = password + salt;
    final secretHash = sha256.convert(utf8.encode(secretString));
    final secretBase64 = base64.encode(secretHash.bytes);

    // 2. SHA256(Base64(secret) + challenge)
    final authResponseString = secretBase64 + challenge;
    final authResponseHash = sha256.convert(utf8.encode(authResponseString));
    final authResponseBase64 = base64.encode(authResponseHash.bytes);

    return authResponseBase64;
  }

  /// 发送 OpCode 消息
  void _sendOp(int opCode, Map<String, dynamic> data) {
    if (_channel == null) return;
    final message = {'op': opCode, 'd': data};
    _channel!.sink.add(jsonEncode(message));
  }

  /// 发送 Request (Op 6)
  Future<Map<String, dynamic>> request(
    String requestType, {
    Map<String, dynamic>? requestData,
  }) async {
    if (!_isConnected) {
      throw Exception('Not connected');
    }

    final requestId = 'req-${++_requestId}';
    final completer = Completer<Map<String, dynamic>>();
    _pendingRequests[requestId] = completer;

    final message = {
      'op': 6, // Request
      'd': {
        'requestType': requestType,
        'requestId': requestId,
        if (requestData != null) 'requestData': requestData,
      },
    };

    _channel!.sink.add(jsonEncode(message));

    return completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () {
        _pendingRequests.remove(requestId);
        throw TimeoutException('Request timeout: $requestType');
      },
    );
  }

  /// 处理消息分发
  void _handleMessage(Map<String, dynamic> message) {
    final op = message['op'] as int?;

    // Op 7: RequestResponse
    if (op == 7) {
      final d = message['d'];
      final requestId = d['requestId'] as String?;
      if (requestId != null && _pendingRequests.containsKey(requestId)) {
        final completer = _pendingRequests.remove(requestId)!;
        final requestStatus = d['requestStatus'] as Map<String, dynamic>;

        if (requestStatus['result'] == true) {
          completer.complete(d['responseData'] as Map<String, dynamic>? ?? {});
        } else {
          completer.completeError('OBS Error: ${requestStatus['code']}');
        }
      }
      return;
    }

    // Op 0 (Hello), Op 2 (Identified), Op 5 (Event) -> 广播
    _eventController.add(message);
  }

  void _disconnectCleanup() {
    _isConnected = false;
    _isAuthenticated = false;
    _channel = null;

    for (final completer in _pendingRequests.values) {
      if (!completer.isCompleted) {
        completer.completeError('Connection closed');
      }
    }
    _pendingRequests.clear();
    // 广播断开事件 - 使用 op -1
    _eventController.add({'op': -1, 'type': 'Disconnected'});
  }

  void disconnect() {
    _channel?.sink.close();
    _disconnectCleanup();
  }

  void dispose() {
    disconnect();
    _eventController.close();
  }

  // ==================== 快捷 API 方法 ====================

  // --- 录像控制 ---

  Future<bool> getRecordStatus() async {
    final res = await request('GetRecordStatus');
    return res['outputActive'] as bool;
  }

  Future<String> getRecordTimecode() async {
    final res = await request('GetRecordStatus');
    return res['outputTimecode'] as String;
  }

  Future<void> startRecord() async {
    await request('StartRecord');
  }

  Future<void> stopRecord() async {
    await request('StopRecord');
  }

  Future<void> toggleRecord() async {
    await request('ToggleRecord');
  }

  Future<void> pauseRecord() async {
    await request('PauseRecord');
  }

  Future<void> resumeRecord() async {
    await request('ResumeRecord');
  }

  // --- 回录缓冲 (Replay Buffer) 控制 ---

  Future<bool> getReplayBufferStatus() async {
    final res = await request('GetReplayBufferStatus');
    return res['outputActive'] as bool;
  }

  Future<void> startReplayBuffer() async {
    await request('StartReplayBuffer');
  }

  Future<void> stopReplayBuffer() async {
    await request('StopReplayBuffer');
  }

  Future<void> toggleReplayBuffer() async {
    await request('ToggleReplayBuffer');
  }

  Future<void> saveReplayBuffer() async {
    await request('SaveReplayBuffer');
  }
}
