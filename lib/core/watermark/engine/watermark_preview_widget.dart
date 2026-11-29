import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../models/watermark_models.dart';
import 'watermark_canvas_drawer.dart';

/// 实时水印预览组件：通过 `CustomPaint` 调用同一份 `WatermarkCanvasDrawer`（遵守红线 1、4）。
class WatermarkPreviewWidget extends StatefulWidget {
  const WatermarkPreviewWidget({
    super.key,
    required this.config,
    required this.renderContext,
    this.drawer = const WatermarkCanvasDrawer(),
  });

  final WatermarkTemplateConfig config;
  final WatermarkRenderContext renderContext;
  final WatermarkCanvasDrawer drawer;

  @override
  State<WatermarkPreviewWidget> createState() => _WatermarkPreviewWidgetState();
}

class _WatermarkPreviewWidgetState extends State<WatermarkPreviewWidget> {
  ui.Image? _logoImage;
  String? _loadedLogoPath;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _syncLogoImage();
  }

  @override
  void didUpdateWidget(covariant WatermarkPreviewWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.renderContext.logoPath != widget.renderContext.logoPath) {
      _syncLogoImage();
    }
  }

  Future<void> _syncLogoImage() async {
    final path = widget.renderContext.logoPath;
    if (path == _loadedLogoPath) return;

    final token = ++_loadToken;
    _loadedLogoPath = path;

    if (path == null || path.trim().isEmpty) {
      _replaceLogoImage(null);
      return;
    }

    final file = File(path);
    if (!await file.exists()) {
      if (token == _loadToken) {
        _replaceLogoImage(null);
      }
      return;
    }

    ui.Codec? codec;
    try {
      final bytes = await file.readAsBytes();
      codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 512,
        allowUpscaling: false,
      );
      final frame = await codec.getNextFrame();
      if (!mounted || token != _loadToken) {
        frame.image.dispose();
        return;
      }
      _replaceLogoImage(frame.image);
    } catch (_) {
      if (mounted && token == _loadToken) {
        _replaceLogoImage(null);
      }
    } finally {
      codec?.dispose();
    }
  }

  void _replaceLogoImage(ui.Image? next) {
    final previous = _logoImage;
    if (mounted) {
      setState(() {
        _logoImage = next;
      });
    } else {
      _logoImage = next;
      next?.dispose();
    }
    previous?.dispose();
  }

  @override
  void dispose() {
    _loadToken++;
    _logoImage?.dispose();
    _logoImage = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _WatermarkCustomPainter(
          drawer: widget.drawer,
          config: widget.config,
          renderContext: widget.renderContext,
          logoImage: _logoImage,
        ),
      ),
    );
  }
}

class _WatermarkCustomPainter extends CustomPainter {
  const _WatermarkCustomPainter({
    required this.drawer,
    required this.config,
    required this.renderContext,
    required this.logoImage,
  });

  final WatermarkCanvasDrawer drawer;
  final WatermarkTemplateConfig config;
  final WatermarkRenderContext renderContext;
  final ui.Image? logoImage;

  @override
  void paint(Canvas canvas, Size size) {
    drawer.draw(
      canvas: canvas,
      canvasSize: size,
      config: config,
      context: renderContext,
      logoImage: logoImage,
    );
  }

  @override
  bool shouldRepaint(covariant _WatermarkCustomPainter oldDelegate) {
    return oldDelegate.config != config ||
        oldDelegate.renderContext != renderContext ||
        oldDelegate.logoImage != logoImage;
  }
}
