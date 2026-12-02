import 'dart:math' as math;
import 'dart:ui' as ui;

import '../models/watermark_models.dart';

/// 水印绘制后的实际画布边界，供预览交互与模板配置器复用。
class WatermarkPanelBounds {
  const WatermarkPanelBounds({
    required this.rect,
    required this.scaleFactor,
  });

  final ui.Rect rect;
  final double scaleFactor;
}

/// 纯 `dart:ui` Canvas 统一水印绘制核心（严格遵守红线 1、2、7，严禁依赖 BuildContext 与 Widget 树）。
///
/// - 实时预览：`WatermarkPreviewWidget` 通过 `CustomPaint` 调用本类。
/// - 后台合成：`WatermarkComposer` 通过 `ui.PictureRecorder` + `ui.Canvas` 调用本类。
class WatermarkCanvasDrawer {
  const WatermarkCanvasDrawer();

  /// 在指定画布上绘制工程水印，返回实际绘制的水印面板边界。
  WatermarkPanelBounds draw({
    required ui.Canvas canvas,
    required ui.Size canvasSize,
    required WatermarkTemplateConfig config,
    required WatermarkRenderContext context,
    ui.Image? logoImage,
  }) {
    if (canvasSize.width <= 0 || canvasSize.height <= 0) {
      return const WatermarkPanelBounds(rect: ui.Rect.zero, scaleFactor: 1.0);
    }

    final isLandscape = canvasSize.width > canvasSize.height;
    final layout = config.layoutForOrientation(isLandscape: isLandscape);
    final style = config.style;

    // 红线 2：所有字号、边距、圆角基于基准短边 1080.0 等比缩放。
    final baseShortSide =
        config.baseShortSide > 0 ? config.baseShortSide : 1080.0;
    final shortSide = math.min(canvasSize.width, canvasSize.height);
    final scaleFactor = (shortSide / baseShortSide) * layout.scale;

    final padding = style.padding * scaleFactor;
    final borderRadius = style.borderRadius * scaleFactor;
    final titleFontSize = style.titleFontSize * scaleFactor;
    final baseFontSize = style.baseFontSize * scaleFactor;
    final rowGap = 8.0 * scaleFactor;
    final headerVerticalPad = padding * 0.72;

    final visibleFields = config.fields.where((f) => f.visible).toList();
    WatermarkField? headerField;
    final bodyFields = <WatermarkField>[];
    for (final field in visibleFields) {
      if (field.isHeader && headerField == null) {
        headerField = field;
      } else {
        bodyFields.add(field);
      }
    }

    final hasLogo = config.logoConfig.visible && logoImage != null;
    final logoSize = hasLogo ? config.logoConfig.size * scaleFactor : 0.0;
    final logoGap = hasLogo ? 14.0 * scaleFactor : 0.0;

    // 面板最大宽度由归一化 maxWidth 控制，自动折行防止超长文本溢出。
    final maxPanelWidth = (canvasSize.width * layout.maxWidth)
        .clamp(120.0 * scaleFactor, canvasSize.width);
    final innerMaxWidth = math.max(40.0, maxPanelWidth - padding * 2);

    List<ui.Shadow>? buildShadowsFor(ui.Color textColor) {
      if (!style.textShadow) return null;
      final isDarkText = textColor.computeLuminance() < 0.35;
      final baseShadow = isDarkText
          ? const ui.Color(0xB3FFFFFF)
          : const ui.Color(0xCC000000);
      return <ui.Shadow>[
        ui.Shadow(
          color: _applyOpacity(baseShadow, layout.opacity),
          offset: ui.Offset(1.5 * scaleFactor, 1.5 * scaleFactor),
          blurRadius: 3.5 * scaleFactor,
        ),
      ];
    }

    // 1. 排版标题栏（支持自动折行 + 顶部 LOGO 避让）
    // 所有 Paragraph 均持有原生排版资源，绘制完成后统一 dispose，避免预览每秒重绘时持续占用内存。
    final paragraphs = <ui.Paragraph>[];
    ui.Paragraph? headerParagraph;
    var headerHeight = 0.0;
    final logoInHeader = hasLogo &&
        (config.logoConfig.position == WatermarkLogoPosition.topLeft ||
            config.logoConfig.position == WatermarkLogoPosition.topRight);

    if (headerField != null) {
      final headerValue = context.resolveFieldValue(headerField).trim();
      final headerText = headerValue.isEmpty ? '未命名工程' : headerValue;
      final headerTextWidth = logoInHeader
          ? math.max(40.0, innerMaxWidth - logoSize - logoGap)
          : innerMaxWidth;

      headerParagraph = _buildParagraph(
        text: headerText,
        color: _applyOpacity(style.textColor, layout.opacity),
        fontSize: titleFontSize,
        fontWeight: ui.FontWeight.w700,
        lineHeight: style.lineSpacing,
        shadows: buildShadowsFor(style.textColor),
        maxWidth: headerTextWidth,
        textAlign: ui.TextAlign.center,
      );
      paragraphs.add(headerParagraph);

      final textHeight = headerParagraph.height;
      final contentHeight =
          logoInHeader ? math.max(textHeight, logoSize) : textHeight;
      headerHeight = contentHeight + headerVerticalPad * 2;
    } else if (logoInHeader) {
      headerHeight = logoSize + headerVerticalPad * 2;
    }

    // 2. 排版正文每一行（长文本按 maxWidth 自动折行并动态撑开底板高度）
    //    施工单位 / 监理单位作为重点项：采用与工程名称同款通栏蓝色背景条 + 纯白加粗略大字号。
    final hdrColor = _applyOpacity(style.headerColor, layout.opacity);
    final enableUnitBand = hdrColor.a > 0;
    final unitFontSize = baseFontSize * 1.12;
    final logoInFooter = hasLogo && !logoInHeader;
    final bodyTextWidth = logoInFooter
        ? math.max(40.0, innerMaxWidth - logoSize - logoGap)
        : innerMaxWidth;

    final runs = <({bool isHighlight, List<ui.Paragraph> paragraphs})>[];

    for (final field in bodyFields) {
      final rawValue = context.resolveFieldValue(field).trim();
      if (rawValue.isEmpty) continue;

      final isUnitField = field.fieldKey == 'contractor_unit' ||
          field.fieldKey == 'supervisor_unit';
      final isHighlight = enableUnitBand && isUnitField;

      final labelBaseColor = isHighlight ? style.textColor : style.bodyTextColor;
      final valueBaseColor = isHighlight ? style.textColor : style.bodyTextColor;
      final labelPrefix =
          field.label.trim().isEmpty ? '' : '${field.label.trim()}：';
      final paragraph = _buildLabelValueParagraph(
        label: labelPrefix,
        value: rawValue,
        labelColor: _applyOpacity(labelBaseColor, layout.opacity),
        valueColor: _applyOpacity(valueBaseColor, layout.opacity),
        fontSize: isHighlight ? unitFontSize : baseFontSize,
        fontWeight: isHighlight ? ui.FontWeight.w600 : style.fontWeight,
        lineHeight: style.lineSpacing,
        labelShadows: buildShadowsFor(labelBaseColor),
        valueShadows: buildShadowsFor(valueBaseColor),
        maxWidth: bodyTextWidth,
      );
      paragraphs.add(paragraph);

      if (runs.isNotEmpty && runs.last.isHighlight == isHighlight) {
        runs.last.paragraphs.add(paragraph);
      } else {
        runs.add((isHighlight: isHighlight, paragraphs: <ui.Paragraph>[paragraph]));
      }
    }

    final unitBandPad = padding * 0.62;
    final innerRunPad = padding * 0.68;
    var bodySectionHeight = 0.0;
    final runMetrics = <({
      bool isHighlight,
      List<ui.Paragraph> paragraphs,
      double topPad,
      double bottomPad,
      double height,
    })>[];

    for (var i = 0; i < runs.length; i++) {
      final run = runs[i];
      var textH = 0.0;
      for (final p in run.paragraphs) {
        textH += p.height;
      }
      if (run.paragraphs.length > 1) {
        textH += rowGap * (run.paragraphs.length - 1);
      }
      final topPad = run.isHighlight
          ? unitBandPad
          : (i == 0 ? padding : innerRunPad);
      final bottomPad = run.isHighlight
          ? unitBandPad
          : (i == runs.length - 1 ? padding : innerRunPad);
      final h = textH + topPad + bottomPad;
      runMetrics.add((
        isHighlight: run.isHighlight,
        paragraphs: run.paragraphs,
        topPad: topPad,
        bottomPad: bottomPad,
        height: h,
      ));
      bodySectionHeight += h;
    }

    if (logoInFooter) {
      bodySectionHeight = math.max(bodySectionHeight, logoSize + padding * 2);
    }

    final totalHeight = math.min(
      canvasSize.height,
      headerHeight + bodySectionHeight,
    );
    final panelWidth = maxPanelWidth;

    // 3. 计算最终面板位置并执行 [0, canvasSize] 边界钳制，严禁越界。
    final origin = _resolveClampedOrigin(
      canvasSize: canvasSize,
      panelSize: ui.Size(panelWidth, totalHeight),
      layout: layout,
    );
    final panelRect = ui.Rect.fromLTWH(
      origin.dx,
      origin.dy,
      panelWidth,
      totalHeight,
    );

    canvas.save();

    // 4. 统一裁剪到面板圆角区域内，标题/单位栏与内容段底色各自独立绘制，避免叠加串色或溢出底板
    final panelRRect = ui.RRect.fromRectAndRadius(
      panelRect,
      ui.Radius.circular(borderRadius),
    );
    canvas.clipRRect(panelRRect);

    final bgColor = _applyOpacity(style.backgroundColor, layout.opacity);
    final bandPaint = ui.Paint()..isAntiAlias = false;

    if (headerHeight > 0) {
      final effectiveHeaderBg = hdrColor.a > 0 ? hdrColor : bgColor;
      if (effectiveHeaderBg.a > 0) {
        final headerRect = ui.Rect.fromLTWH(
          panelRect.left,
          panelRect.top,
          panelRect.width,
          headerHeight,
        );
        canvas.drawRect(headerRect, bandPaint..color = effectiveHeaderBg);
      }
    }

    // 5. 绘制标题文字与顶部 LOGO（顶部 LOGO 不依赖标题文字是否存在）
    final isLogoLeft =
        logoInHeader && config.logoConfig.position == WatermarkLogoPosition.topLeft;
    final isLogoRight =
        logoInHeader && config.logoConfig.position == WatermarkLogoPosition.topRight;

    if (headerParagraph != null) {
      final textLeft = panelRect.left + padding + (isLogoLeft ? logoSize + logoGap : 0.0);
      final textTop =
          panelRect.top + (headerHeight - headerParagraph.height) / 2.0;
      canvas.drawParagraph(headerParagraph, ui.Offset(textLeft, textTop));
    }

    if (logoInHeader) {
      final logoLeft = isLogoRight
          ? panelRect.right - padding - logoSize
          : panelRect.left + padding;
      final logoTop = panelRect.top + (headerHeight - logoSize) / 2.0;
      _drawLogo(
        canvas: canvas,
        logoImage: logoImage,
        targetRect: ui.Rect.fromLTWH(logoLeft, logoTop, logoSize, logoSize),
        opacity: config.logoConfig.opacity * layout.opacity,
      );
    }

    // 6. 绘制正文行（内容段与施工/监理单位重点条背景各自独立绘制）与底部 LOGO
    if (runMetrics.isNotEmpty || logoInFooter) {
      final isLogoBottomLeft = logoInFooter &&
          config.logoConfig.position == WatermarkLogoPosition.bottomLeft;
      final isLogoBottomRight = logoInFooter &&
          config.logoConfig.position == WatermarkLogoPosition.bottomRight;

      final textLeft =
          panelRect.left + padding + (isLogoBottomLeft ? logoSize + logoGap : 0.0);
      var sectionTop = panelRect.top + headerHeight;

      for (final run in runMetrics) {
        final runBg = run.isHighlight ? hdrColor : bgColor;
        if (runBg.a > 0) {
          final bandRect = ui.Rect.fromLTWH(
            panelRect.left,
            sectionTop,
            panelRect.width,
            run.height,
          );
          canvas.drawRect(bandRect, bandPaint..color = runBg);
        }

        var cursorY = sectionTop + run.topPad;
        for (final paragraph in run.paragraphs) {
          canvas.drawParagraph(paragraph, ui.Offset(textLeft, cursorY));
          cursorY += paragraph.height + rowGap;
        }
        sectionTop += run.height;
      }

      if (panelRect.bottom > sectionTop && bgColor.a > 0) {
        final trailingRect = ui.Rect.fromLTWH(
          panelRect.left,
          sectionTop,
          panelRect.width,
          panelRect.bottom - sectionTop,
        );
        canvas.drawRect(trailingRect, bandPaint..color = bgColor);
      }

      if (logoInFooter) {
        final logoLeft = isLogoBottomRight
            ? panelRect.right - padding - logoSize
            : panelRect.left + padding;
        final logoTop = panelRect.bottom - padding - logoSize;
        _drawLogo(
          canvas: canvas,
          logoImage: logoImage,
          targetRect: ui.Rect.fromLTWH(logoLeft, logoTop, logoSize, logoSize),
          opacity: config.logoConfig.opacity * layout.opacity,
        );
      }
    }

    canvas.restore();

    // 绘制（含 drawParagraph）已把文字内容记录到画布，可直接释放原生排版资源。
    for (final paragraph in paragraphs) {
      paragraph.dispose();
    }

    return WatermarkPanelBounds(
      rect: panelRect,
      scaleFactor: scaleFactor,
    );
  }

