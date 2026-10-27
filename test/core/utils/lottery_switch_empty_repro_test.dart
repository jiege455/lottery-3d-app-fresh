import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/condition_filter_store.dart';
import 'package:lottery_3d_app/core/utils/sum_value_filter.dart';
import 'package:lottery_3d_app/models/bet_record.dart';

BetRecord _bet(int id, String number, int lotteryType, {String playType = 'single', double multiplier = 5}) =>
    BetRecord(
      id: id, number: number, playType: playType, playTypeName: '直选',
      lotteryType: lotteryType, multiplier: multiplier);

/// 复刻 multiplier_overview_page._applyFilterAndSort 全链（彩种→和值→胆码→形态→搜索→范围→合并）
List<BetRecord> applyFilterChain({
  required List<BetRecord> allBets,
  required int lotteryTypeFilter,
  Set<int> selectedSumValues = const {},
  Set<int> selectedDanCodes = const {},
  String formFilter = 'all',
  String search = '',
  double? minRemain,
  double? maxRemain,
}) {
  var list = List<BetRecord>.from(allBets);

  if (lotteryTypeFilter > 0) {
    list = list.where((b) => b.lotteryType == lotteryTypeFilter).toList();
  }
  if (selectedSumValues.isNotEmpty) {
    list = list.where((b) => matchSumValue(b.number, selectedSumValues)).toList();
  }
  if (selectedDanCodes.isNotEmpty) {
    list = list.where((b) {
      final n = b.number;
      if (n.length != 3) return true;
      if (!n.codeUnits.every((c) => c >= 48 && c <= 57)) return true;
      for (final ch in n.codeUnits) {
        if (selectedDanCodes.contains(ch - 48)) return true;
      }
      return false;
    }).toList();
  }
  if (formFilter != 'all') {
    list = list.where((b) {
      final n = b.number;
      if (n.length != 3) return true;
      if (!n.codeUnits.every((c) => c >= 48 && c <= 57)) return true;
      final d0 = n.codeUnitAt(0) - 48, d1 = n.codeUnitAt(1) - 48, d2 = n.codeUnitAt(2) - 48;
      if (d0 == d1 && d1 == d2) return false;
      if (formFilter == 'group6') return d0 != d1 && d1 != d2 && d0 != d2;
      return d0 == d1 || d1 == d2 || d0 == d2;
    }).toList();
  }
  if (search.isNotEmpty) {
    list = list.where((b) => b.number.contains(search)).toList();
  }
  if (minRemain != null) {
    list = list.where((b) => b.remainingMultiplier >= minRemain).toList();
  }
  if (maxRemain != null) {
    list = list.where((b) => b.remainingMultiplier <= maxRemain).toList();
  }
  return list;
}

void main() {
  // 模拟用户真实号码池：福体混合三码
  final pool = [
    _bet(1, '358', 1), _bet(2, '467', 1), _bet(3, '112', 1),
    _bet(4, '258', 2), _bet(5, '079', 2), _bet(6, '345', 2),
  ];

  group('用户报告复现：切福/体后列表为空', () {
    test('T1 基线：无筛选残留，切福/体均非空（筛选链本身健康）', () {
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 1), hasLength(3));
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 2), hasLength(3));
    });

    test('T2 和值残留：用户随手点一个和值Chip后切彩种', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, selectedSumValues: {0});
      print('和值残留{0}+福彩 → ${r.length}条');
      expect(r, isEmpty, reason: '池内福彩三码和值均>0，命中和值0的为零 → 空列表');
    });

    test('T3 和值残留极端值：点27同样全空', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 2, selectedSumValues: {27});
      expect(r, isEmpty, reason: '体彩三码和值均<27 → 空');
    });

    test('T4 和值残留常见值：部分命中（列表变少非全空）', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, selectedSumValues: {16});
      expect(r, hasLength(1), reason: '福彩358=16命中，467=17/112=4不中');
    });

    test('T5 形态残留：组三+福彩 → 仅112', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, formFilter: 'group3');
      expect(r.map((b) => b.number).toList(), ['112']);
    });

    test('T6 搜索残留：切彩种后搜索词仍生效', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, search: '99');
      expect(r, isEmpty, reason: '搜索词99在福彩池无命中 → 空');
    });

    test('T7 范围残留：最大剩余5把全部筛掉', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, maxRemain: 0.5);
      expect(r, isEmpty, reason: '剩余5倍>0.5上限 → 全筛掉');
    });
    test('T8 用户精确操作序列：和值残留→福空→体空→点全部(自动清空)→数据恢复', () {
      // 用户刚装新版，切到福彩看到新的和值Chip行，随手点到「0」
      var sumResidue = {0};
      // 切福：残留生效 → 空
      var r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, selectedSumValues: sumResidue);
      expect(r, isEmpty, reason: '步骤1: 点福 → 无数据（用户报告）');
      // 切体：福体互切不清残留 → 空
      r = applyFilterChain(allBets: pool, lotteryTypeFilter: 2, selectedSumValues: sumResidue);
      expect(r, isEmpty, reason: '步骤2: 点体 → 仍无数据（用户报告）');
      // 点全部：_buildLotteryChip type==0 自动清空 dan/form/sum → 数据恢复
      sumResidue = {}; // 模拟 _selectedSumValues.clear()
      r = applyFilterChain(allBets: pool, lotteryTypeFilter: 0, selectedSumValues: sumResidue);
      expect(r, hasLength(6), reason: '步骤3: 点全部 → 有数据（用户报告，因全部自动清空残留）');
    });

    test('T9 胆码残留同样构成该现象（残留家族不止和值）', () {
      var danResidue = {9};
      var r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, selectedDanCodes: danResidue);
      expect(r, isEmpty, reason: '福彩池 358/467/112 均不含数字9 → 空');
      r = applyFilterChain(allBets: pool, lotteryTypeFilter: 2, selectedDanCodes: danResidue);
      expect(r.map((b) => b.number).toList(), ['079'],
          reason: '体彩仅079含9命中 → 残留让列表大幅缩水甚至清空');
      danResidue = {};
      r = applyFilterChain(allBets: pool, lotteryTypeFilter: 0, selectedDanCodes: danResidue);
      expect(r, hasLength(6), reason: '全部清空胆码残留 → 恢复');
    });

    test('T10 搜索/范围残留不构成该现象（全部不清它们，可反证残留归属）', () {
      // 若残留是搜索词：点全部也不恢复（全部不清搜索）——与用户现象矛盾
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 0, search: '99');
      expect(r, isEmpty, reason: '搜索残留下点全部也空 → 用户能看到全部有数据说明残留不在搜索');
    });
  });
}
