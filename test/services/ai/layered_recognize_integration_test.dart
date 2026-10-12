import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_coordinator.dart';
import 'package:lottery_3d_app/services/ai/ai_recognize_models.dart';
import 'package:lottery_3d_app/services/ai/ai_system_prompt_builder.dart';
import 'package:lottery_3d_app/services/ai/few_shot_example_store.dart';
import 'package:lottery_3d_app/core/utils/chinese_slang_preprocessor.dart';
import 'package:lottery_3d_app/core/utils/keyword_rule_scanner.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';
import 'package:lottery_3d_app/core/constants/play_types.dart';
import 'package:flutter/material.dart';

void main() {
  group('集成测试 CO-01~CO-12 三层递进调度', () {
    late AiRecognizeCoordinator coordinator;

    setUp(() {
      coordinator = AiRecognizeCoordinator();
    });

    test('CO-01 L1命中双飞 → 返回结果且lastFilterInfo=本地规则识别', () async {
      final items = await coordinator.recognize(
        input: '双飞258',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(items.length, 1);
      expect(items[0].playType, 'shuangfei_g6');
      expect(coordinator.state, AiRecognizeState.success);
      expect(coordinator.lastFilterInfo, '本地规则识别');
      expect(coordinator.lastResultCount, 1);
    });

    test('CO-02 L1命中金额表达 → 返回结果且multiplier正确', () async {
      final items = await coordinator.recognize(
        input: '飞18，08各50',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(items.length, 2);
      for (final item in items) {
        expect(item.multiplier, 5.0);
      }
      expect(coordinator.state, AiRecognizeState.success);
      expect(coordinator.lastFilterInfo, '本地规则识别');
    });

    test('CO-03 L1命中shuangfei_g3 → playType=shuangfei_g3', () async {
      final items = await coordinator.recognize(
        input: '双飞112',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(items.length, 1);
      expect(items[0].playType, 'shuangfei_g3');
      expect(coordinator.state, AiRecognizeState.success);
    });

    test('CO-04 L1命中共X金额 → multiplier正确', () async {
      final items = await coordinator.recognize(
        input: '飞18，08共100',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(items.length, 2);
      for (final item in items) {
        expect(item.multiplier, 5.0);
      }
    });

    test('CO-05 L1未命中标准格式 → 降级至L3(L3失败返回空)', () async {
      final items = await coordinator.recognize(
        input: '358直选2倍',
        apiKey: 'invalid-key',
        trigger: AiTriggerType.manual,
      );
      expect(coordinator.state, AiRecognizeState.failed);
      expect(items, isEmpty);
    });

    test('CO-06 强制玩法跳过L1 → 直接L3', () async {
      final items = await coordinator.recognize(
        input: '双飞258',
        apiKey: 'invalid-key',
        trigger: AiTriggerType.manual,
        forcePlayType: 'single',
      );
      expect(coordinator.state, AiRecognizeState.failed);
      expect(items, isEmpty);
    });

    test('CO-07 空输入 → 返回空且state=failed', () async {
      final items = await coordinator.recognize(
        input: '   ',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(items, isEmpty);
      expect(coordinator.state, AiRecognizeState.failed);
      expect(coordinator.lastErrorType, AiErrorType.emptyResult);
    });

    test('CO-08 busy状态 → 返回空且errorType=busy', () async {
      final firstCall = coordinator.recognize(
        input: '358直选2倍',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      final items = await coordinator.recognize(
        input: '双飞258',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(items, isEmpty);
      expect(coordinator.lastErrorType, AiErrorType.busy);
      await firstCall;
    });

    test('CO-09 L1命中后lastResultCount正确', () async {
      await coordinator.recognize(
        input: '飞18 08 35',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(coordinator.lastResultCount, 3);
      expect(coordinator.state, AiRecognizeState.success);
    });

    test('CO-10 L1命中直选+各X金额 → multiplier正确', () async {
      final items = await coordinator.recognize(
        input: '358各6',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(items.length, 1);
      expect(items[0].playType, 'single');
      expect(items[0].multiplier, 3.0);
    });

    test('CO-11 飞字非术语 → L1未命中降级至L3', () async {
      final items = await coordinator.recognize(
        input: '飞机号358',
        apiKey: 'invalid-key',
        trigger: AiTriggerType.manual,
      );
      expect(coordinator.state, AiRecognizeState.failed);
      expect(items, isEmpty);
    });

    test('CO-12 reset清空状态', () async {
      await coordinator.recognize(
        input: '双飞258',
        apiKey: 'test-key',
        trigger: AiTriggerType.manual,
      );
      expect(coordinator.state, AiRecognizeState.success);
      coordinator.reset();
      expect(coordinator.state, AiRecognizeState.idle);
      expect(coordinator.lastFilterInfo, isNull);
      expect(coordinator.lastResultCount, 0);
    });
  });

  group('回归测试 RG-01~RG-07 既有功能无回归', () {
    test('RG-01 既有口语映射8条行为不变', () {
      expect(ChineseSlangPreprocessor.translate('米258'), '元258');
      expect(ChineseSlangPreprocessor.translate('块258'), '元258');
      expect(ChineseSlangPreprocessor.translate('打两注'), '投两倍');
      expect(ChineseSlangPreprocessor.translate('来个358'), '组选358');
      expect(ChineseSlangPreprocessor.translate('来一组112'), '组选112');
      expect(ChineseSlangPreprocessor.translate('定个8'), '定位8');
    });

    test('RG-02 Prompt规则1-9、13保留不变', () {
      final prompt = AiSystemPromptBuilder.build();
      expect(prompt.contains('1. 直选'), true);
      expect(prompt.contains('2. 组三'), true);
      expect(prompt.contains('3. 组六'), true);
      expect(prompt.contains('4. 独胆'), true);
      expect(prompt.contains('13. 定位'), true);
      expect(prompt.contains('single'), true);
      expect(prompt.contains('group3'), true);
      expect(prompt.contains('group6'), true);
    });

    test('RG-03 Few-shot既有8个示例保留不变', () {
      final inputs = FewShotExampleStore.allExamples.map((e) => e.input).toList();
      expect(inputs.contains('打两注358'), true);
      expect(inputs.contains('来个358'), true);
      expect(inputs.contains('来一组112'), true);
      expect(inputs.contains('独胆5和358直选'), true);
      expect(inputs.contains('定个8'), true);
      expect(inputs.contains('358组'), true);
      expect(inputs.contains('112组'), true);
      expect(inputs.contains('五块钱打两注组六258'), true);
    });

    test('RG-04 标准格式输入L1不命中(恒等)', () {
      final result = KeywordRuleScanner.scan(input: '358直选2倍');
      expect(result.hit, false);
    });

    test('RG-05 ParsedItem构造行为不变', () {
      final item = ParsedItem(
        number: '358',
        playType: 'single',
        playTypeName: '直选',
        multiplier: 2.0,
        color: Colors.red,
        baseAmount: 2,
        lotteryType: 1,
      );
      expect(item.number, '358');
      expect(item.playType, 'single');
      expect(item.multiplier, 2.0);
      expect(item.baseAmount, 2);
      expect(item.lotteryType, 1);
    });

    test('RG-06 recognize公开签名参数完整', () {
      final coordinator = AiRecognizeCoordinator();
      expect(coordinator.state, AiRecognizeState.idle);
      expect(coordinator.isProcessing, false);
      expect(coordinator.lastErrorType, isNull);
      expect(coordinator.lastErrorMsg, isNull);
      expect(coordinator.lastFilterInfo, isNull);
      expect(coordinator.lastResultCount, 0);
    });

    test('RG-07 AiRecognizeState枚举值不变', () {
      expect(AiRecognizeState.values.length, 4);
      expect(AiRecognizeState.values.contains(AiRecognizeState.idle), true);
      expect(AiRecognizeState.values.contains(AiRecognizeState.loading), true);
      expect(AiRecognizeState.values.contains(AiRecognizeState.success), true);
      expect(AiRecognizeState.values.contains(AiRecognizeState.failed), true);
    });
  });
}