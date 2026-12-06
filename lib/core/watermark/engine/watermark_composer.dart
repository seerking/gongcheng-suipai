import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../models/watermark_models.dart';
import 'watermark_canvas_drawer.dart';

/// 离屏水印合成结果。
class WatermarkComposeResult {
  const WatermarkComposeResult({
    required this.outputPath,
    required this.width,
    required this.height,
    required this.elapsedMs,
  });

  final String outputPath;
  final int width;
  final int height;
  final int elapsedMs;
}

/// 纯 `dart:ui` `PictureRecorder` 离屏水印合成器（严格遵守红线 1、2、4、7）。
///
/// - 严禁依赖 `BuildContext` 与 `RepaintBoundary.toImage()`。
/// - 原图最长边超过 3000px 时自动等比降采样至 <= 3000px。
/// - 所有 `ui.ImmutableBuffer`、`ui.ImageDescriptor`、`ui.Codec`、`ui.Image`、`ui.Picture`
///   均在 `try-finally` 中显式 `.dispose()` 释放。
class WatermarkComposer {
  const WatermarkComposer({
    this.drawer = const WatermarkCanvasDrawer(),
  });

  /// 遵守红线 4（<= 3000px）：默认将成品最长边控制在 2400px（仍为 430 万像素高清工程图），
  /// 相比 3000px 可减少约 36% 像素与 RGBA 传输体积，大幅提升后台合成速度并降低连拍内存峰值。
  static const int maxLongSidePx = 2400;
  static const MethodChannel _encoderChannel =
      MethodChannel('com.seerking.gongcheng_suipai/image_encoder');

  final WatermarkCanvasDrawer drawer;

  /// 读取原图文件、离屏合成水印并输出成品图（Android 上通过原生 Bitmap 高速输出 JPEG）。
  ///
  /// - [targetAspectRatio]：可选目标长宽比（按长边/短边表示，如 `4 / 3` 表示竖图 3:4、横图 4:3 居中裁切）。
  /// - [desiredLandscapeQuarterTurns]：当用户横握手机（1=左横，3=右横）而原图仍为竖图时，自动旋转为正向横图。
  Future<WatermarkComposeResult> composeFromFile({
    required String sourceImagePath,
    required String outputImagePath,
    required WatermarkTemplateConfig config,
    required WatermarkRenderContext renderContext,
    int maxLongSide = maxLongSidePx,
    int jpegQuality = 92,
    double? targetAspectRatio,
    int desiredLandscapeQuarterTurns = 0,
  }) async {
    final sourceFile = File(sourceImagePath);
    if (!await sourceFile.exists()) {
      throw FileSystemException('原图文件不存在', sourceImagePath);
    }
    final bytes = await sourceFile.readAsBytes();
    return composeFromBytes(
      sourceBytes: bytes,
      outputImagePath: outputImagePath,
      config: config,
      renderContext: renderContext,
      maxLongSide: maxLongSide,
      jpegQuality: jpegQuality,
      targetAspectRatio: targetAspectRatio,
      desiredLandscapeQuarterTurns: desiredLandscapeQuarterTurns,
    );
  }

