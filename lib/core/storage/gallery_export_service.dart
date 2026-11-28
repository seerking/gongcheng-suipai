import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';

/// 系统相册同步与按规则批量导出服务（遵守红线 6：成品图自动同步一份至系统相册）。
class GalleryExportService {
  const GalleryExportService();

  /// 将带水印成品图同步保存一份到系统相册。
  ///
  /// 说明：部分国产安卓相册对两级嵌套目录（如 `工程随拍/项目名`）兼容性差或会折叠到「其他相册」，
  /// 因此优先写入单层相册 `工程随拍_项目名`（或 `工程随拍`），若系统相册拒绝自定义相册名则自动回退至默认系统相册根目录，
  /// 确保拍完后在手机系统相册「最近/全部照片」中立即可见。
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
      final singleLevelAlbum =
          safeProject.isEmpty ? '工程随拍' : '工程随拍_$safeProject';

      try {
        await Gal.putImage(watermarkedFilePath, album: singleLevelAlbum);
        return true;
      } catch (_) {
        // 回退 1：单层通用相册「工程随拍」
        try {
          await Gal.putImage(watermarkedFilePath, album: '工程随拍');
          return true;
        } catch (_) {
          // 回退 2：系统默认相册根目录（Pictures）
          await Gal.putImage(watermarkedFilePath);
          return true;
        }
      }
    } catch (_) {
      return false;
    }
  }

  String _sanitizeAlbumSegment(String raw) {
    return raw.trim().replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
  }
}

final galleryExportServiceProvider = Provider<GalleryExportService>((ref) {
  return const GalleryExportService();
});
