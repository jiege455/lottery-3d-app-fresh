import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/services/ai/ai_system_prompt_builder.dart';
import 'package:lottery_3d_app/services/ai/few_shot_example_store.dart';
import 'package:lottery_3d_app/core/utils/chinese_slang_preprocessor.dart';
import 'package:lottery_3d_app/core/constants/play_types.dart';

void main() {
  group('TASK-005 Prompt规则增强', () {
    final prompt = AiSystemPromptBuilder.build();

    test('含第14条双飞识别规则', () {
      expect(prompt.contains('14. 双飞'), true);
      expect(prompt.contains('shuangfei_g3'), true);
      expect(prompt.contains('shuangfei_g6'), true);
    });

    test('含第15条金额识别规则', () {
      expect(prompt.contains('15. 金额表达'), true);
      expect(prompt.contains('各X'), true);
      expect(prompt.contains('共X'), true);
    });

    test('规则10已修复 span_5 → span5', () {
      expect(prompt.contains('span_5'), false);
      expect(prompt.contains('span5'), true);
    });

    test('规则12已修复 big/small/odd/even → bigsmall/oddeven', () {
      expect(prompt.contains('→big,'), false);
      expect(prompt.contains('→small'), false);
      expect(prompt.contains('→odd,'), false);
      expect(prompt.contains('→even'), false);
      expect(prompt.contains('bigsmall'), true);
      expect(prompt.contains('oddeven'), true);
    });

    test('所有规则引用的玩法code存在于PlayTypes.all', () {
      final codes = PlayTypes.all.map((p) => p.code).toSet();
      final ruleCodes = ['single', 'group3', 'group6', 'dan', 'g6_4', 'g6_dt5',
        'fs_3', 'zq6_3', 'zbl_g6_1', 'span5', 'sum_12', 'bigsmall', 'oddeven',
        'pos1', 'shuangfei_g3', 'shuangfei_g6'];
      for (final code in ruleCodes) {
        expect(codes.contains(code), true, reason: '$code 不存在于PlayTypes.all');
      }
    });

    test('注意事项含飞=双飞声明', () {
      expect(prompt.contains('"飞"="双飞"'), true);
    });
  });

  group('TASK-006 Few-shot扩充', () {
    test('含双飞正例', () {
      final inputs = FewShotExampleStore.allExamples.map((e) => e.input).toList();
      expect(inputs.contains('双飞258'), true);
      expect(inputs.contains('飞112'), true);
    });

    test('含金额表达正例', () {
      final inputs = FewShotExampleStore.allExamples.map((e) => e.input).toList();
      expect(inputs.contains('飞18，08各50'), true);
      expect(inputs.contains('358共6'), true);
    });

    test('含飞字非术语反例', () {
      final inputs = FewShotExampleStore.allExamples.map((e) => e.input).toList();
      expect(inputs.contains('飞机号358'), true);
    });

    test('validatePlayTypeCodes通过', () {
      expect(FewShotExampleStore.validatePlayTypeCodes(), true);
    });

    test('token预算≤1500', () {
      final examples = FewShotExampleStore.getExamples();
      final tokens = FewShotExampleStore.estimateTokens(examples);
      expect(tokens, lessThanOrEqualTo(1500));
    });

    test('既有8个示例保留不变', () {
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
  });

  group('TASK-007 词表飞→双飞映射', () {
    test('飞258 → 含双飞', () {
      final result = ChineseSlangPreprocessor.translateWithDiagnostics('飞258');
      expect(result.normalizedText.contains('双飞'), true);
      expect(result.hits.any((h) => h.original == '飞' && h.replacement == '双飞'), true);
    });

    test('飞机号358 → 不含双飞', () {
      final result = ChineseSlangPreprocessor.translateWithDiagnostics('飞机号358');
      expect(result.normalizedText.contains('双飞'), false);
    });

    test('358直选2倍 → 无术语恒等', () {
      final result = ChineseSlangPreprocessor.translateWithDiagnostics('358直选2倍');
      expect(result.normalizedText, '358直选2倍');
    });

    test('既有8条映射行为不变', () {
      expect(ChineseSlangPreprocessor.translate('米258'), '元258');
      expect(ChineseSlangPreprocessor.translate('块258'), '元258');
      expect(ChineseSlangPreprocessor.translate('打两注'), '投两倍');
      expect(ChineseSlangPreprocessor.translate('来个358'), '组选358');
      expect(ChineseSlangPreprocessor.translate('来一组112'), '组选112');
      expect(ChineseSlangPreprocessor.translate('定个8'), '定位8');
    });

    test('双飞中的飞不重复映射', () {
      final result = ChineseSlangPreprocessor.translateWithDiagnostics('双飞258');
      expect(result.normalizedText.contains('双双飞'), false);
    });
  });
}