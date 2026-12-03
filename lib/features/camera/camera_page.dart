import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/camera/camera_controller_manager.dart';
import '../../core/database/app_database.dart';
import '../../core/location/geocoding_service.dart';
import '../../core/location/location_service.dart';
import '../../core/location/weather_service.dart';
import '../../core/watermark/engine/watermark_preview_widget.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../../core/watermark/presets/preset_templates.dart';
import '../project/project_service.dart';
import '../project/watermark_info_page.dart';
import '../settings/app_settings_service.dart';
import '../settings/settings_page.dart';
import 'photo_capture_pipeline.dart';

final _allTemplatesStreamProvider = StreamProvider<List<Template>>((ref) {
  return ref.watch(templatesDaoProvider).watchAllTemplates();
});

/// 工程随拍高清相机主页：
/// - 集成 CameraX，支持 4:3 / 原比例切换、横握自动旋转水印（锁屏方向开启时亦生效）、
///   前后摄切换、闪光灯、触摸对焦、双指变焦与前后台生命周期安全重建。
/// - 实时叠加 `WatermarkPreviewWidget`（与离屏合成器共用 `WatermarkCanvasDrawer`）。
/// - 悬浮「施工部位 / 备注快捷条」集成项目高频 `QuickParts` 一键点选。
/// - 快门防连点异步锁 + 相册多选补打水印（自动读取 EXIF 时间与经纬度）。
class CameraPage extends ConsumerStatefulWidget {
  const CameraPage({super.key});

