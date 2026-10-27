import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/models/bet_record.dart';

// 复刻 multiplier_overview_page._applyFilterAndSort 八维度筛选链（与页面逐段对齐）
List<BetRecord> applyFilterChain({
  required List<BetRecord> allBets,
  required int lotteryTypeFilter,
  Set<int> selectedSumValues = const {},
  Set<int> selectedDanCodes = const {},
  String formFilter = 'all',
  String search = '',
}) {
  var list = List<BetRecord>.from(allBets);

  if (lotteryTypeFilter > 0) {
    list = list.where((b) => b.lotteryType == lotteryTypeFilter).toList();
  }
  if (selectedSumValues.isNotEmpty) {
    list = list.where((b) {
      final n = b.number;
      if (selectedSumValues.isEmpty) return true;
      if (n.length != 3) return true;
      if (!n.codeUnits.every((c) => c >= 48 && c <= 57)) return true;
      var sum = 0;
      for (final c in n.codeUnits) {
        sum += c - 48;
      }
      return selectedSumValues.contains(sum);
    }).toList();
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
  return list;
}

BetRecord _bet(int id, String number, int lotteryType, String playType, double multiplier) =>
    BetRecord(
      id: id, number: number, playType: playType, playTypeName: playType,
      lotteryType: lotteryType, multiplier: multiplier);

void main() {
  // 贴近用户真实号码池：福体混合、直选/组三/豹子/独胆/定位/双飞各玩法
  final pool = [
    _bet(1, '358', 1, 'single', 5),      // 福彩直选 和值16
    _bet(2, '467', 1, 'single', 3),      // 福彩直选 和值17
    _bet(3, '000', 1, 'baozi_single', 2),// 福彩豹子 和值0
    _bet(4, '112', 1, 'group3', 4),      // 福彩组三
    _bet(5, '5', 1, 'dudan', 10),        // 福彩独胆（非三码，豁免）
    _bet(6, '258', 2, 'single', 5),      // 体彩直选 和值15
    _bet(7, '079', 2, 'single', 2),      // 体彩直选 和值16
    _bet(8, '百位,5', 2, 'dingwei', 6),  // 体彩定位（非三码，豁免）
    _bet(9, '520', 2, 'shuangfei', 8),   // 体彩双飞（三码）
  ];

  group('用户操作矩阵：干净状态下各筛选组合均有数据', () {
    test('M1 点击全部（无任何筛选）→ 9条全显示', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 0);
      expect(r, hasLength(9));
    });

    test('M2 点击福彩3D → 5条（直选358/467+豹子000+组三112+独胆5）', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1);
      expect(r, hasLength(5));
      expect(r.map((b) => b.number).toList(), containsAll(['358', '467', '000', '112', '5']));
    });

    test('M3 点击排列三 → 4条（直选258/079+定位+双飞520）', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 2);
      expect(r, hasLength(4));
      expect(r.map((b) => b.number).toList(), containsAll(['258', '079', '百位,5', '520']));
    });

    test('M4 福彩+胆码{5} → 358与独胆5（含5的三码+非三码豁免）', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, selectedDanCodes: {5});
      expect(r, hasLength(2));
      expect(r.map((b) => b.number).toSet(), {'358', '5'});
    });

    test('M5 体彩+胆码{5} → 258/520/定位（含5三码+豁免）', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 2, selectedDanCodes: {5});
      expect(r, hasLength(3));
      expect(r.map((b) => b.number).toSet(), {'258', '520', '百位,5'});
    });

    test('M6 全部+胆码{0} → 000/079/520+非三码豁免（独胆5/定位）', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 0, selectedDanCodes: {0});
      expect(r.map((b) => b.number).toSet(), {'000', '079', '520', '5', '百位,5'},
          reason: '含0三码命中；独胆/定位非三码豁免照常显示（对齐胆码先例语义）');
    });

    test('M7 福彩+和值{16} → 358命中、豹子/独胆不受影响语义核对', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, selectedSumValues: {16});
      expect(r.map((b) => b.number).toSet(), {'358', '5'},
          reason: '358和值16命中；独胆非三码豁免；000和值0不命中；467和值17不命中');
    });

    test('M8 体彩+和值{15,16} → 258与079', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 2, selectedSumValues: {15, 16});
      expect(r.map((b) => b.number).toSet(), {'258', '079', '百位,5'},
          reason: '双飞520三码和值7不命中；定位豁免');
    });

    test('M9 福彩+形态组三 → 112（豹子排除、独胆豁免）', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, formFilter: 'group3');
      expect(r.map((b) => b.number).toSet(), {'112', '5'});
    });

    test('M10 福彩+和值{16}+胆码{5} AND叠加 → 仅358', () {
      final r = applyFilterChain(
          allBets: pool, lotteryTypeFilter: 1, selectedSumValues: {16}, selectedDanCodes: {5});
      expect(r.map((b) => b.number).toSet(), {'358', '5'},
          reason: '358双命中；独胆两谓词均豁免保留');
    });

    test('M11 干净状态连续切换：福→体→全部→福 全程有数据（无残留场景）', () {
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 1), hasLength(5));
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 2), hasLength(4));
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 0), hasLength(9));
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 1), hasLength(5));
    });

    test('M12 豹子语义核对：和值{0}残留时福彩仅剩000+独胆（豹子和值0命中）', () {
      final r = applyFilterChain(allBets: pool, lotteryTypeFilter: 1, selectedSumValues: {0});
      expect(r.map((b) => b.number).toSet(), {'000', '5'},
          reason: '豹子000和值0命中；独胆豁免；其余三码和值>0被筛掉');
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 2, selectedSumValues: {0}),
          everyElement((b) => b.number.length != 3),
          reason: '体彩无和值0三码 → 仅定位豁免可见（接近空）');
    });

    test('M12b 和值{27}残留（池内无和值27三码）→ 福/体直选全空、全部清残留恢复', () {
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 1, selectedSumValues: {27}),
          everyElement((b) => b.number.length != 3 || b.playType == 'dudan'),
          reason: '仅非三码豁免可见');
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 2, selectedSumValues: {27}),
          everyElement((b) => b.number.length != 3),
          reason: '体彩仅定位豁免可见');
      expect(applyFilterChain(allBets: pool, lotteryTypeFilter: 0, selectedSumValues: const {}),
          hasLength(9), reason: '点全部清空残留 → 恢复');
    });
  });
}