import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../../core/camera/exif_helper.dart';
import '../../core/database/app_database.dart';
import '../../core/database/daos/photos_dao.dart';
import '../../core/database/daos/quick_parts_dao.dart';
import '../../core/location/geocoding_service.dart';
import '../../core/location/location_service.dart';
import '../../core/storage/app_storage_service.dart';
import '../../core/storage/gallery_export_service.dart';
import '../../core/watermark/engine/watermark_composer.dart';
import '../../core/watermark/models/watermark_models.dart';

/// 单张拍照或补打水印流水线结果。
class CapturePipelineResult {
  const CapturePipelineResult({
    required this.photoId,
    required this.originalPath,
    required this.watermarkedPath,
    required this.elapsedMs,
    required this.syncedToGallery,
  });

  final String photoId;
  final String originalPath;
  final String watermarkedPath;
  final int elapsedMs;
  final bool syncedToGallery;
}

/// 相册单张补打失败记录。
class GalleryImportFailure {
  const GalleryImportFailure({
    required this.fileName,
    required this.error,
  });

  final String fileName;
  final String error;
}

/// 相册批量补打聚合结果（避免单张损坏导致整批异常冒泡并引发重复导入）。
class GalleryBatchImportResult {
  const GalleryBatchImportResult({
    required this.successes,
    required this.failures,
  });

  final List<CapturePipelineResult> successes;
  final List<GalleryImportFailure> failures;

  int get successCount => successes.length;
  int get failureCount => failures.length;
  List<String> get watermarkedPaths =>
      successes.map((e) => e.watermarkedPath).toList();
}

/// 拍照与相册补打统一异步流水线（严格遵守红线 1、4、5、6）：
/// 原图独立落盘 → 固化 `metadataJson` 快照 → `WatermarkComposer` 离屏合成 → 入库 → 同步系统相册。
class PhotoCapturePipeline {
  PhotoCapturePipeline({
    required this.storageService,
    required this.galleryExportService,
    required this.photosDao,
    required this.quickPartsDao,
    required this.geocodingService,
    this.composer = const WatermarkComposer(),
  });

  static const Uuid _uuid = Uuid();

  final AppStorageService storageService;
  final GalleryExportService galleryExportService;
  final PhotosDao photosDao;
  final QuickPartsDao quickPartsDao;
  final GeocodingService geocodingService;
  final WatermarkComposer composer;

