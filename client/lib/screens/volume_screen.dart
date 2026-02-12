import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../models/models.dart';

/// 音量控制页面
class VolumeScreen extends StatefulWidget {
  const VolumeScreen({super.key});

  @override
  State<VolumeScreen> createState() => _VolumeScreenState();
}

class _VolumeScreenState extends State<VolumeScreen> {
  bool _showHiddenApps = false;

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final visibleSessions = provider.visibleAudioSessions;
        final hiddenSessions = provider.hiddenAudioSessions;

        return RefreshIndicator(
          onRefresh: () => provider.refreshAudioSessions(),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              // 主音量
              _buildMasterVolumeCard(context, provider),

              if (visibleSessions.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('暂无正在播放音频的应用')),
                  ),
                )
              else
                ...visibleSessions.map(
                  (session) => _buildSessionCard(context, provider, session),
                ),

              // 隐藏的应用区域
              if (hiddenSessions.isNotEmpty) ...[
                const SizedBox(height: 16),
                InkWell(
                  onTap: () {
                    setState(() => _showHiddenApps = !_showHiddenApps);
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Icon(
                          _showHiddenApps
                              ? Icons.expand_less
                              : Icons.expand_more,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '隐藏的应用 (${hiddenSessions.length})',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_showHiddenApps)
                  ...hiddenSessions.map(
                    (session) => _buildSessionCard(
                      context,
                      provider,
                      session,
                      isHidden: true,
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildMasterVolumeCard(BuildContext context, AppProvider provider) {
    return Card(
      color: Theme.of(context).colorScheme.surface,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant.withAlpha(80),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {}, // 仅为了统一视觉效果
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              // 系统音量图标
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.speaker,
                  size: 28,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: 12),

              // 标题
              const Text('系统音量', style: TextStyle(fontWeight: FontWeight.w500)),
              const Spacer(),

              // 静音按钮
              InkWell(
                onTap: () {
                  // TODO: 实现主音量静音
                },
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    provider.masterMuted ? Icons.volume_off : Icons.volume_up,
                    size: 20,
                    color: provider.masterMuted
                        ? Theme.of(context).colorScheme.error
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),

              // 百分比
              SizedBox(
                width: 32,
                child: Text(
                  '${(provider.masterVolume * 100).round()}',
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // 滑块
              SizedBox(
                width: 150,
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 6,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 12,
                    ),
                  ),
                  child: Slider(
                    value: provider.masterVolume,
                    onChanged: (value) => provider.setMasterVolume(value),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSessionCard(
    BuildContext context,
    AppProvider provider,
    AudioSession session, {
    bool isHidden = false,
  }) {
    final isPinned = provider.isAppPinned(session.processName);

    return Card(
      key: ValueKey(session.sessionId),
      margin: const EdgeInsets.only(bottom: 8),
      color: Theme.of(context).colorScheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant.withAlpha(80),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Builder(
        builder: (cardContext) => InkWell(
          borderRadius: BorderRadius.circular(8),
          onLongPress: () async {
            final RenderBox cardBox =
                cardContext.findRenderObject() as RenderBox;
            final Offset position = cardBox.localToGlobal(Offset.zero);
            final Size size = cardBox.size;

            final String? action = await showMenu<String>(
              context: cardContext,
              position: RelativeRect.fromLTRB(
                position.dx,
                position.dy + size.height,
                position.dx + size.width,
                position.dy + size.height,
              ),
              items: [
                if (!isHidden)
                  PopupMenuItem(
                    value: 'pin',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isPinned ? Icons.push_pin_outlined : Icons.push_pin,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(isPinned ? '取消置顶' : '置顶'),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: 'hide',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isHidden ? Icons.visibility : Icons.visibility_off,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(isHidden ? '取消隐藏' : '隐藏'),
                    ],
                  ),
                ),
              ],
            );

            if (action != null) {
              switch (action) {
                case 'pin':
                  provider.togglePinApp(session.processName);
                  break;
                case 'hide':
                  provider.toggleHideApp(session.processName);
                  break;
              }
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                // 应用图标
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: session.iconBase64 != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(
                            base64Decode(session.iconBase64!),
                            fit: BoxFit.cover,
                            gaplessPlayback: true,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.apps, size: 28),
                          ),
                        )
                      : const Icon(Icons.apps, size: 28),
                ),
                const SizedBox(width: 12),

                // 应用名 (置顶图标)
                Expanded(
                  child: Row(
                    children: [
                      if (isPinned)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            Icons.push_pin,
                            size: 14,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      Flexible(
                        child: Text(
                          session.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),

                // 静音按钮
                InkWell(
                  onTap: () => provider.setSessionMute(
                    session.processId,
                    !session.isMuted,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      session.isMuted ? Icons.volume_off : Icons.volume_up,
                      size: 20,
                      color: session.isMuted
                          ? Theme.of(context).colorScheme.error
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),

                // 百分比
                SizedBox(
                  width: 32,
                  child: Text(
                    '${(session.volume * 100).round()}',
                    textAlign: TextAlign.end,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // 滑块
                SizedBox(
                  width: 150,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 4,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 6,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 12,
                      ),
                    ),
                    child: Slider(
                      value: session.volume,
                      onChanged: session.isMuted
                          ? null
                          : (value) => provider.setSessionVolume(
                              session.processId,
                              value,
                            ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
