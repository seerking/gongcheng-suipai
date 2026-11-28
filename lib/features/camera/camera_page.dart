import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/camera/camera_controller_manager.dart';
import '../../core/database/app_database.dart';
import '../../core/location/location_service.dart';
import '../../core/watermark/engine/watermark_preview_widget.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../project/project_edit_page.dart';
import '../project/project_service.dart';
import '../settings/app_settings_service.dart';
import 'photo_capture_pipeline.dart';

final _allTemplatesStreamProvider = StreamProvider<List<Template>>((ref) {
  return ref.watch(templatesDaoProvider).watchAllTemplates();
});

/// 工程随拍高清相机主页（阶段 4 核心实现）：
/// - 集成 CameraX，支持横竖屏自适应、前后摄切换、闪光灯、触摸对焦、双指变焦与前后台生命周期安全重建。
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
  final CameraControllerManager _cameraManager = CameraControllerManager();
  final ImagePicker _imagePicker = ImagePicker();
  final TextEditingController _partController = TextEditingController();
  final TextEditingController _remarkController = TextEditingController();

  bool _cameraInitializing = true;
  String? _cameraError;
  bool _capturing = false;
  bool _importing = false;
  bool _quickBarExpanded = false;

  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  LocationResult _location = const LocationResult(
    addressText: '正在获取定位...',
    locationSource: LocationSourceType.failed,
  );
  bool _locating = false;

  // 触摸对焦提示环与双指变焦状态（严禁在同 GestureDetector 混用 onPanUpdate 与 onScaleUpdate）
  Offset? _focusRingPosition;
  Timer? _focusRingTimer;
  double _baseZoomOnScaleStart = 1.0;

  String? _selectedTemplateId;
  String? _lastWatermarkedPath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
    _startClock();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshLocation(requestPermission: true);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _focusRingTimer?.cancel();
    _partController.dispose();
    _remarkController.dispose();
    _cameraManager.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _cameraManager.releaseForBackground().then((_) {
        if (mounted) setState(() {});
      });
    } else if (state == AppLifecycleState.resumed) {
      _resumeCameraSafely();
    }
  }

  void _startClock() {
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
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
        _cameraError = '无法启动相机：$e\n请确认已授予「工程随拍」相机权限。';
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

  Future<void> _refreshLocation({bool requestPermission = false}) async {
    if (_locating) return;
    setState(() {
      _locating = true;
    });
    final currentProject = ref.read(currentProjectProvider).asData?.value;
    final res = await ref.read(locationServiceProvider).resolveLocation(
          projectPresetAddress: currentProject?.address,
          requestPermissionIfNeeded: requestPermission,
        );
    if (!mounted) return;
    setState(() {
      _location = res;
      _locating = false;
    });
  }

  Template? _resolveActiveTemplate(List<Template> templates) {
    if (templates.isEmpty) return null;
    if (_selectedTemplateId != null) {
      for (final t in templates) {
        if (t.id == _selectedTemplateId) return t;
      }
    }
    for (final t in templates) {
      if (t.isDefault) return t;
    }
    return templates.first;
  }

  WatermarkRenderContext _buildPreviewContext(Project? project) {
    final effectiveLocation = _resolveEffectiveLocation(project);
    return WatermarkRenderContext(
      projectName: project?.name ?? '未选择工程（请先在工程页新建）',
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
      logoPath: project?.logoPath,
    );
  }

  LocationResult _resolveEffectiveLocation(Project? project) {
    if (_location.locationSource == LocationSourceType.liveGps ||
        _location.locationSource == LocationSourceType.cachedGps) {
      return _location;
    }
    final preset = (project?.address ?? '').trim();
    if (preset.isNotEmpty) {
      return LocationResult(
        addressText: preset,
        locationSource: LocationSourceType.projectPreset,
        permissionDenied: _location.permissionDenied,
      );
    }
    return _location;
  }

  Future<Project?> _ensureCurrentProjectOrPrompt() async {
    final existing = ref.read(currentProjectProvider).asData?.value;
    if (existing != null) return existing;

    final shouldCreate = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('请先创建工程项目'),
        content: const Text('拍照归档需要关联一个工程项目，是否立即新建默认工程？'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('去新建'),
          ),
        ],
      ),
    );
    if (shouldCreate != true || !mounted) return null;

    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => const ProjectEditPage()),
    );
    return ref.read(projectsDaoProvider).getCurrentProject();
  }

  /// 防连点异步拍照流水线。
  Future<void> _onCapturePressed(List<Template> templates) async {
    if (_capturing || _importing || !_cameraManager.isReady) return;

    final project = await _ensureCurrentProjectOrPrompt();
    if (project == null || !mounted) return;

    final template = _resolveActiveTemplate(templates);
    if (template == null) return;

    setState(() {
      _capturing = true;
    });

    try {
      // 1. 立即执行快门拍照（绝不被定位阻塞）
      final captured = await _cameraManager.takePicture();

      // 2. 获取当前最新定位（已有实时/缓存则直接用，否则最多 4 秒降级调度）
      final loc = (_location.locationSource == LocationSourceType.liveGps ||
              _location.locationSource == LocationSourceType.cachedGps)
          ? _location
          : await ref.read(locationServiceProvider).resolveLocation(
                projectPresetAddress: project.address,
              );

      if (mounted) {
        setState(() {
          _location = loc;
        });
      }

      // 3. 执行原图落盘 -> 快照 -> 离屏合成 -> 入库 -> 相册双保险
      final autoSync = ref.read(appSettingsProvider).autoSyncToGallery;
      final result = await ref.read(photoCapturePipelineProvider).processPhoto(
            sourceFilePath: captured.path,
            project: project,
            template: template,
            partName: _partController.text,
            remark: _remarkController.text,
            location: loc,
            syncToGallery: autoSync,
          );

      if (!mounted) return;
      setState(() {
        _lastWatermarkedPath = result.watermarkedPath;
      });

      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              result.syncedToGallery
                  ? '已保存并同步相册（${result.elapsedMs} ms）'
                  : '已保存至应用私有目录（${result.elapsedMs} ms）',
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('拍照合成失败：$e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _capturing = false;
        });
      }
    }
  }

  /// 相册补打入口：单选/多选图片 -> 确认部位与备注 -> EXIF 读取 + 统一合成入库。
  Future<void> _onImportFromGalleryPressed(List<Template> templates) async {
    if (_capturing || _importing) return;

    final project = await _ensureCurrentProjectOrPrompt();
    if (project == null || !mounted) return;

    final template = _resolveActiveTemplate(templates);
    if (template == null) return;

    final picked = await _imagePicker.pickMultiImage();
    if (picked.isEmpty || !mounted) return;

    final partCtrl = TextEditingController(text: _partController.text);
    final remarkCtrl = TextEditingController(text: _remarkController.text);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('相册补打水印（已选 ${picked.length} 张）'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('将自动解析原图 EXIF 拍摄时间与经纬度，无 EXIF 时自动降级使用当前时间/项目预设地址。'),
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
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('开始补打'),
          ),
        ],
      ),
    );

    final partText = partCtrl.text.trim();
    final remarkText = remarkCtrl.text.trim();
    partCtrl.dispose();
    remarkCtrl.dispose();

    if (confirmed != true || !mounted) return;

    setState(() {
      _importing = true;
      _partController.text = partText;
      _remarkController.text = remarkText;
    });

    try {
      final autoSync = ref.read(appSettingsProvider).autoSyncToGallery;
      final results =
          await ref.read(photoCapturePipelineProvider).importAndStampFromGallery(
                pickedFiles: picked,
                project: project,
                template: template,
                partName: partText,
                remark: remarkText,
                syncToGallery: autoSync,
              );
      if (!mounted) return;
      if (results.isNotEmpty) {
        setState(() {
          _lastWatermarkedPath = results.last.watermarkedPath;
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('相册补打完成：成功合成 ${results.length} 张水印照片并已归档'),
        ),
      );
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

  void _onPreviewTapDown(TapDownDetails details, BoxConstraints constraints) {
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

  Future<void> _showTemplatePicker(List<Template> templates, Template? active) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            const ListTile(
              title: Text('选择水印模板'),
              subtitle: Text('实时预览与拍照成品保持 100% 一致'),
            ),
            for (final tpl in templates)
              ListTile(
                leading: Icon(
                  tpl.id == active?.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: Text(tpl.name),
                subtitle: Text(tpl.isDefault ? '默认模板' : '工程水印模板'),
                onTap: () {
                  setState(() {
                    _selectedTemplateId = tpl.id;
                  });
                  Navigator.of(ctx).pop();
                },
              ),
          ],
        ),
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

    final effectiveLoc = _resolveEffectiveLocation(currentProject);
    final previewContext = _buildPreviewContext(currentProject);
    final activeConfig = activeTemplate == null
        ? null
        : WatermarkTemplateConfig.fromJsonString(activeTemplate.configJson);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // 顶部工程 / 定位 / 相机控制条
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        if (currentProject == null) {
                          Navigator.of(context).push<bool>(
                            MaterialPageRoute<bool>(
                              builder: (_) => const ProjectEditPage(),
                            ),
                          );
                        }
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
                              Icons.business,
                              color: Colors.white,
                              size: 16,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                currentProject?.name ?? '点击新建工程',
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
                    onTap: () => _refreshLocation(requestPermission: true),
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
                  IconButton(
                    tooltip: '闪光灯',
                    icon: Icon(
                      _flashIcon(_cameraManager.flashMode),
                      color: Colors.white,
                    ),
                    onPressed: () async {
                      await _cameraManager.cycleFlashMode();
                      if (mounted) setState(() {});
                    },
                  ),
                  IconButton(
                    tooltip: '切换前后摄像头',
                    icon: const Icon(
                      Icons.cameraswitch_outlined,
                      color: Colors.white,
                    ),
                    onPressed: () async {
                      await _cameraManager.switchCamera();
                      if (mounted) setState(() {});
                    },
                  ),
                ],
              ),
            ),

            // 中央相机预览 + 实时 CustomPaint 水印层 + 悬浮快捷条
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Stack(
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
                        // 红线 3：仅使用 onTapDown + onScaleStart/Update，严禁同时注册 onPanUpdate
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => _onPreviewTapDown(d, constraints),
                          onScaleStart: (_) {
                            _baseZoomOnScaleStart = _cameraManager.currentZoom;
                          },
                          onScaleUpdate: (details) async {
                            if (details.pointerCount >= 2 &&
                                details.scale != 1.0) {
                              await _cameraManager.setZoomLevel(
                                _baseZoomOnScaleStart * details.scale,
                              );
                              if (mounted) setState(() {});
                            }
                          },
                          child: ClipRect(
                            child: Center(
                              child: CameraPreview(_cameraManager.controller!),
                            ),
                          ),
                        ),

                      // 实时水印层（红线 1：CustomPaint 调用同一份 WatermarkCanvasDrawer）
                      if (activeConfig != null)
                        IgnorePointer(
                          child: WatermarkPreviewWidget(
                            config: activeConfig,
                            renderContext: previewContext,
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

                      // 悬浮可展开「施工部位 / 备注快捷条」
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 10,
                        child: _buildQuickPartOverlay(quickParts),
                      ),
                    ],
                  );
                },
              ),
            ),

            // 底部快门与相册补打栏
            Container(
              color: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  // 左侧：相册补打入口
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: (_capturing || _importing)
                        ? null
                        : () => _onImportFromGalleryPressed(templates),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 6,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          _importing
                              ? const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.add_photo_alternate_outlined,
                                  color: Colors.white,
                                  size: 26,
                                ),
                          const SizedBox(height: 4),
                          const Text(
                            '相册补打',
                            style: TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // 中央：防连点快门按钮
                  GestureDetector(
                    onTap: (_capturing || _importing)
                        ? null
                        : () => _onCapturePressed(templates),
                    child: Container(
                      width: 72,
                      height: 72,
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

                  // 右侧：模板快切 + 最近成品缩略图
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () =>
                            _showTemplatePicker(templates, activeTemplate),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              if (_lastWatermarkedPath != null &&
                                  File(_lastWatermarkedPath!).existsSync())
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.file(
                                    File(_lastWatermarkedPath!),
                                    width: 28,
                                    height: 28,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              else
                                const Icon(
                                  Icons.layers_outlined,
                                  color: Colors.white,
                                  size: 26,
                                ),
                              const SizedBox(height: 4),
                              Text(
                                activeTemplate?.name ?? '模板',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                ),
                              ),
                            ],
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

  Widget _buildQuickPartOverlay(List<QuickPart> quickParts) {
    if (!_quickBarExpanded) {
      final summary = _partController.text.trim().isEmpty
          ? '点击填写施工部位 / 备注（支持高频快选）'
          : '部位：${_partController.text.trim()}'
              '${_remarkController.text.trim().isEmpty ? "" : " · ${_remarkController.text.trim()}"}';
      return Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => setState(() => _quickBarExpanded = true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
                    style: const TextStyle(color: Colors.white, fontSize: 12),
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
              const SizedBox(width: 8),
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
