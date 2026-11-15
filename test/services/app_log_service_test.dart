// AppLogService 单元测试。
// 覆盖：日志条目格式化、内存缓冲裁剪、错误详情组装、报告构建，
// 以及 mock path_provider 后的真实文件落盘 / 2MB 轮转 / 7 天清理 / 导出降级。
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:lottery_3d_app/services/app_log_service.dart';

const MethodChannel _pathProviderChannel =
    MethodChannel('plugins.flutter.io/path_provider');

/// 等待 _writeChain / _cleanupOldFiles 等异步文件操作完成。
Future<void> _settle([int millis = 250]) =>
    Future<void>.delayed(Duration(milliseconds: millis));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final service = AppLogService.instance;
  final DateFormat dateFmt = DateFormat('yyyyMMdd');
  late void Function(String? message, {int? wrapWidth}) originalDebugPrint;
  late Directory sandbox;
  late Directory logsDir;

  String sep(String base, String name) =>
      '$base${Platform.pathSeparator}$name';

  File todayFile() => File(sep(logsDir.path, 'app-${dateFmt.format(DateTime.now())}.log'));

  setUpAll(() async {
    sandbox = await Directory.systemTemp.createTemp('app_log_service_test_');
    logsDir = Directory(sep(sandbox.path, 'logs'));
  });

  setUp(() async {
    originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {};
    await service.clear();
  });

  tearDown(() {
    debugPrint = originalDebugPrint;
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_pathProviderChannel, null);
    if (await sandbox.exists()) {
      await sandbox.delete(recursive: true);
    }
  });

  group('日志条目格式化', () {
    test('formattedTime 精确到毫秒，toLine 拼接级别/标签/消息', () {
      final entry = AppLogEntry(
        time: DateTime(2026, 11, 16, 10, 22, 31, 123),
        level: AppLogLevel.info,
        tag: '导出',
        message: '实提1.5倍',
      );
      expect(entry.formattedTime, '2026-11-16 10:22:31.123');
      expect(entry.toLine(), '2026-11-16 10:22:31.123 [INFO] [导出] 实提1.5倍');
    });

    test('三个级别分别输出 INFO / WARN / ERROR 标签', () {
      expect(AppLogLevel.info.label, 'INFO');
      expect(AppLogLevel.warning.label, 'WARN');
      expect(AppLogLevel.error.label, 'ERROR');
    });

    test('detail 为 null 或空串时不追加换行', () {
      final time = DateTime(2026, 1, 1);
      final nullDetail = AppLogEntry(
        time: time,
        level: AppLogLevel.warning,
        tag: 'T',
        message: 'm',
      );
      final emptyDetail = AppLogEntry(
        time: time,
        level: AppLogLevel.warning,
        tag: 'T',
        message: 'm',
        detail: '',
      );
      expect(nullDetail.toLine(), isNot(contains('\n')));
      expect(emptyDetail.toLine(), isNot(contains('\n')));
    });

    test('detail 非空时换行追加并保留多行内容', () {
      final entry = AppLogEntry(
        time: DateTime(2026, 1, 1),
        level: AppLogLevel.error,
        tag: 'Flutter',
        message: '渲染异常',
        detail: 'error: boom\n#0 frame',
      );
      final line = entry.toLine();
      expect(line, startsWith('2026-01-01 00:00:00.000 [ERROR] [Flutter] 渲染异常'));
      expect(line, endsWith('\nerror: boom\n#0 frame'));
    });
  });

  group('内存缓冲（文件日志未启用）', () {
    test('info/warning/error 按调用顺序入缓冲且级别正确', () {
      service.info('T', 'i');
      service.warning('T', 'w');
      service.error('T', 'e');
      final entries = service.entries;
      expect(entries.length, 3);
      expect(entries.map((e) => e.level).toList(),
          [AppLogLevel.info, AppLogLevel.warning, AppLogLevel.error]);
      expect(entries.map((e) => e.message).toList(), ['i', 'w', 'e']);
    });

    test('error() 同时拼接 error 与 stackTrace 生成 detail', () {
      service.error('T', '失败', error: 'boom', stackTrace: StackTrace.fromString('#0 frame'));
      final detail = service.entries.last.detail;
      expect(detail, isNotNull);
      expect(detail, contains('error: boom'));
      expect(detail, contains('#0 frame'));
      expect(detail!.trimRight(), detail, reason: 'detail 右侧空白应被裁剪');
    });

    test('error() 只有 error 时 detail 含 error 行，无异常时 detail 为 null', () {
      service.error('T', '仅异常', error: StateError('bad'));
      expect(service.entries.last.detail, contains('error: Bad state: bad'));

      service.error('T', '无异常');
      expect(service.entries.last.detail, isNull);
    });

    test('超过 maxMemory 条时丢弃最旧记录，只保留最新 500 条', () {
      for (var i = 0; i < AppLogService.maxMemory + 10; i++) {
        service.info('T', '第$i条');
      }
      final entries = service.entries;
      expect(entries.length, AppLogService.maxMemory);
      expect(entries.first.message, '第10条');
      expect(entries.last.message, '第509条');
    });

    test('entries 是只读视图，外部修改会抛 UnsupportedError', () {
      service.info('T', 'x');
      final entries = service.entries;
      expect(
        () => entries.add(AppLogEntry(
          time: DateTime.now(),
          level: AppLogLevel.info,
          tag: 'T',
          message: 'y',
        )),
        throwsUnsupportedError,
      );
    });

    test('未启用文件日志时 isFileLoggingEnabled 为 false', () {
      expect(service.isFileLoggingEnabled, isFalse);
    });

    test('文件不可用时 exportToFile 降级返回 null 而不抛异常', () async {
      service.info('T', 'x');
      final file = await service.exportToFile();
      expect(file, isNull);
    });
  });

  group('报告构建与清空', () {
    test('空缓冲时报告为占位文案', () async {
      expect(await service.buildReport(), '暂无日志记录');
    });

    test('buildReport 按写入顺序拼接，并包含 detail', () async {
      service.info('导出', '第一条');
      service.error('Flutter', '第二条', error: 'boom');
      final report = await service.buildReport();
      expect(report.indexOf('第一条'), lessThan(report.indexOf('第二条')));
      expect(report, contains('[ERROR] [Flutter] 第二条'));
      expect(report, contains('error: boom'));
    });

    test('clear 清空内存日志', () async {
      service.info('T', 'x');
      await service.clear();
      expect(service.entries, isEmpty);
    });
  });

  group('文件日志（mock path_provider）', () {
    test('init 建 logs 目录、清理 7 天前 app-*.log、保留无关文件', () async {
      await logsDir.create(recursive: true);
      final expired = File(sep(logsDir.path, 'app-00000000.log'));
      await expired.writeAsString('expired');
      await expired.setLastModified(DateTime.now().subtract(const Duration(days: 9)));
      final fresh = File(sep(logsDir.path, 'app-29990101.log'));
      await fresh.writeAsString('fresh');
      final unrelated = File(sep(logsDir.path, 'notes.txt'));
      await unrelated.writeAsString('keep');
      await unrelated.setLastModified(DateTime.now().subtract(const Duration(days: 30)));

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_pathProviderChannel, (call) async {
        return sandbox.path;
      });

      await service.init();
      await _settle(500);

      expect(service.isFileLoggingEnabled, isTrue);
      expect(logsDir.existsSync(), isTrue);
      expect(await expired.exists(), isFalse, reason: '9 天前的日志应被清理');
      expect(await fresh.exists(), isTrue, reason: '7 天内日志应保留');
      expect(await unrelated.exists(), isTrue, reason: '非 app-*.log 文件不受影响');
      final startup = service.entries.last;
      expect(startup.tag, 'AppLog');
      expect(startup.message, '日志系统已启动');
    });

    test('重复 init 幂等，不重复写入启动日志', () async {
      final count = service.entries.length;
      await service.init();
      expect(service.entries.length, count);
    });

    test('info/warning/error 逐条追加到当天日志文件', () async {
      service.info('导出', '实提1.5倍');
      service.warning('AI识别', 'AI 降级');
      service.error('Flutter', '渲染异常', error: StateError('bad'));
      await _settle(400);

      final content = await todayFile().readAsString();
      expect(content, contains('[INFO] [导出] 实提1.5倍'));
      expect(content, contains('[WARN] [AI识别] AI 降级'));
      expect(content, contains('[ERROR] [Flutter] 渲染异常'));
      expect(content, contains('error: Bad state: bad'));
      expect(content.split('\n').length, greaterThanOrEqualTo(4));
    });

    test('单文件超过 2MB 时轮转为 .1 并继续写新文件', () async {
      final bigDetail = 'x'.padRight(AppLogService.maxFileBytes + 1024, 'x');
      service.info('T', '第一条大日志', detail: bigDetail);
      await _settle(600);
      service.info('T', '第二条小日志');
      await _settle(600);

      final rotated = File('${todayFile().path}.1');
      expect(await rotated.exists(), isTrue, reason: '超限文件应轮转为 .1');
      expect(await rotated.length(), greaterThan(AppLogService.maxFileBytes));
      final current = await todayFile().readAsString();
      expect(current, contains('第二条小日志'));
      expect(current.contains('第一条大日志'), isFalse, reason: '轮转后新文件只含后续日志');
    });

    test('exportToFile 写入 logs 目录，内容与 buildReport 一致', () async {
      service.info('T', '导出内容A');
      await _settle(300);

      final file = await service.exportToFile();
      expect(file, isNotNull);
      expect(file!.parent.path, logsDir.path);
      expect(file.path, contains('运行日志_'));
      expect(file.path, endsWith('.txt'));
      expect(await file.readAsString(), await service.buildReport());
      expect(await file.readAsString(), contains('导出内容A'));
    });

    test('clear 清空内存条目并删除已落盘日志文件', () async {
      service.info('T', '待清空');
      await _settle(300);
      final file = todayFile();
      expect(await file.exists(), isTrue);

      await service.clear();

      expect(service.entries, isEmpty);
      expect(await file.exists(), isFalse, reason: 'clear 应删除 app-* 日志文件');
    });

    test('日志目录不可写时 exportToFile 返回 null', () async {
      if (await logsDir.exists()) {
        await logsDir.delete(recursive: true);
      }
      final file = await service.exportToFile();
      expect(file, isNull);
      await logsDir.create(recursive: true);
    });
  });
}