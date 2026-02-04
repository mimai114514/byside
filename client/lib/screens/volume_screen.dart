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
            padding: const EdgeInsets.all(16),
            children: [
              // 主音量
              _buildMasterVolumeCard(context, provider),
              const SizedBox(height: 16),

              // 应用音量列表
              Text('应用音量', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),

              if (visibleSessions.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(
                      child: Text(
                        '暂无正在播放音频的应用',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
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
      color: Theme.of(context).colorScheme.primaryContainer.withAlpha(77),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.speaker,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Text(
                  '系统音量',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                IconButton(
                  icon: Icon(
                    provider.masterMuted ? Icons.volume_off : Icons.volume_up,
                  ),
                  onPressed: () {
                    // TODO: 实现主音量静音
                  },
                ),
                Expanded(
                  child: Slider(
                    value: provider.masterVolume,
                    onChanged: (value) => provider.setMasterVolume(value),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    '${(provider.masterVolume * 100).round()}%',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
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
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            // 应用图标
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: session.iconBase64 != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        base64Decode(session.iconBase64!),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        cacheWidth: 96,
                        cacheHeight: 96,
                        errorBuilder: (_, __, ___) => const Icon(Icons.apps),
                      ),
                    )
                  : const Icon(Icons.apps),
            ),
            const SizedBox(width: 12),

            // 应用名和音量
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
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
                      Expanded(
                        child: Text(
                          session.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 4,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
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
                      SizedBox(
                        width: 40,
                        child: Text(
                          '${(session.volume * 100).round()}%',
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // 静音按钮
            IconButton(
              icon: Icon(
                session.isMuted ? Icons.volume_off : Icons.volume_up,
                color: session.isMuted ? Colors.red : null,
              ),
              onPressed: () =>
                  provider.setSessionMute(session.processId, !session.isMuted),
            ),

            // 更多操作菜单
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (value) {
                switch (value) {
                  case 'pin':
                    provider.togglePinApp(session.processName);
                    break;
                  case 'hide':
                    provider.toggleHideApp(session.processName);
                    break;
                }
              },
              itemBuilder: (context) => [
                if (!isHidden)
                  PopupMenuItem(
                    value: 'pin',
                    child: Row(
                      children: [
                        Icon(
                          isPinned ? Icons.push_pin_outlined : Icons.push_pin,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Text(isPinned ? '取消置顶' : '置顶'),
                      ],
                    ),
                  ),
                PopupMenuItem(
                  value: 'hide',
                  child: Row(
                    children: [
                      Icon(
                        isHidden ? Icons.visibility : Icons.visibility_off,
                        size: 20,
                      ),
                      const SizedBox(width: 12),
                      Text(isHidden ? '取消隐藏' : '隐藏'),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
