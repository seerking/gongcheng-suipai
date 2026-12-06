import 'dart:async';
import 'dart:ui';

import 'package:camera/camera.dart';

/// CameraX 相机控制器封装：统一管理初始化、前后摄切换、闪光灯、触摸对焦、双指变焦与前后台安全重建。
class CameraControllerManager {
  CameraController? _controller;
  List<CameraDescription> _cameras = const <CameraDescription>[];
  int _selectedCameraIndex = 0;

  /// 默认关闭闪光灯，避免 CameraX FlashMode.auto 每次拍照触发 0.8~1.5s AE 预闪测光延迟。
  FlashMode _flashMode = FlashMode.off;
  double _minZoom = 1.0;
  double _maxZoom = 1.0;
  double _currentZoom = 1.0;
  bool _isInitializing = false;
  bool _isDisposed = false;

  /// 串行化相机生命周期操作（初始化 / 拍照 / 切摄 / 释放 / 重建），
  /// 避免初始化未完成时切后台、拍照瞬间切摄等场景并发创建或释放 CameraController。
  Future<void> _serialQueue = Future<void>.value();

  Future<T> _runSerialized<T>(Future<T> Function() action) async {
    final previous = _serialQueue;
    final gate = Completer<void>();
    _serialQueue = gate.future;
    await previous;
    try {
      return await action();
    } finally {
      gate.complete();
    }
  }

  CameraController? get controller => _controller;
  List<CameraDescription> get cameras => _cameras;
  FlashMode get flashMode => _flashMode;
  double get minZoom => _minZoom;
  double get maxZoom => _maxZoom;
  double get currentZoom => _currentZoom;
  bool get isReady =>
      _controller != null && (_controller?.value.isInitialized ?? false);

  /// 初始化相机（默认优先后置主摄）。
  Future<void> initialize({
    CameraLensDirection preferredDirection = CameraLensDirection.back,
  }) {
    return _runSerialized(
      () => _initializeInternal(preferredDirection: preferredDirection),
    );
  }

  Future<void> _initializeInternal({
    required CameraLensDirection preferredDirection,
  }) async {
    if (_isDisposed || isReady) return;
    _isInitializing = true;
    try {
      if (_cameras.isEmpty) {
        _cameras = await availableCameras();
      }
      if (_cameras.isEmpty) {
        throw CameraException('NO_CAMERA', '当前设备未检测到可用摄像头');
      }
      if (_isDisposed) return;

      final preferredIndex = _cameras.indexWhere(
        (c) => c.lensDirection == preferredDirection,
      );
      if (preferredIndex >= 0 && _controller == null) {
        _selectedCameraIndex = preferredIndex;
      }

      await _createAndInitController(_cameras[_selectedCameraIndex]);
    } finally {
      _isInitializing = false;
    }
  }

  /// 切换前后摄像头；返回是否真正切换成功（失败但恢复原摄像头时返回 false）。
  Future<bool> switchCamera() {
    return _runSerialized(_switchCameraInternal);
  }

  Future<bool> _switchCameraInternal() async {
    if (_cameras.length < 2 || _isInitializing || _isDisposed) return false;
    final prevIndex = _selectedCameraIndex;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    _isInitializing = true;
    try {
      await _createAndInitController(_cameras[_selectedCameraIndex]);
      return true;
    } catch (_) {
      _selectedCameraIndex = prevIndex;
      try {
        await _createAndInitController(_cameras[prevIndex]);
        return false;
      } catch (_) {
        rethrow;
      }
    } finally {
      _isInitializing = false;
    }
  }

