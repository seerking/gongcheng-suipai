import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/photos_dao.dart';
import '../../core/database/daos/templates_dao.dart';
import '../../core/storage/app_storage_service.dart';
import '../../core/storage/gallery_export_service.dart';
import '../../core/watermark/engine/watermark_composer.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../../core/watermark/presets/preset_templates.dart';

/// 监听全部照片记录（按拍摄时间倒序）。
final allPhotosProvider = StreamProvider<List<Photo>>((ref) {
  return ref.watch(photosDaoProvider).watchAllPhotos();
});

/// 监听指定项目的照片记录（按拍摄时间倒序）。
final photosByProjectProvider =
    StreamProvider.family<List<Photo>, String>((ref, projectId) {
  return ref.watch(photosDaoProvider).watchPhotosByProject(projectId);
});

/// 无损重打水印执行结果。
class RestampPhotoResult {
  const RestampPhotoResult({
    required this.watermarkedPath,
    required this.syncedToGallery,
    required this.elapsedMs,
  });

  final String watermarkedPath;
  final bool syncedToGallery;
  final int elapsedMs;
}

/// 未同步相册批量补推结果。
class RetrySyncResult {
  const RetrySyncResult({
    required this.syncedCount,
    required this.failedCount,
  });

  final int syncedCount;
  final int failedCount;
}

/// 批量无损重打水印执行结果。
class BatchRestampResult {
  const BatchRestampResult({
    required this.succeededCount,
    required this.failedCount,
    required this.syncedToGalleryCount,
  });

  final int succeededCount;
  final int failedCount;
  final int syncedToGalleryCount;
}

/// 照片记录、原图无损重打水印与未同步相册补推服务（严格遵守红线 1、4、6）。
class PhotoRecordService {
  const PhotoRecordService({
    required this.photosDao,
    required this.templatesDao,
    required this.storageService,
    required this.galleryExportService,
    this.composer = const WatermarkComposer(),
  });

  final PhotosDao photosDao;
  final TemplatesDao templatesDao;
  final AppStorageService storageService;
  final GalleryExportService galleryExportService;
  final WatermarkComposer composer;

  /// 安全解析照片固化快照；快照缺失或损坏时回退至数据库表字段。
  WatermarkRenderContext parseMetadata(Photo photo) {
    try {
      if (photo.metadataJson.trim().isNotEmpty) {
        return WatermarkRenderContext.fromSnapshotJson(photo.metadataJson);
      }
    } catch (_) {}
    return WatermarkRenderContext(
      projectName: '工程记录',
      partName: photo.partName,
      remark: photo.remark,
      shootTime: photo.shootTime,
      address: photo.addressText,
      wgs84Lat: photo.wgs84Lat,
      wgs84Lng: photo.wgs84Lng,
      locationSource: photo.locationSource,
    );
  }

