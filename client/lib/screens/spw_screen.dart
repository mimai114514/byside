import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../models/models.dart';

/// 歌词行数据结构
class LyricLine {
  final Duration startTime;
  final String text;
  final String translation;

  LyricLine({
    required this.startTime,
    required this.text,
    this.translation = '',
  });

  LyricLine copyWith({String? translation}) {
    return LyricLine(
      startTime: startTime,
      text: text,
      translation: translation ?? this.translation,
    );
  }
}

/// 临时包装类，用以进行稳定排序
class _TempLyricLine {
  final Duration startTime;
  final String text;
  final int originalIndex;
  _TempLyricLine(this.startTime, this.text, this.originalIndex);
}

/// 解析 LRC 文本
List<LyricLine> parseLrc(String lrcContent) {
  if (lrcContent.isEmpty) return [];

  final List<_TempLyricLine> tempLines = [];
  final RegExp timeRegExp = RegExp(r'\[(\d+):(\d+)(?:\.(\d+))?\]');

  final List<String> rawLines = const LineSplitter().convert(lrcContent);
  int originalIndex = 0;

  for (var line in rawLines) {
    line = line.trim();
    if (line.isEmpty) continue;

    final Iterable<RegExpMatch> timeMatches = timeRegExp.allMatches(line);
    if (timeMatches.isEmpty) continue;

    String lrcText = line.replaceAll(timeRegExp, '').trim();
    if (lrcText.isEmpty) continue; // 过滤歌词内容为空的行

    for (var match in timeMatches) {
      final int min = int.tryParse(match.group(1) ?? '') ?? 0;
      final int sec = int.tryParse(match.group(2) ?? '') ?? 0;
      final int ms = int.tryParse(match.group(3) ?? '') ?? 0;
      int milliseconds = ms;
      if (match.group(3) != null) {
        final String msStr = match.group(3)!;
        if (msStr.length == 1) {
          milliseconds = ms * 100;
        } else if (msStr.length == 2) {
          milliseconds = ms * 10;
        }
      }
      final duration = Duration(
        minutes: min,
        seconds: sec,
        milliseconds: milliseconds,
      );
      tempLines.add(_TempLyricLine(duration, lrcText, originalIndex++));
    }
  }

  // 稳定排序：先按时间，时间相同按物理书写先后顺序
  tempLines.sort((a, b) {
    final cmp = a.startTime.compareTo(b.startTime);
    if (cmp != 0) return cmp;
    return a.originalIndex.compareTo(b.originalIndex);
  });

  // 合并重合时间戳歌词作为翻译，或者切分 /
  final List<LyricLine> mergedLines = [];
  for (var line in tempLines) {
    if (mergedLines.isNotEmpty &&
        mergedLines.last.startTime == line.startTime) {
      final last = mergedLines.last;
      if (last.text.isNotEmpty && line.text.isNotEmpty) {
        final updatedTranslation = last.translation.isEmpty
            ? line.text
            : '${last.translation}\n${line.text}';
        mergedLines[mergedLines.length - 1] = last.copyWith(
          translation: updatedTranslation,
        );
      }
    } else {
      final parts = line.text.split(' / ');
      if (parts.length >= 2) {
        mergedLines.add(
          LyricLine(
            startTime: line.startTime,
            text: parts[0],
            translation: parts.sublist(1).join(' / '),
          ),
        );
      } else {
        mergedLines.add(LyricLine(startTime: line.startTime, text: line.text));
      }
    }
  }

  return mergedLines;
}

/// 寻找当前进度对应的歌词行索引
int findCurrentLyricIndex(List<LyricLine> lines, int positionMs) {
  if (lines.isEmpty) return -1;
  int index = -1;
  for (int i = 0; i < lines.length; i++) {
    if (lines[i].startTime.inMilliseconds <= positionMs) {
      index = i;
    } else {
      break;
    }
  }
  return index;
}

