import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  final TextEditingController _ipController = TextEditingController();
  final TextEditingController _portController = TextEditingController(
    text: '19521',
  );

  @override
  void dispose() {
    _ipController.dispose();
    _portController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final isDiscovering =
            provider.connectionState == AppConnectionState.discovering;
        final isConnecting =
            provider.connectionState == AppConnectionState.connecting;

        // 意外断开连接时弹窗提示
        if (provider.wasConnectionLost) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (provider.wasConnectionLost) {
              provider.clearConnectionLost();
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (context) => AlertDialog(
                  title: const Text('连接已断开'),
                  content: const Text('与 PC 端的 Agent 连接意外断开，请确认 Agent 是否在运行并检查网络。'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('确定'),
                    ),
                  ],
                ),
              );
            }
          });
        }

        return Scaffold(
          appBar: AppBar(
            title: const Text('BySide'),
            actions: [
              IconButton(
                icon: isDiscovering
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                onPressed: isDiscovering || isConnecting
                    ? null
                    : () => provider.discoverDevices(),
              ),
            ],
          ),
          body: Column(
            children: [
              // 上方：手动连接
              Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '手动连接',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _ipController,
                            decoration: const InputDecoration(
                              labelText: 'IP 地址',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.wifi),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 2,
                          child: TextField(
                            controller: _portController,
                            decoration: const InputDecoration(
                              labelText: '端口',
                              border: OutlineInputBorder(),
                              prefixIcon: Icon(Icons.numbers),
                              isDense: true,
                            ),
                            keyboardType: TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: 16),
                        FilledButton.icon(
                          onPressed: isConnecting
                              ? null
                              : () {
                                  final ip = _ipController.text.trim();
                                  final port = int.tryParse(
                                    _portController.text.trim(),
                                  );
                                  if (ip.isNotEmpty && port != null) {
                                    provider.connectToIp(ip, port: port);
                                  }
                                },
                          icon: isConnecting
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.link),
                          label: Text(isConnecting ? '连接中' : '连接'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const Divider(height: 1),

              // 下方：扫描到的设备列表
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Row(
                        children: [
                          Text(
                            '发现的设备',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          if (isDiscovering) ...[
                            const SizedBox(width: 12),
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: provider.discoveredDevices.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.devices_other,
                                    size: 48,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.outlineVariant,
                                  ),
                                  const SizedBox(height: 16),
                                  const Text('未发现设备'),
                                  Text(
                                    '请确保设备在同一局域网并运行服务',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              itemCount: provider.discoveredDevices.length,
                              itemBuilder: (context, index) {
                                final device =
                                    provider.discoveredDevices[index];
                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 4,
                                  ),
                                  child: ListTile(
                                    leading: const Icon(Icons.computer),
                                    title: Text(device.name),
                                    subtitle: Text(
                                      '${device.ip}:${device.wsPort}',
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: isConnecting
                                        ? null
                                        : () =>
                                              provider.connectToDevice(device),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
