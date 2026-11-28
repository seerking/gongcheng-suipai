import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';

/// 系统相册同步与按规则批量导出服务（遵守红线 6：成品图自动同步一份至系统相册专属工程文件夹）。
class GalleryExportService {
  const GalleryExportService();

  /// 将带水印成品图同步保存一份到系统相册专属工程目录（如 `工程随拍/项目名称`）。
  /// 失败或权限被拒时返回 `false`，不阻断应用私有目录的正常落盘。
  Future<bool> syncWatermarkedPhotoToAlbum({
    required String watermarkedFilePath,
    required String projectName,
  }) async {
    final file = File(watermarkedFilePath);
    if (!await file.exists()) {
      return false;
    }

    try {
      var hasAccess = await Gal.hasPermission(toAlbum: true);
      if (!hasAccess) {
        hasAccess = await Gal.requestPermission(toAlbum: true);
      }
      if (!hasAccess) {
        return false;
      }

      final safeProject = _sanitizeAlbumSegment(projectName);
      final albumName =
          safeProject.isEmpty ? '工程随拍' : '工程随拍/$safeProject';
      await Gal.putImage(watermarkedFilePath, album: albumName);
      return true;
    } catch (_) {
      return false;
    }
  }

  String _sanitizeAlbumSegment(String raw) {
    return raw.trim().replaceAll(RegExp(r'[\\/:*?"<>|]+'), '_');
  }
}

final galleryExportServiceProvider = Provider<GalleryExportService>((ref) {
  return const GalleryExportService();
});
