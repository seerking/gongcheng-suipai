import 'dart:convert';
import 'dart:ui' show Color, FontWeight;

import 'package:intl/intl.dart';

/// 标准动态业务字段键名（遵守 4.2 模板数据协议）。
class WatermarkFieldKey {
  WatermarkFieldKey._();

  static const String projectName = 'project_name';
  static const String partName = 'part_name';
  static const String remark = 'remark';
  static const String shootTime = 'shoot_time';
  static const String address = 'address';
  static const String coordinates = 'coordinates';
  static const String clientUnit = 'client_unit';
  static const String contractorUnit = 'contractor_unit';
  static const String supervisorUnit = 'supervisor_unit';
  static const String manager = 'manager';
  static const String weather = 'weather';
  static const String staticText = 'static_text';
}

/// 九宫格停靠锚点。
enum WatermarkAnchor {
  topLeft,
  topCenter,
  topRight,
  centerLeft,
  center,
  centerRight,
  bottomLeft,
  bottomCenter,
  bottomRight;

  static WatermarkAnchor fromString(String? value) {
    for (final anchor in WatermarkAnchor.values) {
      if (anchor.name == value) {
        return anchor;
      }
    }
    return WatermarkAnchor.bottomLeft;
  }
}

/// LOGO 在水印面板或画布中的相对位置。
enum WatermarkLogoPosition {
  topLeft,
  topRight,
  bottomLeft,
  bottomRight;

  static WatermarkLogoPosition fromString(String? value) {
    for (final pos in WatermarkLogoPosition.values) {
      if (pos.name == value) {
        return pos;
      }
    }
    return WatermarkLogoPosition.topLeft;
  }
}

/// 水印视觉样式配置（所有尺寸均基于基准画布短边 1080.0 设计，遵守红线 2）。
class WatermarkStyle {
  const WatermarkStyle({
    required this.backgroundColorHex,
    required this.headerColorHex,
    required this.textColorHex,
    required this.accentColorHex,
    required this.baseFontSize,
    required this.titleFontSize,
    required this.fontWeightName,
    required this.borderRadius,
    required this.padding,
    required this.lineSpacing,
    required this.textShadow,
  });

  factory WatermarkStyle.defaults() => const WatermarkStyle(
        backgroundColorHex: '#99000000',
        headerColorHex: '#E61565C0',
        textColorHex: '#FFFFFFFF',
        accentColorHex: '#FFFFCA28',
        baseFontSize: 32.0,
        titleFontSize: 38.0,
        fontWeightName: 'normal',
        borderRadius: 12.0,
        padding: 20.0,
        lineSpacing: 1.35,
        textShadow: true,
      );

  factory WatermarkStyle.fromJson(Map<String, dynamic>? json) {
    final defaults = WatermarkStyle.defaults();
    if (json == null) return defaults;
    return WatermarkStyle(
      backgroundColorHex:
          _asString(json['backgroundColor'], defaults.backgroundColorHex),
      headerColorHex: _asString(json['headerColor'], defaults.headerColorHex),
      textColorHex: _asString(json['textColor'], defaults.textColorHex),
      accentColorHex: _asString(json['accentColor'], defaults.accentColorHex),
      baseFontSize: _asDouble(json['baseFontSize'], defaults.baseFontSize)
          .clamp(16.0, 96.0),
      titleFontSize: _asDouble(json['titleFontSize'], defaults.titleFontSize)
          .clamp(18.0, 112.0),
      fontWeightName: _asString(json['fontWeight'], defaults.fontWeightName),
      borderRadius: _asDouble(json['borderRadius'], defaults.borderRadius)
          .clamp(0.0, 64.0),
      padding: _asDouble(json['padding'], defaults.padding).clamp(0.0, 80.0),
      lineSpacing:
          _asDouble(json['lineSpacing'], defaults.lineSpacing).clamp(1.0, 2.2),
      textShadow: _asBool(json['textShadow'], defaults.textShadow),
    );
  }

  final String backgroundColorHex;
  final String headerColorHex;
  final String textColorHex;
  final String accentColorHex;
  final double baseFontSize;
  final double titleFontSize;
  final String fontWeightName;
  final double borderRadius;
  final double padding;
  final double lineSpacing;
  final bool textShadow;

  Color get backgroundColor => parseHexColor(backgroundColorHex, 0x99000000);
  Color get headerColor => parseHexColor(headerColorHex, 0xE61565C0);
  Color get textColor => parseHexColor(textColorHex, 0xFFFFFFFF);
  Color get accentColor => parseHexColor(accentColorHex, 0xFFFFCA28);

