import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:screenshot/screenshot.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/theme/app_theme.dart';
import '../../models/draw_record.dart';
import '../../services/trend_service.dart';
import '../../widgets/empty_state.dart';

class TrendChartPage extends StatefulWidget {
  const TrendChartPage({super.key});

  @override
  State<TrendChartPage> createState() => _TrendChartPageState();
}

class _TrendChartPageState extends State<TrendChartPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int _selectedLotteryType = 1;
  int _periodCount = 100;
  List<DrawRecord> _draws = [];
  bool _loading = false;
  String? _error;

  final List<int> _periodOptions = [30, 50, 100, 200];
  final ScreenshotController _screenshotController = ScreenshotController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final draws = await TrendService.fetchTrendData(
        lotteryType: _selectedLotteryType,
        count: _periodCount,
      );

      if (mounted) {
        setState(() {
          _draws = draws;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  String get _lotteryName => _selectedLotteryType == 1 ? '福彩3D' : '排列三';

  Future<void> _saveChartAsImage() async {
    try {
      final status = await Permission.storage.request();
      if (!status.isGranted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('需要存储权限才能保存图片')),
          );
        }
        return;
      }

      final Uint8List? imageBytes = await _screenshotController.capture();
      if (imageBytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('截图失败')),
          );
        }
        return;
      }

      final directory = await getApplicationDocumentsDirectory();
      final fileName = '走势图_${_lotteryName}_${DateTime.now().millisecondsSinceEpoch}.png';
      final filePath = '${directory.path}/$fileName';
      final file = File(filePath);
      await file.writeAsBytes(imageBytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('图片已保存到: $filePath')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('保存失败: $e')),
        );
      }
    }
  }

  Future<void> _shareChart() async {
    try {
      final Uint8List? imageBytes = await _screenshotController.capture();
      if (imageBytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('截图失败')),
          );
        }
        return;
      }

      final directory = await getTemporaryDirectory();
      final fileName = '走势图_${_lotteryName}_${DateTime.now().millisecondsSinceEpoch}.png';
      final filePath = '${directory.path}/$fileName';
      final file = File(filePath);
      await file.writeAsBytes(imageBytes);

      await Share.shareXFiles(
        [XFile(filePath)],
        text: '$_lotteryName 走势图（最近$_periodCount期）',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('分享失败: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('走势图'),
        actions: [
          if (!_loading && _error == null && _draws.isNotEmpty) ...[
            IconButton(
              onPressed: _saveChartAsImage,
              icon: const Icon(Icons.save_alt, size: 20),
              tooltip: '保存图片',
            ),
            IconButton(
              onPressed: _shareChart,
              icon: const Icon(Icons.share, size: 20),
              tooltip: '分享',
            ),
          ],
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: '基本走势'),
            Tab(text: '和值走势'),
            Tab(text: '跨度走势'),
            Tab(text: '形态分布'),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildControls(),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? _buildErrorState()
                    : _draws.isEmpty
                        ? EmptyState(message: '暂无数据', icon: Icons.show_chart)
                        : Screenshot(
                            controller: _screenshotController,
                            child: Container(
                              color: Theme.of(context).scaffoldBackgroundColor,
                              child: TabBarView(
                                controller: _tabController,
                                children: [
                                  _buildDigitTrendChart(),
                                  _buildSumTrendChart(),
                                  _buildSpanTrendChart(),
                                  _buildFormTypeChart(),
                                ],
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.card,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 1, label: Text('福彩3D', style: TextStyle(fontSize: 12))),
                ButtonSegment(value: 2, label: Text('排列三', style: TextStyle(fontSize: 12))),
              ],
              selected: {_selectedLotteryType},
              onSelectionChanged: (set) {
                setState(() => _selectedLotteryType = set.first);
                _loadData();
              },
            ),
          ),
          const SizedBox(width: 12),
          DropdownButton<int>(
            value: _periodCount,
            isDense: true,
            underline: const SizedBox(),
            items: _periodOptions.map((v) => DropdownMenuItem(
              value: v,
              child: Text('${v}期', style: const TextStyle(fontSize: 13)),
            )).toList(),
            onChanged: (v) {
              if (v != null) {
                setState(() => _periodCount = v);
                _loadData();
              }
            },
          ),
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 48, color: AppColors.danger),
          const SizedBox(height: 12),
          Text('加载失败', style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(fontSize: 12, color: AppColors.textLight), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh, size: 16),
            label: const Text('重试'),
          ),
        ],
      ),
    );
  }

  Widget _buildDigitTrendChart() {
    final trend = TrendService.calculateDigitTrend(_draws);
    final colors = [AppColors.primary, AppColors.success, AppColors.warning];
    final positions = ['百位', '十位', '个位'];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 基本走势图（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('每位数字走势（0-9）', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          SizedBox(
            height: 280,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 2,
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (_draws.length / 5).ceil().toDouble(),
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index >= 0 && index < _draws.length) {
                          final issue = _draws.reversed.toList()[index].issue;
                          final displayIssue = issue.length > 4 ? issue.substring(issue.length - 3) : issue;
                          return Text(
                            displayIssue,
                            style: const TextStyle(fontSize: 9, color: AppColors.textLight),
                          );
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
                  rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: true, border: Border.all(color: AppColors.border)),
                minY: 0,
                maxY: 9,
                lineBarsData: List.generate(3, (i) {
                  return LineChartBarData(
                    spots: trend[positions[i]]!.asMap().entries.map((e) {
                      return FlSpot(e.key.toDouble(), e.value.toDouble());
                    }).toList(),
                    isCurved: false,
                    color: colors[i],
                    barWidth: 2,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) {
                        return FlDotCirclePainter(
                          radius: 3,
                          color: colors[i],
                          strokeWidth: 1,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(show: false),
                  );
                }),
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    tooltipBgColor: Colors.black87,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        final posName = positions[spot.barIndex];
                        return LineTooltipItem(
                          '$posName: ${spot.y.toInt()}',
                          TextStyle(color: colors[spot.barIndex], fontSize: 12),
                        );
                      }).toList();
                    },
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(3, (i) {
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 12, height: 3, color: colors[i]),
                  const SizedBox(width: 4),
                  Text(positions[i], style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  if (i < 2) const SizedBox(width: 16),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildSumTrendChart() {
    final sumTrend = TrendService.calculateSumTrend(_draws);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 和值走势图（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('和值范围: 0-27', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          SizedBox(
            height: 280,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 5,
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (sumTrend.length / 5).ceil().toDouble(),
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index >= 0 && index < _draws.length) {
                          final issue = _draws.reversed.toList()[index].issue;
                          final displayIssue = issue.length > 4 ? issue.substring(issue.length - 3) : issue;
                          return Text(
                            displayIssue,
                            style: const TextStyle(fontSize: 9, color: AppColors.textLight),
                          );
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
                  rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: true, border: Border.all(color: AppColors.border)),
                minY: 0,
                maxY: 27,
                lineBarsData: [
                  LineChartBarData(
                    spots: sumTrend.asMap().entries.map((e) {
                      return FlSpot(e.key.toDouble(), e.value.toDouble());
                    }).toList(),
                    isCurved: true,
                    color: AppColors.primary,
                    barWidth: 2,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) {
                        return FlDotCirclePainter(
                          radius: 3,
                          color: AppColors.primary,
                          strokeWidth: 1,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      color: AppColors.primary.withAlpha(26),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    tooltipBgColor: Colors.black87,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        return LineTooltipItem(
                          '和值: ${spot.y.toInt()}',
                          const TextStyle(color: AppColors.primary, fontSize: 12),
                        );
                      }).toList();
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSpanTrendChart() {
    final spanTrend = TrendService.calculateSpanTrend(_draws);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 跨度走势图（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('跨度范围: 0-9', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          SizedBox(
            height: 280,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 2,
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (spanTrend.length / 5).ceil().toDouble(),
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index >= 0 && index < _draws.length) {
                          final issue = _draws.reversed.toList()[index].issue;
                          final displayIssue = issue.length > 4 ? issue.substring(issue.length - 3) : issue;
                          return Text(
                            displayIssue,
                            style: const TextStyle(fontSize: 9, color: AppColors.textLight),
                          );
                        }
                        return const SizedBox();
                      },
                    ),
                  ),
                  rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: true, border: Border.all(color: AppColors.border)),
                minY: 0,
                maxY: 9,
                lineBarsData: [
                  LineChartBarData(
                    spots: spanTrend.asMap().entries.map((e) {
                      return FlSpot(e.key.toDouble(), e.value.toDouble());
                    }).toList(),
                    isCurved: false,
                    color: AppColors.warning,
                    barWidth: 2,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) {
                        return FlDotCirclePainter(
                          radius: 3,
                          color: AppColors.warning,
                          strokeWidth: 1,
                          strokeColor: Colors.white,
                        );
                      },
                    ),
                    belowBarData: BarAreaData(
                      show: true,
                      color: AppColors.warning.withAlpha(26),
                    ),
                  ),
                ],
                lineTouchData: LineTouchData(
                  touchTooltipData: LineTouchTooltipData(
                    tooltipBgColor: Colors.black87,
                    getTooltipItems: (touchedSpots) {
                      return touchedSpots.map((spot) {
                        return LineTooltipItem(
                          '跨度: ${spot.y.toInt()}',
                          const TextStyle(color: AppColors.warning, fontSize: 12),
                        );
                      }).toList();
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormTypeChart() {
    final distribution = TrendService.calculateFormTypeDistribution(_draws);
    final total = distribution.values.fold<int>(0, (a, b) => a + b);

    final colors = [AppColors.danger, AppColors.warning, AppColors.success];
    final formTypes = ['豹子', '组三', '组六'];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 形态分布（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('总计: $total 期', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 24),
          SizedBox(
            height: 200,
            child: PieChart(
              PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 40,
                sections: List.generate(3, (i) {
                  final count = distribution[formTypes[i]] ?? 0;
                  final percentage = total > 0 ? (count / total * 100) : 0;
                  return PieChartSectionData(
                    color: colors[i],
                    value: count.toDouble(),
                    title: '$count期\n${percentage.toStringAsFixed(1)}%',
                    radius: 60,
                    titleStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 24),
          ...List.generate(3, (i) {
            final count = distribution[formTypes[i]] ?? 0;
            final percentage = total > 0 ? (count / total * 100) : 0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Container(width: 16, height: 16, decoration: BoxDecoration(color: colors[i], borderRadius: BorderRadius.circular(4))),
                  const SizedBox(width: 12),
                  Text(formTypes[i], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Text('$count 期', style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
                  const SizedBox(width: 12),
                  Text('${percentage.toStringAsFixed(1)}%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: colors[i])),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
