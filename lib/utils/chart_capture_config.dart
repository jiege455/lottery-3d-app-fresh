import 'dart:math';
import 'package:flutter/material.dart';

/// 走势图截图尺寸自适应计算模块
///
/// 提供纯函数计算 off-screen 渲染的目标尺寸与自适应像素比，
/// 保证截图完整不裁剪且不超出 GPU 纹理上限。
/// 无 Flutter widget 依赖、无 IO 副作用、无状态，可独立单元测试。
class ChartCaptureConfig {
  /// GPU 最大纹理尺寸（多数现代 Android 设备支持 16384）
  static const int gpuMaxTextureSize = 16384;

  /// 标题区高度（与 trend_chart_page.dart 中一致）
  static const double titleAreaHeight = 60.0;

  /// 统计行数（出现次数/最大遗漏/当前遗漏/最大连出）
  static const int statsRowCount = 4;

  // ---- 从 TrendChartMetrics 引用的尺寸常量（保持与屏幕展示一致）----
  // 整表总宽 = 期号(64) + 开奖号(68) + 组选(300) + 百位(300) + 十位(300)
  //         + 个位(300) + 和值(44) + 和尾(300) + 跨度(44) + 跨度走势(300) = 2020
  static const double _tableWidth = 2020.0;
  // 表头行高
  static const double _headerHeight = 48.0;
  // 数据行高
  static const double _rowHeight = 42.0;

  /// 计算走势图 off-screen 渲染的目标逻辑尺寸。
  ///
  /// 入参：
  ///   dataRowCount - 数据行数量（来自 TrendService.calculatePositionTableData 的 tableData.length）
  /// 出参：
  ///   Size - 目标逻辑尺寸（width = tableWidth, height = 完整内容高度）
  /// 前置条件：
  ///   dataRowCount >= 0
  /// 后置条件：
  ///   返回的 Size.width == 2020.0
  ///   返回的 Size.height == 60 + 48 + dataRowCount × 42 + 4 × 42
  /// 异常映射：
  ///   无异常（纯算术运算，输入为 int 不可能溢出）
  static Size computeTargetSize(int dataRowCount) {
    final contentHeight = titleAreaHeight +
        _headerHeight +
        dataRowCount * _rowHeight +
        statsRowCount * _rowHeight;
    return Size(_tableWidth, contentHeight);
  }

  /// 计算自适应像素比，保证最终像素尺寸不超出 GPU 纹理上限。
  ///
  /// 入参：
  ///   contentWidth   - 内容逻辑宽度（通常为 TrendChartMetrics.tableWidth）
  ///   contentHeight  - 内容逻辑高度（来自 computeTargetSize 的 height）
  ///   preferredRatio - 期望像素比（默认 3.0，即高清档）
  ///   gpuLimit       - GPU 最大纹理尺寸（默认 16384）
  /// 出参：
  ///   double - 自适应后的像素比，范围 [1.0, preferredRatio]，按 0.5 步进
  /// 前置条件：
  ///   contentWidth > 0 && contentHeight > 0 && preferredRatio > 0 && gpuLimit > 0
  /// 后置条件：
  ///   max(contentWidth, contentHeight) × 返回值 <= gpuLimit
  ///   返回值 >= 1.0
  ///   返回值 × 2 为整数（0.5 步进约束）
  /// 异常映射：
  ///   无异常（纯算术运算）
  static double computeAdaptivePixelRatio({
    required double contentWidth,
    required double contentHeight,
    double preferredRatio = 3.0,
    int gpuLimit = gpuMaxTextureSize,
  }) {
    final maxRatioByWidth = gpuLimit / contentWidth;
    final maxRatioByHeight = gpuLimit / contentHeight;
    final maxAllowedRatio = min(maxRatioByWidth, maxRatioByHeight);
    final pixelRatio = min(preferredRatio, (maxAllowedRatio * 2).floor() / 2);
    return max(pixelRatio, 1.0);
  }
}