  FontWeight get fontWeight =>
      fontWeightName == 'bold' ? FontWeight.w700 : FontWeight.w400;

  WatermarkStyle copyWith({
    String? backgroundColorHex,
    String? headerColorHex,
    String? textColorHex,
    String? accentColorHex,
    double? baseFontSize,
    double? titleFontSize,
    String? fontWeightName,
    double? borderRadius,
    double? padding,
    double? lineSpacing,
    bool? textShadow,
  }) {
    return WatermarkStyle(
      backgroundColorHex: backgroundColorHex ?? this.backgroundColorHex,
      headerColorHex: headerColorHex ?? this.headerColorHex,
      textColorHex: textColorHex ?? this.textColorHex,
      accentColorHex: accentColorHex ?? this.accentColorHex,
      baseFontSize: baseFontSize ?? this.baseFontSize,
      titleFontSize: titleFontSize ?? this.titleFontSize,
      fontWeightName: fontWeightName ?? this.fontWeightName,
      borderRadius: borderRadius ?? this.borderRadius,
      padding: padding ?? this.padding,
      lineSpacing: lineSpacing ?? this.lineSpacing,
      textShadow: textShadow ?? this.textShadow,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'backgroundColor': backgroundColorHex,
        'headerColor': headerColorHex,
        'textColor': textColorHex,
        'accentColor': accentColorHex,
        'baseFontSize': baseFontSize,
        'titleFontSize': titleFontSize,
        'fontWeight': fontWeightName,
        'borderRadius': borderRadius,
        'padding': padding,
        'lineSpacing': lineSpacing,
        'textShadow': textShadow,
      };
}

/// 横屏或竖屏的独立布局配置（全部使用 [0.0, 1.0] 归一化坐标，遵守红线 2）。
class WatermarkLayout {
  const WatermarkLayout({
    required this.anchor,
    required this.x,
    required this.y,
    required this.maxWidth,
    required this.scale,
    required this.opacity,
  });

  factory WatermarkLayout.portraitDefaults() => const WatermarkLayout(
        anchor: WatermarkAnchor.bottomLeft,
        x: 0.03,
        y: 0.68,
        maxWidth: 0.86,
        scale: 1.0,
        opacity: 1.0,
      );

  factory WatermarkLayout.landscapeDefaults() => const WatermarkLayout(
        anchor: WatermarkAnchor.bottomLeft,
        x: 0.02,
        y: 0.62,
        maxWidth: 0.52,
        scale: 0.95,
        opacity: 1.0,
      );

  factory WatermarkLayout.fromJson(
    Map<String, dynamic>? json, {
    required WatermarkLayout fallback,
  }) {
    if (json == null) return fallback;
    return WatermarkLayout(
      anchor: WatermarkAnchor.fromString(json['anchor'] as String?),
      x: _asDouble(json['x'], fallback.x).clamp(0.0, 1.0),
      y: _asDouble(json['y'], fallback.y).clamp(0.0, 1.0),
      maxWidth: _asDouble(json['maxWidth'], fallback.maxWidth).clamp(0.25, 0.98),
      scale: _asDouble(json['scale'], fallback.scale).clamp(0.5, 2.0),
      opacity: _asDouble(json['opacity'], fallback.opacity).clamp(0.1, 1.0),
    );
  }

  final WatermarkAnchor anchor;
  final double x;
  final double y;
  final double maxWidth;
  final double scale;
  final double opacity;

  WatermarkLayout copyWith({
    WatermarkAnchor? anchor,
    double? x,
    double? y,
    double? maxWidth,
    double? scale,
    double? opacity,
  }) {
    return WatermarkLayout(
      anchor: anchor ?? this.anchor,
      x: (x ?? this.x).clamp(0.0, 1.0),
      y: (y ?? this.y).clamp(0.0, 1.0),
      maxWidth: (maxWidth ?? this.maxWidth).clamp(0.25, 0.98),
      scale: (scale ?? this.scale).clamp(0.5, 2.0),
      opacity: (opacity ?? this.opacity).clamp(0.1, 1.0),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'anchor': anchor.name,
        'x': x,
        'y': y,
        'maxWidth': maxWidth,
        'scale': scale,
        'opacity': opacity,
      };
}

/// LOGO 渲染配置。
class WatermarkLogoConfig {
  const WatermarkLogoConfig({
    required this.visible,
    required this.position,
    required this.size,
    required this.opacity,
  });

  factory WatermarkLogoConfig.defaults() => const WatermarkLogoConfig(
        visible: true,
        position: WatermarkLogoPosition.topLeft,
        size: 88.0,
        opacity: 1.0,
      );