  /// 根据九宫格锚点与归一化坐标计算面板左上角位置，并钳制在画布内部。
  ui.Offset _resolveClampedOrigin({
    required ui.Size canvasSize,
    required ui.Size panelSize,
    required WatermarkLayout layout,
  }) {
    final maxLeft = math.max(0.0, canvasSize.width - panelSize.width);
    final maxTop = math.max(0.0, canvasSize.height - panelSize.height);

    double left = canvasSize.width * layout.x;
    double top = canvasSize.height * layout.y;

    switch (layout.anchor) {
      case WatermarkAnchor.topCenter:
      case WatermarkAnchor.center:
      case WatermarkAnchor.bottomCenter:
        left = (canvasSize.width - panelSize.width) / 2.0;
        break;
      case WatermarkAnchor.topRight:
      case WatermarkAnchor.centerRight:
      case WatermarkAnchor.bottomRight:
        if (layout.x <= 0.04 || left + panelSize.width > canvasSize.width) {
          left = maxLeft;
        }
        break;
      case WatermarkAnchor.topLeft:
      case WatermarkAnchor.centerLeft:
      case WatermarkAnchor.bottomLeft:
        break;
    }

    switch (layout.anchor) {
      case WatermarkAnchor.centerLeft:
      case WatermarkAnchor.center:
      case WatermarkAnchor.centerRight:
        top = (canvasSize.height - panelSize.height) / 2.0;
        break;
      case WatermarkAnchor.bottomLeft:
      case WatermarkAnchor.bottomCenter:
      case WatermarkAnchor.bottomRight:
        if (layout.y <= 0.04 || top + panelSize.height > canvasSize.height) {
          top = maxTop;
        }
        break;
      case WatermarkAnchor.topLeft:
      case WatermarkAnchor.topCenter:
      case WatermarkAnchor.topRight:
        break;
    }

    return ui.Offset(
      left.clamp(0.0, maxLeft),
      top.clamp(0.0, maxTop),
    );
  }