  /// 处理单张相机拍照或相册导入图片。
  Future<CapturePipelineResult> processPhoto({
    required String sourceFilePath,
    required Project project,
    required Template template,
    required String partName,
    required String remark,
    required LocationResult location,
    bool isImported = false,
    DateTime? overrideShootTime,
    bool syncToGallery = true,
    double? targetAspectRatio,
    int desiredLandscapeQuarterTurns = 0,
    String weather = '',
    int maxLongSide = 2400,
    int jpegQuality = 92,
  }) async {
    final photoId = _uuid.v4();
    final shootTime = overrideShootTime ?? DateTime.now();

    // 1. 原图独立落盘（红线 6：绝不与成品图混用，后续任何删除成品操作不得误删原图）。
    final originalPath =
        await storageService.buildOriginalPhotoPath(project.id, photoId);
    final watermarkedPath =
        await storageService.buildWatermarkedPhotoPath(project.id, photoId);

    await File(sourceFilePath).copy(originalPath);

    // 2. 构造并固化拍摄瞬间全量业务快照（红线 6）。
    final renderContext = WatermarkRenderContext(
      projectName: project.name,
      partName: partName.trim(),
      remark: remark.trim(),
      shootTime: shootTime,
      address: location.addressText,
      wgs84Lat: location.wgs84Lat,
      wgs84Lng: location.wgs84Lng,
      locationSource: location.locationSource,
      clientUnit: project.clientUnit,
      contractorUnit: project.contractorUnit,
      supervisorUnit: project.supervisorUnit,
      manager: project.manager,
      weather: weather.trim(),
      logoPath: project.logoPath,
    );

    // 3. 调用纯 dart:ui PictureRecorder 离屏合成成品图（红线 1、4）。
    final templateConfig =
        WatermarkTemplateConfig.fromJsonString(template.configJson);
    final composeResult = await composer.composeFromFile(
      sourceImagePath: originalPath,
      outputImagePath: watermarkedPath,
      config: templateConfig,
      renderContext: renderContext,
      maxLongSide: maxLongSide,
      jpegQuality: jpegQuality,
      targetAspectRatio: targetAspectRatio,
      desiredLandscapeQuarterTurns: desiredLandscapeQuarterTurns,
    );

    final orientation =
        composeResult.width > composeResult.height ? 'landscape' : 'portrait';

    // 4. 并行执行：写入 Photos 表、更新 QuickParts 使用频次、同步成品图至系统相册。
    var synced = false;
    try {
      await Future.wait([
        photosDao.insertPhoto(
          PhotosCompanion.insert(
            id: photoId,
            projectId: project.id,
            partName: Value(partName.trim()),
            remark: Value(remark.trim()),
            shootTime: shootTime,
            wgs84Lat: Value(location.wgs84Lat),
            wgs84Lng: Value(location.wgs84Lng),
            addressText: Value(location.addressText),
            locationSource: Value(location.locationSource),
            orientation: Value(orientation),
            originalPath: originalPath,
            watermarkedPath: Value(watermarkedPath),
            templateId: template.id,
            metadataJson: renderContext.toSnapshotJson(),
            isImported: Value(isImported),
          ),
        ),
        if (partName.trim().isNotEmpty)
          quickPartsDao
              .recordUsage(
                id: _uuid.v4(),
                projectId: project.id,
                partName: partName.trim(),
              )
              .catchError((_) {}),
        if (syncToGallery)
          galleryExportService
              .syncWatermarkedPhotoToAlbum(
                watermarkedFilePath: watermarkedPath,
                projectName: project.name,
              )
              .then((value) {
            synced = value;
          }),
      ]);
    } catch (_) {
      for (final path in [originalPath, watermarkedPath]) {
        try {
          final f = File(path);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
      rethrow;
    }

    // 清理相机临时缓存文件（相册导入文件不删除）。
    if (!isImported && sourceFilePath != originalPath) {
      try {
        final tmpFile = File(sourceFilePath);
        if (await tmpFile.exists()) {
          await tmpFile.delete();
        }
      } catch (_) {}
    }

    return CapturePipelineResult(
      photoId: photoId,
      originalPath: originalPath,
      watermarkedPath: watermarkedPath,
      elapsedMs: composeResult.elapsedMs,
      syncedToGallery: synced,
    );
  }

  /// 相册多选/单选导入补打水印：自动读取原图 EXIF 拍摄时间与 GPS 坐标后走统一合成管线。
  Future<GalleryBatchImportResult> importAndStampFromGallery({
    required List<XFile> pickedFiles,
    required Project project,
    required Template template,
    required String partName,
    required String remark,
    bool syncToGallery = true,
    AddressDetailLevel addressDetailLevel = AddressDetailLevel.standard,
    int maxLongSide = 2400,
    int jpegQuality = 92,
    void Function(int current, int total)? onProgress,
  }) async {
    final successes = <CapturePipelineResult>[];
    final failures = <GalleryImportFailure>[];

    for (var i = 0; i < pickedFiles.length; i++) {
      onProgress?.call(i + 1, pickedFiles.length);
      final file = pickedFiles[i];
      try {
        final bytes = await File(file.path).readAsBytes();
        final exif = await ExifHelper.parseFromBytes(bytes);

        LocationResult location;
        if (exif.wgs84Lat != null && exif.wgs84Lng != null) {
          final structured = await geocodingService.reverseGeocodeStructured(
            wgs84Lat: exif.wgs84Lat!,
            wgs84Lng: exif.wgs84Lng!,
            timeout: const Duration(seconds: 2),
          );
          final trimmedAddr = structured != null
              ? AddressFormatter.format(structured, addressDetailLevel).trim()
              : '';
          if (trimmedAddr.isNotEmpty) {
            location = LocationResult(
              wgs84Lat: exif.wgs84Lat,
              wgs84Lng: exif.wgs84Lng,
              addressText: trimmedAddr,
              structuredAddress: structured,
              locationSource: LocationSourceType.liveGps,
            );
          } else if (project.address.trim().isNotEmpty) {
            location = LocationResult(
              wgs84Lat: exif.wgs84Lat,
              wgs84Lng: exif.wgs84Lng,
              addressText: project.address.trim(),
              locationSource: LocationSourceType.projectPreset,
            );
          } else {
            location = LocationResult(
              wgs84Lat: exif.wgs84Lat,
              wgs84Lng: exif.wgs84Lng,
              addressText: '来自原图 EXIF 坐标',
              locationSource: LocationSourceType.liveGps,
            );
          }
        } else if (project.address.trim().isNotEmpty) {
          location = LocationResult(
            addressText: project.address.trim(),
            locationSource: LocationSourceType.projectPreset,
          );
        } else {
          location = const LocationResult(
            addressText: '定位失败',
            locationSource: LocationSourceType.failed,
          );
        }

        // 校验图片可解码（提前发现损坏文件）
        ui.ImmutableBuffer? buf;
        ui.ImageDescriptor? desc;
        try {
          buf = await ui.ImmutableBuffer.fromUint8List(bytes);
          desc = await ui.ImageDescriptor.encoded(buf);
        } finally {
          desc?.dispose();
          buf?.dispose();
        }

        final res = await processPhoto(
          sourceFilePath: file.path,
          project: project,
          template: template,
          partName: partName,
          remark: remark,
          location: location,
          isImported: true,
          overrideShootTime: exif.shootTime ?? DateTime.now(),
          syncToGallery: syncToGallery,
          maxLongSide: maxLongSide,
          jpegQuality: jpegQuality,
        );
        successes.add(res);
      } catch (e) {
        final name = file.name.isNotEmpty
            ? file.name
            : file.path.split(Platform.pathSeparator).last;
        failures.add(GalleryImportFailure(fileName: name, error: '$e'));
      }
    }

    return GalleryBatchImportResult(
      successes: successes,
      failures: failures,
    );
  }
}

final photoCapturePipelineProvider = Provider<PhotoCapturePipeline>((ref) {
  return PhotoCapturePipeline(
    storageService: ref.watch(appStorageServiceProvider),
    galleryExportService: ref.watch(galleryExportServiceProvider),
    photosDao: ref.watch(photosDaoProvider),
    quickPartsDao: ref.watch(quickPartsDaoProvider),
    geocodingService: ref.watch(geocodingServiceProvider),
  );
});