  factory WatermarkLogoConfig.fromJson(Map<String, dynamic>? json) {
    final defaults = WatermarkLogoConfig.defaults();
    if (json == null) return defaults;
    return WatermarkLogoConfig(
      visible: _asBool(json['visible'], defaults.visible),
      position: WatermarkLogoPosition.fromString(json['position'] as String?),
      size: _asDouble(json['size'], defaults.size).clamp(32.0, 240.0),
      opacity: _asDouble(json['opacity'], defaults.opacity).clamp(0.1, 1.0),
    );
  }

  final bool visible;
  final WatermarkLogoPosition position;
  final double size;
  final double opacity;

  WatermarkLogoConfig copyWith({
    bool? visible,
    WatermarkLogoPosition? position,
    double? size,
    double? opacity,
  }) {
    return WatermarkLogoConfig(
      visible: visible ?? this.visible,
      position: position ?? this.position,
      size: (size ?? this.size).clamp(32.0, 240.0),
      opacity: (opacity ?? this.opacity).clamp(0.1, 1.0),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'visible': visible,
        'position': position.name,
        'size': size,
        'opacity': opacity,
      };
}

/// 单个水印字段项（区分动态绑定字段与静态文本）。
class WatermarkField {
  const WatermarkField({
    required this.fieldKey,
    required this.label,
    required this.visible,
    this.isHeader = false,
    this.staticText,
    this.timeFormat,
  });

  factory WatermarkField.fromJson(Map<String, dynamic> json) {
    return WatermarkField(
      fieldKey: _asString(json['fieldKey'], WatermarkFieldKey.remark),
      label: _asString(json['label'], ''),
      visible: _asBool(json['visible'], true),
      isHeader: _asBool(json['isHeader'], false),
      staticText: json['staticText'] as String?,
      timeFormat: json['timeFormat'] as String?,
    );
  }

  final String fieldKey;
  final String label;
  final bool visible;
  final bool isHeader;
  final String? staticText;
  final String? timeFormat;

  WatermarkField copyWith({
    String? fieldKey,
    String? label,
    bool? visible,
    bool? isHeader,
    String? staticText,
    String? timeFormat,
  }) {
    return WatermarkField(
      fieldKey: fieldKey ?? this.fieldKey,
      label: label ?? this.label,
      visible: visible ?? this.visible,
      isHeader: isHeader ?? this.isHeader,
      staticText: staticText ?? this.staticText,
      timeFormat: timeFormat ?? this.timeFormat,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'fieldKey': fieldKey,
        'label': label,
        'visible': visible,
        if (isHeader) 'isHeader': isHeader,
        if (staticText != null) 'staticText': staticText,
        if (timeFormat != null) 'timeFormat': timeFormat,
      };
}

/// 完整水印模板配置模型（对应 Templates.configJson）。
class WatermarkTemplateConfig {
  const WatermarkTemplateConfig({
    required this.schemaVersion,
    required this.baseShortSide,
    required this.style,
    required this.portraitLayout,
    required this.landscapeLayout,
    required this.logoConfig,
    required this.fields,
    this.sourcePresetId,
  });

  static const int supportedSchemaVersion = 1;