  /// 从图片字节离屏合成带水印照片并落盘。
  Future<WatermarkComposeResult> composeFromBytes({
    required Uint8List sourceBytes,
    required String outputImagePath,
    required WatermarkTemplateConfig config,
    required WatermarkRenderContext renderContext,
    int maxLongSide = maxLongSidePx,
    int jpegQuality = 92,
    double? targetAspectRatio,
    int desiredLandscapeQuarterTurns = 0,
  }) async {
    final stopwatch = Stopwatch()..start();

    ui.ImmutableBuffer? srcBuffer;
    ui.ImageDescriptor? srcDescriptor;
    ui.Codec? srcCodec;
    ui.Image? srcImage;

    ui.Codec? logoCodec;
    ui.Image? logoImage;

    ui.Picture? picture;
    ui.Image? composedImage;

    try {
      // 1. 解析原始尺寸，遵守红线 4：最长边超过 3000px 时等比降采样。
      srcBuffer = await ui.ImmutableBuffer.fromUint8List(sourceBytes);
      srcDescriptor = await ui.ImageDescriptor.encoded(srcBuffer);
      final rawW = srcDescriptor.width;
      final rawH = srcDescriptor.height;

      // 尺寸读取完成后立即释放描述符与缓冲，避免与后续解码的像素数据同时驻留。
      srcDescriptor.dispose();
      srcDescriptor = null;
      srcBuffer.dispose();
      srcBuffer = null;

      int? targetWidth;
      int? targetHeight;
      if (math.max(rawW, rawH) > maxLongSide) {
        if (rawW >= rawH) {
          targetWidth = maxLongSide;
        } else {
          targetHeight = maxLongSide;
        }
      }

      srcCodec = await ui.instantiateImageCodec(
        sourceBytes,
        targetWidth: targetWidth,
        targetHeight: targetHeight,
      );
      final srcFrame = await srcCodec.getNextFrame();
      srcImage = srcFrame.image;

      // 2. 可选加载企业/工程 LOGO（同样降采样并纳入 try-finally 释放）。
      final logoPath = renderContext.logoPath;
      if (config.logoConfig.visible &&
          logoPath != null &&
          logoPath.trim().isNotEmpty) {
        final logoFile = File(logoPath);
        if (await logoFile.exists()) {
          // LOGO 损坏/格式不支持不应让整张照片合成失败：失败时按“无 LOGO”继续。
          try {
            final logoBytes = await logoFile.readAsBytes();
            logoCodec = await ui.instantiateImageCodec(
              logoBytes,
              targetWidth: 512,
              allowUpscaling: false,
            );
            final logoFrame = await logoCodec.getNextFrame();
            logoImage = logoFrame.image;
          } catch (_) {
            logoImage?.dispose();
            logoImage = null;
            logoCodec?.dispose();
            logoCodec = null;
          }
        }
      }

      // 3. 精准对齐照片方向与物理握持方向（支持 0° / 90° / 180° 倒置 / 270° 四向，与预览 100% 一致）：
      // - 安卓相机传感器原生为横置，竖屏拍照时 CameraX 会写入 EXIF=6，Skia 解码后 srcImage 为竖图。
      // - 当手机方向锁定在竖屏 UI 而用户物理横握/倒置手机时，previewTurns 为 1/2/3；
      //   此时按预览旋转角的逆角 (4 - previewTurns) % 4 将底图转正，再绘制正向水印。
      final srcW = srcImage.width.toDouble();
      final srcH = srcImage.height.toDouble();
      final previewTurns = desiredLandscapeQuarterTurns % 4;
      int applyTurns = 0;
      if (previewTurns != 0) {
        final photoCanvasTurns = (4 - previewTurns) % 4;
        if (photoCanvasTurns == 2) {
          // 180° 倒置：直接旋转 180° 转正
          applyTurns = 2;
        } else if (srcW < srcH) {
          // 90° / 270° 横握：若解码后仍为竖图（说明未自动横屏落盘），则旋转为正向横图
          applyTurns = photoCanvasTurns;
        }
      }

      final rotatedW = (applyTurns == 1 || applyTurns == 3) ? srcH : srcW;
      final rotatedH = (applyTurns == 1 || applyTurns == 3) ? srcW : srcH;

      // 4. 若指定目标比例（如 4:3），按居中无变形裁切计算输出画布尺寸。
      double outW = rotatedW;
      double outH = rotatedH;
      if (targetAspectRatio != null && targetAspectRatio > 0) {
        final normalizedRatio = rotatedW >= rotatedH
            ? targetAspectRatio
            : (1.0 / targetAspectRatio);
        final currentRatio = rotatedW / rotatedH;
        if ((currentRatio - normalizedRatio).abs() > 0.01) {
          if (currentRatio > normalizedRatio) {
            outW = rotatedH * normalizedRatio;
            outH = rotatedH;
          } else {
            outW = rotatedW;
            outH = rotatedW / normalizedRatio;
          }
        }
      }

      final width = outW.round().clamp(1, maxLongSide);
      final height = outH.round().clamp(1, maxLongSide);
      final canvasSize = ui.Size(width.toDouble(), height.toDouble());

      // 5. 使用 PictureRecorder + Canvas 绘制原图（含方向与 4:3 裁切）及同一份 WatermarkCanvasDrawer。
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        ui.Rect.fromLTWH(0, 0, canvasSize.width, canvasSize.height),
      );

      canvas.save();
      canvas.translate(canvasSize.width / 2.0, canvasSize.height / 2.0);
      if (applyTurns != 0) {
        canvas.rotate(applyTurns * math.pi / 2.0);
      }
      canvas.drawImage(
        srcImage,
        ui.Offset(-srcW / 2.0, -srcH / 2.0),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      canvas.restore();

      drawer.draw(
        canvas: canvas,
        canvasSize: canvasSize,
        config: config,
        context: renderContext,
        logoImage: logoImage,
      );

      picture = recorder.endRecording();
      composedImage = await picture.toImage(width, height);

      // 成品已栅格化，尽早释放源图、LOGO 与画布资源，降低 JPEG 编码阶段的内存峰值。
      picture.dispose();
      picture = null;
      srcImage.dispose();
      srcImage = null;
      srcCodec.dispose();
      srcCodec = null;
      logoImage?.dispose();
      logoImage = null;
      logoCodec?.dispose();
      logoCodec = null;

      // 4. 输出成品文件（Android 走原生 mmap + Bitmap 高速 JPEG 编码并回写 EXIF，非 Android/测试环境回退 PNG）。
      await _writeComposedImage(
        image: composedImage,
        outputPath: outputImagePath,
        jpegQuality: jpegQuality,
        renderContext: renderContext,
      );

      stopwatch.stop();
      return WatermarkComposeResult(
        outputPath: outputImagePath,
        width: width,
        height: height,
        elapsedMs: stopwatch.elapsedMilliseconds,
      );
    } finally {
      // 红线 4：严格释放所有原生图像与图形资源，防止连拍内存泄漏。
      composedImage?.dispose();
      picture?.dispose();
      logoImage?.dispose();
      logoCodec?.dispose();
      srcImage?.dispose();
      srcCodec?.dispose();
      srcDescriptor?.dispose();
      srcBuffer?.dispose();
    }
  }

