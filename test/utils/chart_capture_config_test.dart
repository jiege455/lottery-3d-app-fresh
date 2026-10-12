import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:lottery_3d_app/utils/chart_capture_config.dart';

void main() {
  group('computeTargetSize', () {
    test('30期返回正确尺寸', () {
      final result = ChartCaptureConfig.computeTargetSize(30);
      expect(result.width, 2020.0);
      expect(result.height, 1536.0); // 60 + 48 + 30*42 + 4*42 = 1536
    });

    test('50期返回正确尺寸', () {
      final result = ChartCaptureConfig.computeTargetSize(50);
      expect(result.width, 2020.0);
      expect(result.height, 2376.0); // 60 + 48 + 50*42 + 4*42 = 2376
    });

    test('100期返回正确尺寸', () {
      final result = ChartCaptureConfig.computeTargetSize(100);
      expect(result.width, 2020.0);
      expect(result.height, 4476.0); // 60 + 48 + 100*42 + 4*42 = 4476
    });

    test('200期返回正确尺寸', () {
      final result = ChartCaptureConfig.computeTargetSize(200);
      expect(result.width, 2020.0);
      expect(result.height, 8676.0); // 60 + 48 + 200*42 + 4*42 = 8676
    });

    test('0期返回正确尺寸', () {
      final result = ChartCaptureConfig.computeTargetSize(0);
      expect(result.width, 2020.0);
      expect(result.height, 276.0); // 60 + 48 + 0 + 4*42 = 276
    });
  });

  group('computeAdaptivePixelRatio', () {
    test('30期不降级', () {
      final result = ChartCaptureConfig.computeAdaptivePixelRatio(
        contentWidth: 2020,
        contentHeight: 1904,
      );
      expect(result, 3.0);
    });

    test('100期不降级', () {
      final result = ChartCaptureConfig.computeAdaptivePixelRatio(
        contentWidth: 2020,
        contentHeight: 4476,
      );
      expect(result, 3.0);
    });

    test('200期降级至1.5', () {
      final result = ChartCaptureConfig.computeAdaptivePixelRatio(
        contentWidth: 2020,
        contentHeight: 8676,
      );
      expect(result, 1.5);
    });

    test('超高内容保底1.0', () {
      final result = ChartCaptureConfig.computeAdaptivePixelRatio(
        contentWidth: 2020,
        contentHeight: 20000,
      );
      expect(result, 1.0);
    });

    test('0.5步进降级至2.5', () {
      final result = ChartCaptureConfig.computeAdaptivePixelRatio(
        contentWidth: 2020,
        contentHeight: 6000,
      );
      expect(result, 2.5);
    });

    test('自定义gpuLimit参数生效', () {
      final result = ChartCaptureConfig.computeAdaptivePixelRatio(
        contentWidth: 2020,
        contentHeight: 4476,
        gpuLimit: 8192,
      );
      // maxRatioByWidth = 8192/2020 = 4.06, maxRatioByHeight = 8192/4476 = 1.83
      // maxAllowed = 1.83, pixelRatio = min(3.0, floor(3.66)/2) = min(3.0, 1.5) = 1.5
      expect(result, 1.5);
    });
  });
}