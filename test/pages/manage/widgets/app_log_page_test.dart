// AppLogPage 组件测试：空态、列表渲染与倒序、等级筛选、关键字搜索、
// 详情展开、复制/分享/清空/刷新交互。
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottery_3d_app/pages/manage/widgets/app_log_page.dart';
import 'package:lottery_3d_app/services/app_log_service.dart';

Widget _host() => const MaterialApp(home: AppLogPage());

/// Toast 走 OverlayEntry：先处理异步回调并渲染一帧，便于断言文案。
Future<void> _flushToast(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Toast 有 2 秒后自动移除的计时器，用例结束前必须跑完，避免 pending timer。
Future<void> _drainToastTimers(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final AppLogService service = AppLogService.instance;

  setUp(() async {
    await service.clear();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  testWidgets('无日志时显示空态、0 条计数与降级提示条', (tester) async {
    await tester.pumpWidget(_host());
    await tester.pump();

    expect(find.text('运行日志'), findsOneWidget);
    expect(find.text('暂无日志记录'), findsOneWidget);
    expect(find.text('共 0 条'), findsOneWidget);
    expect(find.text('文件日志不可用，仅保留本次运行的内存日志'), findsOneWidget);
  });

  testWidgets('条目倒序渲染，展示级别标签、tag 与消息', (tester) async {
    service.info('导出', '第一条消息');
    service.error('Flutter', '第二条消息');

    await tester.pumpWidget(_host());
    await tester.pump();

    expect(find.text('共 2 条'), findsOneWidget);
    expect(find.text('第一条消息'), findsOneWidget);
    expect(find.text('第二条消息'), findsOneWidget);
    expect(find.text('INFO'), findsOneWidget);
    expect(find.text('ERROR'), findsOneWidget);
    expect(find.text('Flutter'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('第二条消息')).dy,
      lessThan(tester.getTopLeft(find.text('第一条消息')).dy),
      reason: '最新日志应排在最上方',
    );
  });

  testWidgets('等级筛选：点“错误”只保留 error 条目', (tester) async {
    service.info('导出', '普通消息');
    service.error('Flutter', '错误消息');

    await tester.pumpWidget(_host());
    await tester.pump();
    expect(find.text('普通消息'), findsOneWidget);

    await tester.tap(find.text('错误'));
    await tester.pump();

    expect(find.text('错误消息'), findsOneWidget);
    expect(find.text('普通消息'), findsNothing);
    expect(find.text('共 1 条'), findsOneWidget);
    expect(find.text('INFO'), findsNothing);

    await tester.tap(find.text('全部'));
    await tester.pump();
    expect(find.text('普通消息'), findsOneWidget);
    expect(find.text('共 2 条'), findsOneWidget);
  });

  testWidgets('关键字搜索命中消息、tag 与 detail', (tester) async {
    service.info('导出', '号码853提取成功');
    service.info('AI识别', '落库失败', detail: 'token-abc');

    await tester.pumpWidget(_host());
    await tester.pump();

    await tester.enterText(find.byType(TextField), '853');
    await tester.pump();
    expect(find.text('号码853提取成功'), findsOneWidget);
    expect(find.text('落库失败'), findsNothing);
    expect(find.text('共 1 条'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'token');
    await tester.pump();
    expect(find.text('落库失败'), findsOneWidget);
    expect(find.text('号码853提取成功'), findsNothing);

    await tester.enterText(find.byType(TextField), 'ai识别');
    await tester.pump();
    expect(find.text('落库失败'), findsOneWidget, reason: 'tag 大小写不敏感匹配');
  });

  testWidgets('搜索框清除按钮恢复完整列表', (tester) async {
    service.info('导出', 'A 消息');
    service.info('导出', 'B 消息');

    await tester.pumpWidget(_host());
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'A');
    await tester.pump();
    expect(find.text('B 消息'), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();

    expect(find.text('A 消息'), findsOneWidget);
    expect(find.text('B 消息'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNothing);
  });

  testWidgets('点击条目展开 detail 全文', (tester) async {
    service.error('Flutter', '渲染异常', error: 'boom', stackTrace: StackTrace.fromString('#0 frame'));

    await tester.pumpWidget(_host());
    await tester.pump();
    expect(find.text('点击查看详情'), findsOneWidget);

    await tester.tap(find.text('点击查看详情'));
    await tester.pump();

    expect(find.text('点击查看详情'), findsNothing);
    expect(find.textContaining('error: boom'), findsOneWidget);
    expect(find.textContaining('#0 frame'), findsOneWidget);
  });

  testWidgets('无 detail 的条目点击不展开也不报错', (tester) async {
    service.info('导出', '纯文本消息');

    await tester.pumpWidget(_host());
    await tester.pump();

    await tester.tap(find.text('纯文本消息'));
    await tester.pump();

    expect(find.text('纯文本消息'), findsOneWidget);
    expect(find.text('点击查看详情'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('复制全部：写入剪贴板并提示成功', (tester) async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call);
      return null;
    });
    service.info('导出', '待复制内容');

    await tester.pumpWidget(_host());
    await tester.pump();
    await tester.tap(find.byIcon(Icons.copy_all));
    await _flushToast(tester);

    expect(find.text('日志已复制'), findsOneWidget);
    final clipboardCall = calls.firstWhere((call) => call.method == 'Clipboard.setData');
    expect((clipboardCall.arguments as Map)['text'], contains('待复制内容'));
    await _drainToastTimers(tester);
  });

  testWidgets('分享日志：导出目录不可用时提示失败文案', (tester) async {
    const pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      pathProviderChannel,
      (call) async => r'C:\__no_such_log_dir__\logs',
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(pathProviderChannel, null);
    });
    service.info('导出', '需导出内容');

    await tester.pumpWidget(_host());
    await tester.pump();
    await tester.tap(find.byIcon(Icons.ios_share));
    await tester.pump();
    // exportToFile 内部是真实 IO，FakeAsync 不会推进，需要 runAsync 跑真实事件循环
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('导出日志失败'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _drainToastTimers(tester);
  });

  testWidgets('清空日志：取消后条目保留', (tester) async {
    service.info('导出', '保留消息');

    await tester.pumpWidget(_host());
    await tester.pump();
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();

    expect(find.text('确定清空内存日志和已保存的日志文件吗？'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    expect(find.text('保留消息'), findsOneWidget);
    expect(service.entries, isNotEmpty);
  });

  testWidgets('清空日志：确认后清空列表并提示成功', (tester) async {
    service.info('导出', '待清空消息');

    await tester.pumpWidget(_host());
    await tester.pump();
    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确定'));
    await _flushToast(tester);

    expect(service.entries, isEmpty,
        reason: '剩余: ${[for (final e in service.entries) '${e.level.label}:${e.tag}:${e.message}']}');
    expect(find.text('暂无日志记录'), findsOneWidget);
    expect(find.text('共 0 条'), findsOneWidget);
    expect(find.text('日志已清空'), findsOneWidget);
    await _drainToastTimers(tester);
  });

  testWidgets('刷新按钮重建列表，条目保持可见', (tester) async {
    service.info('导出', '刷新前消息');

    await tester.pumpWidget(_host());
    await tester.pump();
    expect(find.text('刷新前消息'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.refresh));
    await tester.pump();

    expect(find.text('刷新前消息'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}