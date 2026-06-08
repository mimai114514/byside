import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/discovery_service.dart';
import '../services/obs_service.dart';
import '../services/websocket_service.dart';

/// 连接状态枚举
enum AppConnectionState { disconnected, discovering, connecting, connected }

/// 当前活动页面
enum ActivePage { volume, media, performance, obs, spw }

/// 应用状态管理
class AppProvider extends ChangeNotifier {
  final DiscoveryService _discoveryService = DiscoveryService();
  final WebSocketService _wsService = WebSocketService();
  final ObsService _obsService = ObsService();
  StreamSubscription<DiscoveredDevice>? _deviceSub;
  StreamSubscription<Map<String, dynamic>>? _messageSub;

  AppProvider() {
    // 监听设备流，实时更新发现的设备
    _deviceSub = _discoveryService.deviceStream.listen((device) {
      if (!_discoveredDevices.any((d) => d.ip == device.ip)) {
        _discoveredDevices.add(device);
        notifyListeners();
      }
    });

    // 监听来自 Agent 的广播与推送
    _messageSub = _wsService.messageStream.listen((message) {
      final action = message['action'] as String?;
      if (action == 'connection_closed') {
        _handleUnexpectedDisconnect();
      } else if (action == 'spw_status' && message['data'] != null) {
        final data = message['data'] as Map<String, dynamic>;
        
        // 插件推送不包含也不理会封面，直接保留先前通过 SMTC 抓取到的封面
        final existingCover = _mediaInfo?.thumbnailBase64;
        
        _spwMediaInfo = MediaInfo(
          title: data['title'] ?? '',
          artist: data['artist'] ?? '',
          album: data['album'] ?? '',
          isPlaying: data['isPlaying'] == true,
          position: data['position'] ?? 0,
          lyric: data['lyric'] ?? '',
          translation: data['translation'] ?? '',
          isSpwActive: true,
          thumbnailBase64: existingCover,
          customArtist: data['customArtist'] ?? '',
          customDuration: data['customDuration'] ?? 0,
          lrcContent: data['lrcContent'] ?? '',
        );
        notifyListeners();
      }

    });

    // 启动时自动扫描一次（静默）
    _autoDiscover();
  }

  /// 静默自动发现（不更新状态为 discovering）
  Future<void> _autoDiscover() async {
    try {
      await _discoveryService.discoverDevices();
    } catch (e) {
      debugPrint('自动发现失败: $e');
    }
  }

  AppConnectionState _connectionState = AppConnectionState.disconnected;
  List<DiscoveredDevice> _discoveredDevices = [];
  DiscoveredDevice? _connectedDevice;

  // 当前活动页面
  ActivePage _activePage = ActivePage.volume;

  // 音频数据
  List<AudioSession> _audioSessions = [];
  double _masterVolume = 1.0;
  bool _masterMuted = false;

  // 置顶和隐藏的应用（使用 processName 作为标识）
  final Set<String> _pinnedApps = {};
  final Set<String> _hiddenApps = {};

  // 性能数据
  PerformanceInfo? _performanceInfo;
  // 性能历史缓存（30个数据点）
  final List<double> _cpuHistory = [];
  final List<double> _memHistory = [];
  final List<double> _gpuHistory = [];
  static const int _historyMaxLength = 30;

  // 媒体信息
  MediaInfo? _mediaInfo;
  MediaInfo? _spwMediaInfo;

  // 屏幕截图
  Uint8List? _latestScreenshot;

  // 定时器
  Timer? _pageRefreshTimer;
  Timer? _backgroundPerformanceTimer;
  Timer? _obsStatusTimer;

  // OBS 状态
  bool _isObsConnected = false;
  ObsStatus _obsStatus = ObsStatus();
  String _obsUrl = ''; // IP:Port

  // 连接异常断开标记
  bool _wasConnectionLost = false;
  bool get wasConnectionLost => _wasConnectionLost;
  void clearConnectionLost() {
    _wasConnectionLost = false;
  }

