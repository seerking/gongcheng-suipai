import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/photos_dao.dart';
import '../../core/storage/app_storage_service.dart';

/// 清理结果统计。
class StorageCleanupResult {
  const StorageCleanupResult({
    required this.deletedFiles,
    required this.freedBytes,
    required this.skippedUnsynced,
  });

  final int deletedFiles;
  final int freedBytes;
  final int skippedUnsynced;
}

/// 私有存储空间治理服务（遵守红线 6：清理成品缓存绝不误删原图；清理原图仅允许针对已安全同步到系统相册的记录）。
class StorageGovernanceService {
  const StorageGovernanceService({
    required this.storageService,
    required this.photosDao,
  });

  final AppStorageService storageService;
  final PhotosDao photosDao;

  Future<PrivateStorageStats> getStats() =>
      storageService.calculateStorageStats();

  /// 仅清理私有 `watermarked/` 成品缓存，完整保留无水印原图，并同步清空 DB 中的 `watermarkedPath`。
  Future<StorageCleanupResult> cleanupWatermarkedCache({
    Duration? olderThan,
  }) async {
    final cutoff = olderThan != null ? DateTime.now().subtract(olderThan) : null;
    final allPhotos = await photosDao.getAllPhotos();
    var deletedFiles = 0;
    var freedBytes = 0;

    for (final photo in allPhotos) {
      if (photo.watermarkedPath.trim().isEmpty) continue;
      if (cutoff != null && !photo.shootTime.isBefore(cutoff)) continue;

      final file = File(photo.watermarkedPath);
      if (await file.exists()) {
        try {
          final size = await file.length();
          final ok = await storageService.deleteProjectPhotoFileIfWithinProjects(
            photo.watermarkedPath,
          );
          if (ok) {
            deletedFiles += 1;
            freedBytes += size;
          }
        } catch (_) {}
      }
      await photosDao.clearWatermarkedPath(photo.id);
    }

    // 兜底清扫不在数据库里的残留孤儿成品缓存文件
    final orphanCount = await storageService.cleanupWatermarkedCache(
      olderThan: olderThan,
    );
    deletedFiles += orphanCount;

    return StorageCleanupResult(
      deletedFiles: deletedFiles,
      freedBytes: freedBytes,
      skippedUnsynced: 0,
    );
  }

  /// 清理已同步至系统相册的私有副本（含原图与成品缓存）；未同步相册的照片一律跳过保护。
  Future<StorageCleanupResult> cleanupSyncedPrivatePhotos({
    Duration? olderThan,
  }) async {
    final cutoff = olderThan != null ? DateTime.now().subtract(olderThan) : null;
    final allPhotos = await photosDao.getAllPhotos();
    var deletedFiles = 0;
    var freedBytes = 0;
    var skippedUnsynced = 0;

    for (final photo in allPhotos) {
      if (cutoff != null && !photo.shootTime.isBefore(cutoff)) continue;
      if (!photo.syncedToGallery) {
        skippedUnsynced += 1;
        continue;
      }

      for (final path in <String>[photo.watermarkedPath, photo.originalPath]) {
        if (path.trim().isEmpty) continue;
        final file = File(path);
        if (await file.exists()) {
          try {
            final size = await file.length();
            final ok = await storageService
                .deleteProjectPhotoFileIfWithinProjects(path);
            if (ok) {
              deletedFiles += 1;
              freedBytes += size;
            }
          } catch (_) {}
        }
      }
      await photosDao.deletePhotoById(photo.id);
    }

    return StorageCleanupResult(
      deletedFiles: deletedFiles,
      freedBytes: freedBytes,
      skippedUnsynced: skippedUnsynced,
    );
  }
}

final storageGovernanceServiceProvider =
    Provider<StorageGovernanceService>((ref) {
  return StorageGovernanceService(
    storageService: ref.watch(appStorageServiceProvider),
    photosDao: ref.watch(photosDaoProvider),
  );
});
