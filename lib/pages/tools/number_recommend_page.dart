import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/toast.dart';

class NumberRecommendPage extends StatefulWidget {
  const NumberRecommendPage({super.key});

  @override
  State<NumberRecommendPage> createState() => _NumberRecommendPageState();
}

class _NumberRecommendPageState extends State<NumberRecommendPage> {
  String _fuSanDan = '';
  String _fuShuangFei = '';
  String _fu5Ma = '';
  String _fu6Ma = '';
  String _fu7Ma = '';
  String _fu18Zhu = '';

  String _paiSanDan = '';
  String _paiShuangFei = '';
  String _pai5Ma = '';
  String _pai6Ma = '';
  String _pai7Ma = '';
  String _pai18Zhu = '';

  String _issue = '';
  String _paymentInfo = '';
  String _customPaymentInfo = '';
  bool _showPaymentInfo = false;
  bool _generated = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _paymentInfo =
          prefs.getString('recommend_payment_info') ?? '';
      _customPaymentInfo = prefs.getString('recommend_custom_payment') ?? '';
      _showPaymentInfo = prefs.getBool('recommend_show_payment') ?? false;
    } catch (e) {
      debugPrint('NumberRecommendPage._loadData error: $e');
    }

    if (mounted) {
      _generate();
      setState(() => _loading = false);
    }
  }

  String _getIssue() {
    final now = DateTime.now();
    return '${now.month}.${now.day.toString().padLeft(2, '0')}';
  }

  void _generate() {
    final rand = Random();

    // 生成n个互不重复的0-9数字（用于三胆、5码、6码、7码）
    List<int> randomUniqueDigits(int count) {
      final pool = List.generate(10, (i) => i); // 0-9池
      pool.shuffle(rand); // 随机打乱
      return pool.take(count).toList(); // 取前count个
    }

    // 计算两个数字列表的共同数字数量（用Set交集，不考虑重复）
    int countCommon(List<int> a, List<int> b) {
      return a.toSet().intersection(b.toSet()).length;
    }

    // 生成n个不重复数字，与1个参考列表共同数字≤max1
    // 用于：福6码(与5码≤2)、排5码(与福5码≤3)
    List<int> genUniqueDiff1(int n, List<int> ref1, int max1, {int maxRetry = 30}) {
      for (int i = 0; i < maxRetry; i++) {
        final candidate = randomUniqueDigits(n);
        if (countCommon(candidate, ref1) <= max1) return candidate; // 满足约束
      }
      return randomUniqueDigits(n); // 兜底：重试maxRetry次后放弃
    }

    // 生成n个不重复数字，与2个参考列表都满足约束
    // 用于：福7码(与5码≤2,与6码≤3)、排6码(与排5码≤2,与福6码≤3)
    List<int> genUniqueDiff2(int n, List<int> ref1, int max1, List<int> ref2, int max2, {int maxRetry = 50}) {
      for (int i = 0; i < maxRetry; i++) {
        final candidate = randomUniqueDigits(n);
        if (countCommon(candidate, ref1) <= max1 && countCommon(candidate, ref2) <= max2) {
          return candidate; // 同时满足两个约束
        }
      }
      return randomUniqueDigits(n); // 兜底
    }

    // 生成n个不重复数字，与3个参考列表都满足约束
    // 用于：排7码(与排5码≤2,与排6码≤3,与福7码≤3)
    List<int> genUniqueDiff3(int n, List<int> ref1, int max1, List<int> ref2, int max2, List<int> ref3, int max3, {int maxRetry = 80}) {
      for (int i = 0; i < maxRetry; i++) {
        final candidate = randomUniqueDigits(n);
        if (countCommon(candidate, ref1) <= max1 &&
            countCommon(candidate, ref2) <= max2 &&
            countCommon(candidate, ref3) <= max3) {
          return candidate; // 同时满足三个约束
        }
      }
      return randomUniqueDigits(n); // 兜底
    }

    // 生成字符串，确保与fuValue不同（用于三胆、双飞、18注的福排差异）
    String genDiffString(String fuValue, String Function() gen) {
      for (int i = 0; i < 10; i++) {
        final v = gen();
        if (v != fuValue) return v; // 与福不同
      }
      return gen(); // 兜底
    }

    // 生成三胆字符串（3个不重复数字，带顿号）
    String genSanDan() => randomUniqueDigits(3).join('\u3001');
    // 生成双飞字符串（3组2位全随机，带顿号）
    String genShuangFei() =>
        List.generate(3, (_) => '${rand.nextInt(10)}${rand.nextInt(10)}').join('\u3001');
    // 生成18注直组字符串（18组3位全随机，带顿号）
    String gen18Zhu() =>
        List.generate(18, (_) => '${rand.nextInt(10)}${rand.nextInt(10)}${rand.nextInt(10)}').join('\u3001');

    setState(() {
      _issue = _getIssue();

      // ===== 福资料 =====
      _fuSanDan = genSanDan(); // 三胆：3个不重复
      _fuShuangFei = genShuangFei(); // 双飞：全随机

      final fu5 = randomUniqueDigits(5); // 5码：5个不重复，无约束
      final fu6 = genUniqueDiff1(6, fu5, 2); // 6码：与福5码共同≤2
      final fu7 = genUniqueDiff2(7, fu5, 2, fu6, 3); // 7码：与福5码≤2，与福6码≤3

      fu5.sort(); // 5码：按从小到大排序，方便阅读
      fu6.sort(); // 6码：按从小到大排序
      fu7.sort(); // 7码：按从小到大排序
      _fu5Ma = fu5.join(); // 5码：无顿号，直接拼接
      _fu6Ma = fu6.join(); // 6码：无顿号
      _fu7Ma = fu7.join(); // 7码：无顿号
      _fu18Zhu = gen18Zhu(); // 18注：全随机

      // ===== 排资料（与福有差异约束）=====
      _paiSanDan = genDiffString(_fuSanDan, genSanDan); // 三胆：与福不同
      _paiShuangFei = genDiffString(_fuShuangFei, genShuangFei); // 双飞：与福不同

      final pai5 = genUniqueDiff1(5, fu5, 3); // 5码：与福5码共同≤3
      final pai6 = genUniqueDiff2(6, pai5, 2, fu6, 3); // 6码：与排5码≤2，与福6码≤3
      final pai7 = genUniqueDiff3(7, pai5, 2, pai6, 3, fu7, 3); // 7码：与排5码≤2，与排6码≤3，与福7码≤3

      pai5.sort(); // 5码：按从小到大排序，方便阅读
      pai6.sort(); // 6码：按从小到大排序
      pai7.sort(); // 7码：按从小到大排序
      _pai5Ma = pai5.join(); // 5码：无顿号
      _pai6Ma = pai6.join(); // 6码：无顿号
      _pai7Ma = pai7.join(); // 7码：无顿号
      _pai18Zhu = genDiffString(_fu18Zhu, gen18Zhu); // 18注：与福不同

      _generated = true;
    });
  }

  String _buildFullText() {
    final hasPayment = _showPaymentInfo && _paymentInfo.isNotEmpty;
    String paymentSection = '';
    if (hasPayment) {
      paymentSection = '\n\n$_paymentInfo\n\n\u005b\u73ab\u7470\u005d \u70b9\u51fb\u4e0a\u9762 \u84dd\u8272\u5b57\u4f53 \u652f\u4ed8 \u005b\u73ab\u7470\u005d';
    }

    return '\u798f\u301021:15\u5206 \u51c6\u65f6\u5c01\u76d8\u3011\n\u7b2c${_issue}\u671f\u5185\u90e8\u63a8\u8350VIP \u7801\n\u4e09\u80c6\uff1a${_fuSanDan}\n\u53cc\u98de\uff1a${_fuShuangFei}\n\uff085\u7801\uff09\uff1a${_fu5Ma}\n\uff086\u7801\uff09\uff1a${_fu6Ma}\n\uff087\u7801\uff09\uff1a${_fu7Ma}\n18\u6ce8\u76f4\u7ec4:\n${_fu18Zhu}\n\u5f69\u754c\u65e0\u795e\uff0c\u5bf9\u9519\u52ff\u602a[\u73ab\u7470]\n\u22ef\u2661\u22ef\u22ef\u22ef\u2661\u22ef\u22ef\u22ef\u2661\u22ef\n\u22ef\u2661\u22ef\u22ef\u22ef\u2661\u22ef\u22ef\u22ef\u2661\u22ef\n\u6392\u301021:25\u5206 \u51c6\u65f6\u5c01\u76d8\u3011\n\u7b2c${_issue}\u671f\u5185\u90e8\u63a8\u8350VIP \u7801\n\u4e09\u80c6\uff1a${_paiSanDan}\n\u53cc\u98de\uff1a${_paiShuangFei}\n\uff085\u7801\uff09\uff1a${_pai5Ma}\n\uff086\u7801\uff09\uff1a${_pai6Ma}\n\uff087\u7801\uff09\uff1a${_pai7Ma}\n18\u6ce8\u76f4\u7ec4:\n${_pai18Zhu}\n\n\u2705\u4e0b\u5355\u8bf7\u6ce8\u660e-\u798f\u6216\u4f53-\u76f4\u9009\u7ec4\u9009-\u7ec4\u4e09\u7ec4\u516d-\u51e0\u500d-\u5171\u8ba1\u91d1\u989d-\u611f\u8c22\u914d\u5408\n\n\u2757\u4e0d\u5907\u6ce8\u7ec4\u516d\u7ec4\u4e09-\u6309\u7ec4\u516d\u2757\n\u2757\u4e0d\u5907\u6ce8\u76f4\u9009\u7ec4\u9009-\u6309\u7ec4\u9009\u2757${paymentSection}';
  }

  Future<void> _copyToClipboard() async {
    await Clipboard.setData(ClipboardData(text: _buildFullText()));
    if (mounted) {
      ToastUtil.success(context, '\u5df2\u590d\u5236\u5230\u526a\u8d34\u677f');
    }
  }

  Future<void> _editPaymentInfo() async {
    final mainController = TextEditingController(text: _paymentInfo);
    final customController = TextEditingController(text: _customPaymentInfo);
    bool showPayment = _showPaymentInfo;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('\u7f16\u8f91\u4ed8\u6b3e\u4fe1\u606f'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SwitchListTile(
                  title: const Text('\u663e\u793a\u4ed8\u6b3e\u4fe1\u606f'),
                  subtitle: const Text('\u5f00\u542f\u540e\u6a21\u677f\u4e2d\u5c06\u663e\u793a\u4ed8\u6b3e\u4fe1\u606f'),
                  value: showPayment,
                  onChanged: (v) => setDialogState(() => showPayment = v),
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: mainController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: '\u4ed8\u6b3e\u4fe1\u606f\uff08\u56fa\u5b9a\u884c\uff09',
                    hintText: '#\u4ed8\u6b3e:XXX/YYY',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: customController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: '\u81ea\u5b9a\u4e49\u4ed8\u6b3e\u4fe1\u606f\uff08\u989d\u5916\u884c\uff09',
                    hintText: '\u53ef\u7559\u7a7a',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('\u53d6\u6d88')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, {
                'main': mainController.text,
                'custom': customController.text,
                'show': showPayment,
              }),
              child: const Text('\u4fdd\u5b58'),
            ),
          ],
        ),
      ),
    );

    if (result != null) {
      setState(() {
        _paymentInfo = result['main'] ?? _paymentInfo;
        _customPaymentInfo = result['custom'] ?? _customPaymentInfo;
        _showPaymentInfo = result['show'] ?? _showPaymentInfo;
      });
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('recommend_payment_info', _paymentInfo);
      await prefs.setString('recommend_custom_payment', _customPaymentInfo);
      await prefs.setBool('recommend_show_payment', _showPaymentInfo);
      if (mounted) {
        ToastUtil.success(context, '\u4ed8\u6b3e\u4fe1\u606f\u5df2\u4fdd\u5b58');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('\u53f7\u7801\u63a8\u8350'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_note),
            tooltip: '\u7f16\u8f91\u4ed8\u6b3e\u4fe1\u606f',
            onPressed: _editPaymentInfo,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: SelectableText(
                          _buildFullText(),
                          style: const TextStyle(
                            fontSize: 15,
                            height: 1.6,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _generate,
                            icon: const Icon(Icons.shuffle),
                            label: const Text('\u91cd\u65b0\u751f\u6210'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: _copyToClipboard,
                            icon: const Icon(Icons.copy),
                            label: const Text('\u4e00\u952e\u590d\u5236'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}