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

class _FakeGeocodingService extends GeocodingService {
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

  group('AddressFormatter & AddressDetailLevel Tests', () {
    test('Formats structured Chinese addresses accurately across all 3 levels', () {
      const nanjing = GeocodedAddress(
        adminArea: '江苏省',
        locality: '南京市',
        subLocality: '江宁区',
        thoroughfare: '天印大道',
        subThoroughfare: '1288号',
        featureName: '宏运大厦',
        addressLine: '中国江苏省南京市江宁区东山街道天印大道1288号靠近宏运大厦南门约50米',
      );
      expect(
        AddressFormatter.format(nanjing, AddressDetailLevel.minimal),
        '南京市江宁区',
      );
      expect(
        AddressFormatter.format(nanjing, AddressDetailLevel.standard),
        '南京市江宁区天印大道',
      );
      expect(
        AddressFormatter.format(nanjing, AddressDetailLevel.detailed),
        '江苏省南京市江宁区东山街道天印大道1288号靠近宏运大厦南门约50米',
      );

      // 直辖市（adminArea 与 locality 相同）不重复拼接
      const beijing = GeocodedAddress(
        adminArea: '北京市',
        locality: '北京市',
        subLocality: '朝阳区',
        thoroughfare: '建国路',
        addressLine: '中国北京市北京市朝阳区建国门外街道建国路88号SOHO现代城附近',
      );
      expect(
        AddressFormatter.format(beijing, AddressDetailLevel.minimal),
        '北京市朝阳区',
      );
      expect(
        AddressFormatter.format(beijing, AddressDetailLevel.standard),
        '北京市朝阳区建国路',
      );
      expect(
        AddressFormatter.format(beijing, AddressDetailLevel.detailed),
        '北京市朝阳区建国门外街道建国路88号SOHO现代城附近',
      );
    });

    test('Formats raw verbose address lines cleanly for urban, county, and rural sites',
        () {
      const xian = '中国陕西省西安市雁塔区丈八沟街道科技二路68号西安软件园附近约30米(南门)';
      expect(
        AddressFormatter.formatRawAddress(xian, AddressDetailLevel.minimal),
        '西安市雁塔区',
      );
      expect(
        AddressFormatter.formatRawAddress(xian, AddressDetailLevel.standard),
        '西安市雁塔区科技二路',
      );

      // 单字县名与农村工地（无路名）
      const rural = '中国河北省保定市易县南张镇沙河营村靠近村委会约100米';
      expect(
        AddressFormatter.formatRawAddress(rural, AddressDetailLevel.minimal),
        '保定市易县',
      );
      expect(
        AddressFormatter.formatRawAddress(rural, AddressDetailLevel.standard),
        '保定市易县南张镇沙河营村',
      );

      // 仅有街道无路名
      const subdistrictOnly = '中国广东省深圳市南山区粤海街道附近约80米';
      expect(
        AddressFormatter.formatRawAddress(
          subdistrictOnly,
          AddressDetailLevel.standard,
        ),
        '深圳市南山区粤海街道',
      );
    });

    test('LocationService respects addressDetailLevel and re-formats cached structured address',
        () async {
      var now = DateTime(2026, 11, 28, 12, 0, 0);
      var failLive = false;
      final service = LocationService(
        geocodingService: _FakeGeocodingService(
          '中国江苏省南京市江宁区东山街道天印大道1288号靠近宏运大厦约50米',
        ),
        clock: () => now,
        livePositionFetcher: () async =>
            failLive ? null : _makePosition(31.95, 118.84),
      );

      final rStandard = await service.resolveLocation(
        addressDetailLevel: AddressDetailLevel.standard,
      );
      expect(rStandard.addressText, '南京市江宁区天印大道');
      expect(rStandard.structuredAddress, isNotNull);

      // 缓存命中时切到极简档位可直接重排，无需重新定位
      failLive = true;
      now = now.add(const Duration(minutes: 1));
      final rMinimal = await service.resolveLocation(
        addressDetailLevel: AddressDetailLevel.minimal,
      );
      expect(rMinimal.locationSource, LocationSourceType.cachedGps);
      expect(rMinimal.addressText, '南京市江宁区');
    });

    test('isBetterPosition prefers finer accuracy and coarse cache expires in 30s',
        () async {
      final gpsFix = Position(
        longitude: 118.84,
        latitude: 31.95,
        timestamp: DateTime(2026, 11, 28, 12, 0, 0),
        accuracy: 8.0,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
      final cellFix = Position(
        longitude: 118.845,
        latitude: 31.955,
        timestamp: DateTime(2026, 11, 28, 12, 0, 5),
        accuracy: 250.0,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );
      expect(LocationService.isBetterPosition(gpsFix, cellFix), isTrue);
      expect(LocationService.isBetterPosition(cellFix, gpsFix), isFalse);

      // 粗略定位（250m > 80m）缓存 30 秒后即过期，不再继续漂移 5 分钟
      var now = DateTime(2026, 11, 28, 12, 0, 0);
      var failLive = false;
      final service = LocationService(
        geocodingService: _FakeGeocodingService('南京市江宁区天印大道'),
        clock: () => now,
        livePositionFetcher: () async => failLive ? null : cellFix,
      );

      final r1 = await service.resolveLocation(projectPresetAddress: '工地预设地址');
      expect(r1.locationSource, LocationSourceType.liveGps);

      failLive = true;
      now = now.add(const Duration(seconds: 45));
      final r2 = await service.resolveLocation(projectPresetAddress: '工地预设地址');
      expect(r2.locationSource, LocationSourceType.projectPreset);
    });
  });
}
