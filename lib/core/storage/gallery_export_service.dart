import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';

/// 系统相册同步服务：将带水印成品图直接保存至手机「相机」相册（Android `DCIM/Camera`）。
class GalleryExportService {
  const GalleryExportService();

  static const MethodChannel _galleryChannel =
      MethodChannel('com.seerking.gongcheng_suipai/gallery');

  /// 将带水印成品图写入系统「相机」相册（`DCIM/Camera`），不再进入 `Pictures` 文件夹。
  Future<bool> syncWatermarkedPhotoToAlbum({
    required String watermarkedFilePath,
    required String projectName,
  }) async {
    final file = File(watermarkedFilePath);
    if (!await file.exists()) {
      return false;
    }

    if (Platform.isAndroid) {
      try {
        final saved = await _galleryChannel.invokeMethod<bool>(
          'saveImageToCameraAlbum',
          <String, Object>{'filePath': watermarkedFilePath},
        );
        if (saved == true) {
          return true;
        }
      } catch (_) {
        // 降级回落到 Gal 插件写入
      }
    }

    try {
      var hasAccess = await Gal.hasPermission(toAlbum: false);
      if (!hasAccess) {
        hasAccess = await Gal.requestPermission(toAlbum: false);
      }
      if (!hasAccess) {
        return false;
      }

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
