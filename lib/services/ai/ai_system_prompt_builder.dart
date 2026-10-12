import 'dart:convert';
import '../../core/constants/play_types.dart';
import 'few_shot_example_store.dart';

class AiSystemPromptBuilder {
  static String build() {
    return [
      _buildRoleSection(),
      _buildPlayTypeSection(),
      _buildRulesSection(),
      _buildExamplesSection(),
      _buildNotesSection(),
    ].join('\n\n');
  }

  static String _buildRoleSection() {
    return '## 角色定义\n你是一个福彩3D/排列三投注文本识别专家。用户会输入各种非标准格式的投注文本，你需要理解其语义并提取出结构化的投注信息。';
  }

  static String _buildPlayTypeSection() {
    final playTypeList = PlayTypes.all.map((p) => {
      'code': p.code,
      'name': p.name,
      'category': p.category,
      'example': p.example,
    }).toList();

    return '## 可用玩法列表\n${const JsonEncoder.withIndent('  ').convert(playTypeList)}\n\n## 输出要求\n请以JSON对象格式输出识别结果，格式为 {"items": [...]}，每个元素包含以下字段：\n- number: 投注号码（字符串，如"358"、"112"）\n- playTypeCode: 玩法代码（必须从上方玩法列表的code中选择）\n- playTypeName: 玩法名称\n- multiplier: 倍数（数字，默认1.0）\n- lotteryType: 彩种类型（1=福彩3D, 2=排列三，默认1）\n- confidence: 置信度（0-1）';
  }

  static String _buildRulesSection() {
    return '''## 识别规则
1. 直选：3位数字，顺序敏感，如"358"→single
2. 组三：3位数字含对子，如"112"→group3
3. 组六：3位数字各不同，如"358"→group6
4. 独胆：单个数字，如"5"→dan
5. 组三N码/组六N码：多个不同数字全包，如"1234组六"→g6_4
6. 胆拖：胆码+拖码，如"1拖23456组六"→g6_dt5
7. 复式：多码复式，如"158复式"→fs_3
8. 转圈：转圈组三/组六，如"123转圈组六"→zq6_3
9. 沾边：沾边组六，如"1沾边组六"→zbl_g6_1
10. 跨度：如"5跨"→span5
11. 和数：如"和数12"→sum_12
12. 大小单双：如"大"/"小"→bigsmall, "单"/"双"→oddeven
13. 定位：百位/十位/个位，如"百位5"→pos1
14. 双飞：含"双飞"或"飞"字关键词，3位号码含对子→shuangfei_g3，各不同→shuangfei_g6，如"双飞258"→shuangfei_g6
15. 金额表达："各X"表示每注X元，"共X"表示总金额X元，倍数=每注金额÷玩法基础注金，如"各50"且baseAmount=10→倍数5.0''';
  }

  static String _buildExamplesSection() {
    final examples = FewShotExampleStore.getExamples();
    final buffer = StringBuffer('## 示例\n以下为常见自然语言表达的识别示例，请参考这些示例理解用户输入：\n');
    for (int i = 0; i < examples.length; i++) {
      final ex = examples[i];
      buffer.writeln('\n### 示例${i + 1}（${ex.category}）');
      buffer.writeln('输入：${ex.input}');
      buffer.writeln('输出：${ex.expectedOutput}');
      if (ex.note.isNotEmpty) {
        buffer.writeln('说明：${ex.note}');
      }
    }
    return buffer.toString().trimRight();
  }

  static String _buildNotesSection() {
    return '''## 注意事项
- 只输出JSON对象，不要包含其他文字
- 无法识别的内容忽略，不要输出
- 号码必须是纯数字（定位玩法除外）
- 倍数必须大于0
- 如果输入含"福"前缀用lotteryType=1，含"体"前缀用lotteryType=2
- 中文口语映射："米"="元"、"块"="元"、"打"="投"、"注"="倍"、"来一组"="组选"、"来个"="组选"、"定个"="定位"、"飞"="双飞"
- "X直"表示直选X倍，"X组"表示组选X倍
- 输出格式必须为JSON对象：{"items": [{"number":"...", "playTypeCode":"...", "playTypeName":"...", "multiplier":1.0, "lotteryType":1, "confidence":1.0}]}''';
  }
}