  /// 校验 `shoot_time` 自定义时间格式串是否合法。
  static bool isValidTimeFormat(String? pattern) {
    if (pattern == null || pattern.trim().isEmpty) return true;
    final quoteCount = "'".allMatches(pattern).length;
    if (quoteCount.isOdd) return false;
    final stripped = pattern.replaceAll(RegExp(r"'[^']*'"), '');
    if (!RegExp(r'[yMdHhmsEaSkKwWDFg]').hasMatch(stripped)) return false;
    try {
      final out = DateFormat(pattern).format(DateTime(2026, 1, 1, 12, 0, 0));
      return out.trim().isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  factory WatermarkTemplateConfig.fromJson(Map<String, dynamic> json) {
    final schemaVersion = _asInt(json['schemaVersion'], supportedSchemaVersion);
    if (schemaVersion < 1 || schemaVersion > supportedSchemaVersion) {
      throw FormatException(
        '不支持的模板 schemaVersion: $schemaVersion（当前支持 1~$supportedSchemaVersion）',
      );
    }

    final rawFields = json['fields'];
    final parsedFields = <WatermarkField>[];
    if (rawFields is List) {
      for (final item in rawFields) {
        if (item is Map<String, dynamic>) {
          parsedFields.add(WatermarkField.fromJson(item));
        } else if (item is Map) {
          parsedFields.add(
            WatermarkField.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }

    final rawSourcePresetId = json['sourcePresetId'];
    final sourcePresetId =
        rawSourcePresetId is String && rawSourcePresetId.trim().isNotEmpty
            ? rawSourcePresetId.trim()
            : null;

    return WatermarkTemplateConfig(
      schemaVersion: schemaVersion,
      baseShortSide: _asDouble(json['baseShortSide'], 1080.0).clamp(360.0, 2160.0),
      style: WatermarkStyle.fromJson(_asMap(json['style'])),
      portraitLayout: WatermarkLayout.fromJson(
        _asMap(json['portraitLayout']),
        fallback: WatermarkLayout.portraitDefaults(),
      ),
      landscapeLayout: WatermarkLayout.fromJson(
        _asMap(json['landscapeLayout']),
        fallback: WatermarkLayout.landscapeDefaults(),
      ),
      logoConfig: WatermarkLogoConfig.fromJson(_asMap(json['logoConfig'])),
      fields: parsedFields,
      sourcePresetId: sourcePresetId,
    );
  }

  factory WatermarkTemplateConfig.fromJsonString(String jsonStr) {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map) {
      throw const FormatException('Invalid watermark template config JSON.');
    }
    return WatermarkTemplateConfig.fromJson(Map<String, dynamic>.from(decoded));
  }

  final int schemaVersion;
  final double baseShortSide;
  final WatermarkStyle style;
  final WatermarkLayout portraitLayout;
  final WatermarkLayout landscapeLayout;
  final WatermarkLogoConfig logoConfig;
  final List<WatermarkField> fields;
  final String? sourcePresetId;

  WatermarkLayout layoutForOrientation({required bool isLandscape}) {
    return isLandscape ? landscapeLayout : portraitLayout;
  }

  WatermarkTemplateConfig copyWith({
    int? schemaVersion,
    double? baseShortSide,
    WatermarkStyle? style,
    WatermarkLayout? portraitLayout,
    WatermarkLayout? landscapeLayout,
    WatermarkLogoConfig? logoConfig,
    List<WatermarkField>? fields,
    String? sourcePresetId,
  }) {
    return WatermarkTemplateConfig(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      baseShortSide: baseShortSide ?? this.baseShortSide,
      style: style ?? this.style,
      portraitLayout: portraitLayout ?? this.portraitLayout,
      landscapeLayout: landscapeLayout ?? this.landscapeLayout,
      logoConfig: logoConfig ?? this.logoConfig,
      fields: fields ?? this.fields,
      sourcePresetId: sourcePresetId ?? this.sourcePresetId,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'schemaVersion': schemaVersion,
        'baseShortSide': baseShortSide,
        'style': style.toJson(),
        'portraitLayout': portraitLayout.toJson(),
        'landscapeLayout': landscapeLayout.toJson(),
        'logoConfig': logoConfig.toJson(),
        'fields': fields.map((f) => f.toJson()).toList(growable: false),
        if (sourcePresetId != null) 'sourcePresetId': sourcePresetId,
      };

  String toJsonString() => jsonEncode(toJson());
}

/// 业务层的完整水印模板对象。
class WatermarkTemplateModel {
  const WatermarkTemplateModel({
    required this.id,
    required this.name,
    required this.isDefault,
    required this.isPreset,
    required this.config,
  });

  final String id;
  final String name;
  final bool isDefault;
  final bool isPreset;
  final WatermarkTemplateConfig config;
}

/// 拍摄/渲染瞬间的动态业务上下文（同时作为 Photos.metadataJson 的快照协议，遵守红线 6）。
class WatermarkRenderContext {
  const WatermarkRenderContext({
    required this.projectName,
    required this.partName,
    required this.remark,
    required this.shootTime,
    required this.address,
    this.wgs84Lat,
    this.wgs84Lng,
    this.locationSource = 'failed',
    this.clientUnit = '',
    this.contractorUnit = '',
    this.supervisorUnit = '',
    this.manager = '',
    this.weather = '',
    this.logoPath,
  });

  factory WatermarkRenderContext.fromSnapshotJson(String jsonStr) {
    final decoded = jsonDecode(jsonStr);
    if (decoded is! Map) {
      throw const FormatException('Invalid metadata snapshot JSON.');
    }
    final map = Map<String, dynamic>.from(decoded);
    return WatermarkRenderContext(
      projectName: _asString(map['projectName'], ''),
      partName: _asString(map['partName'], ''),
      remark: _asString(map['remark'], ''),
      shootTime: DateTime.tryParse(_asString(map['shootTime'], '')) ??
          DateTime.now(),
      address: _asString(map['address'], ''),
      wgs84Lat: map['wgs84Lat'] is num ? (map['wgs84Lat'] as num).toDouble() : null,
      wgs84Lng: map['wgs84Lng'] is num ? (map['wgs84Lng'] as num).toDouble() : null,
      locationSource: _asString(map['locationSource'], 'failed'),
      clientUnit: _asString(map['clientUnit'], ''),
      contractorUnit: _asString(map['contractorUnit'], ''),
      supervisorUnit: _asString(map['supervisorUnit'], ''),
      manager: _asString(map['manager'], ''),
      weather: _asString(map['weather'], ''),
      logoPath: map['logoPath'] as String?,
    );
  }

  final String projectName;
  final String partName;
  final String remark;
  final DateTime shootTime;
  final String address;
  final double? wgs84Lat;
  final double? wgs84Lng;
  final String locationSource;
  final String clientUnit;
  final String contractorUnit;
  final String supervisorUnit;
  final String manager;
  final String weather;
  final String? logoPath;

  String resolveFieldValue(WatermarkField field) {
    switch (field.fieldKey) {
      case WatermarkFieldKey.projectName:
        return projectName;
      case WatermarkFieldKey.partName:
        return partName;
      case WatermarkFieldKey.remark:
        return remark;
      case WatermarkFieldKey.shootTime:
        final pattern =
            (field.timeFormat != null && field.timeFormat!.isNotEmpty)
                ? field.timeFormat!
                : 'yyyy-MM-dd HH:mm:ss';
        if (!WatermarkTemplateConfig.isValidTimeFormat(pattern)) {
          return DateFormat('yyyy-MM-dd HH:mm:ss').format(shootTime);
        }
        try {
          final formatted = DateFormat(pattern).format(shootTime);
          if (formatted.trim().isNotEmpty) return formatted;
        } catch (_) {}
        return DateFormat('yyyy-MM-dd HH:mm:ss').format(shootTime);
      case WatermarkFieldKey.address:
        if (address.trim().isEmpty) {
          return locationSource == 'failed' ? '定位失败' : '';
        }
        if (locationSource == 'project_preset') {
          return '$address（预设）';
        }
        return address;
      case WatermarkFieldKey.coordinates:
        if (wgs84Lat == null || wgs84Lng == null) {
          return '';
        }
        final latDir = wgs84Lat! >= 0 ? 'N' : 'S';
        final lngDir = wgs84Lng! >= 0 ? 'E' : 'W';
        return '${wgs84Lat!.abs().toStringAsFixed(6)}°$latDir, '
            '${wgs84Lng!.abs().toStringAsFixed(6)}°$lngDir';
      case WatermarkFieldKey.clientUnit:
        return clientUnit;
      case WatermarkFieldKey.contractorUnit:
        return contractorUnit;
      case WatermarkFieldKey.supervisorUnit:
        return supervisorUnit;
      case WatermarkFieldKey.manager:
        return manager;
      case WatermarkFieldKey.weather:
        return weather;
      case WatermarkFieldKey.staticText:
        return field.staticText ?? '';
      default:
        return field.staticText ?? '';
    }
  }

  Map<String, Object?> toSnapshotMap() => <String, Object?>{
        'projectName': projectName,
        'partName': partName,
        'remark': remark,
        'shootTime': shootTime.toIso8601String(),
        'address': address,
        'wgs84Lat': wgs84Lat,
        'wgs84Lng': wgs84Lng,
        'locationSource': locationSource,
        'clientUnit': clientUnit,
        'contractorUnit': contractorUnit,
        'supervisorUnit': supervisorUnit,
        'manager': manager,
        'weather': weather,
        'logoPath': logoPath,
      };

  String toSnapshotJson() => jsonEncode(toSnapshotMap());
}

Color parseHexColor(String hex, int fallbackArgb) {
  final cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    final parsed = int.tryParse('FF$cleaned', radix: 16);
    return Color(parsed ?? fallbackArgb);
  }
  if (cleaned.length == 8) {
    final parsed = int.tryParse(cleaned, radix: 16);
    return Color(parsed ?? fallbackArgb);
  }
  return Color(fallbackArgb);
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

String _asString(Object? value, String fallback) {
  return value is String ? value : fallback;
}

double _asDouble(Object? value, double fallback) {
  if (value is num) return value.toDouble();
  return fallback;
}

int _asInt(Object? value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return fallback;
}

bool _asBool(Object? value, bool fallback) {
  return value is bool ? value : fallback;
}
