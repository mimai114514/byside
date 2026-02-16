import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import '../services/storage_service.dart';

class ObsScreen extends StatefulWidget {
  const ObsScreen({super.key});

  @override
  State<ObsScreen> createState() => _ObsScreenState();
}

class _ObsScreenState extends State<ObsScreen> {
  late TextEditingController _hostController;
  late TextEditingController _portController;
  late TextEditingController _passwordController;
  bool _isConnecting = false;

  @override
  void initState() {
    super.initState();
    final provider = context.read<AppProvider>();
    // 默认使用当前连接的 Agent IP，端口 4455
    String initialHost = 'localhost';
    if (provider.connectedDevice != null) {
      initialHost = provider.connectedDevice!.ip;
    }

    _hostController = TextEditingController(text: initialHost);
    _portController = TextEditingController(text: '4455');
    _passwordController = TextEditingController();

    _loadPassword();
  }

  Future<void> _loadPassword() async {
    final password = await StorageService().getObsPassword();
    if (password != null && mounted) {
      _passwordController.text = password;
    }
  }

  @override
  void dispose() {
    _hostController.dispose();
    _portController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _connect(AppProvider provider) async {
    setState(() => _isConnecting = true);
    final host = _hostController.text.trim();
    final port = int.tryParse(_portController.text.trim());
    final password = _passwordController.text.trim();

    if (host.isNotEmpty && port != null) {
      final success = await provider.connectToObs(
        host,
        port,
        password: password.isEmpty ? null : password,
      );

      if (mounted) {
        if (!success) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('OBS 连接失败，请检查地址和密码')));
        } else {
          // 连接成功，保存密码
          if (password.isNotEmpty) {
            await StorageService().saveObsPassword(password);
          }
        }
        setState(() => _isConnecting = false);
      }
    } else {
      setState(() => _isConnecting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final isConnected = provider.isObsConnected;
        final status = provider.obsStatus;

        return Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 系统截屏
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Row(
                    children: [
                      const Icon(Icons.camera_alt),
                      const SizedBox(width: 8),
                      Text(
                        '系统截屏',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: () async {
                          final scaffoldMessenger = ScaffoldMessenger.of(
                            context,
                          );
                          final success = await provider.captureScreenToDisk();
                          if (context.mounted) {
                            scaffoldMessenger.showSnackBar(
                              SnackBar(
                                content: Text(
                                  success ? '截图已保存到电脑并复制到剪贴板' : '截图保存失败',
                                ),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.camera),
                        label: const Text('全屏截图'),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 连接设置卡片
              Card(
                child: Padding(
                  padding: isConnected ? EdgeInsets.all(4) : EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.all(8),
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: isConnected ? Colors.green : Colors.grey,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            isConnected ? provider.obsUrl : '未连接',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const Spacer(),
                          if (isConnected)
                            IconButton(
                              onPressed: provider.disconnectObs,
                              icon: const Icon(Icons.link_off),
                              tooltip: '断开连接',
                            ),
                        ],
                      ),
                      if (!isConnected) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextField(
                                controller: _hostController,
                                decoration: const InputDecoration(
                                  labelText: 'OBS IP',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: TextField(
                                controller: _portController,
                                decoration: const InputDecoration(
                                  labelText: '端口',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                                keyboardType: TextInputType.number,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _passwordController,
                          decoration: const InputDecoration(
                            labelText: '密码 (可选)',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          obscureText: true,
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _isConnecting
                                ? null
                                : () => _connect(provider),
                            icon: _isConnecting
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.login),
                            label: Text(_isConnecting ? '连接中...' : '连接 OBS'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 16),

              // 控制区域 (仅连接后显示)
              if (isConnected) ...[
                // 录像控制
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.videocam),
                            const SizedBox(width: 8),
                            Text(
                              '录像控制',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const Spacer(),
                            if (status.isRecording)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.red.withAlpha(50),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.red),
                                ),
                                child: Text(
                                  status.recordTimecode,
                                  style: const TextStyle(
                                    color: Colors.red,
                                    fontWeight: FontWeight.bold,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: provider.toggleObsRecord,
                            style: FilledButton.styleFrom(
                              backgroundColor: status.isRecording
                                  ? Theme.of(context).colorScheme.error
                                  : null,
                              foregroundColor: status.isRecording
                                  ? Theme.of(context).colorScheme.onError
                                  : null,
                            ),
                            icon: Icon(
                              status.isRecording
                                  ? Icons.stop
                                  : Icons.fiber_manual_record,
                            ),
                            label: Text(status.isRecording ? '停止录像' : '开始录像'),
                          ),
                        ),
                        if (status.isRecording) ...[
                          const SizedBox(height: 8),
                          Text(
                            status.isRecordingPaused ? '录像已暂停' : '录像进行中',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // 回录缓冲控制
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.replay),
                            const SizedBox(width: 8),
                            Text(
                              '回录缓冲',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: status.isReplayBufferActive
                                    ? Colors.red
                                    : Colors.grey,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const Spacer(),
                            Switch(
                              value: status.isReplayBufferActive,
                              onChanged: (_) =>
                                  provider.toggleObsReplayBuffer(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: status.isReplayBufferActive
                                ? provider.saveObsReplayBuffer
                                : null,
                            icon: const Icon(Icons.save),
                            label: const Text('保存回录 (Save Replay)'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
