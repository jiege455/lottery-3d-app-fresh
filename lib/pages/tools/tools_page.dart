import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/theme/app_theme.dart';
import '../../services/ocr_service.dart';
import '../../widgets/toast.dart';
import 'ocr_preview_page.dart';
import 'trend_chart_page.dart';
import 'number_filter_page.dart';
import 'number_recommend_page.dart';

class ToolsPage extends StatelessWidget {
  const ToolsPage({super.key});

  Future<bool> _requestPhotoPermission() async {
    if (Platform.isAndroid) {
      final status = await Permission.photos.request();
      if (status.isGranted) return true;
      if (status.isPermanentlyDenied) {
        await openAppSettings();
        return false;
      }
      return status.isGranted;
    }
    return true;
  }

  Future<void> _pickImage(BuildContext context, ImageSource source) async {
    try {
      debugPrint('[OCR] 开始选图流程');

      if (source == ImageSource.gallery) {
        final hasPermission = await _requestPhotoPermission();
        if (!hasPermission) {
          if (context.mounted) {
            ToastUtil.error(context, '需要相册权限才能选择图片');
          }
          return;
        }
      }

      debugPrint('[OCR] 权限检查通过，调用 image_picker');
      final picker = ImagePicker();
      final pickedFile = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1920,
        imageQuality: 85,
      );

      debugPrint('[OCR] image_picker 返回: ${pickedFile?.path ?? 'null'}');

      if (pickedFile == null) {
        debugPrint('[OCR] 用户取消选图');
        return;
      }

      if (!context.mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()),
      );

      debugPrint('[OCR] 开始读取文件');
      final imageFile = File(pickedFile.path);
      if (!await imageFile.exists()) {
        debugPrint('[OCR] 文件不存在: ${pickedFile.path}');
        if (context.mounted) {
          Navigator.pop(context);
          ToastUtil.error(context, '文件不存在');
        }
        return;
      }

      final fileSize = await imageFile.length();
      debugPrint('[OCR] 文件大小: $fileSize bytes');

      debugPrint('[OCR] 调用 OCR 服务');
      final recognizedText = await OcrService.recognizeText(imageFile);
      debugPrint('[OCR] OCR 返回: "$recognizedText"');

      if (!context.mounted) return;
      Navigator.pop(context);

      if (recognizedText.trim().isEmpty) {
        ToastUtil.warning(context, '未识别到文字内容');
        return;
      }

      await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => OcrPreviewPage(recognizedText: recognizedText, imagePath: imageFile.path),
        ),
      );
    } catch (e, stackTrace) {
      debugPrint('[OCR] 异常: $e');
      debugPrint('[OCR] 堆栈: $stackTrace');
      if (!context.mounted) return;
      Navigator.pop(context);
      ToastUtil.error(context, '识别失败: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '工具箱',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            _buildToolCard(
              context,
              icon: Icons.document_scanner,
              title: '图片识别号码',
              subtitle: '从相册选择图片，自动识别其中的数字',
              color: AppColors.primary,
              onTap: () => _showImageSourceDialog(context),
            ),
            const SizedBox(height: 12),
            _buildToolCard(
              context,
              icon: Icons.auto_awesome,
              title: '号码推荐',
              subtitle: '随机生成福彩/排三推荐号码，支持自定义付款信息',
              color: AppColors.purple,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NumberRecommendPage())),
            ),
            const SizedBox(height: 12),
            _buildToolCard(
              context,
              icon: Icons.show_chart,
              title: '走势图工具',
              subtitle: '查看历史开奖数据的走势图表',
              color: AppColors.success,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TrendChartPage())),
            ),
            const SizedBox(height: 12),
            _buildToolCard(
              context,
              icon: Icons.filter_list,
              title: '大底筛选工具',
              subtitle: '根据条件筛选符合条件的号码组合',
              color: AppColors.warning,
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NumberFilterPage())),
            ),
          ],
        ),
      ),
    );
  }

  void _showImageSourceDialog(BuildContext pageContext) {
    showModalBottomSheet(
      context: pageContext,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.photo_library, color: AppColors.primary),
              title: const Text('从相册选择'),
              onTap: () {
                Navigator.pop(sheetContext);
                _pickImage(pageContext, ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppStyles.radiusSm)),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppStyles.radiusSm),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withAlpha(30),
                  borderRadius: BorderRadius.circular(AppStyles.radiusXs),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(subtitle, style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppColors.textLight),
            ],
          ),
        ),
      ),
    );
  }
}