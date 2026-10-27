import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/condition_filter_store.dart';
import 'package:lottery_3d_app/models/bet_record.dart';

BetRecord _bet(int id, String number, int lotteryType) => BetRecord(
      id: id, number: number, playType: 'single', playTypeName: '直选',
      lotteryType: lotteryType, multiplier: 5.0);

void main() {
  group('R5修订·彩种约束导出（2026-10-21 用户确认）', () {
    test('彩种=福：体名单筛中的体彩直选不导出（用户报告场景回归）', () {
      final allBets = [_bet(1, '123', 1), _bet(2, '456', 2)];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: [allBets[0]],
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {'123'},
        tiNumbers: const {'456'},
        sortDesc: true,
        lotteryTypeFilter: 1,
      );
      expect(r.totalCount, 1);
      expect(r.candidates.every((b) => b.lotteryType == 1), isTrue,
          reason: '彩种筛选=福彩时体名单暂不参与导出');
    });

    test('彩种=体：福名单筛中的福彩直选不导出', () {
      final allBets = [_bet(1, '123', 1), _bet(2, '456', 2)];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: [allBets[1]],
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {'123'},
        tiNumbers: const {'456'},
        sortDesc: true,
        lotteryTypeFilter: 2,
      );
      expect(r.totalCount, 1);
      expect(r.candidates.first.lotteryType, 2);
    });

    test('彩种=全部(0)：福体名单筛中的都导（默认参数向后兼容）', () {
      final allBets = [_bet(1, '123', 1), _bet(2, '456', 2)];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: [],
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {'123'},
        tiNumbers: const {'456'},
        sortDesc: true,
      );
      expect(r.totalCount, 2);
    });

    test('彩种=福时搜索/胆码类筛选仍不约束（防漏导本意保留）：filteredBets空仍可导', () {
      final allBets = [_bet(1, '123', 1)];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: [],
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {'123'},
        tiNumbers: const {},
        sortDesc: true,
        lotteryTypeFilter: 1,
      );
      expect(r.totalCount, 1, reason: '显示筛选隐藏的筛中直选仍参与导出（彩种维度除外）');
    });

    test('彩种=福且福名单空：直选零导出（体名单暂不参与语义）', () {
      final allBets = [_bet(1, '123', 1), _bet(2, '456', 2)];
      final r = buildExportCandidates(
        allBets: allBets,
        filteredBets: [allBets[0]],
        displayMergedIdMap: {},
        selectedIds: const {},
        fuNumbers: const {},
        tiNumbers: const {'456'},
        sortDesc: true,
        lotteryTypeFilter: 1,
      );
      expect(r.totalCount, 0);
    });
  });
}
