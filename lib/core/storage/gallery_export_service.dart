import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';

/// 系统相册同步服务：将带水印成品图保存至手机「相机」相册（`DCIM/Camera`）
/// 或按工程分目录保存至 `DCIM/工程记录/<项目名>/`。
class GalleryExportService {
  const GalleryExportService();

  static const MethodChannel _galleryChannel =
      MethodChannel('com.seerking.gongcheng_suipai/gallery');

  /// 清理目录名/文件名前缀中的非法路径字符，防止路径穿越与 MediaStore 拒写。
  static String sanitizeSegment(String raw, {int maxLength = 32}) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]'), '_')
        .replaceAll(RegExp(r'\.{2,}'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .trim()
        .replaceAll(RegExp(r'^[_.\s]+|[_.\s]+$'), '');
    if (cleaned.isEmpty) return '';
    return cleaned.length > maxLength ? cleaned.substring(0, maxLength) : cleaned;
  }

  /// 将带水印成品图写入系统相册：
  /// - `groupByProject == false`（默认）：写入 `DCIM/Camera`；
  /// - `groupByProject == true`：写入 `DCIM/工程记录/<项目名>/`，并按 `<项目名>_<部位>_<时间>` 命名。
  Future<bool> syncWatermarkedPhotoToAlbum({
    required String watermarkedFilePath,
    required String projectName,
    DateTime? shootTime,
    bool groupByProject = false,
    String? partName,
  }) async {
    final file = File(watermarkedFilePath);
    if (!await file.exists()) {
      return false;
    }

    final safeProject =
        groupByProject ? sanitizeSegment(projectName, maxLength: 32) : '';
    final safePart =
        groupByProject ? sanitizeSegment(partName ?? '', maxLength: 24) : '';
    final filePrefix = groupByProject
        ? <String>[
            if (safeProject.isNotEmpty) safeProject,
            if (safePart.isNotEmpty) safePart,
          ].join('_')
        : '';

    if (Platform.isAndroid) {
      try {
        final saved = await _galleryChannel.invokeMethod<bool>(
          'saveImageToCameraAlbum',
          <String, Object?>{
            'filePath': watermarkedFilePath,
            if (shootTime != null)
              'shootTimeMs': shootTime.millisecondsSinceEpoch,
            if (safeProject.isNotEmpty) 'albumSubfolder': safeProject,
            if (filePrefix.isNotEmpty) 'filePrefix': filePrefix,
          },
        );
        if (saved == true) {
          return true;
        }
      } catch (_) {
        // 降级回落到 Gal 插件写入
      }
    }

    try {
      var hasAccess = await Gal.hasPermission(toAlbum: groupByProject);
      if (!hasAccess) {
        hasAccess = await Gal.requestPermission(toAlbum: groupByProject);
      }
      if (!hasAccess) {
        return false;
      }

      await Gal.putImage(
        watermarkedFilePath,
        album: safeProject.isNotEmpty ? safeProject : null,
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

final galleryExportServiceProvider = Provider<GalleryExportService>((ref) {
  return const GalleryExportService();
});
