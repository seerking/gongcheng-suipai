import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../core/database/app_database.dart';
import '../../core/database/daos/photos_dao.dart';
import '../../core/storage/app_storage_service.dart';
import '../../core/storage/gallery_export_service.dart';
import '../../core/watermark/engine/watermark_composer.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../../shared/formatters.dart';

/// 监听全部照片记录（按拍摄时间降序）。
final allPhotosProvider = StreamProvider<List<Photo>>((ref) {
  return ref.watch(photosDaoProvider).watchAllPhotos();
});

/// 批量导出结果摘要。
class BatchExportResult {
  const BatchExportResult({
    required this.exportDirectoryPath,
    required this.exportedFiles,
    required this.syncedToGalleryCount,
  });

  final String exportDirectoryPath;
  final List<File> exportedFiles;
  final int syncedToGalleryCount;
}

/// 照片归档、原图快照重合成与批量导出服务（严格遵守红线 1、4、6）。
class PhotoArchiveService {
  PhotoArchiveService({
    required this.photosDao,
    required this.storageService,
    required this.galleryExportService,
    this.composer = const WatermarkComposer(),
  });

  final PhotosDao photosDao;
  final AppStorageService storageService;
  final GalleryExportService galleryExportService;
  final WatermarkComposer composer;

  /// 独立删除带水印成品图（绝不删除无水印原图 originalPath，严格遵守红线 6）。
  Future<void> deleteWatermarkedOnly(Photo photo) async {
    if (photo.watermarkedPath.trim().isNotEmpty &&
        photo.watermarkedPath != photo.originalPath) {
      final wmFile = File(photo.watermarkedPath);
      if (await wmFile.exists()) {
        await wmFile.delete();
      }
    }
    await photosDao.clearWatermarkedPath(photo.id);
  }

  /// 基于无水印原图 + `metadataJson` 历史快照重新合成水印（红线 6 防失真）：
  /// - 即使项目后来改名，依然优先使用照片拍摄瞬间固化的快照项目名、参建单位、经纬度与时间。
  /// - 允许切换模板、微调施工部位与现场备注。
  Future<WatermarkComposeResult> recomposeFromSnapshot({
    required Photo photo,
    required Template template,
    String? updatedPartName,
    String? updatedRemark,
    bool syncToGallery = true,
  }) async {
    final originalFile = File(photo.originalPath);
    if (!await originalFile.exists()) {
      throw FileSystemException('无水印原图不存在，无法重新生成水印', photo.originalPath);
    }

    // 1. 优先读取历史 metadataJson 快照，确保历史项目名/单位不失真
    final baseSnapshot =
        WatermarkRenderContext.fromSnapshotJson(photo.metadataJson);

    final nextPart = (updatedPartName ?? baseSnapshot.partName).trim();
    final nextRemark = (updatedRemark ?? baseSnapshot.remark).trim();

    final nextContext = WatermarkRenderContext(
      projectName: baseSnapshot.projectName,
      partName: nextPart,
      remark: nextRemark,
      shootTime: baseSnapshot.shootTime,
      address: baseSnapshot.address,
      wgs84Lat: baseSnapshot.wgs84Lat,
      wgs84Lng: baseSnapshot.wgs84Lng,
      locationSource: baseSnapshot.locationSource,
      clientUnit: baseSnapshot.clientUnit,
      contractorUnit: baseSnapshot.contractorUnit,
      supervisorUnit: baseSnapshot.supervisorUnit,
      manager: baseSnapshot.manager,
      logoPath: baseSnapshot.logoPath,
    );

    final outputPath = photo.watermarkedPath.trim().isNotEmpty
        ? photo.watermarkedPath
        : await storageService.buildWatermarkedPhotoPath(
            photo.projectId,
            photo.id,
          );

    final templateConfig =
        WatermarkTemplateConfig.fromJsonString(template.configJson);

    final result = await composer.composeFromFile(
      sourceImagePath: photo.originalPath,
      outputImagePath: outputPath,
      config: templateConfig,
      renderContext: nextContext,
    );

    await photosDao.updatePhoto(
      PhotosCompanion(
        id: Value(photo.id),
        partName: Value(nextPart),
        remark: Value(nextRemark),
        watermarkedPath: Value(outputPath),
        templateId: Value(template.id),
        metadataJson: Value(nextContext.toSnapshotJson()),
      ),
    );

    if (syncToGallery) {
      await galleryExportService.syncWatermarkedPhotoToAlbum(
        watermarkedFilePath: outputPath,
        projectName: nextContext.projectName,
      );
    }

    return result;
  }

