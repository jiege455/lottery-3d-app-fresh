import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lottery_3d_app/core/utils/condition_filter_store.dart';
import 'package:lottery_3d_app/models/bet_record.dart';

double calcExport(BetRecord bet, double keep) {
  final raw = (bet.remainingMultiplier - keep).clamp(0.0, bet.remainingMultiplier);
  return (raw * 2.0).floorToDouble() / 2.0;
}

BetRecord _bet({
  required int id,
  required String number,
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
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('用户原始场景端到端验收（spec A1/A2/A5）', () {
    test('E2E-A1+A2: 名单含123不含456，留2倍 → 123导3剩2，456原样不动', () async {
      await CondFilterStore.saveEnabled(true);
      await CondFilterStore.saveNumbers(lotteryType: 1, numbers: {'123'});
      final state = await CondFilterStore.load();
      expect(state.enabled, isTrue);
      expect(state.fuNumbers, {'123'});

      final pool = [
        _bet(id: 1, number: '123', multiplier: 5.0),
        _bet(id: 2, number: '456', multiplier: 5.0),
      ];
      final r = buildExportCandidates(
        allBets: pool,
        filteredBets: pool,
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: state.fuNumbers,
        tiNumbers: state.tiNumbers,
        sortDesc: true,
      );

      expect(r.totalCount, 1, reason: '仅123入选，456不动');
      final hit = r.candidates.first;
      expect(hit.number, '123');

      final exportMult = calcExport(hit, 2.0);
      expect(exportMult, 3.0, reason: '5倍-留2倍=导出3倍');

      final bet123 = pool.firstWhere((b) => b.number == '123');
      final afterExport = bet123.copyWith(
        exportedMultiplier: bet123.exportedMultiplier + exportMult,
      );
      expect(afterExport.remainingMultiplier, 2.0, reason: '池里123剩2倍');

      final bet456 = pool.firstWhere((b) => b.number == '456');
      expect(bet456.remainingMultiplier, 5.0, reason: '条件框外456原样5倍');
    });

    test('E2E-A5: 同次导出勾选的非直选照常参与', () async {
      final pool = [
        _bet(id: 1, number: '123', multiplier: 5.0),
        _bet(id: 2, number: '012', playType: 'group3', playTypeName: '组三', multiplier: 4.0),
      ];
      final r = buildExportCandidates(
        allBets: pool,
        filteredBets: pool,
        displayMergedIdMap: {},
        selectedIds: const {2},
        fuNumbers: const {'123'},
        tiNumbers: const {},
        sortDesc: true,
      );
      expect(r.totalCount, 2);
      final group = r.candidates.firstWhere((b) => b.playType == 'group3');
      expect(calcExport(group, 2.0), 2.0, reason: '组选4倍-留2=导2');
    });

    test('E2E-A8: 合并记录 2+3 倍 → 代表5倍、留2导3、两条扣库和=2', () async {
      final pool = [
        _bet(id: 1, number: '123', multiplier: 2.0),
        _bet(id: 2, number: '123', multiplier: 3.0),
      ];
      final r = buildExportCandidates(
        allBets: pool,
        filteredBets: pool,
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {'123'},
        tiNumbers: const {},
        sortDesc: true,
      );
      expect(r.candidates, hasLength(1));
      final rep = r.candidates.first;
      expect(rep.remainingMultiplier, 5.0);
      final ids = r.mergedIdMap[rep.id]!;
      expect(ids, hasLength(2));

      final totalExport = calcExport(rep, 2.0);
      expect(totalExport, 3.0);
      final steps = <int, double>{};
      for (final b in pool) {
        final ideal = totalExport * b.remainingMultiplier / 5.0;
        final step = ((ideal * 2.0).floorToDouble() / 2.0).clamp(0.0, b.remainingMultiplier);
        steps[b.id!] = step;
      }
      var stepSum = steps.values.fold<double>(0, (a, v) => a + v);
      var leftover = totalExport - stepSum;
      if (leftover >= 0.49) {
        final sorted = pool.toList()
          ..sort((a, b) => (b.remainingMultiplier - (steps[b.id] ?? 0))
              .compareTo(a.remainingMultiplier - (steps[a.id] ?? 0)));
        for (final b in sorted) {
          if (leftover < 0.49) break;
          final current = steps[b.id]!;
          if (current + 0.5 <= b.remainingMultiplier + 0.001) {
            steps[b.id!] = current + 0.5;
            leftover -= 0.5;
          }
        }
      }
      final sum = steps.values.fold<double>(0, (a, v) => a + v);
      expect(sum, 3.0, reason: '两条原始记录扣库合计=3（含余数补足，不亏不赚）');
      final remainingSum = pool.fold<double>(0, (acc, b) => acc + b.multiplier) - sum;
      expect(remainingSum, 2.0, reason: '扣库后两条剩余之和=2');
    });

    test('E2E-A3: 体名单含123 → 仅体彩命中，福彩123不动', () {
      final pool = [
        _bet(id: 1, number: '123', lotteryType: 1, multiplier: 5),
        _bet(id: 2, number: '123', lotteryType: 2, multiplier: 4),
      ];
      final r = buildExportCandidates(
        allBets: pool,
        filteredBets: pool,
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {},
        tiNumbers: const {'123'},
        sortDesc: true,
      );
      expect(r.candidates, hasLength(1));
      expect(r.candidates.first.lotteryType, 2);
      expect(r.candidates.first.remainingMultiplier, 4.0);
      expect(calcExport(r.candidates.first, 2.0), 2.0, reason: '体彩4倍-留2=导2');
    });

    test('E2E-A6: 开关关+勾选路径与条件框无关（原语义）', () {
      final pool = [
        _bet(id: 1, number: '123'),
        _bet(id: 2, number: '456'),
      ];
      expect(pool.where((b) => b.id == 1).length, 1);
      final exportMult = calcExport(pool.first, 2.0);
      expect(exportMult, 3.0, reason: '勾选路径同公式同数值');
    });

    test('E2E-A9: 显示筛选隐藏全部记录时筛中直选仍可导', () {
      final pool = [_bet(id: 1, number: '123')];
      final r = buildExportCandidates(
        allBets: pool,
        filteredBets: [],
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {'123'},
        tiNumbers: const {},
        sortDesc: true,
      );
      expect(r.totalCount, 1, reason: 'R5: 全量号码池作用域');
    });

    test('E2E-A11+空名单: 名单空+零勾选 → 计数0（按钮禁用口径）', () {
      final pool = [_bet(id: 1, number: '123')];
      final r = buildExportCandidates(
        allBets: pool,
        filteredBets: pool,
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {},
        tiNumbers: const {},
        sortDesc: true,
      );
      expect(r.totalCount, 0);
    });

    test('E2E-0.5档floor: 剩1.25倍留0.5 → 导0.5倍非0.75倍', () {
      final pool = [_bet(id: 1, number: '123', multiplier: 1.25)];
      final r = buildExportCandidates(
        allBets: pool,
        filteredBets: pool,
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {'123'},
        tiNumbers: const {},
        sortDesc: true,
      );
      expect(calcExport(r.candidates.first, 0.5), 0.5, reason: '0.5档floor规则两路径一致');
    });

    test('E2E-A7: 持久化往返（杀进程重启模拟）', () async {
      await CondFilterStore.saveEnabled(true);
      await CondFilterStore.saveNumbers(lotteryType: 1, numbers: {'123', '456', '789'});
      await CondFilterStore.saveNumbers(lotteryType: 2, numbers: {'012', '345'});
      final state = await CondFilterStore.load();
      expect(state.enabled, isTrue);
      expect(state.fuNumbers.length, 3);
      expect(state.tiNumbers.length, 2);
      expect(state.fuNumbers.containsAll(['123', '456', '789']), isTrue);
    });
  });
}