import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'core/theme/app_theme.dart';
import 'providers/bet_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/template_provider.dart';
import 'providers/custom_parse_rule_provider.dart';
import 'providers/ai_config_provider.dart';
import 'pages/home/entry_page.dart' as entry;
import 'pages/stats/stats_page.dart' as stats;
import 'pages/check/check_page.dart' as check;
import 'pages/manage/manage_page.dart' as manage;
import 'pages/tools/tools_page.dart' as tools;
import 'pages/multiplier/multiplier_overview_page.dart' as multiplier;

class Lottery3DApp extends StatelessWidget {
  const Lottery3DApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => BetProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => TemplateProvider()),
        ChangeNotifierProvider(create: (_) => CustomParseRuleProvider()),
        ChangeNotifierProvider(create: (_) => AiConfigProvider()),
      ],
      child: MaterialApp(
        title: '福彩 3D 助手',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [
          Locale('zh', 'CN'),
          Locale('en', 'US'),
        ],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const MainScaffold(),
      ),
    );
  }
}

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _currentIndex = 0;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _initializeProviders();
  }

  Future<void> _initializeProviders() async {
    if (!mounted) return;
    try {
      final betProvider = Provider.of<BetProvider>(context, listen: false);
      final settingsProvider = Provider.of<SettingsProvider>(context, listen: false);

      await settingsProvider.loadSettings();
      if (!mounted) return;

      await betProvider.loadBets();
      if (!mounted) return;

      try {
        await Provider.of<AiConfigProvider>(context, listen: false).loadConfig();
      } catch (e) {
        print('AiConfigProvider loadConfig error: $e');
      }
      if (!mounted) return;

      if (mounted) {
        setState(() {
          _initialized = true;
        });
      }
    } catch (e, stack) {
      print('Provider initialization error: $e\n$stack');
      if (mounted) {
        setState(() {
          _initialized = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text('加载中...', style: TextStyle(color: AppColors.textSecondary, fontSize: 14)),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: _buildPage(_currentIndex),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: AppColors.textSecondary,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 11),
        unselectedLabelStyle: const TextStyle(fontSize: 11),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.edit_note), label: '录入'),
          BottomNavigationBarItem(icon: Icon(Icons.bar_chart), label: '统计'),
          BottomNavigationBarItem(icon: Icon(Icons.verified_outlined), label: '校验'),
          BottomNavigationBarItem(icon: Icon(Icons.format_list_numbered), label: '倍数'),
          BottomNavigationBarItem(icon: Icon(Icons.folder_open), label: '管理'),
          BottomNavigationBarItem(icon: Icon(Icons.construction), label: '工具'),
        ],
      ),
    );
  }

  Widget _buildPage(int index) {
    try {
      switch (index) {
        case 0:
          return const entry.EntryPage();
        case 1:
          return const stats.StatsPage();
        case 2:
          return const check.CheckPage();
        case 3:
          return const multiplier.MultiplierOverviewPage();
        case 4:
          return const manage.ManagePage();
        case 5:
          return const tools.ToolsPage();
        default:
          return const entry.EntryPage();
      }
    } catch (e, stack) {
      print('Page build error: $e\n$stack');
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: AppColors.danger),
            const SizedBox(height: 12),
            Text('页面加载异常', style: TextStyle(fontSize: 16, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Text('错误: $e', style: TextStyle(fontSize: 12, color: Colors.grey[400]), textAlign: TextAlign.center),
          ],
        ),
      );
    }
  }
}