  /// 按规范生成导出文件名：默认 `yyyyMMdd_HHmmss_项目名_施工部位_序号.jpg`（非法字符自动替换为下划线）。
  static String buildExportFileName({
    required Photo photo,
    required String fallbackProjectName,
    required int sequenceNumber,
    String pattern = '{date}_{project}_{part}_{seq}',
  }) {
    String snapshotProject = fallbackProjectName;
    try {
      final snap = WatermarkRenderContext.fromSnapshotJson(photo.metadataJson);
      if (snap.projectName.trim().isNotEmpty) {
        snapshotProject = snap.projectName.trim();
      }
    } catch (_) {}

    final dateStr = DateFormat('yyyyMMdd_HHmmss').format(photo.shootTime);
    final safeProject = SharedFormatters.sanitizeFileName(
      snapshotProject.isEmpty ? '未命名工程' : snapshotProject,
    );
    final safePart = SharedFormatters.sanitizeFileName(
      photo.partName.trim().isEmpty ? '未填部位' : photo.partName.trim(),
    );
    final seqStr = sequenceNumber.toString().padLeft(3, '0');

    final rawName = pattern
        .replaceAll('{date}', dateStr)
        .replaceAll('{project}', safeProject)
        .replaceAll('{part}', safePart)
        .replaceAll('{seq}', seqStr);

    final cleaned = SharedFormatters.sanitizeFileName(rawName);
    return '${cleaned.isEmpty ? "${dateStr}_$seqStr" : cleaned}.jpg';
  }

  /// 批量导出照片：按规范重命名并输出到导出目录，可选同步至系统相册或拉起分享。
  Future<BatchExportResult> batchExportPhotos({
    required List<Photo> photos,
    required Map<String, String> projectNameById,
    String namingPattern = '{date}_{project}_{part}_{seq}',
    bool syncToGallery = true,
    bool shareFiles = false,
  }) async {
    final backupDir = await storageService.getBackupDirectory();
    final batchStamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final exportDir = Directory(p.join(backupDir.path, 'Export_$batchStamp'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }

    final exportedFiles = <File>[];
    var syncedCount = 0;

    for (var i = 0; i < photos.length; i++) {
      final photo = photos[i];
      final preferredPath = photo.watermarkedPath.trim().isNotEmpty
          ? photo.watermarkedPath
          : photo.originalPath;
      final sourceFile = File(preferredPath);
      if (!await sourceFile.exists()) continue;

      final projName = projectNameById[photo.projectId] ?? '';
      final fileName = buildExportFileName(
        photo: photo,
        fallbackProjectName: projName,
        sequenceNumber: i + 1,
        pattern: namingPattern,
      );
      final targetFile = File(p.join(exportDir.path, fileName));
      await sourceFile.copy(targetFile.path);
      exportedFiles.add(targetFile);

      if (syncToGallery) {
        final ok = await galleryExportService.syncWatermarkedPhotoToAlbum(
          watermarkedFilePath: targetFile.path,
          projectName: projName.isEmpty ? '批量导出' : projName,
        );
        if (ok) syncedCount++;
      }
    }

    if (shareFiles && exportedFiles.isNotEmpty) {
      await SharePlus.instance.share(
        ShareParams(
          files: exportedFiles.map((f) => XFile(f.path)).toList(growable: false),
          text: '工程随拍批量导出照片（共 ${exportedFiles.length} 张）',
        ),
      );
    }

    return BatchExportResult(
      exportDirectoryPath: exportDir.path,
      exportedFiles: exportedFiles,
      syncedToGalleryCount: syncedCount,
    );
  }
}

final photoArchiveServiceProvider = Provider<PhotoArchiveService>((ref) {
  return PhotoArchiveService(
    photosDao: ref.watch(photosDaoProvider),
    storageService: ref.watch(appStorageServiceProvider),
    galleryExportService: ref.watch(galleryExportServiceProvider),
  );
});
