import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/theme/app_theme.dart';
import '../../services/db_service.dart';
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

  String _issue = '6.22';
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

      final draws = await DatabaseHelper.instance.getAllDraws(limit: 1);
      if (draws.isNotEmpty) {
        _issue = draws.first.issue;
      }
    } catch (e) {
      debugPrint('NumberRecommendPage._loadData error: $e');
    }

    if (mounted) {
      _generate();
      setState(() => _loading = false);
    }
  }

  void _generate() {
    final rand = Random();

    List<int> randomDigits(int count) {
      return List.generate(count, (_) => rand.nextInt(10));
    }

    List<int> randomUniqueDigits(int count) {
      final pool = List.generate(10, (i) => i);
      pool.shuffle(rand);
      return pool.take(count).toList();
    }

    setState(() {
      _fuSanDan = randomDigits(3).join('\u3001');
      _paiSanDan = randomDigits(3).join('\u3001');

      _fuShuangFei =
          List.generate(3, (_) => '${rand.nextInt(10)}${rand.nextInt(10)}').join('\u3001');
      _paiShuangFei =
          List.generate(3, (_) => '${rand.nextInt(10)}${rand.nextInt(10)}').join('\u3001');

      _fu5Ma = randomUniqueDigits(5).join('\u3001');
      _fu6Ma = randomUniqueDigits(6).join('\u3001');
      _fu7Ma = randomUniqueDigits(7).join('\u3001');

      _pai5Ma = randomUniqueDigits(5).join('\u3001');
      _pai6Ma = randomUniqueDigits(6).join('\u3001');
      _pai7Ma = randomUniqueDigits(7).join('\u3001');

      _fu18Zhu =
          List.generate(18, (_) => '${rand.nextInt(10)}${rand.nextInt(10)}${rand.nextInt(10)}').join('\u3001');
      _pai18Zhu =
          List.generate(18, (_) => '${rand.nextInt(10)}${rand.nextInt(10)}${rand.nextInt(10)}').join('\u3001');

      _generated = true;
    });
  }

  String _buildFullText() {
    final hasPayment = _showPaymentInfo && _paymentInfo.isNotEmpty;
    String paymentSection = '';
    if (hasPayment) {
      paymentSection = '\n$_paymentInfo';
      if (_customPaymentInfo.isNotEmpty) {
        paymentSection += '\n$_customPaymentInfo';
      }
      paymentSection += '\n';
    }

    return '\u798f\u301021:15\u5206 \u51c6\u65f6\u5c01\u76d8\u3011\n\u7b2c${_issue}\u671f\u5185\u90e8\u63a8\u8350VIP \u7801\n\u4e09\u80c6\uff1a${_fuSanDan}\n\u53cc\u98de\uff1a${_fuShuangFei}\n\uff085\u7801\uff09\uff1a${_fu5Ma}\n\uff086\u7801\uff09\uff1a${_fu6Ma}\n\uff087\u7801\uff09\uff1a${_fu7Ma}\n18\u6ce8\u76f4\u7ec4:\n${_fu18Zhu}\n\u5f69\u754c\u65e0\u795e\uff0c\u5bf9\u9519\u52ff\u602a[\u73ab\u7470]\n\u22ef\u2661\u22ef\u22ef\u22ef\u2661\u22ef\u22ef\u22ef\u2661\u22ef\n\u22ef\u2661\u22ef\u22ef\u22ef\u2661\u22ef\u22ef\u22ef\u2661\u22ef\n\u6392\u301021:25\u5206 \u51c6\u65f6\u5c01\u76d8\u3011\n\u7b2c${_issue}\u671f\u5185\u90e8\u63a8\u8350VIP \u7801\n\u4e09\u80c6\uff1a${_paiSanDan}\n\u53cc\u98de\uff1a${_paiShuangFei}\n\uff085\u7801\uff09\uff1a${_pai5Ma}\n\uff086\u7801\uff09\uff1a${_pai6Ma}\n\uff087\u7801\uff09\uff1a${_pai7Ma}\n18\u6ce8\u76f4\u7ec4:\n${_pai18Zhu}\n\n\u2705\u4e0b\u5355\u8bf7\u6ce8\u660e-\u798f\u6216\u4f53-\u76f4\u9009\u7ec4\u9009-\u7ec4\u4e09\u7ec4\u516d-\u51e0\u500d-\u5171\u8ba1\u91d1\u989d-\u611f\u8c22\u914d\u5408\n\n\u2757\u4e0d\u5907\u6ce8\u7ec4\u516d\u7ec4\u4e09-\u6309\u7ec4\u516d\u2757\n\u2757\u4e0d\u5907\u6ce8\u76f4\u9009\u7ec4\u9009-\u6309\u7ec4\u9009\u2757${paymentSection}\n[\u73ab\u7470] \u70b9\u51fb\u4e0a\u9762 \u5b57\u4f53 \u652f\u4ed8 [\u73ab\u7470]';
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