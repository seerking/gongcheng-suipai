import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';

/// 系统相册同步服务：将带水印成品图直接保存至手机默认系统相册，不新建子文件夹。
class GalleryExportService {
  const GalleryExportService();

  /// 将带水印成品图直接写入系统默认相册（不建文件夹），拍完后在系统相册首页立即可见。
  Future<bool> syncWatermarkedPhotoToAlbum({
    required String watermarkedFilePath,
    required String projectName,
  }) async {
    final file = File(watermarkedFilePath);
    if (!await file.exists()) {
      return false;
    }

    try {
      var hasAccess = await Gal.hasPermission(toAlbum: false);
      if (!hasAccess) {
        hasAccess = await Gal.requestPermission(toAlbum: false);
      }
      if (!hasAccess) {
        return false;
      }

      // 不传 album 参数，直接写入系统默认相册，不新建子文件夹
      await Gal.putImage(watermarkedFilePath);
      return true;
    } catch (_) {
      return false;
    }
  }
}

final galleryExportServiceProvider = Provider<GalleryExportService>((ref) {
  return const GalleryExportService();
});