/// 根据 SPW 实时歌词文本和时间寻找匹配的歌词行索引
int findLyricIndex(
  List<LyricLine> lines,
  String currentSpwLyric,
  int positionMs,
) {
  if (currentSpwLyric.isEmpty || lines.isEmpty) return -1;

  final cleanCurrent = currentSpwLyric.trim().toLowerCase();

  // 1. 优先在当前时间附近 15 秒内匹配文本一致的行
  int bestIndex = -1;
  int minTimeDiff = 9999999;

  for (int i = 0; i < lines.length; i++) {
    if (lines[i].text.trim().toLowerCase() == cleanCurrent) {
      final diff = (lines[i].startTime.inMilliseconds - positionMs).abs();
      if (diff < minTimeDiff) {
        minTimeDiff = diff;
        bestIndex = i;
      }
    }
  }

  if (bestIndex != -1 && minTimeDiff < 15000) {
    return bestIndex;
  }

  // 2. 如果在 15 秒内没找到文本匹配项，直接寻找第一个文本匹配项
  for (int i = 0; i < lines.length; i++) {
    if (lines[i].text.trim().toLowerCase() == cleanCurrent) {
      return i;
    }
  }

  return -1;
}

/// 可平滑滚动的歌词展示组件
class ScrollableLyricView extends StatefulWidget {
  final String lrcContent;
  final int positionMs;
  final String currentSpwLyric;

  const ScrollableLyricView({
    super.key,
    required this.lrcContent,
    required this.positionMs,
    required this.currentSpwLyric,
  });

  @override
  State<ScrollableLyricView> createState() => _ScrollableLyricViewState();
}

class _ScrollableLyricViewState extends State<ScrollableLyricView> {
  final ScrollController _scrollController = ScrollController();
  List<LyricLine> _lyricLines = [];
  List<GlobalKey> _itemKeys = [];
  int _currentIndex = -1;