  ui.Paragraph _buildParagraph({
    required String text,
    required ui.Color color,
    required double fontSize,
    required ui.FontWeight fontWeight,
    required double lineHeight,
    required List<ui.Shadow>? shadows,
    required double maxWidth,
    ui.TextAlign textAlign = ui.TextAlign.left,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: textAlign,
        fontFamily: 'NotoSansSC',
        fontSize: fontSize,
        fontWeight: fontWeight,
        height: lineHeight,
      ),
    )..pushStyle(
        ui.TextStyle(
          color: color,
          fontFamily: 'NotoSansSC',
          fontSize: fontSize,
          fontWeight: fontWeight,
          height: lineHeight,
          shadows: shadows,
        ),
      );
    builder.addText(text);
    final paragraph = builder.build();
    paragraph.layout(ui.ParagraphConstraints(width: maxWidth));
    return paragraph;
  }

  ui.Paragraph _buildLabelValueParagraph({
    required String label,
    required String value,
    required ui.Color labelColor,
    required ui.Color valueColor,
    required double fontSize,
    required ui.FontWeight fontWeight,
    required double lineHeight,
    required List<ui.Shadow>? labelShadows,
    required List<ui.Shadow>? valueShadows,
    required double maxWidth,
  }) {
    final builder = ui.ParagraphBuilder(
      ui.ParagraphStyle(
        textAlign: ui.TextAlign.left,
        fontFamily: 'NotoSansSC',
        fontSize: fontSize,
        fontWeight: fontWeight,
        height: lineHeight,
      ),
    );

    if (label.isNotEmpty) {
      builder.pushStyle(
        ui.TextStyle(
          color: labelColor,
          fontFamily: 'NotoSansSC',
          fontSize: fontSize,
          fontWeight: ui.FontWeight.w600,
          height: lineHeight,
          shadows: labelShadows,
        ),
      );
      builder.addText(label);
      builder.pop();
    }

    builder.pushStyle(
      ui.TextStyle(
        color: valueColor,
        fontFamily: 'NotoSansSC',
        fontSize: fontSize,
        fontWeight: fontWeight,
        height: lineHeight,
        shadows: valueShadows,
      ),
    );
    builder.addText(value);
    builder.pop();

    final paragraph = builder.build();
    paragraph.layout(ui.ParagraphConstraints(width: maxWidth));
    return paragraph;
  }

  void _drawLogo({
    required ui.Canvas canvas,
    required ui.Image logoImage,
    required ui.Rect targetRect,
    required double opacity,
  }) {
    final imgW = logoImage.width.toDouble();
    final imgH = logoImage.height.toDouble();
    if (imgW <= 0 || imgH <= 0) return;

    final scale = math.min(targetRect.width / imgW, targetRect.height / imgH);
    final drawW = imgW * scale;
    final drawH = imgH * scale;
    final dstRect = ui.Rect.fromLTWH(
      targetRect.left + (targetRect.width - drawW) / 2.0,
      targetRect.top + (targetRect.height - drawH) / 2.0,
      drawW,
      drawH,
    );
    final srcRect = ui.Rect.fromLTWH(0, 0, imgW, imgH);
    final paint = ui.Paint()
      ..filterQuality = ui.FilterQuality.high
      ..color = ui.Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
    canvas.drawImageRect(logoImage, srcRect, dstRect, paint);
  }

  ui.Color _applyOpacity(ui.Color color, double factor) {
    final nextAlpha = (color.a * factor).clamp(0.0, 1.0);
    return color.withValues(alpha: nextAlpha);
  }
}
