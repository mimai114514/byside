/// 消息模型类

/// 音频会话信息
class AudioSession {
  final String sessionId;
  final int processId;
  final String processName;
  final String displayName;
  final double volume;
  final bool isMuted;
  final String? iconBase64;

  AudioSession({
    required this.sessionId,
    required this.processId,
    required this.processName,
    required this.displayName,
    required this.volume,
    required this.isMuted,
    this.iconBase64,
  });

  factory AudioSession.fromJson(Map<String, dynamic> json) {
    return AudioSession(
      sessionId: json['sessionId'] ?? '',
      processId: json['processId'] ?? 0,
      processName: json['processName'] ?? '',
      displayName: json['displayName'] ?? '',
      volume: (json['volume'] ?? 0).toDouble(),
      isMuted: json['isMuted'] == true,
      iconBase64: json['iconBase64'],
    );
  }

  AudioSession copyWith({
    String? sessionId,
    int? processId,
    String? processName,
    String? displayName,
    double? volume,
    bool? isMuted,
    String? iconBase64,
  }) {
    return AudioSession(
      sessionId: sessionId ?? this.sessionId,
      processId: processId ?? this.processId,
      processName: processName ?? this.processName,
      displayName: displayName ?? this.displayName,
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      iconBase64: iconBase64 ?? this.iconBase64,
    );
  }
}

/// 系统性能信息
class PerformanceInfo {
  final double cpuUsage;
  final double memoryUsage;
  final double memoryUsedGB;
  final double memoryTotalGB;
  final double? gpuUsage;
  final double? gpuMemoryUsage;

  PerformanceInfo({
    required this.cpuUsage,
    required this.memoryUsage,
    required this.memoryUsedGB,
    required this.memoryTotalGB,
    this.gpuUsage,
    this.gpuMemoryUsage,
  });

  factory PerformanceInfo.fromJson(Map<String, dynamic> json) {
    return PerformanceInfo(
      cpuUsage: (json['cpuUsage'] ?? 0).toDouble(),
      memoryUsage: (json['memoryUsage'] ?? 0).toDouble(),
      memoryUsedGB: (json['memoryUsedGB'] ?? 0).toDouble(),
      memoryTotalGB: (json['memoryTotalGB'] ?? 0).toDouble(),
      gpuUsage: json['gpuUsage']?.toDouble(),
      gpuMemoryUsage: json['gpuMemoryUsage']?.toDouble(),
    );
  }
}

/// 发现的设备信息
class DiscoveredDevice {
  final String name;
  final String ip;
  final int wsPort;

  DiscoveredDevice({
    required this.name,
    required this.ip,
    required this.wsPort,
  });

  factory DiscoveredDevice.fromJson(Map<String, dynamic> json) {
    return DiscoveredDevice(
      name: json['name'] ?? 'Unknown',
      ip: json['ip'] ?? '',
      wsPort: json['wsPort'] ?? 19521,
    );
  }

  String get wsUrl => 'ws://$ip:$wsPort';
}

/// 当前媒体信息
class MediaInfo {
  final String title;
  final String artist;
  final String album;
  final String? thumbnailBase64;
  final bool isPlaying;
  final String lyric;
  final String translation;
  final int position;
  final bool isSpwActive;
  final String customArtist;
  final int customDuration;
  final String lrcContent;

  MediaInfo({
    required this.title,
    required this.artist,
    required this.album,
    this.thumbnailBase64,
    required this.isPlaying,
    this.lyric = '',
    this.translation = '',
    this.position = 0,
    this.isSpwActive = false,
    this.customArtist = '',
    this.customDuration = 0,
    this.lrcContent = '',
  });

  factory MediaInfo.fromJson(Map<String, dynamic> json) {
    return MediaInfo(
      title: json['title'] ?? '',
      artist: json['artist'] ?? '',
      album: json['album'] ?? '',
      thumbnailBase64: json['thumbnailBase64'],
      isPlaying: json['isPlaying'] == true,
      lyric: json['lyric'] ?? '',
      translation: json['translation'] ?? '',
      position: json['position'] ?? 0,
      isSpwActive: json['isSpwActive'] == true,
      customArtist: json['customArtist'] ?? '',
      customDuration: json['customDuration'] ?? 0,
      lrcContent: json['lrcContent'] ?? '',
    );
  }

  bool get hasInfo => title.isNotEmpty || artist.isNotEmpty;
}


/// OBS 状态信息
class ObsStatus {
  final bool isRecording;
  final bool isRecordingPaused;
  final String recordTimecode;
  final bool isReplayBufferActive;

  ObsStatus({
    this.isRecording = false,
    this.isRecordingPaused = false,
    this.recordTimecode = '00:00:00',
    this.isReplayBufferActive = false,
  });

  ObsStatus copyWith({
    bool? isRecording,
    bool? isRecordingPaused,
    String? recordTimecode,
    bool? isReplayBufferActive,
  }) {
    return ObsStatus(
      isRecording: isRecording ?? this.isRecording,
      isRecordingPaused: isRecordingPaused ?? this.isRecordingPaused,
      recordTimecode: recordTimecode ?? this.recordTimecode,
      isReplayBufferActive: isReplayBufferActive ?? this.isReplayBufferActive,
    );
  }
}
