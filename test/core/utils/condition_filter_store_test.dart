import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lottery_3d_app/core/utils/condition_filter_store.dart';
import 'package:lottery_3d_app/models/bet_record.dart';

BetRecord _bet({
  int? id,
  String number = '123',
  String playType = 'single',
  String playTypeName = '直选',
  int lotteryType = 1,
  double multiplier = 5.0,
  double exportedMultiplier = 0.0,
}) {
  return BetRecord(
    id: id,
    number: number,
    playType: playType,
    playTypeName: playTypeName,
    lotteryType: lotteryType,
    multiplier: multiplier,
    exportedMultiplier: exportedMultiplier,
  );
}

void main() {
  group('P组 parseNumberInput', () {
    test('P-01 多分隔符混合批量解析', () {
      final r = parseNumberInput('123 456,789\n012');
      expect(r.validNumbers, ['123', '456', '789', '012']);
      expect(r.invalidTokens, isEmpty);
    });

    test('P-02 非法项拒绝并保留顺序', () {
      final r = parseNumberInput('12 1234 12a 456');
      expect(r.validNumbers, ['456']);
      expect(r.invalidTokens, ['12', '1234', '12a']);
    });

    test('P-03 重复号码去重', () {
      final r = parseNumberInput('456 456');
      expect(r.validNumbers, ['456']);
    });

    test('P-04 全角分隔符支持', () {
      final r = parseNumberInput('123，456、789；000');
      expect(r.validNumbers, ['123', '456', '789', '000']);
    });

    test('P-05 全部非法', () {
      final r = parseNumberInput('aa bb cc');
      expect(r.validNumbers, isEmpty);
      expect(r.invalidTokens, ['aa', 'bb', 'cc']);
    });

    test('P-06 空串与纯分隔符', () {
      expect(parseNumberInput('').validNumbers, isEmpty);
      expect(parseNumberInput(' , \n').validNumbers, isEmpty);
      expect(parseNumberInput(' , \n').invalidTokens, isEmpty);
    });

    test('P-07 前导零保留、位数不足拒绝', () {
      final r = parseNumberInput('012 0 00 999');
      expect(r.validNumbers, ['012', '999']);
      expect(r.invalidTokens, ['0', '00']);
    });
  });

  group('H组 isConditionHit', () {
    test('H-01 福彩直选命中', () {
      expect(
        isConditionHit(playType: 'single', number: '123', lotteryType: 1, fuNumbers: {'123'}, tiNumbers: {}),
        isTrue,
      );
    });

    test('H-02 豹子直选命中（Q2）', () {
      expect(
        isConditionHit(playType: 'baozi_single', number: '111', lotteryType: 2, fuNumbers: {}, tiNumbers: {'111'}),
        isTrue,
      );
    });

    test('H-03 彩种隔离（福名单不影响体）', () {
      expect(
        isConditionHit(playType: 'single', number: '123', lotteryType: 1, fuNumbers: {}, tiNumbers: {'123'}),
        isFalse,
      );
    });

    test('H-04 号码精确匹配', () {
      expect(
        isConditionHit(playType: 'single', number: '321', lotteryType: 1, fuNumbers: {'123'}, tiNumbers: {}),
        isFalse,
      );
    });

    test('H-05 非直选玩法不筛', () {
      expect(
        isConditionHit(playType: 'group3', number: '112', lotteryType: 1, fuNumbers: {'112'}, tiNumbers: {}),
        isFalse,
      );
    });

    test('H-06 转圈不命中', () {
      expect(
        isConditionHit(playType: 'zq6_3', number: '123', lotteryType: 1, fuNumbers: {'123'}, tiNumbers: {}),
        isFalse,
      );
    });

    test('H-07 两名单皆空', () {
      expect(
        isConditionHit(playType: 'single', number: '123', lotteryType: 1, fuNumbers: {}, tiNumbers: {}),
        isFalse,
      );
    });

    test('H-08 lotteryType 防御', () {
      expect(
        isConditionHit(playType: 'single', number: '123', lotteryType: 3, fuNumbers: {'123'}, tiNumbers: {'123'}),
        isFalse,
      );
    });
  });

  group('C组 buildExportCandidates', () {
    test('C-01 全量池作用域：显示筛选隐藏不影响导出（R5/A9）', () {
      final allBets = [_bet(id: 1, number: '123', multiplier: 5)];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: [],
        displayMergedIdMap: {},
        selectedIds: {},
        fuNumbers: {'123'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.candidates, hasLength(1));
      expect(r.totalCount, 1);
    });

    test('C-02 彩种隔离（A3/E7）', () {
      final allBets = [
        _bet(id: 1, number: '123', lotteryType: 1),
        _bet(id: 2, number: '123', lotteryType: 2, multiplier: 4),
      ];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: allBets,
        displayMergedIdMap: {},
        selectedIds: {},
        fuNumbers: {},
        tiNumbers: {'123'},
        sortDesc: true,
      );
      expect(r.candidates, hasLength(1));
      expect(r.candidates.first.lotteryType, 2);
    });

    test('C-03 筛中直选+勾选非直选并存（A5/R2）', () {
      final direct = _bet(id: 1, number: '123', multiplier: 5);
      final group = _bet(id: 2, number: '012', playType: 'group3', playTypeName: '组三');
      final r = buildExportCandidates(
        allBets: [direct, group],
        filteredBets: [direct, group],
        displayMergedIdMap: {},
        selectedIds: {2},
        fuNumbers: {'123'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.candidates, hasLength(2));
      expect(r.totalCount, 2);
      expect(r.candidates.any((b) => b.playType == 'single'), isTrue);
      expect(r.candidates.any((b) => b.playType == 'group3'), isTrue);
    });

    test('C-04 勾选对直选失效（A4）', () {
      final direct = _bet(id: 1, number: '789');
      final r = buildExportCandidates(
        allBets: [direct],
        filteredBets: [direct],
        displayMergedIdMap: {},
        selectedIds: {1},
        fuNumbers: {},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.candidates, isEmpty);
      expect(r.totalCount, 0);
    });

    test('C-05 同号合并（E4/A8）', () {
      final allBets = [
        _bet(id: 1, number: '123', multiplier: 2),
        _bet(id: 2, number: '123', multiplier: 3),
      ];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: allBets,
        displayMergedIdMap: {},
        selectedIds: {},
        fuNumbers: {'123'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.candidates, hasLength(1));
      final rep = r.candidates.first;
      expect(rep.multiplier, 5.0);
      expect(rep.remainingMultiplier, 5.0);
      expect(r.mergedIdMap[rep.id], hasLength(2));
      expect(r.mergedIdMap[rep.id], containsAll([1, 2]));
    });

    test('C-06 已提完剔除（E8/R7）', () {
      final allBets = [_bet(id: 1, number: '123', multiplier: 5, exportedMultiplier: 5)];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: allBets,
        displayMergedIdMap: {},
        selectedIds: {},
        fuNumbers: {'123'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.candidates, isEmpty);
    });

    test('C-07 名单空+零勾选（E1/A11）', () {
      final allBets = [_bet(id: 1)];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: allBets,
        displayMergedIdMap: {},
        selectedIds: {},
        fuNumbers: {},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.candidates, isEmpty);
      expect(r.totalCount, 0);
    });

    test('C-08 名单有但池中无（E2）', () {
      final allBets = [_bet(id: 1, number: '123')];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: allBets,
        displayMergedIdMap: {},
        selectedIds: {},
        fuNumbers: {'456'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.totalCount, 0);
    });

    test('C-09 转圈同号不入选（Q2）', () {
      final allBets = [_bet(id: 1, number: '123', playType: 'zq6_3', playTypeName: '转圈')];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: allBets,
        displayMergedIdMap: {},
        selectedIds: {},
        fuNumbers: {'123'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.candidates, isEmpty);
    });

    test('C-10 Q4计数口径', () {
      final direct1 = _bet(id: 1, number: '111');
      final direct2 = _bet(id: 2, number: '222');
      final direct3 = _bet(id: 3, number: '333');
      final g1 = _bet(id: 4, number: '012', playType: 'group3', playTypeName: '组三');
      final g2 = _bet(id: 5, number: '345', playType: 'group3', playTypeName: '组三');
      final r = buildExportCandidates(
        allBets: [direct1, direct2, direct3, g1, g2],
        filteredBets: [direct1, direct2, direct3, g1, g2],
        displayMergedIdMap: {},
        selectedIds: {4, 5},
        fuNumbers: {'111', '222', '333'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(r.totalCount, 5);
    });

    test('C-11 跨名单同号并存（6.1-2）', () {
      final allBets = [
        _bet(id: 1, number: '123', lotteryType: 1),
        _bet(id: 2, number: '123', lotteryType: 2),
      ];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: allBets,
        displayMergedIdMap: {},
        selectedIds: {},
        fuNumbers: {'123'},
        tiNumbers: {'123'},
        sortDesc: true,
      );
      expect(r.candidates, hasLength(2));
    });

    test('C-12 统一排序（两方向）', () {
      final direct = _bet(id: 1, number: '123', multiplier: 5);
      final group = _bet(id: 2, number: '012', playType: 'group3', playTypeName: '组三', multiplier: 2);
      final rDesc = buildExportCandidates(
        allBets: [direct, group],
        filteredBets: [direct, group],
        displayMergedIdMap: {},
        selectedIds: {2},
        fuNumbers: {'123'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(rDesc.candidates.first.remainingMultiplier, 5.0);
      final rAsc = buildExportCandidates(
        allBets: [direct, group],
        filteredBets: [direct, group],
        displayMergedIdMap: {},
        selectedIds: {2},
        fuNumbers: {'123'},
        tiNumbers: {},
        sortDesc: false,
      );
      expect(rAsc.candidates.first.remainingMultiplier, 2.0);
    });

    test('纯度断言：传入集合不被修改、null id 跳过', () {
      final allBets = [_bet(id: null, number: '123'), _bet(id: 1, number: '456')];
      final filtered = [allBets[1]];
      final displayMap = {1: [1]};
      final selected = <int>{1};
      final allBetsBefore = List<BetRecord>.from(allBets);
      buildExportCandidates(
        allBets: allBets,
        filteredBets: filtered,
        displayMergedIdMap: displayMap,
        selectedIds: selected,
        fuNumbers: {'456'},
        tiNumbers: {},
        sortDesc: true,
      );
      expect(allBets.length, allBetsBefore.length);
      expect(selected, {1});
      expect(displayMap[1], [1]);
    });
  });

  group('S组 CondFilterStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('S-01 无键默认态', () async {
      final state = await CondFilterStore.load();
      expect(state.enabled, isFalse);
      expect(state.fuNumbers, isEmpty);
      expect(state.tiNumbers, isEmpty);
    });

    test('S-02 完整恢复（A7 判定层）', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('multiplier_condition_filter_enabled', true);
      await prefs.setStringList(
          'multiplier_condition_filter_numbers_fu', ['123', '456']);
      await prefs.setStringList(
          'multiplier_condition_filter_numbers_ti', ['789', '012']);
      final state = await CondFilterStore.load();
      expect(state.enabled, isTrue);
      expect(state.fuNumbers, {'123', '456'});
      expect(state.tiNumbers, {'789', '012'});
    });

    test('S-03 键级独立：存福不动体', () async {
      await CondFilterStore.saveNumbers(lotteryType: 1, numbers: {'123', '456'});
      await CondFilterStore.saveNumbers(lotteryType: 2, numbers: {'789'});
      await CondFilterStore.saveNumbers(lotteryType: 1, numbers: {'999'});
      final state = await CondFilterStore.load();
      expect(state.fuNumbers, {'999'});
      expect(state.tiNumbers, {'789'});
    });

    test('S-04 开关与名单独立（E9）', () async {
      await CondFilterStore.saveEnabled(true);
      await CondFilterStore.saveNumbers(lotteryType: 1, numbers: {});
      final state = await CondFilterStore.load();
      expect(state.enabled, isTrue);
      expect(state.fuNumbers, isEmpty);
    });

    test('S-05 写入异常返回 false 不抛出（评审覆盖）', () async {
      final ok = await CondFilterStore.saveNumbers(lotteryType: 9, numbers: {'123'});
      expect(ok, isFalse);
      final ok2 = await CondFilterStore.saveEnabled(true);
      expect(ok2, isTrue);
    });
  });
}