  /// 计算下一档闪光灯模式：关闭 -> 自动 -> 强制闪光 -> 常亮补光（暗处/隧道/地下室）-> 关闭。
  static FlashMode nextFlashMode(FlashMode current) {
    return switch (current) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.torch,
      FlashMode.torch => FlashMode.off,
    };
  }

  /// 循环切换闪光灯/补光灯模式（关闭 -> 自动 -> 强制闪光 -> 常亮补光 -> 关闭）。
  Future<FlashMode> cycleFlashMode() async {
    final next = nextFlashMode(_flashMode);
    final ctrl = _controller;
    if (ctrl != null && ctrl.value.isInitialized) {
      try {
        await ctrl.setFlashMode(next);
        _flashMode = next;
      } catch (_) {
        // 若机型不支持常亮补光，自动跳过回到关闭，避免卡在 always 无法切换
        if (next == FlashMode.torch) {
          try {
            await ctrl.setFlashMode(FlashMode.off);
            _flashMode = FlashMode.off;
          } catch (_) {}
        }
      }
    } else {
      _flashMode = next;
    }
    return _flashMode;
  }

  /// 触摸对焦与测光（入参为归一化 `[0.0, 1.0]` 屏幕坐标）。
  Future<void> setFocusAndExposurePoint(Offset normalizedPoint) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final clamped = Offset(
      normalizedPoint.dx.clamp(0.0, 1.0),
      normalizedPoint.dy.clamp(0.0, 1.0),
    );
    try {
      await ctrl.setFocusPoint(clamped);
      await ctrl.setExposurePoint(clamped);
    } catch (_) {
      // 部分设备不支持手动测光点，安全忽略
    }
  }

  /// 双指变焦。
  Future<double> setZoomLevel(double targetZoom) async {
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return _currentZoom;
    final clamped = targetZoom.clamp(_minZoom, _maxZoom);
    try {
      await ctrl.setZoomLevel(clamped);
      _currentZoom = clamped;
    } catch (_) {
      // 忽略超出硬件范围的变焦请求
    }
    return _currentZoom;
  }

  /// 执行高清拍照并返回临时照片文件。
  Future<XFile> takePicture() {
    return _runSerialized(() async {
      final ctrl = _controller;
      if (ctrl == null || !ctrl.value.isInitialized) {
        throw CameraException('NOT_READY', '相机尚未就绪');
      }
      return ctrl.takePicture();
    });
  }

  /// 应用退到后台时安全释放相机，杜绝返回前台黑屏。
  Future<void> releaseForBackground() {
    return _runSerialized(_releaseInternal);
  }

  Future<void> _releaseInternal() async {
    final prev = _controller;
    _controller = null;
    if (prev != null) {
      await prev.dispose();
    }
  }

  /// 应用回到前台时安全重建相机。
  Future<void> resumeFromBackground() {
    return _runSerialized(_resumeInternal);
  }

  Future<void> _resumeInternal() async {
    if (_isDisposed) return;
    if (_cameras.isEmpty) {
      await _initializeInternal(
        preferredDirection: CameraLensDirection.back,
      );
      return;
    }
    if (_controller == null || !_controller!.value.isInitialized) {
      _isInitializing = true;
      try {
        await _createAndInitController(_cameras[_selectedCameraIndex]);
      } finally {
        _isInitializing = false;
      }
    }
  }

  /// 计算相机初始化时的默认变焦倍率：优先使用主摄 `1.0x`（并钳制到设备支持的 `[minZoom, maxZoom]`），
  /// 避免超广角机型（`minZoom = 0.5 / 0.6`）启动时 UI 误显示为 `0.6x`。
  static double resolveInitialZoom({
    required double minZoom,
    required double maxZoom,
  }) {
    final safeMin = minZoom.isFinite && minZoom > 0 ? minZoom : 1.0;
    final safeMax =
        maxZoom.isFinite && maxZoom >= safeMin ? maxZoom : safeMin;
    return 1.0.clamp(safeMin, safeMax);
  }

  Future<void> _createAndInitController(CameraDescription camera) async {
    final old = _controller;
    _controller = null;
    if (old != null) {
      await old.dispose();
    }

    final next = CameraController(
      camera,
      ResolutionPreset.max,
      enableAudio: false,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await next.initialize();
    } catch (_) {
      await next.dispose();
      rethrow;
    }
    if (_isDisposed) {
      await next.dispose();
      return;
    }

    try {
      _minZoom = await next.getMinZoomLevel();
      _maxZoom = await next.getMaxZoomLevel();
      final initialZoom = resolveInitialZoom(
        minZoom: _minZoom,
        maxZoom: _maxZoom,
      );
      _currentZoom = initialZoom;
      try {
        await next.setZoomLevel(initialZoom);
      } catch (_) {}
    } catch (_) {
      _minZoom = 1.0;
      _maxZoom = 1.0;
      _currentZoom = 1.0;
    }

    try {
      await next.setFlashMode(_flashMode);
    } catch (_) {
      _flashMode = FlashMode.off;
    }

    _controller = next;
  }

  Future<void> dispose() async {
    _isDisposed = true;
    await _runSerialized(_releaseInternal);
  }
}
