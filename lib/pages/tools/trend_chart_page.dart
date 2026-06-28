// ====================================================================
// 走势图页面
// 优化点：
// 1. 统一尺寸常量 TrendChartMetrics，放大字号/单元格/圆球，提高颜色不透明度
// 2. 修复保存到手机功能：请求运行时权限 + 优先用无需权限的应用专属外部目录
// 3. 每个关键数值均有中文注释说明用途
// ====================================================================
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:screenshot/screenshot.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/theme/app_theme.dart';
import '../../models/draw_record.dart';
import '../../services/trend_service.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/toast.dart';

// ====================================================================
// 走势图尺寸常量集合
// 集中管理所有尺寸/字号/透明度，便于统一调整清晰度
// 所有数值均从原版放大，解决"看不清、数字小"问题
// ====================================================================
class TrendChartMetrics {
  // ---- 表头 ----
  static const double headerHeight = 40.0;     // 表头行高（原32，加大更清晰）
  static const double headerFontSize = 13.0;   // 表头字号（原10）

  // ---- 数据行 ----
  static const double rowHeight = 36.0;        // 数据行高（原28）
  static const double dataFontSize = 13.0;     // 普通数据字号（原10）
  static const double boldDataFontSize = 14.0; // 加粗数据字号（开奖号）

  // ---- 走势单元格 ----
  static const double cellWidth = 26.0;        // 每个数字格宽（原20）
  static const double trendColWidth = 260.0;   // 走势列总宽 = cellWidth*10（原200）
  static const double ballSize = 26.0;         // 命中圆球尺寸（原18）
  static const double ballFontSize = 13.0;     // 圆球内数字字号（原10）
  static const double missFontSize = 12.0;     // 遗漏数字字号（原9）
  static const double groupHitFontSize = 14.0; // 组选命中字号
  static const double groupMissFontSize = 12.0;// 组选未命中字号

  // ---- 固定列宽 ----
  static const double issueWidth = 56.0;       // 期号列宽（原48）
  static const double numbersWidth = 60.0;     // 开奖号列宽（原52）
  static const double sumValueWidth = 38.0;    // 和值/跨度值列宽（原32）

  // ---- 统计行 ----
  static const double statsFontSize = 12.0;    // 统计行字号（原9）
  static const double statsTitleFontSize = 12.0;// 统计标题字号

  // ---- 颜色透明度（提高后更清晰）----
  static const int missAlpha = 200;            // 普通遗漏数字透明度（原120）
  static const int missHighAlpha = 220;        // 高遗漏(>10)数字透明度（原180）
  static const int groupMissAlpha = 180;       // 组选未命中透明度（原100）

  // ---- 整表总宽（= 各列宽之和，用于截图与连线定位）----
  // 期号 + 开奖号 + 组选 + 百位 + 十位 + 个位 + 和值 + 和尾 + 跨度 + 跨度走势
  static const double tableWidth =
      issueWidth + numbersWidth + trendColWidth +
      trendColWidth * 3 + sumValueWidth + trendColWidth +
      sumValueWidth + trendColWidth;
}

class TrendChartPage extends StatefulWidget {
  const TrendChartPage({super.key});

  @override
  State<TrendChartPage> createState() => _TrendChartPageState();
}

class _TrendChartPageState extends State<TrendChartPage> with SingleTickerProviderStateMixin {
  late TabController _tabController;                       // 9 个 Tab 控制器
  int _selectedLotteryType = 1;                            // 1=福彩3D, 2=排列三
  int _periodCount = 100;                                  // 查询期数
  List<DrawRecord> _draws = [];                            // 开奖数据列表
  bool _loading = false;                                   // 加载状态
  String? _error;                                         // 错误信息

