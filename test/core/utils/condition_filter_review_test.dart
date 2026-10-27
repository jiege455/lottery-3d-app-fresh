import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lottery_3d_app/core/utils/condition_filter_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('复盘补充·极端组合与数据流', () {
    test('R-01 极端混合：四要素+无效重复按次+输入内重复并存', () {
      final r = buildNumberPreview(
        rawText: '123 12 ab 456 123 12 789,456',
        existingNumbers: {'789'},
      );
      expect(r.netNewNumbers, ['123', '456']);
      expect(r.invalidItems.map((i) => i.token).toList(), ['12', 'ab', '12']);
      expect(r.invalidItems.where((i) => i.token == '12'), hasLength(2),
          reason: '无效token重复出现按次列出');
      expect(r.existingDuplicates, ['789']);

      expect(r.inInputDuplicates, ['123', '456']);
      expect(r.totalCountAfterSave, 3);
    });

    test('R-02 无效token不参与输入内重复跟踪', () {
      final r = buildNumberPreview(rawText: '12 12 ab ab', existingNumbers: {});
      expect(r.inInputDuplicates, isEmpty, reason: '非3位token跳过seen跟踪');
      expect(r.invalidItems, hasLength(4));
      expect(r.netNewNumbers, isEmpty);
      expect(r.totalCountAfterSave, 0);
    });

    test('R-03 Tab与多空格混合分隔解析一致', () {
      final r = buildNumberPreview(rawText: '123\t456  789', existingNumbers: {});
      expect(r.netNewNumbers, ['123', '456', '789']);
    });

    test('R-04 前导零重复与净新增并存', () {
      final r = buildNumberPreview(rawText: '012 012 345', existingNumbers: {'345'});
      expect(r.netNewNumbers, ['012']);
      expect(r.existingDuplicates, ['345']);
      expect(r.inInputDuplicates, ['012']);
      expect(r.totalCountAfterSave, 2);
    });

    test('R-05 弹窗保存数据流模拟：净新增并集落盘后基数更新（幂等重验）', () async {
      final existing = <String>{'789'};
      var preview = buildNumberPreview(rawText: '123 456 789', existingNumbers: existing);
      expect(preview.netNewNumbers, ['123', '456']);
      expect(preview.totalCountAfterSave, 3);

      existing.addAll(preview.netNewNumbers);
      await CondFilterStore.saveNumbers(lotteryType: 1, numbers: existing);
      final state = await CondFilterStore.load();
      expect(state.fuNumbers, {'789', '123', '456'});

      final previewAfter = buildNumberPreview(rawText: '123 456 789', existingNumbers: state.fuNumbers);
      expect(previewAfter.netNewNumbers, isEmpty, reason: '重复确认幂等：已入库号码转为存量重复');
      expect(previewAfter.existingDuplicates, ['123', '456', '789']);
      expect(previewAfter.totalCountAfterSave, 3);
    });

    test('R-06 切侧预览重算模拟：同输入对不同侧名单', () {
      const input = '123 456';
      final fuPreview = buildNumberPreview(rawText: input, existingNumbers: {'123'});
      final tiPreview = buildNumberPreview(rawText: input, existingNumbers: {});
      expect(fuPreview.netNewNumbers, ['456']);
      expect(fuPreview.existingDuplicates, ['123']);
      expect(fuPreview.totalCountAfterSave, 2);
      expect(tiPreview.netNewNumbers, ['123', '456']);
      expect(tiPreview.totalCountAfterSave, 2);
    });

    test('R-07 空名单清空后预览语义翻转模拟', () {
      var existing = <String>{'789'};
      final before = buildNumberPreview(rawText: '789 123', existingNumbers: existing);
      expect(before.netNewNumbers, ['123']);
      expect(before.existingDuplicates, ['789']);

      existing = <String>{};
      final after = buildNumberPreview(rawText: '789 123', existingNumbers: existing);
      expect(after.netNewNumbers, ['789', '123'], reason: '清空后原存量重复转为净新增');
      expect(after.existingDuplicates, isEmpty);
      expect(after.totalCountAfterSave, 2);
    });
  });
}