  // Getters
  AppConnectionState get connectionState => _connectionState;
  List<DiscoveredDevice> get discoveredDevices => _discoveredDevices;
  DiscoveredDevice? get connectedDevice => _connectedDevice;
  bool get isConnected => _wsService.isConnected;
  ActivePage get activePage => _activePage;

  List<AudioSession> get audioSessions => _audioSessions;
  double get masterVolume => _masterVolume;
  bool get masterMuted => _masterMuted;

  /// 获取可见的音频会话（排除隐藏的和无效的，置顶的排在前面）
  List<AudioSession> get visibleAudioSessions {
    final visible = _audioSessions
        .where(
          (s) =>
              !_hiddenApps.contains(s.processName) && s.displayName.isNotEmpty,
        ) // 排除没有标题的僵尸会话
        .toList();

    // 置顶的排在前面
    visible.sort((a, b) {
      final aPinned = _pinnedApps.contains(a.processName);
      final bPinned = _pinnedApps.contains(b.processName);
      if (aPinned && !bPinned) return -1;
      if (!aPinned && bPinned) return 1;
      return 0;
    });

    return visible;
  }

  /// 获取隐藏的音频会话
  List<AudioSession> get hiddenAudioSessions {
    return _audioSessions
        .where((s) => _hiddenApps.contains(s.processName))
        .toList();
  }

  /// 检查应用是否被置顶
  bool isAppPinned(String processName) => _pinnedApps.contains(processName);

  /// 检查应用是否被隐藏
  bool isAppHidden(String processName) => _hiddenApps.contains(processName);

  /// 置顶/取消置顶应用
  void togglePinApp(String processName) {
    if (_pinnedApps.contains(processName)) {
      _pinnedApps.remove(processName);
    } else {
      _pinnedApps.add(processName);
    }
    notifyListeners();
  }

  /// 隐藏/取消隐藏应用
  void toggleHideApp(String processName) {
    if (_hiddenApps.contains(processName)) {
      _hiddenApps.remove(processName);
    } else {
      // 隐藏时自动取消置顶
      _pinnedApps.remove(processName);
      _hiddenApps.add(processName);
    }
    notifyListeners();
  }

  PerformanceInfo? get performanceInfo => _performanceInfo;
  List<double> get cpuHistory => List.unmodifiable(_cpuHistory);
  List<double> get memHistory => List.unmodifiable(_memHistory);
  List<double> get gpuHistory => List.unmodifiable(_gpuHistory);

  MediaInfo? get mediaInfo => _mediaInfo;
  MediaInfo? get spwMediaInfo => _spwMediaInfo;
  Uint8List? get latestScreenshot => _latestScreenshot;

  bool get isObsConnected => _isObsConnected;
  ObsStatus get obsStatus => _obsStatus;
  String get obsUrl => _obsUrl;

  // ==================== 页面切换 ====================

  /// 设置当前活动页面
  void setActivePage(ActivePage page) {
    if (_activePage == page) return;
    _activePage = page;
    _restartPageRefreshTimer();
    // 切换页面时立即刷新一次
    _refreshCurrentPage();
    notifyListeners();
  }

  /// 刷新当前页面数据
  Future<void> _refreshCurrentPage() async {
    switch (_activePage) {
      case ActivePage.volume:
        await refreshAudioSessions();
        break;
      case ActivePage.media:
        await refreshMediaInfo();
        break;
      case ActivePage.performance:
        await refreshPerformance();
        break;
      case ActivePage.obs:
        if (_isObsConnected) {
          // OBS 页面刷新主要是状态同步，通过定时器或事件处理
          await _refreshObsStatus();
        }
        break;
      case ActivePage.spw:
        await Future.wait([refreshMediaInfo(), refreshSpwMediaInfo()]);
        break;
    }
  }

  // ==================== 设备连接 ====================

