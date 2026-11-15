import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';

enum AppLogLevel { info, warning, error }

extension AppLogLevelLabel on AppLogLevel {
  String get label => switch (this) {
        AppLogLevel.info => 'INFO',
        AppLogLevel.warning => 'WARN',
        AppLogLevel.error => 'ERROR',
      };
}

class AppLogEntry {
  AppLogEntry({
    required this.time,
    required this.level,
    required this.tag,
    required this.message,
    this.detail,
  });

  final DateTime time;
  final AppLogLevel level;
  final String tag;
  final String message;
  final String? detail;

  String get formattedTime => DateFormat('yyyy-MM-dd HH:mm:ss.SSS').format(time);

  String toLine() {
    final base = '$formattedTime [${level.label}] [$tag] $message';
    final d = detail;
    if (d == null || d.isEmpty) return base;
    return '$base\n$d';
  }
}

/// 应用运行日志：内存保留最近 [maxMemory] 条，同时按天写入文档目录 logs 文件夹。
/// 文件不可用（如测试环境无 path_provider）时自动降级为纯内存日志。
class AppLogService {
  AppLogService._();

  static final AppLogService instance = AppLogService._();

  static const int maxMemory = 500;
  static const int keepDays = 7;
  static const int maxFileBytes = 2 * 1024 * 1024;

  final List<AppLogEntry> _buffer = [];
  final DateFormat _fileDateFormat = DateFormat('yyyyMMdd');
  Directory? _logDir;
  bool _ready = false;
  Future<void> _writeChain = Future<void>.value();
  int _generation = 0;
  bool _writeErrorLogged = false;

  bool get isFileLoggingEnabled => _ready;

  List<AppLogEntry> get entries => List<AppLogEntry>.unmodifiable(_buffer);

  Future<void> init() async {
    if (_ready) return;
    try {
      final base = await getApplicationDocumentsDirectory();
      final dir = Directory('${base.path}${Platform.pathSeparator}logs');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _logDir = dir;
      _ready = true;
      unawaited(_cleanupOldFiles());
      info('AppLog', '日志系统已启动');
    } catch (e) {
      debugPrint('[AppLog] 文件日志不可用，降级为内存日志: $e');
    }
  }

  void info(String tag, String message, {String? detail}) =>
      _add(AppLogLevel.info, tag, message, detail);

  void warning(String tag, String message, {String? detail}) =>
      _add(AppLogLevel.warning, tag, message, detail);

  void error(String tag, String message, {Object? error, StackTrace? stackTrace}) {
    final detail = StringBuffer();
    if (error != null) detail.writeln('error: $error');
    if (stackTrace != null) detail.writeln(stackTrace.toString());
    final text = detail.toString().trimRight();
    _add(AppLogLevel.error, tag, message, text.isEmpty ? null : text);
  }

  void _add(AppLogLevel level, String tag, String message, String? detail) {
    final entry = AppLogEntry(
      time: DateTime.now(),
      level: level,
      tag: tag,
      message: message,
      detail: detail,
    );
    _buffer.add(entry);
    if (_buffer.length > maxMemory) {
      _buffer.removeRange(0, _buffer.length - maxMemory);
    }
    debugPrint('[${level.label}][$tag] $message');

    final dir = _logDir;
    if (dir == null) return;
    final file = File(
      '${dir.path}${Platform.pathSeparator}app-${_fileDateFormat.format(entry.time)}.log',
    );
    final generation = _generation;
    _writeChain = _writeChain.then((_) async {
      if (generation != _generation) return;
      try {
        final exists = await file.exists();
        final size = exists ? await file.length() : 0;
        if (size >= maxFileBytes) {
          final rotated = File('${file.path}.1');
          if (await rotated.exists()) {
            await rotated.delete();
          }
          await file.rename(rotated.path);
        }
        await file.writeAsString('${entry.toLine()}\n', mode: FileMode.append);
      } catch (e) {
        if (generation != _generation) return;
        if (_writeErrorLogged) return;
        _writeErrorLogged = true;
        final warn = AppLogEntry(
          time: DateTime.now(),
          level: AppLogLevel.warning,
          tag: 'AppLog',
          message: '文件日志写入失败，后续仅记录在内存: $e',
        );
        _buffer.add(warn);
        if (_buffer.length > maxMemory) {
          _buffer.removeRange(0, _buffer.length - maxMemory);
        }
        debugPrint('[WARN][AppLog] ${warn.message}');
      }
    });
  }

  Future<void> _cleanupOldFiles() async {
    final dir = _logDir;
    if (dir == null) return;
    try {
      final deadline =
          DateTime.now().subtract(const Duration(days: keepDays));
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final isAppLog = name.startsWith('app-') &&
            (name.endsWith('.log') || name.contains('.log.'));
        final isExport = name.startsWith('运行日志_') && name.endsWith('.txt');
        if (!isAppLog && !isExport) continue;
        if ((await entity.lastModified()).isBefore(deadline)) {
          await entity.delete();
        }
      }
    } catch (_) {}
  }

  Future<String> buildReport() async {
    if (_buffer.isEmpty) return '暂无日志记录';
    return _buffer.map((e) => e.toLine()).join('\n');
  }

  Future<File?> exportToFile() async {
    try {
      final dir = _logDir ?? await getTemporaryDirectory();
      final file = File(
        '${dir.path}${Platform.pathSeparator}运行日志_${DateFormat('yyyyMMdd_HHmmss').format(DateTime.now())}.txt',
      );
      await file.writeAsString(await buildReport());
      return file;
    } catch (e) {
      debugPrint('[AppLog] 导出日志失败: $e');
      return null;
    }
  }

  Future<void> clear() async {
    _generation++;
    _buffer.clear();
    await _writeChain;
    final dir = _logDir;
    if (dir == null) return;
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (!name.startsWith('app-') && !name.startsWith('运行日志_')) continue;
        await entity.delete();
      }
    } catch (_) {}
  }
}