  final List<int> _periodOptions = [30, 50, 100, 200];     // 可选期数
  final ScreenshotController _screenshotController = ScreenshotController(); // 截图控制器
  final ScrollController _horizontalScrollController = ScrollController();   // 横向滚动控制器

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 9, vsync: this); // 初始化 9 个 Tab
    _loadData();                                           // 首次加载数据
  }

  @override
  void dispose() {
    _tabController.dispose();                             // 释放 Tab 控制器
    _horizontalScrollController.dispose();                // 释放滚动控制器
    super.dispose();
  }

  // ---- 拉取开奖数据 ----
  Future<void> _loadData() async {
    if (_loading) return;                                  // 防止重复加载
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final draws = await TrendService.fetchTrendData(
        lotteryType: _selectedLotteryType,                // 彩票类型
        count: _periodCount,                              // 期数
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

  // ---- 彩票名称 ----
  String get _lotteryName => _selectedLotteryType == 1 ? '福彩3D' : '排列三';

  // ====================================================================
  // 保存走势图为图片到手机
  // 修复方案：
  // 1. 先请求存储权限（Android 9 及以下需要）
  // 2. 优先保存到应用专属外部目录 getExternalStorageDirectory()（无需权限，文件管理器可见）
  // 3. 尝试公共 Pictures 目录（需权限，老版本可用）
  // 4. 回退到应用内部文档目录
  // 5. 保存成功后弹出 SnackBar，并提供"分享"按钮兜底（用户可存到相册）
  // ====================================================================
  Future<void> _saveChartAsImage() async {
    try {
      // 1. 先捕获完整走势图图片
      final Uint8List? imageBytes = await _captureFullChart();
      if (imageBytes == null) {
        if (mounted) {
          ToastUtil.error(context, '截图失败，请重试');
        }
        return;
      }

      // 2. 生成文件名：走势图_福彩3D_时间戳.png
      final fileName = '走势图_${_lotteryName}_${DateTime.now().millisecondsSinceEpoch}.png';

      String? savedPath; // 最终保存路径

      // 3. 优先尝试保存到"应用专属外部存储目录"
      //    该目录无需任何权限，Android 各版本均可写入，且用户可通过文件管理器查看
      //    路径示例：/storage/emulated/0/Android/data/<包名>/files/走势图/
      try {
        final externalDir = await getExternalStorageDirectory();
        if (externalDir != null) {
          final appDir = Directory('${externalDir.path}/走势图');
          if (!await appDir.exists()) {
            await appDir.create(recursive: true); // 目录不存在则递归创建
          }
          final file = File('${appDir.path}/$fileName');
          await file.writeAsBytes(imageBytes);   // 写入图片字节
          savedPath = file.path;
        }
      } catch (e) {
        // 应用专属目录写入失败，继续尝试其他方式
        debugPrint('[TrendChart] 应用专属目录保存失败: $e');
      }

      // 4. 尝试保存到公共 Pictures 目录（相册可直接看到）
      //    Android 10+ 分区存储限制下，需先请求权限；老版本可直接写
      if (savedPath == null && Platform.isAndroid) {
        // 请求存储权限（permission_handler 已在依赖中）
        // Android 13+ 使用 READ_MEDIA_IMAGES，10-12 用 WRITE_EXTERNAL_STORAGE
        Permission permission = Permission.storage;
        final status = await permission.request();
        if (status.isGranted || status.isLimited) {
          try {
            final publicDir = Directory('/storage/emulated/0/Pictures/走势图');
            if (!await publicDir.exists()) {
              await publicDir.create(recursive: true);
            }
            final file = File('${publicDir.path}/$fileName');
            await file.writeAsBytes(imageBytes);
            savedPath = file.path;
          } catch (e) {
            // 公共目录写入失败（分区存储限制），继续回退
            debugPrint('[TrendChart] 公共目录保存失败: $e');
          }
        }
      }

      // 5. 最终回退：保存到应用内部文档目录（一定可写，但用户不易找到）
      if (savedPath == null) {
        final directory = await getApplicationDocumentsDirectory();
        final picturesDir = Directory('${directory.path}/走势图');
        if (!await picturesDir.exists()) {
          await picturesDir.create(recursive: true);
        }
        final file = File('${picturesDir.path}/$fileName');
        await file.writeAsBytes(imageBytes);
        savedPath = file.path;
      }

      // 6. 弹出保存成功提示，并提供"分享"按钮（用户可借此保存到相册）
      if (mounted) {
        final isPublic = savedPath!.contains('Pictures/走势图') &&
            !savedPath.contains('Android/data');
        ToastUtil.success(
          context,
          isPublic
              ? '已保存到相册 Pictures/走势图/$fileName'
              : '已保存到：$savedPath\n(可通过文件管理器查看，或点击分享存到相册)',
        );
        // 延迟弹出分享选项，让用户先看到成功提示
        Future.delayed(const Duration(milliseconds: 800), () {
          if (mounted) {
            _showShareDialog(savedPath!);
          }
        });
      }
    } catch (e) {
      if (mounted) {
        ToastUtil.error(context, '保存失败: $e');
      }
    }
  }

  // ---- 弹出分享对话框（用户可选择分享或保存到相册）----
  void _showShareDialog(String filePath) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('是否分享或保存到相册？'),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: '分享/存相册',
          onPressed: () {
            Share.shareXFiles(
              [XFile(filePath)],
              text: '$_lotteryName 走势图（最近$_periodCount期）',
            );
          },
        ),
      ),
    );
  }

  // ---- 分享走势图 ----
  Future<void> _shareChart() async {
    try {
      final Uint8List? imageBytes = await _captureFullChart();
      if (imageBytes == null) {
        if (mounted) {
          ToastUtil.error(context, '截图失败，请重试');
        }
        return;
      }

      // 保存到临时目录后调用系统分享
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
        ToastUtil.error(context, '分享失败: $e');
      }
    }
  }

  // ====================================================================
  // 使用 off-screen 渲染捕获完整走势图（不受滚动裁剪影响）
  // 尺寸全部引用 TrendChartMetrics 常量，保证截图与显示一致且清晰
  // ====================================================================
  Future<Uint8List?> _captureFullChart() async {
    final tableDataResult = TrendService.calculatePositionTableData(_draws);
    final tableData = tableDataResult['tableData'] as List<Map<String, dynamic>>;
    final stats = TrendService.calculatePositionStats(_draws);
    final posColors = [Colors.red, Colors.blue, Colors.pink];

    // 整表宽度（引用常量）
    const tableWidth = TrendChartMetrics.tableWidth;
    // 内容高度 = 标题区 + 表头 + 数据行 + 统计行
    final contentHeight = 60.0 +                           // 标题区
        TrendChartMetrics.headerHeight +                   // 表头
        tableData.length * TrendChartMetrics.rowHeight +   // 数据行
        4 * TrendChartMetrics.rowHeight;                   // 4 行统计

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
                        style: const TextStyle(
                          fontSize: 20,                    // 截图标题字号加大
                          fontWeight: FontWeight.bold,
                          color: Colors.red,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _buildFullTableHeader(),               // 表头
                    Stack(
                      children: [
                        _buildFullConnectionLines(tableData, posColors), // 连线
                        Column(
                          children: List.generate(tableData.length, (index) {
                            return _buildFullTableRow(tableData[index], index); // 数据行
                          }),
                        ),
                      ],
                    ),
                    _buildFullStatsRow(stats, ['百位', '十位', '个位']), // 统计行
                  ],
                ),
              ),
            ),
          ),
        ),
        delay: const Duration(milliseconds: 500),           // 等待渲染完成
        pixelRatio: 3.0,                                   // 像素比提高到3.0（原2.0），截图更清晰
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
        title: const Text('走势图', style: TextStyle(fontSize: 18)),
        actions: [
          if (!_loading && _error == null && _draws.isNotEmpty) ...[
            IconButton(
              onPressed: _saveChartAsImage,                // 保存到手机
              icon: const Icon(Icons.save_alt, size: 24),
              tooltip: '保存图片',
            ),
            IconButton(
              onPressed: _shareChart,                      // 分享
              icon: const Icon(Icons.share, size: 24),
              tooltip: '分享',
            ),
          ],
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,                              // Tab 可滚动
          tabAlignment: TabAlignment.start,
          labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600), // Tab 字号加大
          unselectedLabelStyle: const TextStyle(fontSize: 14),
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
          _buildControls(),                                // 顶部控制栏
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
                                  _buildDigitTrendChart(),   // 基本走势
                                  _buildSumTrendChart(),     // 和值走势
                                  _buildSpanTrendChart(),    // 跨度走势
                                  _buildMissingAnalysisChart(), // 遗漏分析
                                  _buildHotColdAnalysisChart(), // 冷热分析
                                  _buildSizeOddEvenChart(),  // 大小单双
                                  _build012RouteChart(),     // 012路
                                  _buildFormTypeChart(),     // 形态分布
                                  _buildDataTableView(),     // 数据表格
                                ],
                              ),
                          ),
          ),
        ],
      ),
    );
  }

  // ---- 顶部控制栏：彩票类型切换 + 期数选择 + 刷新 ----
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
                ButtonSegment(value: 1, label: Text('福彩3D', style: TextStyle(fontSize: 14))),
                ButtonSegment(value: 2, label: Text('排列三', style: TextStyle(fontSize: 14))),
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
              child: Text('${v}期', style: const TextStyle(fontSize: 14)),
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
            icon: const Icon(Icons.refresh, size: 24),
          ),
        ],
      ),
    );
  }

  // ---- 错误状态显示 ----
  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline, size: 48, color: AppColors.danger),
          const SizedBox(height: 12),
          Text('加载失败', style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Text(_error!, style: TextStyle(fontSize: 13, color: AppColors.textLight), textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh, size: 18),
            label: const Text('重试', style: TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }

  // ====================================================================
  // 基本走势图（主表）
  // 横向滚动，包含：期号/开奖号/组选分布/百位/十位/个位/和值/和尾/跨度/跨度走势
  // ====================================================================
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
              scrollDirection: Axis.horizontal,             // 横向滚动查看完整走势
              physics: const ClampingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFullTableHeader(),                  // 表头
                  Stack(
                    children: [
                      _buildFullConnectionLines(tableData, posColors), // 连线层
                      Column(
                        children: List.generate(tableData.length, (index) {
                          return _buildFullTableRow(tableData[index], index); // 数据行
                        }),
                      ),
                    ],
                  ),
                  _buildFullStatsRow(stats, positions),     // 统计行
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---- 表头行 ----
  Widget _buildFullTableHeader() {
    return Container(
      height: TrendChartMetrics.headerHeight,               // 表头高度（加大）
      decoration: BoxDecoration(
        color: const Color(0xFFE8E8E8),
        border: Border.all(color: const Color(0xFFCCCCCC), width: 0.5),
      ),
      child: Row(
        children: [
          _buildFullHeaderCell('期号', TrendChartMetrics.issueWidth),
          _buildFullHeaderCell('开奖号', TrendChartMetrics.numbersWidth),
          _buildFullHeaderCell('组选0-9分布图', TrendChartMetrics.trendColWidth),
          _buildFullHeaderCell('百位走势', TrendChartMetrics.trendColWidth),
          _buildFullHeaderCell('十位走势', TrendChartMetrics.trendColWidth),
          _buildFullHeaderCell('个位走势', TrendChartMetrics.trendColWidth),
          _buildFullHeaderCell('和值', TrendChartMetrics.sumValueWidth),
          _buildFullHeaderCell('和尾走势', TrendChartMetrics.trendColWidth),
          _buildFullHeaderCell('跨度', TrendChartMetrics.sumValueWidth),
          _buildFullHeaderCell('跨度走势', TrendChartMetrics.trendColWidth),
        ],
      ),
    );
  }

  // ---- 表头单元格 ----
  Widget _buildFullHeaderCell(String text, double width) {
    return Container(
      width: width,
      height: TrendChartMetrics.headerHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: TrendChartMetrics.headerFontSize,       // 表头字号加大
          fontWeight: FontWeight.bold,
          color: Colors.black87,
        ),
      ),
    );
  }

  // ---- 数据行 ----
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

    // 期号只显示后 3 位
    final displayIssue = issue.length > 4 ? issue.substring(issue.length - 3) : issue;
    final digits = [
      int.parse(numbers[0]),
      int.parse(numbers[1]),
      int.parse(numbers[2]),
    ];

    return Container(
      height: TrendChartMetrics.rowHeight,                  // 数据行高（加大）
      decoration: BoxDecoration(
        color: index % 2 == 0 ? Colors.white : const Color(0xFFF5F5F5), // 隔行变色
        border: Border(
          left: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
          right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
          bottom: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5),
        ),
      ),
      child: Row(
        children: [
          _buildFullDataCell(displayIssue, TrendChartMetrics.issueWidth),
          _buildFullDataCell(numbers, TrendChartMetrics.numbersWidth, isBold: true, color: Colors.blue),
          _buildGroupDistributionCell(digits, TrendChartMetrics.trendColWidth),
          ...List.generate(3, (posIndex) {
            final posName = ['百位', '十位', '个位'][posIndex];
            final posInfo = posData[posName] as Map<String, dynamic>;
            final hitDigit = posInfo['digit'] as int;
            final missList = posMissData[posName]!;
            return _buildPositionTrendCell(hitDigit, missList, TrendChartMetrics.trendColWidth, posIndex);
          }),
          _buildFullDataCell('$sumValue', TrendChartMetrics.sumValueWidth, color: Colors.purple),
          _buildSumTailCell(sumTail, sumTailMiss, TrendChartMetrics.trendColWidth),
          _buildFullDataCell('$span', TrendChartMetrics.sumValueWidth, color: Colors.purple),
          _buildSpanTrendCell(span, spanMiss, TrendChartMetrics.trendColWidth),
        ],
      ),
    );
  }

  // ---- 普通数据单元格 ----
  Widget _buildFullDataCell(String text, double width, {bool isBold = false, Color? color}) {
    return Container(
      width: width,
      height: TrendChartMetrics.rowHeight,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: isBold ? TrendChartMetrics.boldDataFontSize : TrendChartMetrics.dataFontSize,
          fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          color: color ?? Colors.black87,
        ),
      ),
    );
  }

  // ---- 组选 0-9 分布单元格（命中的号码红色显示）----
  Widget _buildGroupDistributionCell(List<int> digits, double width) {
    final uniqueDigits = digits.toSet().toList()..sort();
    return Container(
      width: width,
      height: TrendChartMetrics.rowHeight,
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
            width: TrendChartMetrics.cellWidth,             // 单元格宽（加大）
            height: TrendChartMetrics.rowHeight,
            alignment: Alignment.center,
            child: isHit
                ? Text(
                    '$digit',
                    style: const TextStyle(
                      fontSize: TrendChartMetrics.groupHitFontSize, // 命中字号加大
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  )
                : Text(
                    '$digit',
                    style: TextStyle(
                      fontSize: TrendChartMetrics.groupMissFontSize, // 未命中字号加大
                      color: Colors.grey.withAlpha(TrendChartMetrics.groupMissAlpha), // 透明度提高
                    ),
                  ),
          );
        }),
      ),
    );
  }

  // ---- 百位/十位/个位 走势单元格（命中圆球 + 遗漏数字）----
  Widget _buildPositionTrendCell(int hitDigit, List<int> missList, double width, int posIndex) {
    final bgColors = [const Color(0xFFFFF3E0), const Color(0xFFE8F5E9), const Color(0xFFFCE4EC)];
    final dotColors = [Colors.red, Colors.blue, Colors.pink];
    return Container(
      width: width,
      height: TrendChartMetrics.rowHeight,
      decoration: BoxDecoration(
        color: bgColors[posIndex],
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Row(
        children: List.generate(10, (digit) {
          final isHit = digit == hitDigit;
          final missCount = missList[digit];
          return Container(
            width: TrendChartMetrics.cellWidth,             // 单元格宽（加大）
            height: TrendChartMetrics.rowHeight,
            alignment: Alignment.center,
            child: isHit
                ? Container(
                    width: TrendChartMetrics.ballSize,      // 圆球尺寸（加大）
                    height: TrendChartMetrics.ballSize,
                    decoration: BoxDecoration(
                      color: dotColors[posIndex],
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$digit',
                      style: const TextStyle(
                        fontSize: TrendChartMetrics.ballFontSize, // 圆球字号加大
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  )
                : Text(
                    '$missCount',
                    style: TextStyle(
                      fontSize: TrendChartMetrics.missFontSize, // 遗漏字号加大
                      color: missCount > 10
                          ? Colors.red.withAlpha(TrendChartMetrics.missHighAlpha) // 高遗漏红色加深
                          : Colors.grey.withAlpha(TrendChartMetrics.missAlpha),   // 普通遗漏加深
                    ),
                  ),
          );
        }),
      ),
    );
  }

  // ---- 和尾走势单元格 ----
  Widget _buildSumTailCell(int sumTail, List<int> missList, double width) {
    return Container(
      width: width,
      height: TrendChartMetrics.rowHeight,
      decoration: BoxDecoration(
        color: const Color(0xFFF3E5F5),
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Row(
        children: List.generate(10, (digit) {
          final isHit = digit == sumTail;
          final missCount = missList[digit];
          return Container(
            width: TrendChartMetrics.cellWidth,
            height: TrendChartMetrics.rowHeight,
            alignment: Alignment.center,
            child: isHit
                ? Container(
                    width: TrendChartMetrics.ballSize,
                    height: TrendChartMetrics.ballSize,
                    decoration: const BoxDecoration(
                      color: Colors.purple,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$digit',
                      style: const TextStyle(
                        fontSize: TrendChartMetrics.ballFontSize,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  )
                : Text(
                    '$missCount',
                    style: TextStyle(
                      fontSize: TrendChartMetrics.missFontSize,
                      color: missCount > 10
                          ? Colors.red.withAlpha(TrendChartMetrics.missHighAlpha)
                          : Colors.grey.withAlpha(TrendChartMetrics.missAlpha),
                    ),
                  ),
          );
        }),
      ),
    );
  }

  // ---- 跨度走势单元格 ----
  Widget _buildSpanTrendCell(int span, List<int> missList, double width) {
    return Container(
      width: width,
      height: TrendChartMetrics.rowHeight,
      decoration: BoxDecoration(
        color: const Color(0xFFE8F5E9),
        border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
      ),
      child: Row(
        children: List.generate(10, (digit) {
          final isHit = digit == span;
          final missCount = missList[digit];
          return Container(
            width: TrendChartMetrics.cellWidth,
            height: TrendChartMetrics.rowHeight,
            alignment: Alignment.center,
            child: isHit
                ? Container(
                    width: TrendChartMetrics.ballSize,
                    height: TrendChartMetrics.ballSize,
                    decoration: const BoxDecoration(
                      color: Colors.green,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$digit',
                      style: const TextStyle(
                        fontSize: TrendChartMetrics.ballFontSize,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  )
                : Text(
                    '$missCount',
                    style: TextStyle(
                      fontSize: TrendChartMetrics.missFontSize,
                      color: missCount > 10
                          ? Colors.red.withAlpha(TrendChartMetrics.missHighAlpha)
                          : Colors.grey.withAlpha(TrendChartMetrics.missAlpha),
                    ),
                  ),
          );
        }),
      ),
    );
  }

  // ---- 连线层（CustomPaint 绘制百位/十位/个位/和尾/跨度连线）----
  Widget _buildFullConnectionLines(List<Map<String, dynamic>> tableData, List<Color> posColors) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size(
          TrendChartMetrics.tableWidth,                     // 总宽度（引用常量）
          tableData.length * TrendChartMetrics.rowHeight,   // 总高度
        ),
        painter: _FullConnectionLinePainter(tableData, posColors),
      ),
    );
  }

  // ---- 统计行（出现次数/最大遗漏/当前遗漏/最大连出）----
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

  // ---- 单行统计区块 ----
  Widget _buildFullStatsSection(String title, Map<String, dynamic> stats, List<String> positions) {
    // 根据标题映射到统计字段 key
    final statKey = title == '出现次数' ? 'count' :
                    title == '最大遗漏' ? 'maxMiss' :
                    title == '当前遗漏' ? 'currentMiss' : 'maxConsecutive';

    // 构建 10 个数字的统计单元格
    Widget buildStatCells(Map<int, Map<String, int>> posStats) {
      return Row(
        children: List.generate(10, (digit) {
          final value = posStats[digit]![statKey] ?? 0;
          return Container(
            width: TrendChartMetrics.cellWidth,
            height: TrendChartMetrics.rowHeight,
            alignment: Alignment.center,
            child: Text(
              '$value',
              style: TextStyle(
                fontSize: TrendChartMetrics.statsFontSize, // 统计字号加大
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

    // 空占位单元格
    Widget buildEmptyCells(double width) {
      return Container(
        width: width,
        height: TrendChartMetrics.rowHeight,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
        ),
        child: const Text(''),
      );
    }

    return Container(
      height: TrendChartMetrics.rowHeight,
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
          // 统计标题（期号+开奖号列合并）
          Container(
            width: TrendChartMetrics.issueWidth + TrendChartMetrics.numbersWidth,
            height: TrendChartMetrics.rowHeight,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
            ),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: TrendChartMetrics.statsTitleFontSize,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ),
          // 组选分布统计（空白占位）
          buildEmptyCells(TrendChartMetrics.trendColWidth),
          // 百位、十位、个位统计
          ...List.generate(3, (posIndex) {
            final posName = positions[posIndex];
            final posStats = stats[posName] as Map<int, Map<String, int>>;
            return Container(
              width: TrendChartMetrics.trendColWidth,
              height: TrendChartMetrics.rowHeight,
              decoration: BoxDecoration(
                border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
              ),
              child: buildStatCells(posStats),
            );
          }),
          // 和值（空白占位）
          buildEmptyCells(TrendChartMetrics.sumValueWidth),
          // 和尾走势统计
          Container(
            width: TrendChartMetrics.trendColWidth,
            height: TrendChartMetrics.rowHeight,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
            ),
            child: buildStatCells(stats['和尾'] as Map<int, Map<String, int>>),
          ),
          // 跨度（空白占位）
          buildEmptyCells(TrendChartMetrics.sumValueWidth),
          // 跨度走势统计
          Container(
            width: TrendChartMetrics.trendColWidth,
            height: TrendChartMetrics.rowHeight,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: const Color(0xFFCCCCCC), width: 0.5)),
            ),
            child: buildStatCells(stats['跨度'] as Map<int, Map<String, int>>),
          ),
        ],
      ),
    );
  }

  // ====================================================================
  // 和值走势图（折线图 + 和尾柱状图）
  // 字号整体放大，坐标轴标签更清晰
  // ====================================================================
  Widget _buildSumTrendChart() {
    final sumTrend = TrendService.calculateSumTrend(_draws);
    final sumTailData = TrendService.calculateSumTailTrend(_draws);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 和值走势图（最近$_periodCount期）', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('和值范围: 0-27', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          SizedBox(
            height: 320,                                       // 图表高度加大
            child: LineChart(
              LineChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 5,
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary), // 字号加大
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (sumTrend.length / 5).ceil().toDouble(),
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index >= 0 && index < _draws.length) {
                          final issue = _draws.reversed.toList()[index].issue;
                          final displayIssue = issue.length > 4 ? issue.substring(issue.length - 3) : issue;
                          return Text(
                            displayIssue,
                            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
                    barWidth: 2.5,                              // 线宽加大
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) {
                        return FlDotCirclePainter(
                          radius: 4,                            // 圆点加大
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
                          const TextStyle(color: AppColors.primary, fontSize: 13),
                        );
                      }).toList();
                    },
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('和尾分布', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          SizedBox(
            height: 240,                                       // 柱状图高度加大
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
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
                        width: 20,                             // 柱宽加大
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

  // ====================================================================
  // 跨度走势图（折线图）
  // ====================================================================
  Widget _buildSpanTrendChart() {
    final spanTrend = TrendService.calculateSpanTrend(_draws);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 跨度走势图（最近$_periodCount期）', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('跨度范围: 0-9', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          SizedBox(
            height: 320,
            child: LineChart(
              LineChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 2,
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (spanTrend.length / 5).ceil().toDouble(),
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index >= 0 && index < _draws.length) {
                          final issue = _draws.reversed.toList()[index].issue;
                          final displayIssue = issue.length > 4 ? issue.substring(issue.length - 3) : issue;
                          return Text(
                            displayIssue,
                            style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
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
                    barWidth: 2.5,
                    isStrokeCapRound: true,
                    dotData: FlDotData(
                      show: true,
                      getDotPainter: (spot, percent, bar, index) {
                        return FlDotCirclePainter(
                          radius: 4,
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
                          const TextStyle(color: AppColors.warning, fontSize: 13),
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

  // ====================================================================
  // 遗漏分析（柱状图 + 号码卡片）
  // ====================================================================
  Widget _buildMissingAnalysisChart() {
    final missingData = TrendService.calculateMissingValues(_draws);
    final positions = ['百位', '十位', '个位'];
    final colors = [AppColors.danger, AppColors.primary, AppColors.warning];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 遗漏分析（最近$_periodCount期）', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('当前各号码遗漏期数', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          ...List.generate(3, (posIndex) {
            final posData = missingData[posIndex];
            final data = posData['data'] as List<Map<String, dynamic>>;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(positions[posIndex], style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors[posIndex])),
                const SizedBox(height: 8),
                SizedBox(
                  height: 220,                                 // 柱状图高度加大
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
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 36,
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
                              width: 20,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // 号码遗漏卡片
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: data.map((item) {
                    final digit = item['digit'] as int;
                    final miss = item['miss'] as int;
                    final color = miss > 10 ? AppColors.danger : (miss > 5 ? AppColors.warning : AppColors.success);
                    return Container(
                      width: 60,                               // 卡片加大
                      height: 60,
                      decoration: BoxDecoration(
                        color: color.withAlpha(26),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: color.withAlpha(128), width: 1.5),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            digit.toString(),
                            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color), // 字号加大
                          ),
                          Text(
                            '${miss}期',
                            style: TextStyle(fontSize: 12, color: color.withAlpha(200)),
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

  // ====================================================================
  // 冷热分析（柱状图 + 热/温/冷号展示）
  // ====================================================================
  Widget _buildHotColdAnalysisChart() {
    final hotColdData = TrendService.calculateHotColdAnalysis(_draws, periods: _periodCount);
    final positions = ['百位', '十位', '个位'];
    final colors = [AppColors.danger, AppColors.primary, AppColors.warning];

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 冷热分析（最近$_periodCount期）', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('热号(高频) / 温号(中频) / 冷号(低频)', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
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
                Text(positions[posIndex], style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors[posIndex])),
                const SizedBox(height: 12),
                SizedBox(
                  height: 240,                                 // 柱状图高度加大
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
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 36,
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
                              width: 20,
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

  // ---- 热温冷号小区块 ----
  Widget _buildHotColdSection(String title, List<String> digits, Color color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withAlpha(100), width: 1.5),
      ),
      child: Column(
        children: [
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: digits.map((d) => Container(
              width: 34,                                       // 号码块加大
              height: 34,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: color.withAlpha(50),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Text(d, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
              ),
            )).toList(),
          ),
        ],
      ),
    );
  }

  // ====================================================================
  // 大小单双走势（饼图 + 走势序列）
  // ====================================================================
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
          Text('$_lotteryName 大小单双走势（最近$_periodCount期）', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('大(5-9) / 小(0-4) / 奇 / 偶', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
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
                Text(posName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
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

  // ---- 分布饼图 ----
  Widget _buildDistributionPie(String title, Map<String, int> stats, List<Color> colors) {
    final total = stats.values.fold<int>(0, (a, b) => a + b);
    final entries = stats.entries.toList();

    return Column(
      children: [
        Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SizedBox(
          height: 150,                                         // 饼图加大
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 28,
              sections: List.generate(entries.length, (i) {
                final count = entries[i].value;
                final percentage = total > 0 ? (count / total * 100) : 0;
                return PieChartSectionData(
                  color: colors[i],
                  value: count.toDouble(),
                  title: '${entries[i].key}\n${percentage.toStringAsFixed(0)}%',
                  radius: 48,
                  titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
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
              Container(width: 10, height: 10, decoration: BoxDecoration(color: colors[i], borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 4),
              Text('${entries[i].key}: ${entries[i].value}期', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ],
          );
        }),
      ],
    );
  }

  // ---- 走势序列（横向滚动色块）----
  Widget _buildTrendSequence(String title, List<String> sequence, Map<String, Color> colorMap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        const SizedBox(height: 4),
        Container(
          height: 38,                                           // 色块高度加大
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: sequence.length,
            itemBuilder: (context, index) {
              final value = sequence[index];
              return Container(
                width: 34,                                      // 色块宽度加大
                margin: const EdgeInsets.only(right: 2),
                decoration: BoxDecoration(
                  color: colorMap[value]!.withAlpha(40),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: colorMap[value]!.withAlpha(100), width: 1.2),
                ),
                child: Center(
                  child: Text(
                    value,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: colorMap[value]),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  // ====================================================================
  // 012 路走势（柱状图 + 走势序列 + 组合分布）
  // ====================================================================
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
          Text('$_lotteryName 012路走势（最近$_periodCount期）', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('0路(0,3,6,9) / 1路(1,4,7) / 2路(2,5,8)', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          ...List.generate(3, (posIndex) {
            final posName = positions[posIndex];
            final routeList = positionRoute[posName]!;

            final stats = <int, int>{0: 0, 1: 0, 2: 0};
            for (final r in routeList) stats[r] = stats[r]! + 1;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(posName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 200,                                 // 柱状图高度加大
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
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            ),
                          ),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 36,
                            getTitlesWidget: (value, meta) => Text(
                              value.toInt().toString(),
                              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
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
                              width: 28,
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
          Text('组合012路分布', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: () {
              final sorted = combinedStats.entries.toList();
              sorted.sort((a, b) => b.value.compareTo(a.value));
              return sorted.map((e) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.primary.withAlpha(100), width: 1.2),
                  ),
                  child: Text(
                    '${e.key}: ${e.value}期',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.primary),
                  ),
                );
              }).toList();
            }(),
          ),
        ],
      ),
    );
  }

  // ====================================================================
  // 形态分布（饼图 + 连号分析）
  // ====================================================================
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
          Text('$_lotteryName 形态分布（最近$_periodCount期）', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('总计: $total 期', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          const SizedBox(height: 24),
          SizedBox(
            height: 240,                                         // 饼图加大
            child: PieChart(
              PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 48,
                sections: List.generate(3, (i) {
                  final count = distribution[formTypes[i]] ?? 0;
                  final percentage = total > 0 ? (count / total * 100) : 0;
                  return PieChartSectionData(
                    color: colors[i],
                    value: count.toDouble(),
                    title: '$count期\n${percentage.toStringAsFixed(1)}%',
                    radius: 68,
                    titleStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white),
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
                  Container(width: 18, height: 18, decoration: BoxDecoration(color: colors[i], borderRadius: BorderRadius.circular(4))),
                  const SizedBox(width: 12),
                  Text(formTypes[i], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Text('$count 期', style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
                  const SizedBox(width: 12),
                  Text('${percentage.toStringAsFixed(1)}%', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: colors[i])),
                ],
              ),
            );
          }),
          const Divider(height: 32),
          Text('连号分析', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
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
                    Container(width: 14, height: 14, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 8),
                    Text(e.key, style: const TextStyle(fontSize: 14)),
                    const Spacer(),
                    Text('${e.value}期', style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
                    const SizedBox(width: 8),
                    Text('${percentage.toStringAsFixed(1)}%', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
                  ],
                ),
              );
            }).toList();
          }()),
        ],
      ),
    );
  }

  // ====================================================================
  // 数据表格视图（号码分布热力图）
  // ====================================================================
  Widget _buildDataTableView() {
    final reversedDraws = _draws.reversed.toList();
    final numDistribution = TrendService.calculateNumberDistribution(_draws);
    final distribution = numDistribution['distribution'] as List<List<int>>;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$_lotteryName 开奖数据明细（最近$_periodCount期）', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('号码分布热力图：红色表示该号码出现', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(AppColors.primaryLight),
              border: TableBorder.all(color: AppColors.border, width: 0.5),
              columnSpacing: 16,
              headingRowHeight: 44,                            // 表头行高加大
              dataRowHeight: 44,                               // 数据行高加大
              columns: [
                const DataColumn(label: Text('期号', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
                const DataColumn(label: Text('开奖号', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
                ...List.generate(10, (i) => DataColumn(
                  label: Container(
                    width: 32,                                 // 列宽加大
                    alignment: Alignment.center,
                    child: Text('$i', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                  ),
                )),
                const DataColumn(label: Text('和值', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
                const DataColumn(label: Text('跨度', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
                const DataColumn(label: Text('形态', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold))),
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
                      style: const TextStyle(fontSize: 13),
                    )),
                    DataCell(Text(
                      draw.numbers,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.primary),
                    )),
                    ...List.generate(10, (digit) {
                      final count = distRow[digit];
                      final isPresent = count > 0;
                      return DataCell(
                        Container(
                          width: 32,
                          height: 32,                         // 单元格加大
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isPresent ? AppColors.danger.withAlpha(180) : Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: isPresent
                              ? Text(
                                  '$digit',
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white),
                                )
                              : Text(
                                  '$digit',
                                  style: TextStyle(fontSize: 13, color: AppColors.textLight),
                                ),
                        ),
                      );
                    }),
                    DataCell(Text('${draw.sumValue}', style: const TextStyle(fontSize: 13))),
                    DataCell(Text('${draw.span}', style: const TextStyle(fontSize: 13))),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: draw.formType == '豹子'
                              ? AppColors.danger.withAlpha(26)
                              : (draw.formType == '组三' ? AppColors.warning.withAlpha(26) : AppColors.success.withAlpha(26)),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          draw.formType,
                          style: TextStyle(
                            fontSize: 12,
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
          Text('号码出现次数统计', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          _buildNumberFrequencySummary(),
        ],
      ),
    );
  }

  // ---- 号码出现次数统计（进度条）----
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
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              Container(
                width: 38,                                     // 号码块加大
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(digit, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primary)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio.toDouble(),
                    minHeight: 14,                             // 进度条高度加大
                    backgroundColor: AppColors.border,
                    valueColor: AlwaysStoppedAnimation(
                      count == maxVal ? AppColors.danger : AppColors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 96,
                child: Text(
                  '$count次 (${percentage.toStringAsFixed(1)}%)',
                  style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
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

// ====================================================================
// 连线画笔：绘制百位/十位/个位/和尾/跨度的走势连线
// 所有偏移常量引用 TrendChartMetrics，保证与表格列位完全对齐
// ====================================================================
class _FullConnectionLinePainter extends CustomPainter {
  final List<Map<String, dynamic>> tableData;
  final List<Color> posColors;

  _FullConnectionLinePainter(this.tableData, this.posColors);

  @override
  void paint(Canvas canvas, Size size) {
    if (tableData.length < 2) return;                        // 数据不足 2 行无法连线

    // 引用统一尺寸常量，保证连线与表格列对齐
    const issueWidth = TrendChartMetrics.issueWidth;         // 期号列宽
    const numbersWidth = TrendChartMetrics.numbersWidth;     // 开奖号列宽
    const groupWidth = TrendChartMetrics.trendColWidth;      // 组选分布列宽
    const posTrendWidth = TrendChartMetrics.trendColWidth;   // 单个走势列宽
    const sumValueWidth = TrendChartMetrics.sumValueWidth;   // 和值/跨度值列宽
    const sumTailWidth = TrendChartMetrics.trendColWidth;    // 和尾走势列宽
    const spanWidth = TrendChartMetrics.sumValueWidth;       // 跨度值列宽
    const spanTrendWidth = TrendChartMetrics.trendColWidth;  // 跨度走势列宽

    const rowHeight = TrendChartMetrics.rowHeight;           // 数据行高
    const cellWidth = TrendChartMetrics.cellWidth;           // 单个数字格宽

    // 各走势列的起始 X 坐标
    // 百位列起始 = 期号 + 开奖号 + 组选分布
    const baiweiOffset = issueWidth + numbersWidth + groupWidth;
    // 十位列起始
    const shiweiOffset = baiweiOffset + posTrendWidth;
    // 个位列起始
    const geweiOffset = shiweiOffset + posTrendWidth;
    // 和尾列起始 = 期号 + 开奖号 + 组选 + 百位 + 十位 + 个位 + 和值
    const sumTailOffset = issueWidth + numbersWidth + groupWidth + posTrendWidth * 3 + sumValueWidth;
    // 跨度列起始 = 和尾偏移 + 和尾宽 + 跨度值宽
    const spanOffset = sumTailOffset + sumTailWidth + spanWidth;

    // 画百位、十位、个位连线
    for (var posIndex = 0; posIndex < 3; posIndex++) {
      final paint = Paint()
        ..color = posColors[posIndex]
        ..strokeWidth = 1.8                                  // 线宽加大（原1.2）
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

        // 圆心 X = 列起始 + 数字格宽 * digit + 半格宽
        final x = colOffset + digit * cellWidth + cellWidth / 2;
        // 圆心 Y = 行高 * i + 半行高
        final y = i * rowHeight + rowHeight / 2;

        if (isFirst) {
          path.moveTo(x, y);                                 // 第一段移动到起点
          isFirst = false;
        } else {
          path.lineTo(x, y);                                 // 后续段连线
        }
      }

      canvas.drawPath(path, paint);                          // 绘制连线
    }

    // 和尾连线
    final sumTailPaint = Paint()
      ..color = Colors.purple
      ..strokeWidth = 1.6                                    // 线宽加大（原1.0）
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
      ..strokeWidth = 1.6                                    // 线宽加大（原1.0）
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
