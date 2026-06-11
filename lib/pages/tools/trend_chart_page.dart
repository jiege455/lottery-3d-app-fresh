import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:screenshot/screenshot.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:image_gallery_saver/image_gallery_saver.dart';
import '../../core/theme/app_theme.dart';
import '../../models/draw_record.dart';
import '../../services/trend_service.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/toast.dart';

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
  final ScrollController _horizontalScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 9, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _horizontalScrollController.dispose();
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
      final Uint8List? imageBytes = await _captureFullChart();
      if (imageBytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('截图失败，请重试')),
          );
        }
        return;
      }

      // 先保存到临时文件，再写入相册
      final tempDir = await getTemporaryDirectory();
      final fileName = '走势图_${_lotteryName}_${DateTime.now().millisecondsSinceEpoch}.png';
      final tempFile = File('${tempDir.path}/$fileName');
      await tempFile.writeAsBytes(imageBytes);

      // 请求相册权限并保存到系统相册
      if (Platform.isAndroid || Platform.isIOS) {
        final status = await Permission.photos.request();
        if (status.isGranted) {
          await ImageGallerySaver.saveFile(tempFile.path, name: fileName);
          if (mounted) {
            ToastUtil.success(context, '已保存到手机相册');
          }
        } else {
          // 权限被拒时保存到应用文档目录作为备份
          final directory = await getApplicationDocumentsDirectory();
          final picturesDir = Directory('${directory.path}/走势图');
          if (!await picturesDir.exists()) {
            await picturesDir.create(recursive: true);
          }
          final backupFile = File('${picturesDir.path}/$fileName');
          await backupFile.writeAsBytes(imageBytes);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('已保存到应用目录（需相册权限才能保存到相册）'),
                duration: const Duration(seconds: 3),
                action: SnackBarAction(
                  label: '去授权',
                  onPressed: () => openAppSettings(),
                ),
              ),
            );
          }
        }
      }

      // 清理临时文件
      if (await tempFile.exists()) {
        await tempFile.delete();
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
      final Uint8List? imageBytes = await _captureFullChart();
      if (imageBytes == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('截图失败，请重试')),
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

  /// 使用 off-screen 渲染捕获完整走势图（不受滚动裁剪影响）
  Future<Uint8List?> _captureFullChart() async {
    final tableDataResult = TrendService.calculatePositionTableData(_draws);
    final tableData = tableDataResult['tableData'] as List<Map<String, dynamic>>;
    final stats = TrendService.calculatePositionStats(_draws);
    final posColors = [Colors.red, Colors.blue, Colors.pink];

    const tableWidth = 1364.0;
    final contentHeight = 200.0 + tableData.length * 28.0;


    try {
      final result = await _screenshotController.captureFromWidget(
        SizedBox(
          width: tableWidth,
          child: Container(
            color: Colors.white,
            child: Material(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        '$_lotteryName 开奖号走势图',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.red),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildFullTableHeader(),
                    Stack(
                      children: [
                        _buildFullConnectionLines(tableData, posColors),
                        Column(
                          children: List.generate(tableData.length, (index) {
                            return _buildFullTableRow(tableData[index], index);
                          }),
                        ),
                      ],
                    ),
                    _buildFullStatsRow(stats, ['百位', '十位', '个位']),
                  ],
                ),
              ),
            ),
          ),
        ),
        delay: const Duration(milliseconds: 500),
        pixelRatio: 2.0,
        targetSize: Size(tableWidth, contentHeight),
      );

      if (result == null) {
        debugPrint('[TrendChart] captureFromWidget returned null');
      }
      return result;
    } catch (e, stackTrace) {
      debugPrint('[TrendChart] _captureFullChart error: $e');
      debugPrint('[TrendChart] stack: $stackTrace');
      rethrow;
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
          tabAlignment: TabAlignment.start,
          tabs: const [
            Tab(text: '基本走势'),
            Tab(text: '和值走势'),
            Tab(text: '跨度走势'),
            Tab(text: '遗漏分析'),
            Tab(text: '冷热分析'),
            Tab(text: '大小单双'),
            Tab(text: '012路'),
            Tab(text: '形态分布'),
            Tab(text: '数据表格'),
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
                        : Container(
                            color: Theme.of(context).scaffoldBackgroundColor,
                            child: TabBarView(
                                controller: _tabController,
                                children: [
                                  _buildDigitTrendChart(),
                                  _buildSumTrendChart(),
                                  _buildSpanTrendChart(),
                                  _buildMissingAnalysisChart(),
                                  _buildHotColdAnalysisChart(),
                                  _buildSizeOddEvenChart(),
                                  _build012RouteChart(),
                                  _buildFormTypeChart(),
                                  _buildDataTableView(),
                                ],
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
    final tableDataResult = TrendService.calculatePositionTableData(_draws);
    final tableData = tableDataResult['tableData'] as List<Map<String, dynamic>>;
    final stats = TrendService.calculatePositionStats(_draws);
    final positions = ['百位', '十位', '个位'];
    final posColors = [Colors.red, Colors.blue, Colors.pink];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(4),
      physics: const ClampingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Text(
              '$_lotteryName 开奖号走势图',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.red),
            ),
          ),
          const SizedBox(height: 8),
          Scrollbar(
            controller: _horizontalScrollController,
            thumbVisibility: true,
            trackVisibility: true,
            child: SingleChildScrollView(
              controller: _horizontalScrollController,
              scrollDirection: Axis.horizontal,
              physics: const ClampingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFullTableHeader(),
                  Stack(
                    children: [
                      _buildFullConnectionLines(tableData, posColors),
                      Column(
                        children: List.generate(tableData.length, (index) {
                          return _buildFullTableRow(tableData[index], index);
                        }),
                      ),
                    ],
                  ),
                  _buildFullStatsRow(stats, positions),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFullTableHeader() {
    return Container(
      height: 32,
      decoration: BoxDecoration(
        color: const Color(0xFFE8E8E8),
        border: Border.all(color: const Color(0xFFCCCCCC), width: 0.5),
      ),
      child: Row(
        children: [
          _buildFullHeaderCell('期号', 48),
          _buildFullHeaderCell('开奖号', 52),
          _buildFullHeaderCell('组选0-9分布图', 200),
          _buildFullHeaderCell('百位走势', 200),
          _buildFullHeaderCell('十位走势', 200),
          _buildFullHeaderCell('个位走势', 200),
          _buildFullHeaderCell('和值', 32),
          _buildFullHeaderCell('和尾走势', 200),
          _buildFullHeaderCell('跨度', 32),
          _buildFullHeaderCell('跨度走势', 200),
        ],
      ),
    );
  }

  Widget _buildFullHeaderCell(String text, double width) {
    return Container(
      width: width,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black87),
      ),
    );
  }

  Widget _buildFullTableRow(Map<String, dynamic> data, int index) {
    final issue = data['issue'] as String;
    final numbers = data['numbers'] as String;
    final posData = data['posData'] as Map<String, dynamic>;
    final posMissData = data['posMissData'] as Map<String, List<int>>;
    final sumValue = data['sumValue'] as int;
    final span = data['span'] as int;
    final sumTail = data['sumTail'] as int;
    final sumTailMiss = data['sumTailMiss'] as List<int>;
    final spanMiss = data['spanMiss'] as List<int>;

    final displayIssue = issue.length > 4 ? issue.substring(issue.length - 3) : issue;
    final digits = [
      int.parse(numbers[0]),
      int.parse(numbers[1]),
      int.parse(numbers[2]),
    ];

    return Container(
      height: 28,
      decoration: BoxDecoration(
        color: index % 2 == 0 ? Colors.white : const Color(0xFFF5F5F5),
        border: Border(
          left: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
          right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
          bottom: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
        ),
      ),
      child: Row(
        children: [
          _buildFullDataCell(displayIssue, 48),
          _buildFullDataCell(numbers, 52, isBold: true, color: Colors.blue),
          _buildGroupDistributionCell(digits, 200),
          ...List.generate(3, (posIndex) {
            final posName = ['百位', '十位', '个位'][posIndex];
            final posInfo = posData[posName] as Map<String, dynamic>;
            final hitDigit = posInfo['digit'] as int;
            final missList = posMissData[posName]!;
            return _buildPositionTrendCell(hitDigit, missList, 200, posIndex);
          }),
          _buildFullDataCell('$sumValue', 32, color: Colors.purple),
          _buildSumTailCell(sumTail, sumTailMiss, 200),
          _buildFullDataCell('$span', 32, color: Colors.purple),
          _buildSpanTrendCell(span, spanMiss, 200),
        ],
      ),
    );
  }

  Widget _buildFullDataCell(String text, double width, {bool isBold = false, Color? color}) {
    return Container(
      width: width,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          color: color ?? Colors.black87,
        ),
      ),
    );
  }

  Widget _buildGroupDistributionCell(List<int> digits, double width) {
    final uniqueDigits = digits.toSet().toList()..sort();
    return Container(
      width: width,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFE0F7FA),
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(10, (digit) {
          final isHit = uniqueDigits.contains(digit);
          return Container(
            width: 20,
            height: 28,
            alignment: Alignment.center,
            child: isHit
                ? Text(
                    '$digit',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.red),
                  )
                : Text(
                    '$digit',
                    style: TextStyle(fontSize: 9, color: Colors.grey.withAlpha(100)),
                  ),
          );
        }),
      ),
    );
  }

  Widget _buildPositionTrendCell(int hitDigit, List<int> missList, double width, int posIndex) {
    final bgColors = [const Color(0xFFFFF3E0), const Color(0xFFE8F5E9), const Color(0xFFFCE4EC)];
    final dotColors = [Colors.red, Colors.blue, Colors.pink];
    return Container(
      width: width,
      height: 28,
      decoration: BoxDecoration(
        color: bgColors[posIndex],
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Row(
        children: List.generate(10, (digit) {
          final isHit = digit == hitDigit;
          final missCount = missList[digit];
          return Container(
            width: 20,
            height: 28,
            alignment: Alignment.center,
            child: isHit
                ? Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: dotColors[posIndex],
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$digit',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  )
                : Text(
                    '$missCount',
                    style: TextStyle(
                      fontSize: 9,
                      color: missCount > 10 ? Colors.red.withAlpha(180) : Colors.grey.withAlpha(120),
                    ),
                  ),
          );
        }),
      ),
    );
  }

  Widget _buildSumTailCell(int sumTail, List<int> missList, double width) {
    return Container(
      width: width,
      height: 28,
      decoration: BoxDecoration(
        color: const Color(0xFFF3E5F5),
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Row(
        children: List.generate(10, (digit) {
          final isHit = digit == sumTail;
          final missCount = missList[digit];
          return Container(
            width: 20,
            height: 28,
            alignment: Alignment.center,
            child: isHit
                ? Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(
                      color: Colors.purple,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$digit',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  )
                : Text(
                    '$missCount',
                    style: TextStyle(
                      fontSize: 9,
                      color: missCount > 10 ? Colors.red.withAlpha(180) : Colors.grey.withAlpha(120),
                    ),
                  ),
          );
        }),
      ),
    );
  }

  Widget _buildSpanTrendCell(int span, List<int> missList, double width) {
    return Container(
      width: width,
      height: 28,
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9),
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Row(
        children: List.generate(10, (digit) {
          final isHit = digit == span;
          final missCount = missList[digit];
          return Container(
            width: 20,
            height: 28,
            alignment: Alignment.center,
            child: isHit
                ? Container(
                    width: 18,
                    height: 18,
                    decoration: const BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$digit',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  )
                : Text(
                    '$missCount',
                    style: TextStyle(
                      fontSize: 9,
                      color: missCount > 10 ? Colors.red.withAlpha(180) : Colors.grey.withAlpha(120),
                    ),
                  ),
          );
        }),
      ),
    );
  }

  Widget _buildFullConnectionLines(List<Map<String, dynamic>> tableData, List<Color> posColors) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size(
          48 + 52 + 200 * 6 + 32 * 2,
          tableData.length * 28.0,
        ),
        painter: _FullConnectionLinePainter(tableData, posColors),
      ),
    );
  }

  Widget _buildFullStatsRow(Map<String, dynamic> stats, List<String> positions) {
    return Column(
      children: [
        _buildFullStatsSection('出现次数', stats, positions),
        _buildFullStatsSection('最大遗漏', stats, positions),
        _buildFullStatsSection('当前遗漏', stats, positions),
        _buildFullStatsSection('最大连出', stats, positions),
      ],
    );
  }

  Widget _buildFullStatsSection(String title, Map<String, dynamic> stats, List<String> positions) {
    final statKey = title == '出现次数' ? 'count' :
                    title == '最大遗漏' ? 'maxMiss' :
                    title == '当前遗漏' ? 'currentMiss' : 'maxConsecutive';

    // 辅助方法：构建10个数字的统计行
    Widget buildStatCells(Map<int, Map<String, int>> posStats) {
      return Row(
        children: List.generate(10, (digit) {
          final value = posStats[digit]![statKey] ?? 0;
          return Container(
            width: 20,
            height: 28,
            alignment: Alignment.center,
            child: Text(
              '$value',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w600,
                color: statKey == 'currentMiss' && value > 10
                    ? Colors.red
                    : Colors.black87,
              ),
            ),
          );
        }),
      );
    }

    // 辅助方法：构建空占位行
    Widget buildEmptyCells(double width) {
      return Container(
        width: width,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
        ),
        child: const Text(''),
      );
    }

    return Container(
      height: 28,
      decoration: BoxDecoration(
        color: const Color(0xFFE8E8E8),
        border: Border(
          left: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
          right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
          bottom: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
        ),
      ),
      child: Row(
        children: [
          // 统计标题
          Container(
            width: 48 + 52,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
            ),
            child: Text(
              title,
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
          ),
          // 组选分布统计（空白占位）
          buildEmptyCells(200),
          // 百位、十位、个位统计
          ...List.generate(3, (posIndex) {
            final posName = positions[posIndex];
            final posStats = stats[posName] as Map<int, Map<String, int>>;
            return Container(
              width: 200,
              height: 28,
              decoration: BoxDecoration(
                border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
              ),
              child: buildStatCells(posStats),
            );
          }),
          // 和值（空白占位）
          buildEmptyCells(32),
          // 和尾走势统计
          Container(
            width: 200,
            height: 28,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
            ),
            child: buildStatCells(stats['和尾'] as Map<int, Map<String, int>>),
          ),
          // 跨度（空白占位）
          buildEmptyCells(32),
          // 跨度走势统计
          Container(
            width: 200,
            height: 28,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
            ),
            child: buildStatCells(stats['跨度'] as Map<int, Map<String, int>>),
          ),
        ],
      ),
    );
  }

  Widget _buildSumTrendChart() {
    final sumTrend = TrendService.calculateSumTrend(_draws);
    final sumTailData = TrendService.calculateSumTailTrend(_draws);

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
          const SizedBox(height: 24),
          Text('和尾分布', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SizedBox(
            height: 200,
            child: BarChart(
              BarChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                      ),
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 30,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                      ),
                    ),
                  ),
                  rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                borderData: FlBorderData(show: true, border: Border.all(color: AppColors.border)),
                barGroups: (sumTailData['tailDistribution'] as Map<int, int>).entries.map((e) {
                  return BarChartGroupData(
                    x: e.key,
                    barRods: [
                      BarChartRodData(
                        toY: e.value.toDouble(),
                        color: AppColors.primary,
                        width: 16,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                      ),
                    ],
                  );
                }).toList(),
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

  Widget _buildMissingAnalysisChart() {
    final missingData = TrendService.calculateMissingValues(_draws);
    final positions = ['百位', '十位', '个位'];
    final colors = [AppColors.danger, AppColors.primary, AppColors.warning];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 遗漏分析（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('当前各号码遗漏期数', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          ...List.generate(3, (posIndex) {
            final posData = missingData[posIndex];
            final data = posData['data'] as List<Map<String, dynamic>>;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(positions[posIndex], style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colors[posIndex])),
                const SizedBox(height: 8),
                SizedBox(
                  height: 180,
                  child: BarChart(
                    BarChartData(
                      gridData: FlGridData(show: true, drawVerticalLine: false),
                      titlesData: FlTitlesData(
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 1,
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                            ),
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 30,
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                            ),
                          ),
                        ),
                        rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      ),
                      borderData: FlBorderData(show: true, border: Border.all(color: AppColors.border)),
                      barGroups: data.map((item) {
                        final digit = item['digit'] as int;
                        final miss = item['miss'] as int;
                        return BarChartGroupData(
                          x: digit,
                          barRods: [
                            BarChartRodData(
                              toY: miss.toDouble(),
                              color: miss > 10 ? AppColors.danger : (miss > 5 ? AppColors.warning : AppColors.success),
                              width: 16,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: data.map((item) {
                    final digit = item['digit'] as int;
                    final miss = item['miss'] as int;
                    final color = miss > 10 ? AppColors.danger : (miss > 5 ? AppColors.warning : AppColors.success);
                    return Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: color.withAlpha(26),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: color.withAlpha(128)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            digit.toString(),
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color),
                          ),
                          Text(
                            '${miss}期',
                            style: TextStyle(fontSize: 9, color: color.withAlpha(179)),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
                if (posIndex < 2) const Divider(height: 32),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildHotColdAnalysisChart() {
    final hotColdData = TrendService.calculateHotColdAnalysis(_draws, periods: _periodCount);
    final positions = ['百位', '十位', '个位'];
    final colors = [AppColors.danger, AppColors.primary, AppColors.warning];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 冷热分析（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('热号(高频) / 温号(中频) / 冷号(低频)', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          ...List.generate(3, (posIndex) {
            final posData = hotColdData[positions[posIndex]] as Map<String, dynamic>;
            final frequency = posData['frequency'] as Map<String, int>;
            final hot = posData['hot'] as List<dynamic>;
            final warm = posData['warm'] as List<dynamic>;
            final cold = posData['cold'] as List<dynamic>;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(positions[posIndex], style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: colors[posIndex])),
                const SizedBox(height: 12),
                SizedBox(
                  height: 200,
                  child: BarChart(
                    BarChartData(
                      gridData: FlGridData(show: true, drawVerticalLine: false),
                      titlesData: FlTitlesData(
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 1,
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                            ),
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 30,
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                            ),
                          ),
                        ),
                        rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      ),
                      borderData: FlBorderData(show: true, border: Border.all(color: AppColors.border)),
                      barGroups: frequency.entries.map((e) {
                        final digit = int.parse(e.key);
                        final count = e.value;
                        final isHot = hot.contains(e.key);
                        final isCold = cold.contains(e.key);
                        final color = isHot ? AppColors.danger : (isCold ? AppColors.primary : AppColors.warning);
                        return BarChartGroupData(
                          x: digit,
                          barRods: [
                            BarChartRodData(
                              toY: count.toDouble(),
                              color: color,
                              width: 16,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildHotColdSection('热号', hot.cast<String>(), AppColors.danger),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildHotColdSection('温号', warm.cast<String>(), AppColors.warning),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildHotColdSection('冷号', cold.cast<String>(), AppColors.primary),
                    ),
                  ],
                ),
                if (posIndex < 2) const Divider(height: 32),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildHotColdSection(String title, List<String> digits, Color color) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withAlpha(100)),
      ),
      child: Column(
        children: [
          Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color)),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: digits.map((d) => Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: color.withAlpha(50),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Center(
                child: Text(d, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
              ),
            )).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSizeOddEvenChart() {
    final trendData = TrendService.calculateSizeOddEvenTrend(_draws);
    final sizeTrend = trendData['size'] as Map<String, List<String>>;
    final oddEvenTrend = trendData['oddEven'] as Map<String, List<String>>;
    final positions = ['百位', '十位', '个位'];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 大小单双走势（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('大(5-9) / 小(0-4) / 奇 / 偶', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          ...List.generate(3, (posIndex) {
            final posName = positions[posIndex];
            final sizeList = sizeTrend[posName]!;
            final oddEvenList = oddEvenTrend[posName]!;

            final sizeStats = <String, int>{'大': 0, '小': 0};
            final oddEvenStats = <String, int>{'奇': 0, '偶': 0};

            for (final s in sizeList) sizeStats[s] = sizeStats[s]! + 1;
            for (final s in oddEvenList) oddEvenStats[s] = oddEvenStats[s]! + 1;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(posName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildDistributionPie('大小分布', sizeStats, [AppColors.danger, AppColors.primary]),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildDistributionPie('奇偶分布', oddEvenStats, [AppColors.warning, AppColors.success]),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildTrendSequence('$posName 大小走势', sizeList, {'大': AppColors.danger, '小': AppColors.primary}),
                const SizedBox(height: 8),
                _buildTrendSequence('$posName 奇偶走势', oddEvenList, {'奇': AppColors.warning, '偶': AppColors.success}),
                if (posIndex < 2) const Divider(height: 32),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDistributionPie(String title, Map<String, int> stats, List<Color> colors) {
    final total = stats.values.fold<int>(0, (a, b) => a + b);
    final entries = stats.entries.toList();

    return Column(
      children: [
        Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SizedBox(
          height: 120,
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 20,
              sections: List.generate(entries.length, (i) {
                final count = entries[i].value;
                final percentage = total > 0 ? (count / total * 100) : 0;
                return PieChartSectionData(
                  color: colors[i],
                  value: count.toDouble(),
                  title: '${entries[i].key}\n${percentage.toStringAsFixed(0)}%',
                  radius: 40,
                  titleStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 4),
        ...List.generate(entries.length, (i) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: colors[i], borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 4),
              Text('${entries[i].key}: ${entries[i].value}期', style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
            ],
          );
        }),
      ],
    );
  }

  Widget _buildTrendSequence(String title, List<String> sequence, Map<String, Color> colorMap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        const SizedBox(height: 4),
        Container(
          height: 32,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: sequence.length,
            itemBuilder: (context, index) {
              final value = sequence[index];
              return Container(
                width: 28,
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(
                  color: colorMap[value]!.withAlpha(40),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: colorMap[value]!.withAlpha(100)),
                ),
                child: Center(
                  child: Text(
                    value,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: colorMap[value]),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _build012RouteChart() {
    final routeData = TrendService.calculate012RouteTrend(_draws);
    final positionRoute = routeData['positionRoute'] as Map<String, List<int>>;
    final combinedRoute = routeData['combinedRoute'] as List<String>;
    final positions = ['百位', '十位', '个位'];
    final routeColors = [AppColors.danger, AppColors.primary, AppColors.warning];

    final combinedStats = <String, int>{};
    for (final route in combinedRoute) {
      combinedStats[route] = (combinedStats[route] ?? 0) + 1;
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 012路走势（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('0路(0,3,6,9) / 1路(1,4,7) / 2路(2,5,8)', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          ...List.generate(3, (posIndex) {
            final posName = positions[posIndex];
            final routeList = positionRoute[posName]!;

            final stats = <int, int>{0: 0, 1: 0, 2: 0};
            for (final r in routeList) stats[r] = stats[r]! + 1;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(posName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 160,
                  child: BarChart(
                    BarChartData(
                      gridData: FlGridData(show: true, drawVerticalLine: false),
                      titlesData: FlTitlesData(
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            interval: 1,
                            getTitlesWidget: (value, meta) => Text(
                              '${value.toInt()}路',
                              style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                            ),
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 30,
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 10, color: AppColors.textLight),
                            ),
                          ),
                        ),
                        rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                        topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      ),
                      borderData: FlBorderData(show: true, border: Border.all(color: AppColors.border)),
                      barGroups: stats.entries.map((e) {
                        return BarChartGroupData(
                          x: e.key,
                          barRods: [
                            BarChartRodData(
                              toY: e.value.toDouble(),
                              color: routeColors[e.key],
                              width: 24,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _buildTrendSequence('$posName 012路走势', routeList.map((r) => r.toString()).toList(), {
                  '0': routeColors[0],
                  '1': routeColors[1],
                  '2': routeColors[2],
                }),
                if (posIndex < 2) const Divider(height: 32),
              ],
            );
          }),
          const SizedBox(height: 16),
          Text('组合012路分布', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: () {
              final sorted = combinedStats.entries.toList();
              sorted.sort((a, b) => b.value.compareTo(a.value));
              return sorted.map((e) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.primary.withAlpha(100)),
                  ),
                  child: Text(
                    '${e.key}: ${e.value}期',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary),
                  ),
                );
              }).toList();
            }()),
        ],
      ),
    );
  }

  Widget _buildFormTypeChart() {
    final distribution = TrendService.calculateFormTypeDistribution(_draws);
    final total = distribution.values.fold<int>(0, (a, b) => a + b);

    final colors = [AppColors.danger, AppColors.warning, AppColors.success];
    final formTypes = ['豹子', '组三', '组六'];

    final consecutiveData = TrendService.calculateConsecutiveAnalysis(_draws);
    final pairTypes = consecutiveData['pairTypes'] as List<String>;
    final pairStats = <String, int>{};
    for (final p in pairTypes) {
      pairStats[p] = (pairStats[p] ?? 0) + 1;
    }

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
          const Divider(height: 32),
          Text('连号分析', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          ...(() {
            final sorted = pairStats.entries.toList();
            sorted.sort((a, b) => b.value.compareTo(a.value));
            return sorted.map((e) {
              final color = e.key == '三连号' ? AppColors.danger : (e.key == '二连号' ? AppColors.warning : AppColors.success);
              final percentage = total > 0 ? (e.value / total * 100) : 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 8),
                    Text(e.key, style: const TextStyle(fontSize: 13)),
                    const Spacer(),
                    Text('${e.value}期', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                    const SizedBox(width: 8),
                    Text('${percentage.toStringAsFixed(1)}%', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
                  ],
                ),
              );
            }).toList();
          }()),
        ],
      ),
    );
  }

  Widget _buildDataTableView() {
    final reversedDraws = _draws.reversed.toList();
    final numDistribution = TrendService.calculateNumberDistribution(_draws);
    final distribution = numDistribution['distribution'] as List<List<int>>;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 开奖数据明细（最近$_periodCount期）', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('号码分布热力图：红色表示该号码出现', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(AppColors.primaryLight),
              border: TableBorder.all(color: AppColors.border, width: 0.5),
              columnSpacing: 16,
              columns: [
                const DataColumn(label: Text('期号', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                const DataColumn(label: Text('开奖号', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                ...List.generate(10, (i) => DataColumn(
                  label: Container(
                    width: 28,
                    alignment: Alignment.center,
                    child: Text('$i', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                )),
                const DataColumn(label: Text('和值', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                const DataColumn(label: Text('跨度', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
                const DataColumn(label: Text('形态', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold))),
              ],
              rows: List.generate(reversedDraws.length, (index) {
                final draw = reversedDraws[index];
                final distRow = index < distribution.length ? distribution[index] : List<int>.filled(10, 0);

                return DataRow(
                  color: WidgetStateProperty.all(
                    index % 2 == 0 ? Colors.white : AppColors.bg,
                  ),
                  cells: [
                    DataCell(Text(
                      draw.issue.length > 4 ? draw.issue.substring(draw.issue.length - 3) : draw.issue,
                      style: const TextStyle(fontSize: 11),
                    )),
                    DataCell(Text(
                      draw.numbers,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.primary),
                    )),
                    ...List.generate(10, (digit) {
                      final count = distRow[digit];
                      final isPresent = count > 0;
                      return DataCell(
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isPresent ? AppColors.danger.withAlpha(180) : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: isPresent
                              ? Text(
                                  '$digit',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                                )
                              : Text(
                                  '$digit',
                                  style: TextStyle(fontSize: 11, color: AppColors.textLight),
                                ),
                        ),
                      );
                    }),
                    DataCell(Text('${draw.sumValue}', style: const TextStyle(fontSize: 11))),
                    DataCell(Text('${draw.span}', style: const TextStyle(fontSize: 11))),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: draw.formType == '豹子'
                              ? AppColors.danger.withAlpha(26)
                              : (draw.formType == '组三' ? AppColors.warning.withAlpha(26) : AppColors.success.withAlpha(26)),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          draw.formType,
                          style: TextStyle(
                            fontSize: 10,
                            color: draw.formType == '豹子'
                                ? AppColors.danger
                                : (draw.formType == '组三' ? AppColors.warning : AppColors.success),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }),
            ),
          ),
          const SizedBox(height: 24),
          Text('号码出现次数统计', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _buildNumberFrequencySummary(),
        ],
      ),
    );
  }

  Widget _buildNumberFrequencySummary() {
    final freq = <String, int>{};
    for (var i = 0; i < 10; i++) freq[i.toString()] = 0;

    for (final draw in _draws) {
      if (draw.numbers.length == 3) {
        for (final c in draw.numbers.split('')) {
          freq[c] = freq[c]! + 1;
        }
      }
    }

    final total = freq.values.fold<int>(0, (a, b) => a + b);
    final maxVal = freq.values.reduce((a, b) => a > b ? a : b);

    return Column(
      children: freq.entries.toList().asMap().entries.map((entry) {
        final digit = entry.value.key;
        final count = entry.value.value;
        final ratio = maxVal > 0 ? count / maxVal : 0;
        final percentage = total > 0 ? (count / total * 100) : 0;

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(digit, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio.toDouble(),
                    minHeight: 10,
                    backgroundColor: AppColors.border,
                    valueColor: AlwaysStoppedAnimation(
                      count == maxVal ? AppColors.danger : AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 80,
                child: Text(
                  '$count次 (${percentage.toStringAsFixed(1)}%)',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class _FullConnectionLinePainter extends CustomPainter {
  final List<Map<String, dynamic>> tableData;
  final List<Color> posColors;

  _FullConnectionLinePainter(this.tableData, this.posColors);

  @override
  void paint(Canvas canvas, Size size) {
    if (tableData.length < 2) return;

    // 精确列宽定义，与表格保持一致
    const issueWidth = 48.0;
    const numbersWidth = 52.0;
    const groupWidth = 200.0;
    const posTrendWidth = 200.0;
    const sumValueWidth = 32.0;
    const sumTailWidth = 200.0;
    const spanWidth = 32.0;
    const spanTrendWidth = 200.0;

    const rowHeight = 28.0;
    const cellWidth = 20.0; // 走势列内部每个数字格子的宽度

    // 百位列起始位置 = 期号 + 开奖号 + 组选分布
    const baiweiOffset = issueWidth + numbersWidth + groupWidth;
    // 十位列起始位置
    const shiweiOffset = baiweiOffset + posTrendWidth;
    // 个位列起始位置
    const geweiOffset = shiweiOffset + posTrendWidth;
    // 和尾列起始位置 = 期号 + 开奖号 + 组选 + 百位 + 十位 + 个位 + 和值
    const sumTailOffset = issueWidth + numbersWidth + groupWidth + posTrendWidth * 3 + sumValueWidth;
    // 跨度列起始位置 = 和尾偏移 + 和尾宽 + 跨度值宽
    const spanOffset = sumTailOffset + sumTailWidth + spanWidth;

    // 画百位、十位、个位连线
    for (var posIndex = 0; posIndex < 3; posIndex++) {
      final paint = Paint()
        ..color = posColors[posIndex]
        ..strokeWidth = 1.2
        ..style = PaintingStyle.stroke;

      final path = Path();
      bool isFirst = true;

      final colOffset = posIndex == 0
          ? baiweiOffset
          : (posIndex == 1 ? shiweiOffset : geweiOffset);

      for (var i = 0; i < tableData.length; i++) {
        final data = tableData[i];
        final posData = data['posData'] as Map<String, dynamic>;
        final posName = ['百位', '十位', '个位'][posIndex];
        final posInfo = posData[posName] as Map<String, dynamic>;
        final digit = posInfo['digit'] as int;

        final x = colOffset + digit * cellWidth + cellWidth / 2;
        final y = i * rowHeight + rowHeight / 2;

        if (isFirst) {
          path.moveTo(x, y);
          isFirst = false;
        } else {
          path.lineTo(x, y);
        }
      }

      canvas.drawPath(path, paint);
    }

    // 和尾连线
    final sumTailPaint = Paint()
      ..color = Colors.purple
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final sumTailPath = Path();
    bool sumTailFirst = true;

    for (var i = 0; i < tableData.length; i++) {
      final sumTail = tableData[i]['sumTail'] as int;
      final x = sumTailOffset + sumTail * cellWidth + cellWidth / 2;
      final y = i * rowHeight + rowHeight / 2;

      if (sumTailFirst) {
        sumTailPath.moveTo(x, y);
        sumTailFirst = false;
      } else {
        sumTailPath.lineTo(x, y);
      }
    }
    canvas.drawPath(sumTailPath, sumTailPaint);

    // 跨度连线
    final spanPaint = Paint()
      ..color = Colors.green
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    final spanPath = Path();
    bool spanFirst = true;

    for (var i = 0; i < tableData.length; i++) {
      final span = tableData[i]['span'] as int;
      final x = spanOffset + span * cellWidth + cellWidth / 2;
      final y = i * rowHeight + rowHeight / 2;

      if (spanFirst) {
        spanPath.moveTo(x, y);
        spanFirst = false;
      } else {
        spanPath.lineTo(x, y);
      }
    }
    canvas.drawPath(spanPath, spanPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
