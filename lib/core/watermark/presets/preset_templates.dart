import 'dart:convert';

/// 预置工程水印模板定义（与数据库表结构解耦，供首次启动自动写入）。
class PresetTemplateSpec {
  const PresetTemplateSpec({
    required this.id,
    required this.name,
    required this.isDefault,
    required this.config,
  });

  final String id;
  final String name;
  final bool isDefault;
  final Map<String, Object?> config;

  String get configJson => jsonEncode(config);
}

/// 内置 4 套预置工程水印模板（严格遵守归一化坐标与 1080 基准短边规范）。
class PresetTemplates {
  PresetTemplates._();

  static const int currentSchemaVersion = 1;

  static const String standardId = 'preset_engineering_standard';
  static const String minimalId = 'preset_minimal';
  static const String enterpriseId = 'preset_enterprise';
  static const String portraitSpecialId = 'preset_portrait_special';

  static final List<PresetTemplateSpec> all = <PresetTemplateSpec>[
    _engineeringStandard,
    _minimal,
    _enterprise,
    _portraitSpecial,
  ];

  /// 1. 工程标准款（默认）：蓝色标题栏 + 半透明深黑底板 + 完整工程信息表，左下角停靠。
  static const PresetTemplateSpec _engineeringStandard = PresetTemplateSpec(
    id: standardId,
    name: '工程标准款',
    isDefault: true,
    config: <String, Object?>{
      'schemaVersion': currentSchemaVersion,
      'baseShortSide': 1080.0,
      'style': <String, Object?>{
        'backgroundColor': '#99000000',
        'headerColor': '#E61565C0',
        'textColor': '#FFFFFFFF',
        'accentColor': '#FFFFCA28',
        'baseFontSize': 32.0,
        'titleFontSize': 38.0,
        'fontWeight': 'normal',
        'borderRadius': 22.0,
        'padding': 20.0,
        'lineSpacing': 1.35,
        'textShadow': true,
      },
      'portraitLayout': <String, Object?>{
        'anchor': 'bottomLeft',
        'x': 0.03,
        'y': 0.68,
        'maxWidth': 0.86,
        'scale': 1.0,
        'opacity': 1.0,
      },
      'landscapeLayout': <String, Object?>{
        'anchor': 'bottomLeft',
        'x': 0.02,
        'y': 0.62,
        'maxWidth': 0.52,
        'scale': 0.95,
        'opacity': 1.0,
      },
      'logoConfig': <String, Object?>{
        'visible': true,
        'position': 'topLeft',
        'size': 88.0,
        'opacity': 1.0,
      },
      'fields': <Map<String, Object?>>[
        <String, Object?>{
          'fieldKey': 'project_name',
          'label': '工程名称',
          'visible': true,
          'isHeader': true,
        },
        <String, Object?>{
          'fieldKey': 'part_name',
          'label': '施工部位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'shoot_time',
          'label': '拍摄时间',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'weather',
          'label': '当天天气',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'address',
          'label': '拍摄地点',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'coordinates',
          'label': '经 纬 度',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'contractor_unit',
          'label': '施工单位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'supervisor_unit',
          'label': '监理单位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'remark',
          'label': '现场备注',
          'visible': true,
        },
      ],
    },
  );

  /// 2. 简洁款：无色块纯文字 + 强文字描边/阴影，仅展示核心字段，最大化保留照片视野。
  static const PresetTemplateSpec _minimal = PresetTemplateSpec(
    id: minimalId,
    name: '简洁款',
    isDefault: false,
    config: <String, Object?>{
      'schemaVersion': currentSchemaVersion,
      'baseShortSide': 1080.0,
      'style': <String, Object?>{
        'backgroundColor': '#00000000',
        'headerColor': '#00000000',
        'textColor': '#FFFFFFFF',
        'accentColor': '#FFFFD54F',
        'baseFontSize': 34.0,
        'titleFontSize': 40.0,
        'fontWeight': 'bold',
        'borderRadius': 0.0,
        'padding': 12.0,
        'lineSpacing': 1.35,
        'textShadow': true,
      },
      'portraitLayout': <String, Object?>{
        'anchor': 'bottomLeft',
        'x': 0.03,
        'y': 0.78,
        'maxWidth': 0.88,
        'scale': 1.0,
        'opacity': 1.0,
      },
      'landscapeLayout': <String, Object?>{
        'anchor': 'bottomLeft',
        'x': 0.02,
        'y': 0.72,
        'maxWidth': 0.54,
        'scale': 0.95,
        'opacity': 1.0,
      },
      'logoConfig': <String, Object?>{
        'visible': false,
        'position': 'topLeft',
        'size': 72.0,
        'opacity': 0.9,
      },
      'fields': <Map<String, Object?>>[
        <String, Object?>{
          'fieldKey': 'project_name',
          'label': '工程名称',
          'visible': true,
          'isHeader': true,
        },
        <String, Object?>{
          'fieldKey': 'part_name',
          'label': '施工部位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'shoot_time',
          'label': '拍摄时间',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'address',
          'label': '拍摄地点',
          'visible': true,
        },
      ],
    },
  );

