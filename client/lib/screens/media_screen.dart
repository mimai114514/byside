import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../models/models.dart';

/// 媒体控制页面 - 仅显示系统常规媒体会话，不包含 SPW 特有歌词逻辑
class MediaScreen extends StatelessWidget {
  const MediaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final mediaInfo = provider.mediaInfo;

        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // 封面
              Container(
                width: 200,
                height: 200,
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
                          errorBuilder: (context, error, stackTrace) =>
                              _buildPlaceholderIcon(context),
                        )
                      : _buildPlaceholderIcon(context),
                ),
              ),
              const SizedBox(height: 24),

              // 标题和艺术家
              if (mediaInfo != null && mediaInfo.hasInfo) ...[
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
              ] else ...[
                Text(
                  '暂无播放内容',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
              const SizedBox(height: 32),

              // 控制按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // 上一曲
                  _buildControlButton(
                    context,
                    icon: Icons.skip_previous,
                    size: 56,
                    onPressed: () => provider.previousTrack(),
                  ),
                  const SizedBox(width: 24),

                  // 播放/暂停
                  _buildControlButton(
                    context,
                    icon: mediaInfo?.isPlaying == true
                        ? Icons.pause
                        : Icons.play_arrow,
                    size: 80,
                    isPrimary: true,
                    onPressed: () => provider.playPause(),
                  ),
                  const SizedBox(width: 24),

                  // 下一曲
                  _buildControlButton(
                    context,
                    icon: Icons.skip_next,
                    size: 56,
                    onPressed: () => provider.nextTrack(),
                  ),
                ],
              ),
            ],
          ),
        );
      },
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
}