  /// 发现设备
  Future<void> discoverDevices() async {
    _connectionState = AppConnectionState.discovering;
    _discoveredDevices = [];
    notifyListeners();

    try {
      await _discoveryService.discoverDevices();
    } catch (e) {
      debugPrint('发现设备失败: $e');
    }

    _connectionState = AppConnectionState.disconnected;
    notifyListeners();
  }

  /// 连接到设备
  Future<bool> connectToDevice(DiscoveredDevice device) async {
    _connectionState = AppConnectionState.connecting;
    notifyListeners();

    final success = await _wsService.connect(device.wsUrl);

    if (success) {
      _connectionState = AppConnectionState.connected;
      _connectedDevice = device;
      _wasConnectionLost = false;
      _startTimers();
      // 初始刷新当前页面
      await _refreshCurrentPage();
    } else {
      _connectionState = AppConnectionState.disconnected;
    }

    notifyListeners();
    return success;
  }

  /// 手动连接到 IP
  Future<bool> connectToIp(String ip, {int port = 19521}) async {
    final device = DiscoveredDevice(name: ip, ip: ip, wsPort: port);
    return connectToDevice(device);
  }

  /// 断开连接
  void disconnect() {
    _stopTimers();
    _wsService.disconnect();
    _connectionState = AppConnectionState.disconnected;
    _connectedDevice = null;
    _audioSessions = [];
    _performanceInfo = null;
    _mediaInfo = null;
    // 保留性能历史缓存
    notifyListeners();
  }

  // ==================== 定时器管理 ====================

  /// 启动所有定时器
  void _startTimers() {
    _restartPageRefreshTimer();
    _startBackgroundPerformanceTimer();
  }

  /// 停止所有定时器
  void _stopTimers() {
    _pageRefreshTimer?.cancel();
    _pageRefreshTimer = null;
    _backgroundPerformanceTimer?.cancel();
    _backgroundPerformanceTimer = null;
    _obsStatusTimer?.cancel();
    _obsStatusTimer = null;
  }

