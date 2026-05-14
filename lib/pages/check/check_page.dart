import 'package:flutter/material.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/draw_record.dart';
import '../../providers/settings_provider.dart';
import '../../services/check_service.dart';
import '../../services/lottery_api_service.dart';
import '../../services/db_service.dart';
import '../../widgets/toast.dart';

class CheckPage extends StatefulWidget {
  const CheckPage({super.key});

  @override
  State<CheckPage> createState() => _CheckPageState();
}

class _CheckPageState extends State<CheckPage> {
  final TextEditingController _issueController = TextEditingController();
  final TextEditingController _numberController = TextEditingController();
  List<CheckResult> _results = [];
  bool _checking = false;
  bool _betsLoaded = false;
  bool _syncing = false;
  bool _loseExpanded = false;
  bool _drawsExpanded = false;
  static const int _collapsedLoseCount = 10;
  static const int _latestDrawsCount = 3;
  List<DrawRecord> _recentDraws = [];
  int _selectedLotteryType = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_betsLoaded) {
        _betsLoaded = true;
        _selectedLotteryType = Provider.of<SettingsProvider>(context, listen: false).defaultLotteryType;
        _initData();
      }
    });
  }

  Future<void> _initData() async {
    _loadRecentDraws();
  }

  Future<void> _loadRecentDraws() async {
    try {
      final draws = await DatabaseHelper.instance.getAllDraws(lotteryType: _selectedLotteryType, limit: 20);
      if (mounted) setState(() => _recentDraws = draws);
    } catch (e) {
      print('CheckPage._loadRecentDraws error: $e');
    }
  }

  Future<void> _syncFromApi() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      int totalCount = 0;
      int failCount = 0;
      try {
        totalCount += await LotteryApiService.syncDraws(lotteryType: 1, count: 20);
      } catch (e) {
        print('同步福彩3D失败: $e');
        failCount++;
      }
      try {
        totalCount += await LotteryApiService.syncDraws(lotteryType: 2, count: 20);
      } catch (e) {
        print('同步排列三失败: $e');
        failCount++;
      }
      await _loadRecentDraws();
      if (mounted) {
        if (failCount == 2) {
          ToastUtil.error(context, '同步失败，请检查网络连接');
        } else if (failCount > 0) {
          ToastUtil.warning(context, '部分同步失败，成功新增 $totalCount 条');
        } else if (totalCount > 0) {
          ToastUtil.success(context, '同步成功，新增 $totalCount 条开奖数据');
        } else {
          ToastUtil.success(context, '已同步，暂无新数据');
        }
      }
    } catch (e) {
      if (mounted) ToastUtil.error(context, '同步失败: $e');
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  void _selectDraw(DrawRecord draw) {
    _issueController.text = draw.issue;
    _numberController.text = draw.numbers;
    if (draw.lotteryType != _selectedLotteryType) {
      setState(() => _selectedLotteryType = draw.lotteryType);
      _loadRecentDraws();
    }
  }

  void _startCheck() {
    final issue = _issueController.text.trim();
    final numbers = _numberController.text.trim();

    if (numbers.length != 3 || !RegExp(r'^[0-9]{3}$').hasMatch(numbers)) {
      ToastUtil.warning(context, '请输入 3 位有效开奖号码');
      return;
    }

    final typeName = _selectedLotteryType == 1 ? '福彩3D' : '排列三';

    setState(() {
      _checking = true;
      _loseExpanded = false;
    });

    final draw = DrawRecord(
      issue: issue.isEmpty ? '手动录入' : issue,
      numbers: numbers,
      sumValue: DrawRecord.getSumValue(numbers),
      span: DrawRecord.getSpan(numbers),
      formType: DrawRecord.getFormType(numbers),
      drawDate: DateTime.now(),
      lotteryType: _selectedLotteryType,
    );

    Future.delayed(const Duration(milliseconds: 300), () async {
      if (!mounted) return;
      try {
        final bets = await DatabaseHelper.instance.getAllBets(lotteryType: _selectedLotteryType);
        if (bets.isEmpty) {
          if (mounted) {
            setState(() => _checking = false);
            ToastUtil.warning(context, '暂无$typeName投注记录');
          }
          return;
        }
        final settings = Provider.of<SettingsProvider>(context, listen: false);
        final winAmounts = <String, double>{};
        for (final bet in bets) {
          winAmounts[bet.playType] = settings.getPlayTypeWinAmount(bet.playType);
        }
        final results = CheckService.checkAll(bets, draw, winAmounts);
        if (mounted) {
          setState(() {
            _results = results;
            _checking = false;
          });
        }
        final betIds = bets.where((b) => b.id != null).map((b) => b.id!).toList();
        if (betIds.isNotEmpty && draw.issue.isNotEmpty) {
          await DatabaseHelper.instance.updateBetsCheckedIssue(betIds, draw.issue);
        }
      } catch (e) {
        if (mounted) {
          setState(() => _checking = false);
          ToastUtil.error(context, '校验失败: $e');
        }
      }
    });
  }

  @override
  void dispose() {
    _issueController.dispose();
    _numberController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(child: SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 100),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.fromLTRB(20, 16, 20, 12), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [const Text('中奖校验', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)), Text('开发者：杰哥网络科技', style: TextStyle(fontSize: 10, color: AppColors.textLight))])),
        _buildLotterySwitcher(),
        const SizedBox(height: 8),
        _buildSyncCard(),
        const SizedBox(height: 8),
        _buildInputCard(),
        if (_checking) const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator())),
        if (!_checking && _results.isNotEmpty) ...[
          _buildSummaryCard(),
          const SizedBox(height: 8),
          ..._buildResultList(),
        ],
        if (!_checking && _results.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 48), child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Center(child: Icon(Icons.verified_outlined, size: 64, color: AppColors.textLight)),
            const SizedBox(height: 12),
            Center(child: Text('输入开奖号码开始校验', style: TextStyle(fontSize: 15, color: AppColors.textSecondary))),
          ])),
      ]),
    ));
  }

  void _onLotteryTypeChanged(int type) {
    if (_selectedLotteryType == type) return;
    setState(() {
      _selectedLotteryType = type;
      _results = [];
      _drawsExpanded = false;
    });
    _loadRecentDraws();
  }

  Widget _buildLotterySwitcher() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: Row(children: [
        Expanded(child: GestureDetector(
          onTap: () => _onLotteryTypeChanged(1),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: _selectedLotteryType == 1 ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(AppStyles.radiusXs)),
            child: Text('福彩 3D', textAlign: TextAlign.center, style: TextStyle(color: _selectedLotteryType == 1 ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        )),
        Expanded(child: GestureDetector(
          onTap: () => _onLotteryTypeChanged(2),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: _selectedLotteryType == 2 ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(AppStyles.radiusXs)),
            child: Text('排列三', textAlign: TextAlign.center, style: TextStyle(color: _selectedLotteryType == 2 ? Colors.white : AppColors.textPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
          ),
        )),
      ]),
    );
  }

  Widget _buildSyncCard() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm), boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)]), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            Icon(Icons.cloud_download, size: 18, color: AppColors.primary),
            const SizedBox(width: 6),
            const Text('开奖数据同步', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          ]),
          ElevatedButton.icon(
            onPressed: _syncing ? null : _syncFromApi,
            icon: _syncing ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.sync, size: 16),
            label: Text(_syncing ? '同步中...' : '同步开奖', style: const TextStyle(fontSize: 12)),
            style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6)),
          ),
        ]),
        if (_recentDraws.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('最新开奖（点击自动填入）', style: TextStyle(fontSize: 11, color: AppColors.textLight)),
          const SizedBox(height: 6),
          ..._buildLatestDraws(),
          if (_recentDraws.length > _latestDrawsCount) ...[
            const SizedBox(height: 6),
            GestureDetector(
              onTap: () => setState(() => _drawsExpanded = !_drawsExpanded),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight.withAlpha(51),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.primary.withAlpha(26)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _drawsExpanded ? '收起历史开奖' : '查看历史开奖 (${_recentDraws.length - _latestDrawsCount}条)',
                      style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _drawsExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
            if (_drawsExpanded) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: _recentDraws.sublist(_latestDrawsCount).map((d) => GestureDetector(
                onTap: () => _selectDraw(d),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.primary.withAlpha(51))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(d.issue, style: TextStyle(fontSize: 10, color: AppColors.textSecondary)),
                    const SizedBox(width: 4),
                    Text(d.numbers, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.primary, fontFamily: 'monospace')),
                  ]),
                ),
              )).toList()),
            ],
          ],
        ] else ...[
          const SizedBox(height: 6),
          Text('暂无开奖数据，点击同步获取', style: TextStyle(fontSize: 11, color: AppColors.textLight)),
        ],
      ]),
    );
  }

  List<Widget> _buildLatestDraws() {
    final latestDraws = _recentDraws.take(_latestDrawsCount).toList();
    return latestDraws.asMap().entries.map((entry) {
      final index = entry.key;
      final d = entry.value;
      final isFirst = index == 0;
      return GestureDetector(
        onTap: () => _selectDraw(d),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isFirst ? AppColors.primary.withAlpha(15) : AppColors.primaryLight,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: isFirst ? AppColors.primary.withAlpha(76) : AppColors.primary.withAlpha(26)),
          ),
          child: Row(children: [
            if (isFirst) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(4)),
                child: const Text('最新', style: TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
            ] else ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: AppColors.textLight.withAlpha(30), borderRadius: BorderRadius.circular(4)),
                child: Text('第${index + 1}期', style: TextStyle(fontSize: 9, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(child: Text(d.issue, style: TextStyle(fontSize: 12, color: AppColors.textSecondary))),
            Text(d.numbers.split('').join(' '), style: TextStyle(
              fontSize: isFirst ? 22 : 18,
              fontWeight: FontWeight.bold,
              color: isFirst ? AppColors.primary : AppColors.primary.withAlpha(180),
              fontFamily: 'monospace',
              letterSpacing: isFirst ? 4 : 2,
            )),
          ]),
        ),
      );
    }).toList();
  }

  Widget _buildInputCard() {
    return Container(margin: const EdgeInsets.symmetric(horizontal: 16), padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm), boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)]), child: Column(children: [
      Row(children: [
        Expanded(child: TextField(controller: _issueController, decoration: InputDecoration(hintText: '期号(可选)', isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)))),
        const SizedBox(width: 12),
        SizedBox(width: 120, child: TextField(controller: _numberController, maxLength: 3, keyboardType: TextInputType.number, textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: 6), decoration: InputDecoration(hintText: '号码', counterText: '', isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10)))),
      ]),
      const SizedBox(height: 16),
      SizedBox(width: double.infinity, height: 48, child: ElevatedButton.icon(onPressed: _startCheck, icon: Icon(_checking ? Icons.hourglass_empty : Icons.search, size: 18), label: Text(_checking ? '校验中...' : '开始校验', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)))),
    ]));
  }

  Widget _buildSummaryCard() {
    final totalBet = _results.fold<double>(0, (sum, r) => sum + r.betAmount);
    final totalWin = _results.fold<double>(0, (sum, r) => sum + r.winAmount);
    final profit = totalBet - totalWin;
    final winCount = CheckService.getWinCount(_results);
    final loseCount = CheckService.getLoseCount(_results);

    return Container(margin: const EdgeInsets.symmetric(horizontal: 16), padding: const EdgeInsets.all(18), decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(AppStyles.radiusSm), boxShadow: [BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4)]), child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _buildStatItem('总投注', '${totalBet.toStringAsFixed(2)} 元', AppColors.primary),
        _buildStatItem('总赔付', '${totalWin.toStringAsFixed(2)} 元', AppColors.danger),
        _buildStatItem(profit >= 0 ? '盈利' : '亏损', '${profit.abs().toStringAsFixed(2)} 元', profit >= 0 ? AppColors.success : AppColors.danger),
      ]),
      const Divider(height: 24),
      Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _buildStatItem2('$winCount', '中奖注数', AppColors.success),
        _buildStatItem2('$loseCount', '未中注数', AppColors.textLight),
        _buildStatItem2('${_results.length}', '总注数', AppColors.primary),
      ]),
    ]));
  }

  Widget _buildStatItem(String label, String value, Color color) {
    return Column(children: [
      Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
      const SizedBox(height: 4), Text(label, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
    ]);
  }

  Widget _buildStatItem2(String value, String label, Color color) {
    return Column(children: [
      Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
      const SizedBox(height: 4), Text(label, style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
    ]);
  }

  Future<void> _togglePaidStatus(CheckResult checkResult) async {
    final idx = _results.indexOf(checkResult);
    if (idx == -1) return;
    final result = _results[idx];
    if (!result.isWin) return;
    await DatabaseHelper.instance.updateBetPaidStatus(result.bet.id!, !result.bet.paidStatus);
    setState(() {
      _results[idx] = CheckResult(
        bet: result.bet.copyWith(paidStatus: !result.bet.paidStatus),
        isWin: result.isWin,
        winType: result.winType,
        winAmount: result.winAmount,
        betAmount: result.betAmount,
        paidStatus: !result.paidStatus,
      );
    });
  }

  List<Widget> _buildResultList() {
    final winResults = _results.where((r) => r.isWin).toList();
    final loseResults = _results.where((r) => !r.isWin).toList();
    final needCollapse = loseResults.length > _collapsedLoseCount;
    final displayLose = (_loseExpanded || !needCollapse) ? loseResults : loseResults.sublist(0, _collapsedLoseCount);
    final paidWinAmount = winResults.where((r) => r.paidStatus).fold<double>(0, (sum, r) => sum + r.winAmount);
    final unpaidWinAmount = winResults.where((r) => !r.paidStatus).fold<double>(0, (sum, r) => sum + r.winAmount);

    return [
      if (winResults.isNotEmpty) ...[
        _buildSectionHeader('🎉 中奖记录 (${winResults.length})', AppColors.success),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.warning.withAlpha(20),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Text('待赔付: ¥${unpaidWinAmount.toStringAsFixed(2)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.warning)),
              const SizedBox(width: 16),
              Text('已赔付: ¥${paidWinAmount.toStringAsFixed(2)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.success)),
            ],
          ),
        ),
        const SizedBox(height: 4),
        ...winResults.asMap().entries.map((entry) => _buildResultItem(entry.value, true)),
      ],
      if (loseResults.isNotEmpty) ...[
        _buildSectionHeader('❌ 未中记录 (${loseResults.length})', AppColors.textLight),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: displayLose.map((r) => _buildLoseResultItem(r)).toList(),
          ),
        ),
        if (needCollapse) ...[
          const SizedBox(height: 6),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: GestureDetector(
              onTap: () => setState(() => _loseExpanded = !_loseExpanded),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight.withAlpha(51),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.primary.withAlpha(26)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _loseExpanded ? '收起未中记录' : '展开全部 (${loseResults.length}条)',
                      style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      _loseExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                      size: 16,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ];
  }

  Widget _buildSectionHeader(String title, Color color) {
    return Container(margin: const EdgeInsets.fromLTRB(16, 12, 16, 4), padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: color.withAlpha(20), borderRadius: BorderRadius.circular(AppStyles.radiusXs)), child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)));
  }

  Widget _buildResultItem(CheckResult result, bool isWin) {
    return Container(margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: isWin ? AppColors.success.withAlpha(15) : Colors.transparent, borderRadius: BorderRadius.circular(AppStyles.radiusXs)), child: Row(children: [
      Expanded(flex: 2, child: Text(result.bet.number, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, fontFamily: 'monospace'))),
      Expanded(flex: 2, child: Text(result.bet.playTypeName, style: TextStyle(fontSize: 11, color: AppColors.textSecondary))),
      Expanded(child: Text('${result.betAmount.toStringAsFixed(2)} 元', style: TextStyle(fontSize: 11, color: AppColors.textSecondary), textAlign: TextAlign.right)),
      if (isWin) ...[
        const SizedBox(width: 8),
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: AppColors.success.withAlpha(38), borderRadius: BorderRadius.circular(6)), child: Text('+${result.winAmount.toStringAsFixed(2)}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.success))),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => _togglePaidStatus(result),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: result.paidStatus ? AppColors.success.withAlpha(38) : AppColors.warning.withAlpha(38),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: result.paidStatus ? AppColors.success.withAlpha(76) : AppColors.warning.withAlpha(76)),
            ),
            child: Text(
              result.paidStatus ? '已赔付' : '待赔付',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: result.paidStatus ? AppColors.success : AppColors.warning,
              ),
            ),
          ),
        ),
      ] else ...[
        const SizedBox(width: 8),
        Expanded(child: Text('-${result.betAmount.toStringAsFixed(2)}', style: TextStyle(fontSize: 12, color: AppColors.textLight), textAlign: TextAlign.right)),
      ],
    ]));
  }

  Widget _buildLoseResultItem(CheckResult result) {
    final itemWidth = (MediaQuery.of(context).size.width - 44) / 2;
    return Container(
      width: itemWidth,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.textLight.withAlpha(10),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.border.withAlpha(40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(result.bet.number, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, fontFamily: 'monospace')),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.textLight.withAlpha(20),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(result.bet.playTypeName, style: TextStyle(fontSize: 9, color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Text('-${result.betAmount.toStringAsFixed(2)}元', style: TextStyle(fontSize: 10, color: AppColors.textLight)),
              if ((result.bet.multiplier - 1.0).abs() > 0.001) ...[
                const SizedBox(width: 3),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withAlpha(20),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text('${(result.bet.multiplier * result.bet.baseAmount).toStringAsFixed(2)}元', style: TextStyle(fontSize: 8, color: AppColors.warning, fontWeight: FontWeight.w600)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
