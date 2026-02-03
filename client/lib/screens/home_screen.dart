import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import 'connection_screen.dart';
import 'volume_screen.dart';
import 'media_screen.dart';
import 'performance_screen.dart';

/// 主页面 - 使用 NavigationDrawer 进行导航
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  final List<Widget> _pages = const [
    VolumeScreen(),
    MediaScreen(),
    PerformanceScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        // 未连接时显示连接页面
        if (!provider.isConnected) {
          return const ConnectionScreen();
        }

        return Scaffold(
          body: Row(
            children: [
              // 固定的侧边导航
              SizedBox(
                width: 250,
                child: NavigationDrawer(
                  selectedIndex: _currentIndex,
                  onDestinationSelected: (index) {
                    setState(() => _currentIndex = index);
                    // 通知 provider 页面切换
                    final pages = [
                      ActivePage.volume,
                      ActivePage.media,
                      ActivePage.performance,
                    ];
                    provider.setActivePage(pages[index]);
                  },
                  children: [
                    // 头部
                    Padding(
                      padding: const EdgeInsets.fromLTRB(28, 24, 16, 24),
                      child: Text(
                        'BySide',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                      ),
                    ),

                    // 导航项
                    const NavigationDrawerDestination(
                      icon: Icon(Icons.volume_up_outlined),
                      selectedIcon: Icon(Icons.volume_up),
                      label: Text('音量控制'),
                    ),
                    const NavigationDrawerDestination(
                      icon: Icon(Icons.music_note_outlined),
                      selectedIcon: Icon(Icons.music_note),
                      label: Text('媒体控制'),
                    ),
                    const NavigationDrawerDestination(
                      icon: Icon(Icons.speed_outlined),
                      selectedIcon: Icon(Icons.speed),
                      label: Text('系统性能'),
                    ),

                    // 底部断开连接按钮
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // 设备信息
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.computer,
                                  size: 16,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    provider.connectedDevice?.name ?? '未知设备',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 8),
                          // 断开连接按钮
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.tonal(
                              onPressed: () => provider.disconnect(),
                              child: const Text('断开连接'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 主内容区域
              Expanded(
                child: Column(
                  children: [
                    // AppBar
                    AppBar(
                      title: Text(['音量控制', '媒体控制', '系统性能'][_currentIndex]),
                      actions: [
                        IconButton(
                          icon: const Icon(Icons.refresh),
                          tooltip: '刷新',
                          onPressed: () {
                            switch (_currentIndex) {
                              case 0:
                                provider.refreshAudioSessions();
                                break;
                              case 1:
                                provider.refreshMediaInfo();
                                break;
                              case 2:
                                provider.refreshPerformance();
                                break;
                            }
                          },
                        ),
                      ],
                    ),
                    // 页面内容
                    Expanded(child: _pages[_currentIndex]),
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