  /// 重启当前页面刷新定时器
  void _restartPageRefreshTimer() {
    _pageRefreshTimer?.cancel();
    _pageRefreshTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (isConnected) {
        _refreshCurrentPage();
      }
    });
  }

  /// 启动后台性能监控定时器（始终运行）
  void _startBackgroundPerformanceTimer() {
    _backgroundPerformanceTimer?.cancel();
    _backgroundPerformanceTimer = Timer.periodic(const Duration(seconds: 2), (
      _,
    ) {
      if (isConnected && _activePage != ActivePage.performance) {
        // 不在性能页时静默获取性能数据
        _fetchPerformanceForHistory();
      }
    });
  }

  /// 静默获取性能数据（仅用于历史缓存）
  Future<void> _fetchPerformanceForHistory() async {
    if (!isConnected) return;

    try {
      final response = await _wsService.request('getPerformance');
      if (response['success'] == true && response['data'] != null) {
        final info = PerformanceInfo.fromJson(
          response['data'] as Map<String, dynamic>,
        );
        _performanceInfo = info;
        _updatePerformanceHistory(info);
        // 后台获取不通知 UI 更新
      }
    } catch (e) {
      debugPrint('后台获取性能信息失败: $e');
    }
  }

  /// 更新性能历史数据
  void _updatePerformanceHistory(PerformanceInfo info) {
    _cpuHistory.add(info.cpuUsage);
    _memHistory.add(info.memoryUsage);
    _gpuHistory.add(info.gpuUsage ?? 0);

    // 保持最大长度
    while (_cpuHistory.length > _historyMaxLength) {
      _cpuHistory.removeAt(0);
    }
    while (_memHistory.length > _historyMaxLength) {
      _memHistory.removeAt(0);
    }
    while (_gpuHistory.length > _historyMaxLength) {
      _gpuHistory.removeAt(0);
    }
  }

  /// 操作后延迟刷新（50ms）
  void _delayedRefresh(Future<void> Function() refreshFn) {
    Future.delayed(const Duration(milliseconds: 50), refreshFn);
  }

  // ==================== 音频控制 ====================

  /// 刷新音频会话列表（同时刷新主音量）
  Future<void> refreshAudioSessions() async {
    if (!isConnected) return;

    // 同时获取音频会话和主音量
    await Future.wait([_fetchAudioSessions(), refreshMasterVolume()]);
  }

  /// 获取音频会话列表
  Future<void> _fetchAudioSessions() async {
    try {
      final response = await _wsService.request('getAudioSessions');
      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as List;
        _audioSessions = data
            .map((e) => AudioSession.fromJson(e as Map<String, dynamic>))
            .toList();
        notifyListeners();
      }
    } catch (e) {
      debugPrint('刷新音频会话失败: $e');
    }
  }

  /// 设置会话音量
  Future<void> setSessionVolume(int processId, double volume) async {
    if (!isConnected) return;

    // 乐观更新
    final index = _audioSessions.indexWhere((s) => s.processId == processId);
    if (index != -1) {
      _audioSessions[index] = _audioSessions[index].copyWith(volume: volume);
      notifyListeners();
    }

    try {
      await _wsService.request(
        'setVolume',
        payload: {'processId': processId, 'volume': volume},
      );
      _delayedRefresh(refreshAudioSessions);
    } catch (e) {
      debugPrint('设置音量失败: $e');
      await refreshAudioSessions();
    }
  }

  /// 设置会话静音
  Future<void> setSessionMute(int processId, bool mute) async {
    if (!isConnected) return;

    final index = _audioSessions.indexWhere((s) => s.processId == processId);
    if (index != -1) {
      _audioSessions[index] = _audioSessions[index].copyWith(isMuted: mute);
      notifyListeners();
    }

    try {
      await _wsService.request(
        'setMute',
        payload: {'processId': processId, 'mute': mute},
      );
      _delayedRefresh(refreshAudioSessions);
    } catch (e) {
      debugPrint('设置静音失败: $e');
      await refreshAudioSessions();
    }
  }

  /// 获取主音量
  Future<void> refreshMasterVolume() async {
    if (!isConnected) return;

    try {
      final response = await _wsService.request('getMasterVolume');
      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;
        _masterVolume = (data['volume'] ?? 1.0).toDouble();
        _masterMuted = data['muted'] ?? false;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('获取主音量失败: $e');
    }
  }

  /// 设置主音量
  Future<void> setMasterVolume(double volume) async {
    if (!isConnected) return;

    _masterVolume = volume;
    notifyListeners();

    try {
      await _wsService.request('setMasterVolume', payload: {'volume': volume});
    } catch (e) {
      debugPrint('设置主音量失败: $e');
    }
  }

  // ==================== 媒体控制 ====================

  // ==================== 媒体控制 ====================

  /// 刷新常规媒体信息
  Future<void> refreshMediaInfo() async {
    if (!isConnected) return;

    try {
      final response = await _wsService.request('getMediaInfo');
      if (response['success'] == true && response['data'] != null) {
        _mediaInfo = MediaInfo.fromJson(
          response['data'] as Map<String, dynamic>,
        );
        notifyListeners();
      } else {
        _mediaInfo = null;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('获取常规媒体信息失败: $e');
    }
  }

  /// 刷新 SPW 媒体信息
  Future<void> refreshSpwMediaInfo() async {
    if (!isConnected) return;

    try {
      final response = await _wsService.request('getMediaInfo', payload: {'isSpw': true});
      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;
        
        // 沿用当前 _mediaInfo 的系统媒体封面
        final existingCover = data['thumbnailBase64'] ?? _mediaInfo?.thumbnailBase64;
        
        _spwMediaInfo = MediaInfo.fromJson({
          ...data,
          if (existingCover != null) 'thumbnailBase64': existingCover,
        });
        notifyListeners();
      } else {
        _spwMediaInfo = null;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('获取 SPW 媒体信息失败: $e');
    }
  }

  Future<void> playPause({bool isSpw = false}) async {
    if (!isConnected) return;
    await _wsService.request('playPause', payload: {'isSpw': isSpw});
    if (isSpw) {
      _delayedRefresh(() async {
        await Future.wait([refreshMediaInfo(), refreshSpwMediaInfo()]);
      });
    } else {
      _delayedRefresh(refreshMediaInfo);
    }
  }

  Future<void> nextTrack({bool isSpw = false}) async {
    if (!isConnected) return;
    await _wsService.request('nextTrack', payload: {'isSpw': isSpw});
    if (isSpw) {
      Future.delayed(const Duration(milliseconds: 500), () async {
        await Future.wait([refreshMediaInfo(), refreshSpwMediaInfo()]);
      });
    } else {
      Future.delayed(const Duration(milliseconds: 500), refreshMediaInfo);
    }
  }

  Future<void> previousTrack({bool isSpw = false}) async {
    if (!isConnected) return;
    await _wsService.request('previousTrack', payload: {'isSpw': isSpw});
    if (isSpw) {
      Future.delayed(const Duration(milliseconds: 500), () async {
        await Future.wait([refreshMediaInfo(), refreshSpwMediaInfo()]);
      });
    } else {
      Future.delayed(const Duration(milliseconds: 500), refreshMediaInfo);
    }
  }

  Future<void> stop({bool isSpw = false}) async {
    if (!isConnected) return;
    await _wsService.request('stop', payload: {'isSpw': isSpw});
    if (isSpw) {
      _delayedRefresh(refreshSpwMediaInfo);
    } else {
      _delayedRefresh(refreshMediaInfo);
    }
  }

  Future<void> seekTo(int positionMs) async {
    if (!isConnected) return;
    try {
      await _wsService.request('seekTo', payload: {'position': positionMs});
      if (_spwMediaInfo != null) {
        _spwMediaInfo = MediaInfo(
          title: _spwMediaInfo!.title,
          artist: _spwMediaInfo!.artist,
          album: _spwMediaInfo!.album,
          thumbnailBase64: _spwMediaInfo!.thumbnailBase64,
          isPlaying: _spwMediaInfo!.isPlaying,
          lyric: _spwMediaInfo!.lyric,
          translation: _spwMediaInfo!.translation,
          position: positionMs,
          isSpwActive: _spwMediaInfo!.isSpwActive,
          customArtist: _spwMediaInfo!.customArtist,
          customDuration: _spwMediaInfo!.customDuration,
          lrcContent: _spwMediaInfo!.lrcContent,
        );
        notifyListeners();
      }
    } catch (e) {
      debugPrint('进度跳转失败: $e');
    }
  }


  // ==================== 性能监控 ====================

  /// 刷新性能信息
  Future<void> refreshPerformance() async {
    if (!isConnected) return;

    try {
      final response = await _wsService.request('getPerformance');
      if (response['success'] == true && response['data'] != null) {
        _performanceInfo = PerformanceInfo.fromJson(
          response['data'] as Map<String, dynamic>,
        );
        _updatePerformanceHistory(_performanceInfo!);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('获取性能信息失败: $e');
    }
  }

  // ==================== 屏幕截图 ====================

  /// 获取屏幕截图
  Future<void> captureScreen({int quality = 75}) async {
    if (!isConnected) return;

    try {
      final response = await _wsService.request(
        'captureScreen',
        payload: {'quality': quality},
        timeout: const Duration(seconds: 30),
      );
      if (response['success'] == true && response['data'] != null) {
        final data = response['data'] as Map<String, dynamic>;
        final base64Image = data['image'] as String?;
        if (base64Image != null) {
          _latestScreenshot = base64Decode(base64Image);
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('屏幕截图失败: $e');
    }
  }

  /// 截取全屏并保存到磁盘和剪贴板
  Future<bool> captureScreenToDisk() async {
    if (!isConnected) return false;

    try {
      final response = await _wsService.request(
        'captureScreenToDiskAndClipboard',
        timeout: const Duration(seconds: 10),
      );
      return response['success'] == true;
    } catch (e) {
      debugPrint('保存截图失败: $e');
      return false;
    }
  }

  // ==================== OBS 控制 ====================

  /// 连接 OBS
  Future<bool> connectToObs(String host, int port, {String? password}) async {
    _obsUrl = '$host:$port';
    final success = await _obsService.connect(host, port, password: password);
    _isObsConnected = success;

    if (success) {
      // 监听事件
      _obsService.eventStream.listen((event) {
        _handleObsEvent(event);
      });
      // 获取初始状态
      await _refreshObsStatus();
      // 启动轮询定时器（用于更新时间码等）
      _startObsStatusTimer();
    } else {
      _stopObsStatusTimer();
    }

    notifyListeners();
    return success;
  }

  /// 断开 OBS
  void disconnectObs() {
    _obsService.disconnect();
    _isObsConnected = false;
    _stopObsStatusTimer();
    notifyListeners();
  }

  void _startObsStatusTimer() {
    _obsStatusTimer?.cancel();
    _obsStatusTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isObsConnected) {
        _refreshObsStatus();
      }
    });
  }

  void _stopObsStatusTimer() {
    _obsStatusTimer?.cancel();
    _obsStatusTimer = null;
  }

  /// 处理 OBS 事件
  void _handleObsEvent(Map<String, dynamic> event) {
    if (event['op'] == -1) {
      // Disconnected event from service
      _isObsConnected = false;
      _stopObsStatusTimer();
      notifyListeners();
      return;
    }

    final d = event['d'];
    final eventType = d['eventType'] as String?;

    if (eventType == 'RecordStateChanged') {
      final active = d['eventData']['outputActive'] as bool;
      final state =
          d['eventData']['outputState']
              as String; // "OBS_WEBSOCKET_OUTPUT_STARTED", etc.
      _obsStatus = _obsStatus.copyWith(
        isRecording: active,
        isRecordingPaused: state == 'OBS_WEBSOCKET_OUTPUT_PAUSED',
      );
      notifyListeners();
    } else if (eventType == 'ReplayBufferStateChanged') {
      final active = d['eventData']['outputActive'] as bool;
      _obsStatus = _obsStatus.copyWith(isReplayBufferActive: active);
      notifyListeners();
    }
  }

  /// 刷新 OBS 状态
  Future<void> _refreshObsStatus() async {
    if (!_isObsConnected) return;

    try {
      // 获取录制状态和时间码
      final recordRes = await _obsService.request('GetRecordStatus');
      final recordActive = recordRes['outputActive'] as bool;
      final recordPaused = recordRes['outputPaused'] as bool;
      final timecode = recordRes['outputTimecode'] as String;

      // 获取回录缓冲状态
      final replayRes = await _obsService.request('GetReplayBufferStatus');
      final replayActive = replayRes['outputActive'] as bool;

      _obsStatus = _obsStatus.copyWith(
        isRecording: recordActive,
        isRecordingPaused: recordPaused,
        recordTimecode: timecode,
        isReplayBufferActive: replayActive,
      );
      notifyListeners();
    } catch (e) {
      debugPrint('刷新 OBS 状态失败: $e');
    }
  }

  Future<void> toggleObsRecord() async {
    if (!_isObsConnected) return;
    await _obsService.toggleRecord();
    _delayedRefresh(_refreshObsStatus);
  }

  Future<void> toggleObsReplayBuffer() async {
    if (!_isObsConnected) return;
    await _obsService.toggleReplayBuffer();
    _delayedRefresh(_refreshObsStatus);
  }

  Future<void> saveObsReplayBuffer() async {
    if (!_isObsConnected) return;
    await _obsService.saveReplayBuffer();
  }

  void _handleUnexpectedDisconnect() {
    disconnect();
    _wasConnectionLost = true;
    notifyListeners();
  }

  void dispose() {
    _stopTimers();
    _obsService.dispose();
    _deviceSub?.cancel();
    _messageSub?.cancel();
    _discoveryService.dispose();
    _wsService.dispose();
    super.dispose();
  }
}