  @override
  ConsumerState<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends ConsumerState<CameraPage>
    with WidgetsBindingObserver {
  static const EventChannel _orientationChannel =
      EventChannel('com.seerking.gongcheng_suipai/device_orientation');

  final CameraControllerManager _cameraManager = CameraControllerManager();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _partController = TextEditingController();
  final TextEditingController _remarkController = TextEditingController();

  bool _cameraInitializing = true;
  String? _cameraError;
  bool _capturing = false;
  bool _importing = false;
  bool _quickBarExpanded = false;
  bool _shutterFlashing = false;
  Timer? _shutterFlashTimer;

  /// 非阻塞串行后台保存队列：快门完成即解锁，允许用户像原生相机一样连拍，
  /// 原图落盘、水印合成、入库与相册同步在后台依次串行完成，避免内存尖峰。
  Future<void> _saveQueue = Future<void>.value();
  int _pendingSaveCount = 0;
  List<String> _lastWatermarkedPaths = const [];

  /// 默认工程创建的单飞 Future，避免无项目时同时触发两次创建。
  Future<Project>? _ensuringProject;

  /// 默认开启 4:3 工程照片比例（竖拍 3:4 / 横拍 4:3），可一键切换原比例。
  bool _forceFourByThree = true;

  /// Android 重力传感器物理方向（0=竖屏，1=左横屏，3=右横屏），锁屏方向开启时也能自动旋转水印。
  int _deviceQuarterTurns = 0;
  StreamSubscription<dynamic>? _orientationSub;

  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  LocationResult _location = const LocationResult(
    addressText: '正在获取定位...',
    locationSource: LocationSourceType.failed,
  );
  bool _locating = false;
  bool _fetchingWeather = false;
  DateTime? _lastWeatherFetchedAt;

  /// 缓存已解析的模板配置：页面每秒刷新拍摄时间时无需重复 JSON 解码。
  String? _cachedTemplateJson;
  WatermarkTemplateConfig? _cachedTemplateConfig;

  // 触摸对焦提示环与双指变焦状态（严禁在同 GestureDetector 混用 onPanUpdate 与 onScaleUpdate）
  Offset? _focusRingPosition;
  Timer? _focusRingTimer;
  double _baseZoomOnScaleStart = 1.0;

  // 物理音量键拍照监听
  StreamSubscription<dynamic>? _volumeShutterSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    _startClock();
    _listenDeviceOrientation();
    _listenVolumeShutter();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshLocation(requestPermission: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _orientationSub?.cancel();
    _volumeShutterSub?.cancel();
    _clockTimer?.cancel();
    _focusRingTimer?.cancel();
    _shutterFlashTimer?.cancel();
    _partController.dispose();
    _remarkController.dispose();
    _cameraManager.dispose();
    super.dispose();
  }

  void _listenVolumeShutter() {
    if (!Platform.isAndroid) return;
    _volumeShutterSub =
        const EventChannel('com.seerking.gongcheng_suipai/volume_shutter')
            .receiveBroadcastStream()
            .listen((_) {
      if (!mounted) return;
      final settings = ref.read(appSettingsProvider);
      if (!settings.volumeKeyShutter) return;
      final templates =
          ref.read(_allTemplatesStreamProvider).asData?.value ??
              const <Template>[];
      _onCapturePressed(templates);
    });
  }

  void _listenDeviceOrientation() {
    if (!Platform.isAndroid) return;
    _orientationSub = _orientationChannel.receiveBroadcastStream().listen(
      (event) {
        if (!mounted || event is! num) return;
        final turns = event.toInt();
        if (turns != _deviceQuarterTurns) {
          setState(() {
            _deviceQuarterTurns = turns;
          });
        }
      },
      onError: (_) {},
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      // 仅在真正退到后台时释放相机；inactive（权限弹窗、通知栏等）不拆相机，避免黑屏重连。
      unawaited(
        _cameraManager.releaseForBackground().then((_) {
          if (mounted) setState(() {});
        }).catchError((Object _) {}),
      );
    } else if (state == AppLifecycleState.resumed) {
      _resumeCameraSafely();
      _refreshLocation(requestPermission: false);
    }
  }

  void _startClock() {
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      // 被设置页/水印页覆盖时不刷新水印时间，返回相机页后由下一次 tick 自动追上。
      final route = ModalRoute.of(context);
      if (route != null && !route.isCurrent) return;
      setState(() {
        _now = DateTime.now();
      });
    });
  }

  Future<void> _initCamera() async {
    setState(() {
      _cameraInitializing = true;
      _cameraError = null;
    });
    try {
      await _cameraManager.initialize();
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
        _cameraError = '无法启动相机：$e\n请确认已授予「工程记录」相机权限。';
      });
    }
  }

  Future<void> _resumeCameraSafely() async {
    setState(() {
      _cameraInitializing = true;
      _cameraError = null;
    });
    try {
      await _cameraManager.resumeFromBackground();
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cameraInitializing = false;
        _cameraError = '返回前台重建相机失败：$e';
      });
    }
  }

  Future<void> _refreshLocation({
    bool requestPermission = false,
    bool showFeedbackOnFailure = false,
  }) async {
    if (_locating) return;
    final locationService = ref.read(locationServiceProvider);
    final currentProject = ref.read(currentProjectProvider).asData?.value;
    final detailLevel = ref.read(appSettingsProvider).addressDetailLevel;
    setState(() {
      _locating = true;
    });

    LocationResult res;
    try {
      res = await locationService.resolveLocation(
        projectPresetAddress: currentProject?.address,
        requestPermissionIfNeeded: requestPermission,
        addressDetailLevel: detailLevel,
      );
    } catch (e) {
      // 定位服务自身异常时也不能让“定位中”永久卡住，按失败降级展示。
      res = LocationResult(
        addressText: '定位失败',
        locationSource: LocationSourceType.failed,
        failureReason: '定位异常：$e',
      );
    }
    if (!mounted) return;
    setState(() {
      _location = res;
      _locating = false;
    });

    final settings = ref.read(appSettingsProvider);
    final weatherLat = res.wgs84Lat ??
        (settings.useCustomCoordinates ? settings.customLat : null);
    final weatherLng = res.wgs84Lng ??
        (settings.useCustomCoordinates ? settings.customLng : null);
    if (weatherLat != null && weatherLng != null) {
      unawaited(_autoRefreshWeatherIfNeeded(weatherLat, weatherLng));
    }

    if (showFeedbackOnFailure &&
        res.locationSource != LocationSourceType.liveGps &&
        res.locationSource != LocationSourceType.cachedGps) {
      final locSvc = ref.read(locationServiceProvider);
      if (res.serviceDisabled) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.failureReason ?? '手机未开启系统定位（GPS）开关'),
            action: SnackBarAction(
              label: '去开启',
              onPressed: locSvc.openLocationSettings,
            ),
          ),
        );
      } else if (res.permissionDenied) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.failureReason ?? '未授予定位权限'),
            action: SnackBarAction(
              label: '去授权',
              onPressed: locSvc.openAppSettings,
            ),
          ),
        );
      } else if (res.failureReason != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${res.failureReason}，已按降级规则处理')),
        );
      }
    }
  }

  Future<void> _autoRefreshWeatherIfNeeded(double lat, double lng) async {
    final settings = ref.read(appSettingsProvider);
    if (!settings.showWeather || _fetchingWeather) return;
    final now = DateTime.now();
    final hasRecent = _lastWeatherFetchedAt != null &&
        now.difference(_lastWeatherFetchedAt!) < const Duration(minutes: 30);
    if (hasRecent && settings.weatherText.trim().isNotEmpty) return;

    _fetchingWeather = true;
    try {
      final weather = await ref.read(weatherServiceProvider).fetchWeatherText(
            lat: lat,
            lng: lng,
          );
      if (!mounted) return;
      if (weather != null && weather.isNotEmpty) {
        _lastWeatherFetchedAt = DateTime.now();
        final latest = ref.read(appSettingsProvider);
        if (latest.weatherText != weather) {
          await ref.read(appSettingsProvider.notifier).updateSettings(
                latest.copyWith(weatherText: weather),
              );
        }
      }
    } catch (_) {
      // 网络离线时静默保留上次缓存天气，不影响拍照
    } finally {
      _fetchingWeather = false;
    }
  }

  Template? _resolveActiveTemplate(List<Template> templates) {
    if (templates.isEmpty) return null;
    for (final t in templates) {
      if (t.isDefault) return t;
    }
    return templates.first;
  }

  /// 按 configJson 缓存模板解析结果；配置损坏时回退到工程标准款，避免相机页红屏。
  WatermarkTemplateConfig? _resolveActiveConfig(Template? template) {
    final json = template?.configJson;
    if (json == null) return null;
    if (json == _cachedTemplateJson) return _cachedTemplateConfig;

    WatermarkTemplateConfig? parsed;
    try {
      parsed = WatermarkTemplateConfig.fromJsonString(json);
    } catch (_) {
      try {
        parsed = WatermarkTemplateConfig.fromJsonString(
          PresetTemplates.all.first.configJson,
        );
      } catch (_) {
        parsed = null;
      }
    }
    _cachedTemplateJson = json;
    _cachedTemplateConfig = parsed;
    return parsed;
  }

  WatermarkRenderContext _buildPreviewContext(
    Project? project,
    AppSettingsModel settings,
  ) {
    final effectiveLocation = _resolveEffectiveLocation(project, settings);
    return WatermarkRenderContext(
      projectName: project?.name ?? '默认工程水印（点击顶部编辑）',
      partName: _partController.text.trim(),
      remark: _remarkController.text.trim(),
      shootTime: _now,
      address: effectiveLocation.addressText,
      wgs84Lat: effectiveLocation.wgs84Lat,
      wgs84Lng: effectiveLocation.wgs84Lng,
      locationSource: effectiveLocation.locationSource,
      clientUnit: project?.clientUnit ?? '',
      contractorUnit: project?.contractorUnit ?? '',
      supervisorUnit: project?.supervisorUnit ?? '',
      manager: project?.manager ?? '',
      weather: settings.showWeather ? settings.weatherText : '',
      logoPath: project?.logoPath,
    );
  }

  LocationResult _resolveEffectiveLocation(
    Project? project,
    AppSettingsModel settings,
  ) {
    LocationResult base;
    if (_location.locationSource == LocationSourceType.liveGps ||
        _location.locationSource == LocationSourceType.cachedGps) {
      final formattedAddr = _location.structuredAddress != null
          ? AddressFormatter.format(
              _location.structuredAddress!,
              settings.addressDetailLevel,
            ).trim()
          : _location.addressText;
      base = LocationResult(
        wgs84Lat: _location.wgs84Lat,
        wgs84Lng: _location.wgs84Lng,
        addressText:
            formattedAddr.isNotEmpty ? formattedAddr : _location.addressText,
        structuredAddress: _location.structuredAddress,
        locationSource: _location.locationSource,
        permissionDenied: _location.permissionDenied,
        serviceDisabled: _location.serviceDisabled,
        failureReason: _location.failureReason,
      );
    } else {
      final preset = (project?.address ?? '').trim();
      if (preset.isNotEmpty) {
        base = LocationResult(
          addressText: preset,
          locationSource: LocationSourceType.projectPreset,
          permissionDenied: _location.permissionDenied,
          serviceDisabled: _location.serviceDisabled,
          failureReason: _location.failureReason,
        );
      } else {
        base = _location;
      }
    }

    if (!settings.showCoordinates) {
      return LocationResult(
        wgs84Lat: null,
        wgs84Lng: null,
        addressText: base.addressText,
        structuredAddress: base.structuredAddress,
        locationSource: base.locationSource,
        permissionDenied: base.permissionDenied,
        serviceDisabled: base.serviceDisabled,
        failureReason: base.failureReason,
      );
    }

    if (settings.useCustomCoordinates &&
        settings.customLat != null &&
        settings.customLng != null) {
      return LocationResult(
        wgs84Lat: settings.customLat,
        wgs84Lng: settings.customLng,
        addressText: base.addressText,
        structuredAddress: base.structuredAddress,
        locationSource: base.locationSource == LocationSourceType.failed
            ? LocationSourceType.projectPreset
            : base.locationSource,
        permissionDenied: base.permissionDenied,
        serviceDisabled: base.serviceDisabled,
        failureReason: base.failureReason,
      );
    }
    return base;
  }

  Future<Project> _ensureActiveWatermarkProfile() {
    final inflight = _ensuringProject;
    if (inflight != null) return inflight;

    final completer = Completer<Project>();
    _ensuringProject = completer.future;
    _ensureActiveWatermarkProfileInternal().then(
      (project) {
        _ensuringProject = null;
        completer.complete(project);
      },
      onError: (Object error, StackTrace stackTrace) {
        _ensuringProject = null;
        completer.completeError(error, stackTrace);
      },
    );
    return completer.future;
  }

  Future<Project> _ensureActiveWatermarkProfileInternal() async {
    final existing = ref.read(currentProjectProvider).asData?.value ??
        await ref.read(projectsDaoProvider).getCurrentProject();
    if (existing != null) return existing;

    final all = await ref.read(projectsDaoProvider).getAllProjects();
    if (all.isNotEmpty) {
      await ref.read(projectsDaoProvider).setCurrentProject(all.first.id);
      return all.first;
    }

    final newId = await ref.read(projectServiceProvider).createProject(
          name: '默认工程水印',
          setAsCurrent: true,
        );
    return (await ref.read(projectsDaoProvider).getProjectById(newId))!;
  }

  void _triggerShutterFlash() {
    _shutterFlashTimer?.cancel();
    setState(() {
      _shutterFlashing = true;
    });
    _shutterFlashTimer = Timer(const Duration(milliseconds: 110), () {
      if (mounted) {
        setState(() {
          _shutterFlashing = false;
        });
      }
    });
  }

  /// 极速拍照流水线：
  /// 1. 瞬时触发震动与快门白闪反馈；
  /// 2. 0ms 快照当前定位/水印参数，绝不因等待 GPS 而阻塞快门；
  /// 3. `takePicture()` 返回即立刻解锁快门，支持连续快拍；
  /// 4. 原图落盘、水印合成、入库与系统相册写入进入后台串行队列执行。
  Future<void> _onCapturePressed(List<Template> templates) async {
    if (_capturing || _importing || !_cameraManager.isReady) return;

    final template = _resolveActiveTemplate(templates);
    if (template == null) return;

    // 提前取好流水线，避免拍照期间页面被销毁后继续访问 ref 导致已拍照片丢失。
    final pipeline = ref.read(photoCapturePipelineProvider);

    // 检查通过后立即同步置锁，防止冷启动异步加载项目期间快速连点触发双次拍照
    setState(() {
      _capturing = true;
    });

    XFile? captured;
    late final Project project;
    late final bool forceFourByThreeSnapshot;
    late final int desiredDeviceTurns;
    late final AppSettingsModel settings;
    late final String partSnapshot;
    late final String remarkSnapshot;
    late final DateTime shootTimeSnapshot;
    late final LocationResult finalLoc;

    try {
      // 优先同步读取当前项目配置，避免在 takePicture 之前等待 SQLite I/O
      project = ref.read(currentProjectProvider).asData?.value ??
          await _ensureActiveWatermarkProfile();
      if (!mounted) return;

      final uiIsLandscape =
          MediaQuery.of(context).orientation == Orientation.landscape;
      desiredDeviceTurns = uiIsLandscape ? 0 : _deviceQuarterTurns;
      settings = ref.read(appSettingsProvider);
      partSnapshot = _partController.text;
      remarkSnapshot = _remarkController.text;
      forceFourByThreeSnapshot = _forceFourByThree;
      shootTimeSnapshot = DateTime.now();

      // 0ms 快照当前有效定位；若尚未拿到实时 GPS，仅在后台静默刷新供下一张使用
      finalLoc = _resolveEffectiveLocation(project, settings);
      if (_location.locationSource != LocationSourceType.liveGps &&
          _location.locationSource != LocationSourceType.cachedGps) {
        unawaited(_refreshLocation(requestPermission: false));
      }

      // 立即给予接近原生相机的触觉与快门闪烁反馈
      HapticFeedback.mediumImpact();
      _triggerShutterFlash();

      captured = await _cameraManager.takePicture();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('拍照失败：$e')),
        );
      }
    } finally {
      // 快门采集完毕立刻解锁，无需等待水印合成与相册写入即可继续拍下一张
      if (mounted) {
        setState(() {
          _capturing = false;
        });
      }
    }

    if (captured == null) return;

    final sourcePath = captured.path;
    final weatherSnapshot = settings.showWeather ? settings.weatherText : '';
    final effectiveShootTime =
        settings.enforceRealTime ? DateTime.now() : shootTimeSnapshot;

    if (mounted) {
      setState(() {
        _pendingSaveCount += 1;
        if (settings.autoIncrementCode) {
          final nextPart = _incrementTrailingNumber(_partController.text);
          if (nextPart != null) {
            _partController.text = nextPart;
          } else {
            final nextRemark = _incrementTrailingNumber(_remarkController.text);
            if (nextRemark != null) {
              _remarkController.text = nextRemark;
            }
          }
        }
      });
    }

    _saveQueue = _saveQueue.then((_) async {
      try {
        final result = await pipeline.processPhoto(
          sourceFilePath: sourcePath,
          project: project,
          template: template,
          partName: partSnapshot,
          remark: remarkSnapshot,
          location: finalLoc,
          overrideShootTime: effectiveShootTime,
          syncToGallery: settings.autoSyncToGallery,
          targetAspectRatio: forceFourByThreeSnapshot ? (4.0 / 3.0) : null,
          desiredLandscapeQuarterTurns: desiredDeviceTurns,
          weather: weatherSnapshot,
          maxLongSide:
              settings.photoQualityPreset == 'standard' ? 1440 : 3000,
          jpegQuality: settings.photoQualityPreset == 'standard' ? 82 : 92,
        );
        if (mounted) {
          setState(() {
            _lastWatermarkedPaths = [result.watermarkedPath];
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('后台合成保存失败：$e')),
          );
        }
      } finally {
        if (mounted) {
          setState(() {
            _pendingSaveCount =
                _pendingSaveCount > 0 ? _pendingSaveCount - 1 : 0;
          });
        }
      }
    });
  }

  /// 相册补打入口：单选/多选图片 -> 确认部位与备注 -> EXIF 读取 + 统一合成入库。
  Future<void> _onImportFromGalleryPressed(List<Template> templates) async {
    if (_capturing || _importing) return;

    final project = await _ensureActiveWatermarkProfile();
    if (!mounted) return;

    final template = _resolveActiveTemplate(templates);
    if (template == null) return;

    final picked = await _imagePicker.pickMultiImage();
    if (picked.isEmpty || !mounted) return;

    final partCtrl = TextEditingController(text: _partController.text);
    final remarkCtrl = TextEditingController(text: _remarkController.text);

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('已选 ${picked.length} 张照片'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text('可直接转发到微信，或先补打水印后再转发（自动解析原图 EXIF 拍摄时间与经纬度）。'),
              const SizedBox(height: 12),
              TextField(
                controller: partCtrl,
                decoration: const InputDecoration(
                  labelText: '施工部位',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: remarkCtrl,
                decoration: const InputDecoration(
                  labelText: '现场备注',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('cancel'),
            child: const Text('取消'),
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(ctx).pop('share'),
            icon: const Icon(Icons.share, size: 16),
            label: Text('直接转发 (${picked.length})'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop('stamp'),
            child: const Text('开始补打'),
          ),
        ],
      ),
    );

    final partText = partCtrl.text.trim();
    final remarkText = remarkCtrl.text.trim();
    partCtrl.dispose();
    remarkCtrl.dispose();

    if (action == 'share') {
      try {
        await SharePlus.instance.share(
          ShareParams(files: picked),
        );
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('调起系统分享失败：$e')),
          );
        }
      }
      return;
    }

    if (action != 'stamp' || !mounted) return;

    if (!mounted) return;

    setState(() {
      _importing = true;
      _partController.text = partText;
      _remarkController.text = remarkText;
    });

    try {
      final settings = ref.read(appSettingsProvider);
      final batchResult =
          await ref.read(photoCapturePipelineProvider).importAndStampFromGallery(
                pickedFiles: picked,
                project: project,
                template: template,
                partName: partText,
                remark: remarkText,
                syncToGallery: settings.autoSyncToGallery,
                addressDetailLevel: settings.addressDetailLevel,
                maxLongSide:
                    settings.photoQualityPreset == 'standard' ? 1440 : 3000,
                jpegQuality:
                    settings.photoQualityPreset == 'standard' ? 82 : 92,
              );
      if (!mounted) return;
      if (batchResult.watermarkedPaths.isNotEmpty) {
        setState(() {
          _lastWatermarkedPaths = batchResult.watermarkedPaths;
        });
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('相册补打完成'),
            content: Text(
              batchResult.failureCount == 0
                  ? '成功合成 ${batchResult.successCount} 张水印照片并已归档。'
                  : '成功 ${batchResult.successCount} 张，失败 ${batchResult.failureCount} 张'
                      '（${batchResult.failures.map((f) => f.fileName).join('、')}）。',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('完成'),
              ),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  _shareLastPhotos();
                },
                icon: const Icon(Icons.share, size: 18),
                label: Text('转发到微信 (${batchResult.successCount})'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '相册补打失败：${batchResult.failures.map((f) => f.fileName).join('、')}',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('相册补打失败：$e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
        });
      }
    }
  }

  Future<void> _shareLastPhotos() async {
    final validPaths = _lastWatermarkedPaths
        .where((path) => path.isNotEmpty && File(path).existsSync())
        .toList();
    if (validPaths.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('暂无可转发的水印照片，请先拍照或从相册导入')),
      );
      return;
    }

    try {
      await SharePlus.instance.share(
        ShareParams(
          files: validPaths.map(XFile.new).toList(),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('调起系统分享失败：$e')),
      );
    }
  }

  Future<void> _showLastPhotoPreview() async {
    final validPaths = _lastWatermarkedPaths
        .where((path) => path.isNotEmpty && File(path).existsSync())
        .toList();
    if (validPaths.isEmpty || !mounted) return;
    final latestPath = validPaths.last;
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                child: InteractiveViewer(
                  child: Image.file(File(latestPath), fit: BoxFit.contain),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('关闭', style: TextStyle(color: Colors.white70)),
                  ),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _shareLastPhotos();
                    },
                    icon: const Icon(Icons.share, size: 18),
                    label: const Text('转发分享'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _onPreviewTapUp(TapUpDetails details, BoxConstraints constraints) {
    final local = details.localPosition;
    final normX = local.dx / constraints.maxWidth;
    final normY = local.dy / constraints.maxHeight;
    _cameraManager.setFocusAndExposurePoint(Offset(normX, normY));

    _focusRingTimer?.cancel();
    setState(() {
      _focusRingPosition = local;
    });
    _focusRingTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _focusRingPosition = null;
        });
      }
    });
  }

  IconData _flashIcon(FlashMode mode) {
    switch (mode) {
      case FlashMode.always:
        return Icons.flash_on;
      case FlashMode.off:
        return Icons.flash_off;
      default:
        return Icons.flash_auto;
    }
  }

  String _locationBadgeText(LocationResult loc) {
    switch (loc.locationSource) {
      case LocationSourceType.liveGps:
        return '实时GPS';
      case LocationSourceType.cachedGps:
        return '缓存定位';
      case LocationSourceType.projectPreset:
        return '预设地址';
      default:
        return '定位失败';
    }
  }

  Future<void> _openWatermarkSettings() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const WatermarkInfoPage(),
      ),
    );
  }

  Future<void> _openSettingsPage() {
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const SettingsPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentProject = ref.watch(currentProjectProvider).asData?.value;
    final templates =
        ref.watch(_allTemplatesStreamProvider).asData?.value ?? const <Template>[];
    final activeTemplate = _resolveActiveTemplate(templates);
    final quickParts = currentProject == null
        ? const <QuickPart>[]
        : (ref.watch(quickPartsByProjectProvider(currentProject.id)).asData?.value ??
            const <QuickPart>[]);

    final settings = ref.watch(appSettingsProvider);
    final effectiveLoc = _resolveEffectiveLocation(currentProject, settings);
    final previewContext = _buildPreviewContext(currentProject, settings);
    final activeConfig = _resolveActiveConfig(activeTemplate);

    final uiIsLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final viewfinderAspectRatio = uiIsLandscape ? (4.0 / 3.0) : (3.0 / 4.0);
    // 锁屏方向开启时，若用户物理横握或倒置手机，自动旋转水印预览并切换布局
    final previewWatermarkQuarterTurns =
        uiIsLandscape ? 0 : _deviceQuarterTurns;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // 顶部水印信息 / 定位 / 4:3 比例 / 相机控制条
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => const WatermarkInfoPage(),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white12,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.edit_note,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                currentProject?.name ?? '点击编辑水印',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _refreshLocation(
                      requestPermission: true,
                      showFeedbackOnFailure: true,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white12,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            effectiveLoc.locationSource ==
                                    LocationSourceType.failed
                                ? Icons.location_off
                                : Icons.location_on,
                            color: effectiveLoc.locationSource ==
                                    LocationSourceType.liveGps
                                ? Colors.lightGreenAccent
                                : Colors.amberAccent,
                            size: 15,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _locating
                                ? '定位中'
                                : _locationBadgeText(effectiveLoc),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  // 4:3 / 原比例切换按钮
                  InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      setState(() {
                        _forceFourByThree = !_forceFourByThree;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _forceFourByThree
                            ? Colors.amber.withValues(alpha: 0.28)
                            : Colors.white12,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _forceFourByThree ? '4:3' : '原比例',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: '闪光灯',
                    icon: Icon(
                      _flashIcon(_cameraManager.flashMode),
                      color: Colors.white,
                      size: 21,
                    ),
                    onPressed: () async {
                      await _cameraManager.cycleFlashMode();
                      if (mounted) setState(() {});
                    },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: '切换前后摄像头',
                    icon: const Icon(
                      Icons.cameraswitch_outlined,
                      color: Colors.white,
                      size: 21,
                    ),
                    onPressed: (_capturing || _importing)
                        ? null
                        : () async {
                            final messenger =
                                ScaffoldMessenger.of(context);
                            try {
                              final switched =
                                  await _cameraManager.switchCamera();
                              if (!mounted) return;
                              if (!switched) {
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content: Text('切换摄像头失败，已恢复当前摄像头'),
                                  ),
                                );
                              }
                              setState(() {
                                _cameraError = null;
                              });
                            } catch (e) {
                              if (mounted) {
                                setState(() {
                                  _cameraError = '切换摄像头失败：$e\n可点击「重试打开相机」。';
                                });
                              }
                            }
                          },
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: '设置与检查更新',
                    icon: const Icon(
                      Icons.settings_outlined,
                      color: Colors.white70,
                      size: 20,
                    ),
                    onPressed: _openSettingsPage,
                  ),
                ],
              ),
            ),

            // 中央相机取景框（默认锁定 4:3，且水印随横握方向自动旋转切换横屏布局）
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: <Widget>[
                  Center(
                    child: AspectRatio(
                      aspectRatio: viewfinderAspectRatio,
                      child: _buildCameraViewfinder(
                        activeConfig: activeConfig,
                        previewContext: previewContext,
                        watermarkQuarterTurns: previewWatermarkQuarterTurns,
                      ),
                    ),
                  ),

                  // 悬浮可展开「施工部位 / 备注快捷条」
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: _buildQuickPartOverlay(quickParts),
                  ),
                ],
              ),
            ),

            // 底部极简纯黑控制区：焦距胶囊条 + 「相册选图 / 快门 / 水印设置」
            Container(
              color: Colors.black,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_cameraManager.isReady &&
                      _cameraManager.maxZoom > _cameraManager.minZoom + 0.1) ...<Widget>[
                    _buildZoomPresetBar(),
                    const SizedBox(height: 16),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      // 左侧：最近成片缩略图（若有）+ 相册选图胶囊按钮
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          if (_lastWatermarkedPaths.isNotEmpty &&
                              File(_lastWatermarkedPaths.last).existsSync()) ...[
                            GestureDetector(
                              onTap: _showLastPhotoPreview,
                              child: Container(
                                width: 44,
                                height: 44,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.6),
                                    width: 1.5,
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Image.file(
                                  File(_lastWatermarkedPaths.last),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ],
                          InkWell(
                            borderRadius: BorderRadius.circular(28),
                            onTap: (_capturing || _importing)
                                ? null
                                : () => _onImportFromGalleryPressed(templates),
                            child: Container(
                              constraints: const BoxConstraints(minWidth: 92),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.22),
                                ),
                              ),
                              alignment: Alignment.center,
                              child: _importing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      '相册选图',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),

                      // 中央：极速快门按钮
                      GestureDetector(
                        onTap: (_capturing || _importing)
                            ? null
                            : () => _onCapturePressed(templates),
                        child: Container(
                          width: 74,
                          height: 74,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 4),
                          ),
                          padding: const EdgeInsets.all(5),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _capturing ? Colors.amber : Colors.white,
                            ),
                            child: _capturing
                                ? const Padding(
                                    padding: EdgeInsets.all(14),
                                    child: CircularProgressIndicator(
                                      strokeWidth: 3,
                                      color: Colors.black,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ),

                      // 右侧：水印设置胶囊按钮
                      InkWell(
                        borderRadius: BorderRadius.circular(28),
                        onTap: _openWatermarkSettings,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 102),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 13,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.05),
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            '水印设置',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _incrementTrailingNumber(String input) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return null;
    final match = RegExp(r'^(.*?)(\d+)$').firstMatch(trimmed);
    if (match == null) return null;
    final prefix = match.group(1)!;
    final numStr = match.group(2)!;
    final nextNum = int.parse(numStr) + 1;
    final padded = nextNum.toString().padLeft(numStr.length, '0');
    return '$prefix$padded';
  }

  Widget _buildCameraViewfinder({
    required WatermarkTemplateConfig? activeConfig,
    required WatermarkRenderContext previewContext,
    required int watermarkQuarterTurns,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (_cameraInitializing)
                const Center(
                  child: CircularProgressIndicator(color: Colors.white),
                )
              else if (_cameraError != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        const Icon(
                          Icons.no_photography_outlined,
                          color: Colors.white70,
                          size: 48,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _cameraError!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 12,
                          children: <Widget>[
                            FilledButton(
                              onPressed: _initCamera,
                              child: const Text('重试打开相机'),
                            ),
                            OutlinedButton(
                              onPressed: () => ref
                                  .read(locationServiceProvider)
                                  .openAppSettings(),
                              child: const Text('前往系统设置'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                )
              else if (_cameraManager.controller != null)
                // 红线 3：仅使用 onTapUp + onScaleStart/Update，严禁同时注册 onPanUpdate
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _onPreviewTapUp(d, constraints),
                  onScaleStart: (_) {
                    _baseZoomOnScaleStart = _cameraManager.currentZoom;
                  },
                  onScaleUpdate: (details) async {
                    if (details.pointerCount >= 2 && details.scale != 1.0) {
                      await _cameraManager.setZoomLevel(
                        _baseZoomOnScaleStart * details.scale,
                      );
                      if (mounted) setState(() {});
                    }
                  },
                  child: FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: constraints.maxWidth,
                      child: CameraPreview(_cameraManager.controller!),
                    ),
                  ),
                ),

              // 实时水印层：随手机物理横握方向自动旋转并切换横屏布局
              if (activeConfig != null)
                IgnorePointer(
                  child: RotatedBox(
                    quarterTurns: watermarkQuarterTurns,
                    child: WatermarkPreviewWidget(
                      config: activeConfig,
                      renderContext: previewContext,
                    ),
                  ),
                ),

              // 触摸对焦提示环
              if (_focusRingPosition != null)
                Positioned(
                  left: _focusRingPosition!.dx - 28,
                  top: _focusRingPosition!.dy - 28,
                  child: IgnorePointer(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: Colors.amberAccent,
                          width: 2,
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),

              // 变焦倍率提示
              if (_cameraManager.currentZoom > 1.05)
                Positioned(
                  top: 10,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${_cameraManager.currentZoom.toStringAsFixed(1)}x',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),

              // 后台水印合成与相册写入队列提示（不阻塞连拍）
              if (_pendingSaveCount > 0)
                Positioned(
                  top: 10,
                  left: 12,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const SizedBox(
                            width: 11,
                            height: 11,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: Colors.amberAccent,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '后台保存中 ($_pendingSaveCount)',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

              // 快门瞬时白闪反馈（模拟原生相机快门视觉反馈）
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _shutterFlashing ? 0.55 : 0.0,
                  duration: const Duration(milliseconds: 90),
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  List<double> _computeZoomPresets() {
    final minZ = _cameraManager.minZoom;
    final maxZ = _cameraManager.maxZoom;
    final presets = <double>[];

    if (minZ <= 0.85) {
      presets.add(double.parse(minZ.toStringAsFixed(1)));
    }
    for (final candidate in const <double>[1.0, 2.0, 3.0, 5.0]) {
      if (candidate >= minZ - 0.05 && candidate <= maxZ + 0.05) {
        final clamped = candidate.clamp(minZ, maxZ);
        if (presets.every((p) => (p - clamped).abs() >= 0.2)) {
          presets.add(clamped);
        }
      }
    }
    if (presets.isEmpty) {
      presets.add(minZ);
    }
    return presets;
  }

  String _formatZoomLabel(double zoom, bool isSelected) {
    final display = isSelected ? _cameraManager.currentZoom : zoom;
    if ((display - display.round()).abs() < 0.05) {
      return '${display.round()}x';
    }
    return '${display.toStringAsFixed(1)}x';
  }

  Widget _buildZoomPresetBar() {
    final presets = _computeZoomPresets();
    final current = _cameraManager.currentZoom;

    // 找出距离当前倍率最近的预设按钮作为高亮项
    var activeIndex = 0;
    var bestDiff = double.infinity;
    for (var i = 0; i < presets.length; i++) {
      final diff = (presets[i] - current).abs();
      if (diff < bestDiff) {
        bestDiff = diff;
        activeIndex = i;
      }
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (var i = 0; i < presets.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(
              onTap: () async {
                await _cameraManager.setZoomLevel(presets[i]);
                if (mounted) setState(() {});
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 6,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  color: i == activeIndex
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.white.withValues(alpha: 0.03),
                  border: Border.all(
                    color: i == activeIndex
                        ? Colors.white.withValues(alpha: 0.42)
                        : Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: Text(
                  _formatZoomLabel(presets[i], i == activeIndex),
                  style: TextStyle(
                    color: i == activeIndex
                        ? Colors.white
                        : Colors.white.withValues(alpha: 0.52),
                    fontSize: 13,
                    fontWeight:
                        i == activeIndex ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildQuickPartOverlay(List<QuickPart> quickParts) {
    if (!_quickBarExpanded) {
      final summary = _partController.text.trim().isEmpty
          ? '点击填写施工部位 / 备注（支持高频快选）'
          : '部位：${_partController.text.trim()}'
              '${_remarkController.text.trim().isEmpty ? "" : " · ${_remarkController.text.trim()}"}';
      return Row(
        children: <Widget>[
          Flexible(
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => setState(() => _quickBarExpanded = true),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.68),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.edit_note,
                      color: Colors.amberAccent,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.expand_less,
                      color: Colors.white70,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: _lastWatermarkedPaths.isEmpty
                ? '拍完或导入照片后可转发到微信'
                : '转发最近 ${_lastWatermarkedPaths.length} 张水印照片到微信',
            child: InkWell(
              onTap: _lastWatermarkedPaths.isEmpty ? null : _shareLastPhotos,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: _lastWatermarkedPaths.isEmpty
                      ? Colors.black.withValues(alpha: 0.5)
                      : Colors.green.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: _lastWatermarkedPaths.isEmpty
                        ? Colors.white24
                        : Colors.greenAccent,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.share,
                      size: 16,
                      color: _lastWatermarkedPaths.isEmpty
                          ? Colors.white38
                          : Colors.greenAccent,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _lastWatermarkedPaths.length > 1
                          ? '转发(${_lastWatermarkedPaths.length})'
                          : '转发',
                      style: TextStyle(
                        color: _lastWatermarkedPaths.isEmpty
                            ? Colors.white38
                            : Colors.greenAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Text(
                '施工部位与现场备注',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: const Icon(Icons.expand_more, color: Colors.white70),
                onPressed: () => setState(() => _quickBarExpanded = false),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _partController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: '施工部位（如 1#楼一层剪力墙）',
                    hintStyle: TextStyle(color: Colors.white54, fontSize: 12),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white30),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.amberAccent),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: _lastWatermarkedPaths.isEmpty
                    ? '拍完或导入照片后可转发到微信'
                    : '转发最近 ${_lastWatermarkedPaths.length} 张水印照片到微信',
                child: InkWell(
                  onTap: _lastWatermarkedPaths.isEmpty ? null : _shareLastPhotos,
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _lastWatermarkedPaths.isEmpty
                          ? Colors.white10
                          : Colors.green.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _lastWatermarkedPaths.isEmpty
                            ? Colors.white24
                            : Colors.greenAccent,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.share,
                          size: 16,
                          color: _lastWatermarkedPaths.isEmpty
                              ? Colors.white38
                              : Colors.greenAccent,
                        ),
                        if (_lastWatermarkedPaths.length > 1) ...[
                          const SizedBox(width: 3),
                          Text(
                            '${_lastWatermarkedPaths.length}',
                            style: const TextStyle(
                              color: Colors.greenAccent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _remarkController,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: const InputDecoration(
                    hintText: '现场备注（可选）',
                    hintStyle: TextStyle(color: Colors.white54, fontSize: 12),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.white30),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderSide: BorderSide(color: Colors.amberAccent),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ],
          ),
          if (quickParts.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  for (final part in quickParts)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          part.partName,
                          style: const TextStyle(fontSize: 12),
                        ),
                        onPressed: () {
                          setState(() {
                            _partController.text = part.partName;
                          });
                        },
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
