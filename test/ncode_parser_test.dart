import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/core/utils/batch_parser.dart';

void main() {
  group('多码格式解析测试', () {
    test('粘连后缀格式: 450382-049862各组六40 组三 10元', () {
      final result = BatchParser.parse('450382-049862各组六40 组三 10元');
      expect(result.length, 4);
      
      // 450382 组六6码 4倍
      expect(result[0].number, '023458');
      expect(result[0].playType, 'g6_6');
      expect(result[0].multiplier, 4.0);
      
      // 049862 组六6码 4倍
      expect(result[1].number, '024689');
      expect(result[1].playType, 'g6_6');
      expect(result[1].multiplier, 4.0);
      
      // 450382 组三6码 1倍
      expect(result[2].number, '023458');
      expect(result[2].playType, 'g3_6');
      expect(result[2].multiplier, 1.0);
      
      // 049862 组三6码 1倍
      expect(result[3].number, '024689');
      expect(result[3].playType, 'g3_6');
      expect(result[3].multiplier, 1.0);
    });

    test('金额对格式: 450382 40x10', () {
      final result = BatchParser.parse('450382 40x10');
      expect(result.length, 2);
      
      // 组六6码 4倍
      expect(result[0].number, '023458');
      expect(result[0].playType, 'g6_6');
      expect(result[0].multiplier, 4.0);
      
      // 组三6码 1倍
      expect(result[1].number, '023458');
      expect(result[1].playType, 'g3_6');
      expect(result[1].multiplier, 1.0);
    });

    test('单玩法粘连: 45038组六10', () {
      final result = BatchParser.parse('45038组六10');
      expect(result.length, 1);
      expect(result[0].number, '03458');
      expect(result[0].playType, 'g6_5');
      expect(result[0].multiplier, 1.0);
    });

    test('全包格式: 全包 40x10', () {
      final result = BatchParser.parse('全包 40x10');
      expect(result.length, 2);
      
      expect(result[0].number, '0123456789');
      expect(result[0].playType, 'g6_all');
      expect(result[0].multiplier, 4.0);
      
      expect(result[1].number, '0123456789');
      expect(result[1].playType, 'g3_all');
      expect(result[1].multiplier, 1.0);
    });
  });
}