  @override
  void initState() {
    super.initState();
    _parseLyrics();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ScrollableLyricView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lrcContent != widget.lrcContent) {
      _parseLyrics();
      _currentIndex = -1;
    }
    _scrollToCurrentIndex();
  }

  void _parseLyrics() {
    _lyricLines = parseLrc(widget.lrcContent);
    _itemKeys = List.generate(_lyricLines.length, (index) => GlobalKey());
  }

  void _scrollToCurrentIndex() {
    if (_lyricLines.isEmpty) return;

    // 1. 基于时间轴算出当前大概处于哪一行
    final timeIndex = findCurrentLyricIndex(_lyricLines, widget.positionMs);

    // 2. 基于 SPW 实时上报文本算出匹配行
    final textIndex = findLyricIndex(
      _lyricLines,
      widget.currentSpwLyric,
      widget.positionMs,
    );

    int index = -1;
    if (textIndex != -1) {
      // 如果文本匹配到的行和时间轴算出的行相差不超过 1 行，我们信任文本匹配以保证极致音画同步
      if ((textIndex - timeIndex).abs() <= 1) {
        index = textIndex;
      } else {
        // 如果相差很大（通常说明刚刚进行了长距离跳转，SPW 尚未推送新位置的当前句更新）
        // 此时我们信任时间轴定位，防止滚动倒退回旧歌词行
        index = timeIndex;
      }
    } else {
      // 文本没有匹配到任何行，回退到时间轴
      index = timeIndex;
    }

    if (index != _currentIndex) {
      _currentIndex = index;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_currentIndex >= 0 && _currentIndex < _itemKeys.length) {
          final key = _itemKeys[_currentIndex];
          if (key.currentContext != null) {
            Scrollable.ensureVisible(
              key.currentContext!,
              duration: const Duration(milliseconds: 350),
              alignment: 0.5,
              curve: Curves.easeInOutCubic,
            );
          }
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_lyricLines.isEmpty) {
      return Center(
        child: Text(
          '无歌词数据',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(
              context,
            ).colorScheme.onSurfaceVariant.withAlpha(150),
          ),
        ),
      );
    }

    return ShaderMask(
      shaderCallback: (rect) {
        return const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.white,
            Colors.white,
            Colors.transparent,
          ],
          stops: [0.0, 0.15, 0.85, 1.0],
        ).createShader(rect);
      },
      blendMode: BlendMode.dstIn,
      child: SingleChildScrollView(
        controller: _scrollController,
        padding: const EdgeInsets.symmetric(vertical: 180),
        child: Column(
          children: List.generate(_lyricLines.length, (index) {
            final line = _lyricLines[index];
            final isCurrent = index == _currentIndex;

            return Padding(
              key: _itemKeys[index],
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 250),
                    style: isCurrent
                        ? Theme.of(context).textTheme.titleLarge!.copyWith(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.bold,
                          )
                        : Theme.of(context).textTheme.bodyLarge!.copyWith(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurface.withAlpha(120),
                          ),
                    textAlign: TextAlign.center,
                    child: Text(line.text, style: const TextStyle(height: 1.3)),
                  ),
                  if (line.translation.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: isCurrent
                          ? Theme.of(context).textTheme.titleMedium!.copyWith(
                              color: Theme.of(context).colorScheme.secondary,
                              fontWeight: FontWeight.bold,
                            )
                          : Theme.of(context).textTheme.bodyMedium!.copyWith(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurface.withAlpha(90),
                            ),
                      textAlign: TextAlign.center,
                      child: Text(
                        line.translation,
                        style: const TextStyle(height: 1.3),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

/// 椒盐音乐 (SPW) 专属控制页面
class SpwScreen extends StatelessWidget {
  const SpwScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final mediaInfo = provider.spwMediaInfo;

        return LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 600;

            if (isWide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 左侧控制区域
                  Expanded(
                    flex: 5,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildTitleArtist(context, mediaInfo),
                        const SizedBox(height: 24),
                        _buildCover(context, provider.mediaInfo),
                        const SizedBox(height: 24),
                        _buildProgress(context, provider, mediaInfo),
                        const SizedBox(height: 24),
                        _buildControls(context, provider, mediaInfo),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  // 右侧歌词区域
                  Expanded(flex: 5, child: _buildLyricArea(context, mediaInfo)),
                ],
              );
            } else {
              return SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 16),
                      _buildTitleArtist(context, mediaInfo),
                      const SizedBox(height: 24),
                      _buildCover(context, provider.mediaInfo),
                      const SizedBox(height: 24),
                      _buildProgress(context, provider, mediaInfo),
                      const SizedBox(height: 24),
                      _buildLyricArea(context, mediaInfo, height: 350),
                      const SizedBox(height: 32),
                      _buildControls(context, provider, mediaInfo),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              );
            }
          },
        );
      },
    );
  }

  // 封面
  Widget _buildCover(BuildContext context, MediaInfo? mediaInfo) {
    return Container(
      width: 220,
      height: 220,
      decoration: BoxDecoration(
        gradient: mediaInfo?.thumbnailBase64 == null
            ? LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primary.withAlpha(77),
                  Theme.of(context).colorScheme.secondary.withAlpha(77),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              )
            : null,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.primary.withAlpha(51),
            blurRadius: 20,
            spreadRadius: 2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: mediaInfo?.thumbnailBase64 != null
            ? Image.memory(
                base64Decode(mediaInfo!.thumbnailBase64!),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => _buildPlaceholderIcon(context),
              )
            : _buildPlaceholderIcon(context),
      ),
    );
  }

  // 标题和艺术家
  Widget _buildTitleArtist(BuildContext context, MediaInfo? mediaInfo) {
    if (mediaInfo != null && mediaInfo.hasInfo) {
      final artistName = mediaInfo.customArtist.isNotEmpty
          ? mediaInfo.customArtist
          : (mediaInfo.artist.isNotEmpty ? mediaInfo.artist : '未知歌手');

      return SizedBox(
        width: double.infinity, // 允许歌名和作者向两端正常自由延伸
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                mediaInfo.title.isNotEmpty ? mediaInfo.title : '未知曲目',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Text(
                artistName,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      );
    } else {
      return Text(
        '暂无播放内容',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
  }

  // 进度控制 Slider
  Widget _buildProgress(
    BuildContext context,
    AppProvider provider,
    MediaInfo? mediaInfo,
  ) {
    if (mediaInfo == null || !mediaInfo.isSpwActive) {
      return const SizedBox.shrink();
    }

    final position = mediaInfo.position;
    final duration = mediaInfo.customDuration > 0
        ? mediaInfo.customDuration
        : 0;
    final currentPos = position > duration ? duration : position;

    return SizedBox(
      width: 350, // 限定进度条整体长度最大为 350px
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              activeTrackColor: Theme.of(context).colorScheme.primary,
              inactiveTrackColor: Theme.of(
                context,
              ).colorScheme.primary.withAlpha(40),
              thumbColor: Theme.of(context).colorScheme.primary,
            ),
            child: Slider(
              value: currentPos.toDouble(),
              min: 0.0,
              max: duration > 0 ? duration.toDouble() : 1.0,
              onChanged: (val) {
                // 允许滑动动作
              },
              onChangeEnd: (val) {
                provider.seekTo(val.toInt());
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatTime(currentPos),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  _formatTime(duration),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 歌词区域
  Widget _buildLyricArea(
    BuildContext context,
    MediaInfo? mediaInfo, {
    double? height,
  }) {
    final bool isSpw = mediaInfo?.isSpwActive ?? false;

    return SizedBox(
      width: double.infinity,
      height: height,
      child: isSpw
          ? (mediaInfo?.lrcContent != null && mediaInfo!.lrcContent.isNotEmpty
                ? ScrollableLyricView(
                    lrcContent: mediaInfo.lrcContent,
                    positionMs: mediaInfo.position,
                    currentSpwLyric: mediaInfo.lyric,
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        mediaInfo?.lyric != null && mediaInfo!.lyric.isNotEmpty
                            ? mediaInfo.lyric
                            : "🎵 享受音乐...",
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ))
          : Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.music_video_outlined,
                    size: 40,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant.withAlpha(150),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '等待椒盐音乐运行并连接...',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
    );
  }

  // 控制按钮
  Widget _buildControls(
    BuildContext context,
    AppProvider provider,
    MediaInfo? mediaInfo,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _buildControlButton(
          context,
          icon: Icons.skip_previous,
          size: 56,
          onPressed: () => provider.previousTrack(isSpw: true),
        ),
        const SizedBox(width: 24),
        _buildControlButton(
          context,
          icon: mediaInfo?.isPlaying == true ? Icons.pause : Icons.play_arrow,
          size: 80,
          isPrimary: true,
          onPressed: () => provider.playPause(isSpw: true),
        ),
        const SizedBox(width: 24),
        _buildControlButton(
          context,
          icon: Icons.skip_next,
          size: 56,
          onPressed: () => provider.nextTrack(isSpw: true),
        ),
      ],
    );
  }

  Widget _buildPlaceholderIcon(BuildContext context) {
    return Center(
      child: Icon(
        Icons.music_note,
        size: 80,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  Widget _buildControlButton(
    BuildContext context, {
    required IconData icon,
    required double size,
    required VoidCallback onPressed,
    bool isPrimary = false,
  }) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isPrimary
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.surfaceContainer,
        boxShadow: isPrimary
            ? [
                BoxShadow(
                  color: Theme.of(context).colorScheme.primary.withAlpha(102),
                  blurRadius: 20,
                  spreadRadius: 2,
                ),
              ]
            : null,
      ),
      child: IconButton(
        icon: Icon(
          icon,
          size: size * 0.5,
          color: isPrimary ? Colors.white : null,
        ),
        onPressed: onPressed,
      ),
    );
  }

  String _formatTime(int milliseconds) {
    final int seconds = milliseconds ~/ 1000;
    final int minutes = seconds ~/ 60;
    final int remainingSeconds = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainingSeconds.toString().padLeft(2, '0')}';
  }
}
