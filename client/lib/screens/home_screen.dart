import 'dart:io' show Platform;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/app_provider.dart';
import 'connection_screen.dart';
import 'media_screen.dart';
import 'spw_screen.dart';
import 'obs_screen.dart';
import 'performance_screen.dart';
import 'volume_screen.dart';

/// 主页面 - 使用顶部悬浮胶囊导航栏（iPadOS 18 风格）进行导航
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
    SpwScreen(),
    PerformanceScreen(),
    ObsScreen(),
  ];

  void _handlePageChange(int index, AppProvider provider) {
    setState(() => _currentIndex = index);
    final pages = [
      ActivePage.volume,
      ActivePage.media,
      ActivePage.spw,
      ActivePage.performance,
      ActivePage.obs,
    ];
    provider.setActivePage(pages[index]);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        // 未连接时显示连接页面，并恢复安卓状态栏/导航栏
        if (!provider.isConnected) {
          try {
            if (Platform.isAndroid) {
              SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
            }
          } catch (_) {}
          return const ConnectionScreen();
        } else {
          // 连接后进入全屏模式（安卓）
          try {
            if (Platform.isAndroid) {
              SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
            }
          } catch (_) {}
        }

        // 保持 UI 导航栏状态与 AppProvider 同步
        final activePage = provider.activePage;
        final pages = [
          ActivePage.volume,
          ActivePage.media,
          ActivePage.spw,
          ActivePage.performance,
          ActivePage.obs,
        ];
        final expectedIndex = pages.indexOf(activePage);
        if (expectedIndex != -1 && expectedIndex != _currentIndex) {
          _currentIndex = expectedIndex;
        }

        return Scaffold(
          body: Column(
            children: [
              // 顶部悬浮胶囊导航栏，使用仅限顶部的 SafeArea 确保在全屏时充分利用顶部空间，非全屏时自动避让
              SafeArea(
                bottom: false,
                left: false,
                right: false,
                child: _buildFloatingTabBar(context, provider),
              ),
              // 主内容区域，过滤掉 top 安全区，允许内容铺满整个屏幕高度
              Expanded(
                child: SafeArea(
                  top: false,
                  child: _pages[_currentIndex],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFloatingTabBar(BuildContext context, AppProvider provider) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: theme.colorScheme.outlineVariant.withAlpha(80),
              width: 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.08),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(28),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                color: theme.colorScheme.surfaceContainer.withValues(alpha: 0.8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _NavigationTab(
                      index: 0,
                      label: '音量控制',
                      icon: Icons.volume_up,
                      isActive: _currentIndex == 0,
                      onTap: () => _handlePageChange(0, provider),
                    ),
                    _NavigationTab(
                      index: 1,
                      label: '媒体控制',
                      icon: Icons.music_note,
                      isActive: _currentIndex == 1,
                      onTap: () => _handlePageChange(1, provider),
                    ),
                    _NavigationTab(
                      index: 2,
                      label: '椒盐音乐',
                      icon: Icons.album,
                      isActive: _currentIndex == 2,
                      onTap: () => _handlePageChange(2, provider),
                    ),
                    _NavigationTab(
                      index: 3,
                      label: '系统性能',
                      icon: Icons.speed,
                      isActive: _currentIndex == 3,
                      onTap: () => _handlePageChange(3, provider),
                    ),
                    _NavigationTab(
                      index: 4,
                      label: '截屏录屏',
                      icon: Icons.videocam,
                      isActive: _currentIndex == 4,
                      onTap: () => _handlePageChange(4, provider),
                    ),
                    
                    // 垂直分割线
                    Container(
                      height: 20,
                      width: 1,
                      margin: const EdgeInsets.symmetric(horizontal: 8),
                      color: theme.colorScheme.outlineVariant.withAlpha(120),
                    ),
                    
                    // 断开连接按钮
                    _ActionButton(
                      label: '断开连接',
                      icon: Icons.link_off,
                      onTap: () => provider.disconnect(),
                      hoverColor: theme.colorScheme.errorContainer.withValues(alpha: 0.8),
                      iconColor: theme.colorScheme.error,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 导航项子组件 - 实现悬停过渡及选中高亮
class _NavigationTab extends StatefulWidget {
  final int index;
  final String label;
  final IconData icon;
  final bool isActive;
  final VoidCallback onTap;

  const _NavigationTab({
    required this.index,
    required this.label,
    required this.icon,
    required this.isActive,
    required this.onTap,
  });

  @override
  State<_NavigationTab> createState() => _NavigationTabState();
}

class _NavigationTabState extends State<_NavigationTab> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // 选中、悬停、普通状态的背景颜色与前景色计算
    final bgColor = widget.isActive
        ? theme.colorScheme.secondaryContainer
        : (_isHovered
            ? theme.colorScheme.onSurface.withValues(alpha: 0.08)
            : Colors.transparent);

    final fgColor = widget.isActive
        ? theme.colorScheme.onSecondaryContainer
        : theme.colorScheme.onSurfaceVariant;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 18,
                color: fgColor,
              ),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: widget.isActive ? FontWeight.w600 : FontWeight.w500,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 动作按钮子组件 - 具有红色的高亮提示，专门用于断开连接等特殊操作
class _ActionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final Color hoverColor;
  final Color iconColor;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.hoverColor,
    required this.iconColor,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final bgColor = _isHovered
        ? widget.hoverColor
        : Colors.transparent;

    final fgColor = _isHovered
        ? theme.colorScheme.onErrorContainer
        : widget.iconColor;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                widget.icon,
                size: 18,
                color: fgColor,
              ),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
