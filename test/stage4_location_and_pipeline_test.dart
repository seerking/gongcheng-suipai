import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:gongcheng_suipai/core/database/app_database.dart';
import 'package:gongcheng_suipai/core/location/coordinate_converter.dart';
import 'package:gongcheng_suipai/core/location/geocoding_service.dart';
import 'package:gongcheng_suipai/core/location/location_service.dart';
import 'package:gongcheng_suipai/core/storage/app_storage_service.dart';
import 'package:gongcheng_suipai/core/storage/gallery_export_service.dart';
import 'package:gongcheng_suipai/core/watermark/engine/watermark_composer.dart';
import 'package:gongcheng_suipai/core/watermark/models/watermark_models.dart';
import 'package:gongcheng_suipai/features/camera/photo_capture_pipeline.dart';
import 'package:gongcheng_suipai/features/project/project_service.dart';
import 'package:path/path.dart' as p;

class _FakeGeocodingService implements GeocodingService {
  _FakeGeocodingService(this.address);
  final String? address;

  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 3),
  }) async {
    return address;
  }
}

Position _makePosition(double lat, double lng) {
  return Position(
    longitude: lng,
    latitude: lat,
    timestamp: DateTime(2026, 11, 28, 12, 0, 0),
    accuracy: 5.0,
    altitude: 0.0,
    altitudeAccuracy: 0.0,
    heading: 0.0,
    headingAccuracy: 0.0,
    speed: 0.0,
    speedAccuracy: 0.0,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Stage 4 CoordinateConverter Tests', () {
    test('WGS-84 to GCJ-02 shifts inside China and round-trips accurately', () {
      const wgsLat = 39.908722;
      const wgsLng = 116.397499;
      final gcj = CoordinateConverter.wgs84ToGcj02(wgsLat, wgsLng);
      expect(gcj.latitude, isNot(closeTo(wgsLat, 1e-5)));
      expect(gcj.longitude, isNot(closeTo(wgsLng, 1e-5)));

      final back = CoordinateConverter.gcj02ToWgs84(gcj.latitude, gcj.longitude);
      expect((back.latitude - wgsLat).abs(), lessThan(1e-4));
      expect((back.longitude - wgsLng).abs(), lessThan(1e-4));
    });

    test('Coordinates outside China remain unchanged', () {
      const sfLat = 37.7749;
      const sfLng = -122.4194;
      final out = CoordinateConverter.wgs84ToGcj02(sfLat, sfLng);
      expect(out.latitude, sfLat);
      expect(out.longitude, sfLng);
    });
  });

  group('Stage 4 LocationService 4-Level Fallback Tests', () {
    test('Falls back live_gps -> cached_gps (<=5m) -> project_preset -> failed',
        () async {
      var now = DateTime(2026, 11, 28, 12, 0, 0);
      var shouldFailLive = false;

      final service = LocationService(
        geocodingService: _FakeGeocodingService('北京市朝阳区建国路88号'),
        clock: () => now,
        livePositionFetcher: () async {
          if (shouldFailLive) return null;
          return _makePosition(39.908722, 116.468214);
        },
      );

      // 1. 实时定位成功
      final r1 = await service.resolveLocation(projectPresetAddress: '项目预设地址');
      expect(r1.locationSource, LocationSourceType.liveGps);
      expect(r1.addressText, '北京市朝阳区建国路88号');
      expect(r1.wgs84Lat, 39.908722);

      // 2. 3 分钟后实时定位失败 -> 降级为 cached_gps
      shouldFailLive = true;
      now = now.add(const Duration(minutes: 3));
      final r2 = await service.resolveLocation(projectPresetAddress: '项目预设地址');
      expect(r2.locationSource, LocationSourceType.cachedGps);
      expect(r2.addressText, '北京市朝阳区建国路88号');

      // 3. 再过 4 分钟（缓存已超过 5 分钟）-> 降级为 project_preset
      now = now.add(const Duration(minutes: 4));
      final r3 = await service.resolveLocation(projectPresetAddress: '项目预设地址');
      expect(r3.locationSource, LocationSourceType.projectPreset);
      expect(r3.addressText, '项目预设地址');

      // 4. 无预设地址 -> 降级为 failed
      final r4 = await service.resolveLocation(projectPresetAddress: '');
      expect(r4.locationSource, LocationSourceType.failed);
      expect(r4.addressText, '定位失败');
    });
  });

  group('Stage 4 PhotoCapturePipeline Tests', () {
    test('Separates original & watermarked files, freezes snapshot, bumps QuickParts',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('stage4_pipe_test_');
      final db = AppDatabase(NativeDatabase.memory());
      try {
        final storage = AppStorageService(
          baseDirectoryProvider: () async => tempDir,
        );
        await storage.ensureInitialized();

        final projectService = ProjectService(
          projectsDao: db.projectsDao,
          storageService: storage,
        );
        final projectId = await projectService.createProject(
          name: '阶段4拍照流水线工程',
          address: '测试工地预设地址',
          contractorUnit: '测试施工总包',
        );
        final project = (await db.projectsDao.getProjectById(projectId))!;
        final template = (await db.templatesDao.getDefaultTemplate())!;

        const composer = WatermarkComposer();
        final srcBytes = await composer.generateTestPhotoBytes(
          width: 800,
          height: 600,
          title: 'Capture Test',
        );
        final tempCaptureFile = File(p.join(tempDir.path, 'temp_cam.png'));
        await tempCaptureFile.writeAsBytes(srcBytes);

        final pipeline = PhotoCapturePipeline(
          storageService: storage,
          galleryExportService: const GalleryExportService(),
          photosDao: db.photosDao,
          quickPartsDao: db.quickPartsDao,
          geocodingService: _FakeGeocodingService(null),
          composer: composer,
        );

        final result = await pipeline.processPhoto(
          sourceFilePath: tempCaptureFile.path,
          project: project,
          template: template,
          partName: '3#楼主体二层柱钢筋',
          remark: '现场验收通过',
          location: const LocationResult(
            addressText: '测试工地预设地址',
            locationSource: LocationSourceType.projectPreset,
          ),
          syncToGallery: false,
        );

        expect(await File(result.originalPath).exists(), isTrue);
        expect(await File(result.watermarkedPath).exists(), isTrue);
        expect(result.originalPath, isNot(result.watermarkedPath));

        final savedPhoto = await db.photosDao.getPhotoById(result.photoId);
        expect(savedPhoto, isNotNull);
        expect(savedPhoto!.orientation, 'landscape');
        final snapshot =
            WatermarkRenderContext.fromSnapshotJson(savedPhoto.metadataJson);
        expect(snapshot.projectName, '阶段4拍照流水线工程');
        expect(snapshot.partName, '3#楼主体二层柱钢筋');

        final parts = await db.quickPartsDao.getByProject(projectId);
        expect(parts.length, 1);
        expect(parts.first.partName, '3#楼主体二层柱钢筋');
      } finally {
        await db.close();
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });
}