  /// 基于无水印原图与固化快照无损重打水印（红线 6：绝不修改或删除 `originalPath`）。
  Future<RestampPhotoResult> restampPhoto({
    required Photo photo,
    required Template template,
    String? projectName,
    String? partName,
    String? remark,
    String? address,
    String? clientUnit,
    String? contractorUnit,
    String? supervisorUnit,
    String? manager,
    bool syncToGallery = true,
    bool groupByProject = false,
    int maxLongSide = 3000,
    int jpegQuality = 92,
  }) async {
    final originalFile = File(photo.originalPath);
    if (!await originalFile.exists()) {
      throw StateError('无水印原图不存在或已被清理，无法重打水印');
    }

    final baseCtx = parseMetadata(photo);
    final updatedCtx = WatermarkRenderContext(
      projectName: (projectName ?? baseCtx.projectName).trim(),
      partName: (partName ?? baseCtx.partName).trim(),
      remark: (remark ?? baseCtx.remark).trim(),
      shootTime: baseCtx.shootTime,
      address: (address ?? baseCtx.address).trim(),
      wgs84Lat: baseCtx.wgs84Lat,
      wgs84Lng: baseCtx.wgs84Lng,
      altitude: baseCtx.altitude,
      heading: baseCtx.heading,
      timeVerified: baseCtx.timeVerified,
      locationSource: baseCtx.locationSource,
      clientUnit: (clientUnit ?? baseCtx.clientUnit).trim(),
      contractorUnit: (contractorUnit ?? baseCtx.contractorUnit).trim(),
      supervisorUnit: (supervisorUnit ?? baseCtx.supervisorUnit).trim(),
      manager: (manager ?? baseCtx.manager).trim(),
      weather: baseCtx.weather,
      logoPath: baseCtx.logoPath,
    );

    final config = _parseTemplateConfigSafe(template.configJson);
    final targetWatermarkedPath = photo.watermarkedPath.trim().isNotEmpty
        ? photo.watermarkedPath
        : await storageService.buildWatermarkedPhotoPath(
            photo.projectId,
            photo.id,
          );

    final composeResult = await composer.composeFromFile(
      sourceImagePath: photo.originalPath,
      outputImagePath: targetWatermarkedPath,
      config: config,
      renderContext: updatedCtx,
      maxLongSide: maxLongSide,
      jpegQuality: jpegQuality,
    );

    final orientation = composeResult.width >= composeResult.height
        ? 'landscape'
        : 'portrait';

    var synced = photo.syncedToGallery;
    if (syncToGallery) {
      try {
        final ok = await galleryExportService.syncWatermarkedPhotoToAlbum(
          watermarkedFilePath: targetWatermarkedPath,
          projectName: updatedCtx.projectName,
          shootTime: updatedCtx.shootTime,
          groupByProject: groupByProject,
          partName: updatedCtx.partName,
        );
        synced = ok;
      } catch (_) {
        synced = false;
      }
    }

    await photosDao.updatePhoto(
      PhotosCompanion(
        id: Value(photo.id),
        partName: Value(updatedCtx.partName),
        remark: Value(updatedCtx.remark),
        addressText: Value(updatedCtx.address),
        templateId: Value(template.id),
        orientation: Value(orientation),
        watermarkedPath: Value(targetWatermarkedPath),
        metadataJson: Value(updatedCtx.toSnapshotJson()),
        syncedToGallery: Value(synced),
      ),
    );

    return RestampPhotoResult(
      watermarkedPath: targetWatermarkedPath,
      syncedToGallery: synced,
      elapsedMs: composeResult.elapsedMs,
    );
  }

  /// 批量从原图无损重打水印：
  /// - 仅覆写非空字段（留空则保留每张照片原有值）；
  /// - 单张失败不中断整批，回调实时进度。
  Future<BatchRestampResult> batchRestampPhotos({
    required List<Photo> photos,
    Template? overrideTemplate,
    String? projectNameOverride,
    String? partNameOverride,
    String? remarkOverride,
    String? addressOverride,
    bool syncToGallery = true,
    bool groupByProject = false,
    int maxLongSide = 3000,
    int jpegQuality = 92,
    void Function(int current, int total)? onProgress,
  }) async {
    if (photos.isEmpty) {
      return const BatchRestampResult(
        succeededCount: 0,
        failedCount: 0,
        syncedToGalleryCount: 0,
      );
    }

    final fallbackTpl = overrideTemplate ??
        await templatesDao.getDefaultTemplate() ??
        (await templatesDao.getAllTemplates()).firstOrNull;

    var succeeded = 0;
    var failed = 0;
    var syncedCount = 0;

    final nextProject = projectNameOverride?.trim();
    final nextPart = partNameOverride?.trim();
    final nextRemark = remarkOverride?.trim();
    final nextAddress = addressOverride?.trim();

    for (var i = 0; i < photos.length; i++) {
      onProgress?.call(i + 1, photos.length);
      final photo = photos[i];
      try {
        final tpl = overrideTemplate ??
            await templatesDao.getTemplateById(photo.templateId) ??
            fallbackTpl;
        if (tpl == null) {
          failed += 1;
          continue;
        }
        final res = await restampPhoto(
          photo: photo,
          template: tpl,
          projectName: (nextProject != null && nextProject.isNotEmpty)
              ? nextProject
              : null,
          partName:
              (nextPart != null && nextPart.isNotEmpty) ? nextPart : null,
          remark: (nextRemark != null && nextRemark.isNotEmpty)
              ? nextRemark
              : null,
          address: (nextAddress != null && nextAddress.isNotEmpty)
              ? nextAddress
              : null,
          syncToGallery: syncToGallery,
          groupByProject: groupByProject,
          maxLongSide: maxLongSide,
          jpegQuality: jpegQuality,
        );
        succeeded += 1;
        if (res.syncedToGallery) {
          syncedCount += 1;
        }
      } catch (_) {
        failed += 1;
      }
    }

    return BatchRestampResult(
      succeededCount: succeeded,
      failedCount: failed,
      syncedToGalleryCount: syncedCount,
    );
  }