  /// 3. 企业定制款：突出顶部企业 LOGO 与工程标题栏，展示建设/施工/监理三方单位及负责人。
  static const PresetTemplateSpec _enterprise = PresetTemplateSpec(
    id: enterpriseId,
    name: '企业定制款',
    isDefault: false,
    config: <String, Object?>{
      'schemaVersion': currentSchemaVersion,
      'baseShortSide': 1080.0,
      'style': <String, Object?>{
        'backgroundColor': '#B3102030',
        'headerColor': '#F20D47A1',
        'textColor': '#FFFFFFFF',
        'accentColor': '#FFFFC107',
        'baseFontSize': 30.0,
        'titleFontSize': 38.0,
        'fontWeight': 'normal',
        'borderRadius': 24.0,
        'padding': 22.0,
        'lineSpacing': 1.38,
        'textShadow': true,
      },
      'portraitLayout': <String, Object?>{
        'anchor': 'bottomLeft',
        'x': 0.03,
        'y': 0.60,
        'maxWidth': 0.90,
        'scale': 1.0,
        'opacity': 1.0,
      },
      'landscapeLayout': <String, Object?>{
        'anchor': 'bottomLeft',
        'x': 0.02,
        'y': 0.54,
        'maxWidth': 0.56,
        'scale': 0.95,
        'opacity': 1.0,
      },
      'logoConfig': <String, Object?>{
        'visible': true,
        'position': 'topLeft',
        'size': 104.0,
        'opacity': 1.0,
      },
      'fields': <Map<String, Object?>>[
        <String, Object?>{
          'fieldKey': 'project_name',
          'label': '工程名称',
          'visible': true,
          'isHeader': true,
        },
        <String, Object?>{
          'fieldKey': 'part_name',
          'label': '施工部位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'client_unit',
          'label': '建设单位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'contractor_unit',
          'label': '施工单位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'supervisor_unit',
          'label': '监理单位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'manager',
          'label': '负 责 人',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'shoot_time',
          'label': '拍摄时间',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'address',
          'label': '拍摄地点',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'remark',
          'label': '现场备注',
          'visible': true,
        },
      ],
    },
  );

  /// 4. 竖屏专用款：针对竖拍高构图优化，底部通栏紧凑排版（maxWidth: 0.94）。
  static const PresetTemplateSpec _portraitSpecial = PresetTemplateSpec(
    id: portraitSpecialId,
    name: '竖屏专用款',
    isDefault: false,
    config: <String, Object?>{
      'schemaVersion': currentSchemaVersion,
      'baseShortSide': 1080.0,
      'style': <String, Object?>{
        'backgroundColor': '#A6000000',
        'headerColor': '#E600695C',
        'textColor': '#FFFFFFFF',
        'accentColor': '#FF80CBC4',
        'baseFontSize': 28.0,
        'titleFontSize': 34.0,
        'fontWeight': 'normal',
        'borderRadius': 20.0,
        'padding': 16.0,
        'lineSpacing': 1.28,
        'textShadow': true,
      },
      'portraitLayout': <String, Object?>{
        'anchor': 'bottomCenter',
        'x': 0.03,
        'y': 0.74,
        'maxWidth': 0.94,
        'scale': 1.0,
        'opacity': 1.0,
      },
      'landscapeLayout': <String, Object?>{
        'anchor': 'bottomLeft',
        'x': 0.02,
        'y': 0.68,
        'maxWidth': 0.56,
        'scale': 0.92,
        'opacity': 1.0,
      },
      'logoConfig': <String, Object?>{
        'visible': true,
        'position': 'topRight',
        'size': 76.0,
        'opacity': 0.95,
      },
      'fields': <Map<String, Object?>>[
        <String, Object?>{
          'fieldKey': 'project_name',
          'label': '工程名称',
          'visible': true,
          'isHeader': true,
        },
        <String, Object?>{
          'fieldKey': 'part_name',
          'label': '施工部位',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'shoot_time',
          'label': '拍摄时间',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'address',
          'label': '拍摄地点',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'coordinates',
          'label': '经 纬 度',
          'visible': true,
        },
        <String, Object?>{
          'fieldKey': 'remark',
          'label': '现场备注',
          'visible': true,
        },
      ],
    },
  );
}
