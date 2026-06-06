import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../models/models.dart';

/// 椒盐音乐 (SPW) 专属控制页面 - 包含歌词同步与高精度控制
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
              return Padding(
                padding: const EdgeInsets.all(32),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // 左侧控制区域
                    Expanded(
                      flex: 4,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildCover(context, mediaInfo),
                          const SizedBox(height: 24),
                          _buildTitleArtist(context, mediaInfo),
                          const SizedBox(height: 24),
                          _buildProgress(context, provider, mediaInfo),
                          const SizedBox(height: 24),
                          _buildControls(context, provider, mediaInfo),
                        ],
                      ),
                    ),
                    const SizedBox(width: 32),
                    // 右侧歌词区域
                    Expanded(
                      flex: 6,
                      child: _buildLyricArea(context, mediaInfo),
                    ),
                  ],
                ),
              );
            } else {
              return SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 16),
                      _buildCover(context, mediaInfo),
                      const SizedBox(height: 24),
                      _buildTitleArtist(context, mediaInfo),
                      const SizedBox(height: 24),
                      _buildProgress(context, provider, mediaInfo),
                      const SizedBox(height: 24),
                      _buildLyricArea(context, mediaInfo),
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
      width: 180,
      height: 180,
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
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            mediaInfo.title.isNotEmpty ? mediaInfo.title : '未知曲目',
            style: Theme.of(context)
                .textTheme
                .titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (mediaInfo.artist.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              mediaInfo.artist,
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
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

  // 进度控制
  Widget _buildProgress(BuildContext context, AppProvider provider, MediaInfo? mediaInfo) {
    if (mediaInfo == null || !mediaInfo.isSpwActive) {
      return const SizedBox.shrink();
    }
    
    final position = mediaInfo.position;
    final timeStr = _formatTime(position);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          timeStr,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
              ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: () {
                final target = position - 10000;
                provider.seekTo(target < 0 ? 0 : target);
              },
              icon: const Icon(Icons.replay_10),
              label: const Text('后退 10s'),
            ),
            const SizedBox(width: 16),
            OutlinedButton.icon(
              onPressed: () {
                final target = position + 10000;
                provider.seekTo(target);
              },
              icon: const Icon(Icons.forward_10),
              label: const Text('前进 10s'),
            ),
          ],
        )
      ],
    );
  }

  // 歌词区域
  Widget _buildLyricArea(BuildContext context, MediaInfo? mediaInfo) {
    final bool isSpw = mediaInfo?.isSpwActive ?? false;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer.withAlpha(150),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withAlpha(30),
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (isSpw) ...[
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (Widget child, Animation<double> animation) {
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0.0, 0.2),
                      end: Offset.zero,
                    ).animate(CurvedAnimation(
                        parent: animation, curve: Curves.easeOutCubic)),
                    child: child,
                  ),
                );
              },
              child: Text(
                mediaInfo?.lyric != null && mediaInfo!.lyric.isNotEmpty
                    ? mediaInfo.lyric
                    : "🎵 享受音乐...",
                key: ValueKey<String>(mediaInfo?.lyric ?? ''),
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                      letterSpacing: 0.5,
                    ),
                textAlign: TextAlign.center,
              ),
            ),
            if (mediaInfo?.translation != null &&
                mediaInfo!.translation.isNotEmpty) ...[
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: child,
                  );
                },
                child: Text(
                  mediaInfo.translation,
                  key: ValueKey<String>(mediaInfo.translation),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant
                            .withAlpha(200),
                        fontStyle: FontStyle.italic,
                      ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ] else ...[
            Icon(
              Icons.music_video_outlined,
              size: 40,
              color: Theme.of(context).colorScheme.onSurfaceVariant.withAlpha(150),
            ),
            const SizedBox(height: 12),
            Text(
              '等待椒盐音乐运行并连接...',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
              textAlign: TextAlign.center,
            ),
          ]
        ],
      ),
    );
  }

  // 控制按钮
  Widget _buildControls(
      BuildContext context, AppProvider provider, MediaInfo? mediaInfo) {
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
