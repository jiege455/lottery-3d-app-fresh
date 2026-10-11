import 'dart:math';

/// 号码推荐生成服务
class NumberRecommendService {
  static final Random _random = Random();

  /// 从0-9中随机选取n个不重复数字
  static List<int> pickUnique(int count) {
    final digits = List<int>.generate(10, (i) => i);
    digits.shuffle(_random);
    return digits.take(count).toList()..sort();
  }

  /// 生成三胆：0-9随机选1个
  static int sanDan() {
    return _random.nextInt(10);
  }

  /// 生成双飞：随机选2个数字组成一组，生成3组
  static List<String> shuangFei() {
    final List<String> results = [];
    for (int i = 0; i < 3; i++) {
      final a = _random.nextInt(10);
      var b = _random.nextInt(10);
      while (b == a) {
        b = _random.nextInt(10);
      }
      results.add('$a$b');
    }
    return results;
  }

  /// 生成5码：0-9随机选5个不重复数字
  static String fiveCode() {
    final nums = pickUnique(5);
    return nums.join('、');
  }

  /// 生成6码：0-9随机选6个不重复数字
  static String sixCode() {
    final nums = pickUnique(6);
    return nums.join('、');
  }

  /// 生成7码：0-9随机选7个不重复数字
  static String sevenCode() {
    final nums = pickUnique(7);
    return nums.join('、');
  }

  /// 生成18注直组：每注为3位随机数字(0-9)
  static List<String> eighteenNotes() {
    final List<String> notes = [];
    for (int i = 0; i < 18; i++) {
      final a = _random.nextInt(10);
      final b = _random.nextInt(10);
      final c = _random.nextInt(10);
      notes.add('$a$b$c');
    }
    return notes;
  }

  /// 生成完整推荐文本
  static String generate({
    required String period,
    String lotteryPrefix = '福',
    String paymentInfo = '',
    String footer = '--直选1850--',
  }) {
    final sanDanVal = sanDan();
    final sfList = shuangFei();
    final fc = fiveCode();
    final sc = sixCode();
    final ssc = sevenCode();
    final notes = eighteenNotes();

    final sfStr = sfList.join('、');
    final notesStr = notes.join('、');

    final endTime = lotteryPrefix == '福' ? '15' : '25';

    return '''$lotteryPrefix【21:$endTime分 准时封盘】
第$period期内部推荐VIP 码
三胆：$sanDanVal
双飞：$sfStr
（5码）：$fc
（6码）：$sc
（7码）：$ssc
18注直组:
$notesStr
彩界无神，对错勿怪[玫瑰]
⋯♡⋯⋯⋯♡⋯⋯⋯♡⋯
⋯♡⋯⋯⋯♡⋯⋯⋯♡⋯
$paymentInfo
$footer''';
  }
}