  /// 生成一张纯内存测试底图（用于阶段 2 调试页无相机时的横图/竖图压测）。
  Future<Uint8List> generateTestPhotoBytes({
    required int width,
    required int height,
    String? title,
  }) async {
    ui.Picture? picture;
    ui.Image? image;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      );

      final gradient = ui.Gradient.linear(
        ui.Offset.zero,
        ui.Offset(width.toDouble(), height.toDouble()),
        const <ui.Color>[
          ui.Color(0xFF1E3A5F),
          ui.Color(0xFF2E5B88),
          ui.Color(0xFF3E7B9C),
        ],
        const <double>[0.0, 0.55, 1.0],
      );
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        ui.Paint()..shader = gradient,
      );

      // 绘制参考网格线便于肉眼比对预览与成品的位置一致性
      final gridPaint = ui.Paint()
        ..color = const ui.Color(0x33FFFFFF)
        ..strokeWidth = math.max(1.0, math.min(width, height) / 600.0);
      for (var i = 1; i < 6; i++) {
        final x = width * (i / 6.0);
        final y = height * (i / 6.0);
        canvas.drawLine(
          ui.Offset(x, 0),
          ui.Offset(x, height.toDouble()),
          gridPaint,
        );
        canvas.drawLine(
          ui.Offset(0, y),
          ui.Offset(width.toDouble(), y),
          gridPaint,
        );
      }

      if (title != null && title.isNotEmpty) {
        final fontSize = math.min(width, height) * 0.045;
        final builder = ui.ParagraphBuilder(
          ui.ParagraphStyle(
            textAlign: ui.TextAlign.center,
            fontSize: fontSize,
          ),
        )..pushStyle(
            ui.TextStyle(
              color: const ui.Color(0xAAFFFFFF),
              fontSize: fontSize,
              fontWeight: ui.FontWeight.w600,
            ),
          );
        builder.addText(title);
        final paragraph = builder.build()
          ..layout(ui.ParagraphConstraints(width: width.toDouble()));
        canvas.drawParagraph(
          paragraph,
          ui.Offset(0, height * 0.12),
        );
        paragraph.dispose();
      }

      picture = recorder.endRecording();
      image = await picture.toImage(width, height);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Failed to encode test photo bytes.');
      }
      return byteData.buffer.asUint8List();
    } finally {
      image?.dispose();
      picture?.dispose();
    }
  }

  Future<void> _writeComposedImage({
    required ui.Image image,
    required String outputPath,
    required int jpegQuality,
    required WatermarkRenderContext renderContext,
  }) async {
    final outFile = File(outputPath);
    if (!await outFile.parent.exists()) {
      await outFile.parent.create(recursive: true);
    }

    if (Platform.isAndroid) {
      final width = image.width;
      final height = image.height;
      final rgbaData =
          await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (rgbaData == null) {
        throw StateError('Failed to extract RGBA bytes from composed image.');
      }

      final exifArgs = <String, Object?>{
        'shootTimeMs': renderContext.shootTime.millisecondsSinceEpoch,
        if (renderContext.wgs84Lat != null && renderContext.wgs84Lng != null) ...{
          'wgs84Lat': renderContext.wgs84Lat,
          'wgs84Lng': renderContext.wgs84Lng,
        },
      };

      // 优先通过临时 RGBA 文件交接给 Android 原生 FileChannel.map，避免 27MB 跨端 MethodChannel
      // 与 JVM ByteArray 双重拷贝导致的 >100MB 内存尖峰。
      final tempRgbaFile = File('$outputPath.rgba.tmp');
      try {
        final view = rgbaData.buffer.asUint8List(
          rgbaData.offsetInBytes,
          rgbaData.lengthInBytes,
        );
        await tempRgbaFile.writeAsBytes(view, flush: false);

        await _encoderChannel.invokeMethod<String>(
          'encodeRgbaFileToJpeg',
          <String, Object?>{
            'rgbaPath': tempRgbaFile.path,
            'width': width,
            'height': height,
            'quality': jpegQuality,
            'outputPath': outputPath,
            ...exifArgs,
          },
        );
        return;
      } on MissingPluginException {
        // 单元测试或旧原生端：继续尝试旧通道或回退 PNG
      } on PlatformException {
        // 回退下方兜底
      } finally {
        try {
          if (await tempRgbaFile.exists()) {
            await tempRgbaFile.delete();
          }
        } catch (_) {}
      }

      try {
        await _encoderChannel.invokeMethod<String>(
          'encodeRgbaToJpeg',
          <String, Object?>{
            'rgbaBytes': rgbaData.buffer.asUint8List(
              rgbaData.offsetInBytes,
              rgbaData.lengthInBytes,
            ),
            'width': width,
            'height': height,
            'quality': jpegQuality,
            'outputPath': outputPath,
            ...exifArgs,
          },
        );
        return;
      } on MissingPluginException {
        // 单元测试等无原生通道环境自动回退 PNG 写入
      } on PlatformException {
        // 原生 JPEG 编码失败时兜底回退 PNG 写入，避免照片丢失
      }
    }

    final pngData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (pngData == null) {
      throw StateError('Failed to encode composed image.');
    }
    await outFile.writeAsBytes(pngData.buffer.asUint8List(), flush: true);
  }
}
