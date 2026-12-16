import '../../models/changelog_entry.dart';

class ChangelogData {
  // >>> CI-GENERATED ENTRIES BEGIN
  static const List<Map<String, String>> entries = [
    {
      'version': '8.0.0+50',
      'buildTime': '2026-12-16 21:21',
      'summary': '### 修复 - 修复倍数总览提取时报错「导出失败: Invalid argument(s): 0.0」：个别记录因历史数据/浮点误差导致已提取倍数大于总倍数时，剩余倍数为负触发 clamp 异常，现自动跳过该记录并正常完成整批提取',
    },
{
      'version': '8.0.0+49',
      'buildTime': '2026-12-15 23:48',
      'summary': '### 新增 - 提取历史页每个批次新增「撤回」按钮：撤回后删除该批提取记录，并把已提取倍数精确退回倍数总览，恢复为未提取前的剩余倍数 ### 优化 - 倍数提取改为单事务落库（已导出倍数 + 提取历史 + 批次明细），避免中途失败产生数据不一致 - 提取历史改为按批次标识分组，不再因同秒多次提取被合并；旧版本历史批次（无明细）撤回时仅删除记录并明确提示无法退回倍数',
    },
{
      'version': '8.0.0+48',
      'buildTime': '2026-12-11 23:55',
      'summary': 'chore: 自动更新构建号与版本信息 [skip ci]',
    },
{
      'version': '8.0.0+47',
      'buildTime': '2026-12-11 23:42',
      'summary': 'ci: APK 改发布到 GitHub Release，规避 artifact 存储配额限制',
    },
{
      'version': '8.0.0+46',
      'buildTime': '2026-12-11 23:13',
      'summary': 'feat(export-history): 提取历史新增号码搜索框并联动统计',
    },
{
      'version': '8.0.0+45',
      'buildTime': '2026-11-27 02:58',
      'summary': 'feat(bet-history): 批次转直选增加已转标记与逐条明细弹窗',
    },
{
      'version': '8.0.0+44',
      'buildTime': '2026-11-27 02:09',
      'summary': 'feat(bet-history): 批次卡新增整批转直选功能',
    },
{
      'version': '8.0.0+43',
      'buildTime': '2026-11-16 01:33',
      'summary': 'fix(multiplier): 合并卡按合计整档拆账并新增运行日志',
    },
{
      'version': '8.0.0+42',
      'buildTime': '2026-10-27 21:52',
      'summary': '移除倍数总览和值筛选功能',
    },
{
      'version': '8.0.0+41',
      'buildTime': '2026-10-24 01:13',
      'summary': 'style(home): 移除常驻提示框后清理编辑残留空行',
    },
{
      'version': '8.0.0+40',
      'buildTime': '2026-10-23 22:49',
      'summary': 'refactor(home): 移除福体上方常驻玩法规则提示框（玩法说明改由❓弹窗承载）',
    },
{
      'version': '8.0.0+39',
      'buildTime': '2026-10-23 20:01',
      'summary': 'fix(home): 玩法选择卡两处大字体溢出修复（问号复盘发现）',
    },
{
      'version': '8.0.0+38',
      'buildTime': '2026-10-23 19:22',
      'summary': 'feat(home): 选择玩法标题栏新增问号帮助入口',
    },
{
      'version': '8.0.0+37',
      'buildTime': '2026-10-23 17:33',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+36',
      'buildTime': '2026-10-23 17:14',
      'summary': 'feat(multiplier): 筛选区可折叠/展开',
    },
{
      'version': '8.0.0+35',
      'buildTime': '2026-10-23 16:33',
      'summary': 'fix(multiplier): 倍数总览大字体/小屏设备布局适配——一加手机列表被挤没问题',
    },
{
      'version': '8.0.0+34',
      'buildTime': '2026-10-23 02:20',
      'summary': 'fix(parser): 转圈玩法名在前输入支持与三类边界修复',
    },
{
      'version': '8.0.0+33',
      'buildTime': '2026-10-22 22:50',
      'summary': 'ui(multiplier): 空态筛选摘要与一键清除——筛选残留可感知可恢复',
    },
{
      'version': '8.0.0+32',
      'buildTime': '2026-10-22 00:01',
      'summary': 'ui(multiplier): 彩种筛选行「全部」移至最右防误触',
    },
{
      'version': '8.0.0+31',
      'buildTime': '2026-10-21 22:29',
      'summary': 'style(ai): 长按手势包裹块缩进对齐修正',
    },
{
      'version': '8.0.0+30',
      'buildTime': '2026-10-21 21:46',
      'summary': 'feat(ai): 长按AI按钮强制识别绕过用户习惯层与清除习惯记录入口',
    },
{
      'version': '8.0.0+29',
      'buildTime': '2026-10-21 17:48',
      'summary': 'fix(multiplier): 条件框导出彩种约束——彩种筛选选福只导福彩直选',
    },
{
      'version': '8.0.0+28',
      'buildTime': '2026-10-21 16:41',
      'summary': 'feat(multiplier): 倍数总览新增和值显示筛选',
    },
{
      'version': '8.0.0+27',
      'buildTime': '2026-10-21 05:24',
      'summary': 'fix(multiplier): 条件框保存失败路径弹窗显示一致性修复',
    },
{
      'version': '8.0.0+26',
      'buildTime': '2026-10-21 05:06',
      'summary': 'feat(multiplier): 条件框名单弹窗录入优化与预览确认',
    },
{
      'version': '8.0.0+25',
      'buildTime': '2026-10-21 03:57',
      'summary': 'fix(multiplier): 条件框名单弹窗对齐设计D4-A底部弹窗形态',
    },
{
      'version': '8.0.0+24',
      'buildTime': '2026-10-21 03:39',
      'summary': 'feat(multiplier): 倍数总览条件框筛选导出',
    },
{
      'version': '8.0.0+23',
      'buildTime': '2026-10-21 01:13',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+22',
      'buildTime': '2026-10-20 23:49',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+21',
      'buildTime': '2026-10-20 22:46',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+20',
      'buildTime': '2026-10-13 01:52',
      'summary': 'fix: 倍数导出按0.5档向下取整',
    },
{
      'version': '8.0.0+19',
      'buildTime': '2026-10-13 01:12',
      'summary': 'fix: 修复走势图保存不完整 - 传入targetSize避免屏幕裁剪 + pixelRatio自适应GPU纹理上限(16384)',
    },
{
      'version': '8.0.0+18',
      'buildTime': '2026-10-13 00:25',
      'summary': 'fix: 倍数显示精度修复补全 - 3处遗漏的toStringAsFixed(1)',
    },
{
      'version': '8.0.0+17',
      'buildTime': '2026-10-12 23:30',
      'summary': 'feat: 倍数提取导出TXT格式改造',
    },
{
      'version': '8.0.0+16',
      'buildTime': '2026-10-12 16:44',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+15',
      'buildTime': '2026-10-12 15:34',
      'summary': 'feat: AI关键词识别三层递进架构（方案D）',
    },
{
      'version': '8.0.0+14',
      'buildTime': '2026-10-12 12:22',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+13',
      'buildTime': '2026-10-12 12:10',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+12',
      'buildTime': '2026-10-12 12:00',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+11',
      'buildTime': '2026-10-12 04:54',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+10',
      'buildTime': '2026-10-12 04:34',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+9',
      'buildTime': '2026-10-12 04:21',
      'summary': 'Merge branch \'main\' of github.com:jiege455/lottery-3d-app-fresh',
    },
{
      'version': '8.0.0+8',
      'buildTime': '2026-10-12 03:16',
      'summary': 'feat: 新增版本号显示与更新日志功能',
    },
{
      'version': '8.0.0+7',
      'buildTime': '2026-10-12 14:30',
      'summary': '1. 新增DeepSeek AI识别功能；2. 倍数提取支持同号码合并累加',
    },
  ];
  // >>> CI-GENERATED ENTRIES END

  static List<ChangelogEntry> get parsedEntries {
    try {
      if (entries.isEmpty) return [];
      final list = entries.map((e) => ChangelogEntry.fromMap(e)).toList();
      list.sort((a, b) => _extractBuildNumber(b.entryVersion) - _extractBuildNumber(a.entryVersion));
      return list;
    } catch (_) {
      return [];
    }
  }

  static int _extractBuildNumber(String version) {
    final idx = version.indexOf('+');
    if (idx < 0) return int.tryParse(version.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
    return int.tryParse(version.substring(idx + 1).trim()) ?? 0;
  }
}