  /// 补同步单张照片到系统相册（若成品缓存被清但原图健在，自动从原图重建后同步）。
  Future<bool> retrySyncSinglePhoto(
    Photo photo, {
    bool groupByProject = false,
    int maxLongSide = 3000,
    int jpegQuality = 92,
  }) async {
    try {
      final meta = parseMetadata(photo);
      var wmPath = photo.watermarkedPath;
      final wmExists = wmPath.trim().isNotEmpty && await File(wmPath).exists();

      if (!wmExists) {
        if (!await File(photo.originalPath).exists()) {
          return false;
        }
        final tpl = await templatesDao.getTemplateById(photo.templateId) ??
            await templatesDao.getDefaultTemplate();
        final config = _parseTemplateConfigSafe(
          tpl?.configJson ?? PresetTemplates.all.first.configJson,
        );
        wmPath = await storageService.buildWatermarkedPhotoPath(
          photo.projectId,
          photo.id,
        );
        await composer.composeFromFile(
          sourceImagePath: photo.originalPath,
          outputImagePath: wmPath,
          config: config,
          renderContext: meta,
          maxLongSide: maxLongSide,
          jpegQuality: jpegQuality,
        );
        await photosDao.updatePhoto(
          PhotosCompanion(
            id: Value(photo.id),
            watermarkedPath: Value(wmPath),
          ),
        );
      }

      final ok = await galleryExportService.syncWatermarkedPhotoToAlbum(
        watermarkedFilePath: wmPath,
        projectName: meta.projectName,
        shootTime: meta.shootTime,
        groupByProject: groupByProject,
        partName: meta.partName,
      );
      if (ok) {
        await photosDao.updatePhoto(
          PhotosCompanion(
            id: Value(photo.id),
            syncedToGallery: const Value(true),
          ),
        );
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// 一键补同步所有 `syncedToGallery == false` 的照片到系统相册；
  /// 若成品缓存曾被清理但无水印原图健在，自动从原图重建成品后再同步。
  Future<RetrySyncResult> retrySyncUnsyncedPhotos({
    String? projectId,
    bool groupByProject = false,
    int maxLongSide = 3000,
    int jpegQuality = 92,
  }) async {
    final all = projectId != null
        ? await photosDao.getPhotosByProject(projectId)
        : await photosDao.getAllPhotos();
    final unsynced = all.where((p) => !p.syncedToGallery).toList();
    if (unsynced.isEmpty) {
      return const RetrySyncResult(syncedCount: 0, failedCount: 0);
    }

    var syncedCount = 0;
    var failedCount = 0;

    for (final photo in unsynced) {
      final ok = await retrySyncSinglePhoto(
        photo,
        groupByProject: groupByProject,
        maxLongSide: maxLongSide,
        jpegQuality: jpegQuality,
      );
      if (ok) {
        syncedCount += 1;
      } else {
        failedCount += 1;
      }
    }

    return RetrySyncResult(
      syncedCount: syncedCount,
      failedCount: failedCount,
    );
  }

  /// 删除应用内拍摄记录；默认仅删除成品缓存并保留原图（除非显式勾选删除原图）。
  /// 绝不删除已同步至系统相册的照片。
  Future<void> deletePhotoRecord(
    Photo photo, {
    bool deleteOriginalFile = false,
  }) async {
    if (photo.watermarkedPath.trim().isNotEmpty) {
      await storageService
          .deleteProjectPhotoFileIfWithinProjects(photo.watermarkedPath);
    }
    if (deleteOriginalFile && photo.originalPath.trim().isNotEmpty) {
      await storageService
          .deleteProjectPhotoFileIfWithinProjects(photo.originalPath);
    }
    await photosDao.deletePhotoById(photo.id);
  }

  WatermarkTemplateConfig _parseTemplateConfigSafe(String configJson) {
    try {
      return WatermarkTemplateConfig.fromJsonString(configJson);
    } catch (_) {
      return WatermarkTemplateConfig.fromJsonString(
        PresetTemplates.all.first.configJson,
      );
    }
  }
}

final photoRecordServiceProvider = Provider<PhotoRecordService>((ref) {
  return PhotoRecordService(
    photosDao: ref.watch(photosDaoProvider),
    templatesDao: ref.watch(templatesDaoProvider),
    storageService: ref.watch(appStorageServiceProvider),
    galleryExportService: ref.watch(galleryExportServiceProvider),
  );
});
