import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';

import '../providers/app_provider.dart';

/// 性能监控页面
class PerformanceScreen extends StatelessWidget {
  const PerformanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final perf = provider.performanceInfo;
        // 使用 provider 中的历史数据
        final cpuHistory = provider.cpuHistory;
        final memHistory = provider.memHistory;
        final gpuHistory = provider.gpuHistory;

        return RefreshIndicator(
          onRefresh: () => provider.refreshPerformance(),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                // 第一行：CPU 和 内存
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildUsageCard(
                          context,
                          title: 'CPU 使用率',
                          icon: Icons.memory,
                          history: cpuHistory,
                          color: Theme.of(context).colorScheme.primary,
                          subtitle:
                              '${perf?.cpuUsage.toStringAsFixed(1) ?? '0'}%',
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildUsageCard(
                          context,
                          title: '内存使用',
                          icon: Icons.storage,
                          history: memHistory,
                          color: Theme.of(context).colorScheme.tertiary,
                          subtitle: perf != null
                              ? '${perf.memoryUsedGB.toStringAsFixed(1)} GB'
                              : '-- GB',
                        ),
                      ),
                    ],
                  ),
                ),

                // 第二行：GPU（如果存在）
                if (perf?.gpuUsage != null) ...[
                  const SizedBox(height: 16),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: _buildUsageCard(
                            context,
                            title: 'GPU 使用率',
                            icon: Icons.memory_outlined,
                            history: gpuHistory,
                            color: const Color(0xFFFF7043),
                            subtitle:
                                '${perf?.gpuUsage?.toStringAsFixed(1) ?? '0'}%',
                          ),
                        ),
                        const SizedBox(width: 16),
                        const Expanded(child: SizedBox()),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildUsageCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<double> history,
    required Color color,
    required String subtitle,
  }) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Icon(icon, color: color),
                Flexible(
                  child: Text(
                    subtitle,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),

            Text(
              title,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),

            const SizedBox(height: 16),

            // 历史图表
            Expanded(
              child: history.isEmpty
                  ? Center(
                      child: Text(
                        '等待数据...',
                        style: TextStyle(color: color.withAlpha(128)),
                      ),
                    )
                  : LineChart(
                      duration: Duration.zero,
                      LineChartData(
                        clipData: const FlClipData.all(),
                        gridData: const FlGridData(show: false),
                        titlesData: const FlTitlesData(show: false),
                        borderData: FlBorderData(show: false),
                        lineTouchData: const LineTouchData(enabled: false),
                        minX: 0,
                        maxX: (history.length - 1).toDouble().clamp(
                          0,
                          double.infinity,
                        ),
                        minY: 0,
                        maxY: 100,
                        lineBarsData: [
                          LineChartBarData(
                            spots: history
                                .asMap()
                                .entries
                                .map((e) => FlSpot(e.key.toDouble(), e.value))
                                .toList(),
                            isCurved: true,
                            color: color,
                            barWidth: 2,
                            isStrokeCapRound: true,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              color: color.withAlpha(51),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
