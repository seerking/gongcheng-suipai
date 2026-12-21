import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/watermark/engine/watermark_canvas_drawer.dart';
import '../../core/watermark/engine/watermark_preview_widget.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../project/project_service.dart';
import 'template_service.dart';

/// V1.0 务实版水印模板配置编辑页（严格遵守红线 1、2、3）：
/// - 顶部切换「竖屏布局 / 横屏布局」，两套布局独立保存。
/// - 中间实时画布使用 `WatermarkPreviewWidget` + 单个 `GestureDetector`（仅 `onScale*`，绝不混用 `onPanUpdate`）。
/// - 底部 4 个 Tab：位置（九宫格 + 缩放 + 1% 方向微调）、字段、样式、LOGO。
/// - 最多 30 步撤销 / 重做与恢复默认。
class TemplateEditorPage extends ConsumerStatefulWidget {
  const TemplateEditorPage({
    super.key,
    required this.template,
  });

  final Template template;

  @override
  ConsumerState<TemplateEditorPage> createState() => _TemplateEditorPageState();
}

class _TemplateEditorPageState extends ConsumerState<TemplateEditorPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TemplateHistoryStack _history;
  late WatermarkTemplateConfig _workingConfig;

  bool _isLandscape = false;
  bool _saving = false;
  late String _savedConfigJson;

  // 手势拖动/双指缩放临时基准值（在 onScaleEnd 统一压入撤销栈）
  WatermarkLayout? _layoutAtGestureStart;
  Size _previewCanvasSize = const Size(300, 400);
  double _dragMinNormX = 0.0;
  double _dragMaxNormX = 1.0;
  double _dragMinNormY = 0.0;
  double _dragMaxNormY = 1.0;

  static const List<String> _bgColorPresets = <String>[
    '#FF000000',
    '#FF102030',
    '#FF1A237E',
    '#FF004D40',
    '#FF1565C0',
    '#FFBF360C',
    '#FF455A64',
    '#FFE0E0E0',
    '#FFFFFFFF',
    '#00000000',
  ];

  static const List<String> _headerColorPresets = <String>[
    '#FF1565C0',
    '#FF0D47A1',
    '#FF00695C',
    '#FFBF360C',
    '#FFB71C1C',
    '#FF37474F',
    '#FF000000',
    '#FFFFFFFF',
    '#00000000',
  ];

  static const List<String> _textColorPresets = <String>[
    '#FFFFFFFF',
    '#FFFFF59D',
    '#FFE0F7FA',
    '#FF424242',
    '#FF212121',
  ];

  static const List<String> _accentColorPresets = <String>[
    '#FFFFCA28',
    '#FFFFFFFF',
    '#FF80CBC4',
    '#FF1565C0',
    '#FFBF360C',
    '#FF424242',
    '#FF212121',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    final initial =
        WatermarkTemplateConfig.fromJsonString(widget.template.configJson);
    _history = TemplateHistoryStack(initial, maxSteps: 30);
    _workingConfig = initial;
    _savedConfigJson = initial.toJsonString();
  }

  bool get _isDirty => _workingConfig.toJsonString() != _savedConfigJson;

  Future<void> _confirmDiscardAndPop() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('放弃未保存的模板修改？'),
        content: const Text('当前模板配置尚未保存，返回将丢失本次修改。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('继续编辑'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('放弃修改'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      setState(() {
        _savedConfigJson = _workingConfig.toJsonString();
      });
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  WatermarkLayout get _activeLayout =>
      _workingConfig.layoutForOrientation(isLandscape: _isLandscape);

  void _commitConfig(WatermarkTemplateConfig next) {
    setState(() {
      _history.push(next);
      _workingConfig = _history.current;
    });
  }

  void _updateLiveConfigWithoutHistory(WatermarkTemplateConfig next) {
    setState(() {
      _workingConfig = next;
    });
  }

  WatermarkTemplateConfig _replaceActiveLayout(
    WatermarkTemplateConfig source,
    WatermarkLayout nextLayout,
  ) {
    return _isLandscape
        ? source.copyWith(landscapeLayout: nextLayout)
        : source.copyWith(portraitLayout: nextLayout);
  }

  /// 基于当前渲染画布测量水印当前锚点对应的参考边坐标及可移动范围。
  ({double x, double y, double minX, double maxX, double minY, double maxY})
      _measureAnchorPoint(Size canvasSize, WatermarkAnchor anchor) {
    final safeSize = (canvasSize.width > 0 && canvasSize.height > 0)
        ? canvasSize
        : (_isLandscape ? const Size(400, 300) : const Size(300, 400));
    final previewCtx = _buildPreviewContext();
    final hasLogo = (previewCtx.logoPath?.trim().isNotEmpty ?? false);
    final bounds = const WatermarkCanvasDrawer().measureBounds(
      canvasSize: safeSize,
      config: _workingConfig,
      context: previewCtx,
      hasLogoImage: hasLogo,
    );
    final isRight = anchor == WatermarkAnchor.topRight ||
        anchor == WatermarkAnchor.centerRight ||
        anchor == WatermarkAnchor.bottomRight;
    final isBottom = anchor == WatermarkAnchor.bottomLeft ||
        anchor == WatermarkAnchor.bottomCenter ||
        anchor == WatermarkAnchor.bottomRight;

    final wNorm = (bounds.rect.width / safeSize.width).clamp(0.0, 1.0);
    final hNorm = (bounds.rect.height / safeSize.height).clamp(0.0, 1.0);

    final minX = isRight ? wNorm : 0.0;
    final maxX = isRight ? 1.0 : (1.0 - wNorm).clamp(0.0, 1.0);
    final minY = isBottom ? hNorm : 0.0;
    final maxY = isBottom ? 1.0 : (1.0 - hNorm).clamp(0.0, 1.0);

    final rawX = isRight
        ? bounds.rect.right / safeSize.width
        : bounds.rect.left / safeSize.width;
    final rawY = isBottom
        ? bounds.rect.bottom / safeSize.height
        : bounds.rect.top / safeSize.height;

    return (
      x: rawX.clamp(minX, maxX),
      y: rawY.clamp(minY, maxY),
      minX: minX,
      maxX: maxX,
      minY: minY,
      maxY: maxY,
    );
  }

  void _applyNineGridAnchor(WatermarkAnchor anchor) {
    final x = switch (anchor) {
      WatermarkAnchor.topLeft ||
      WatermarkAnchor.centerLeft ||
      WatermarkAnchor.bottomLeft =>
        0.02,
      WatermarkAnchor.topCenter ||
      WatermarkAnchor.center ||
      WatermarkAnchor.bottomCenter =>
        0.5,
      WatermarkAnchor.topRight ||
      WatermarkAnchor.centerRight ||
      WatermarkAnchor.bottomRight =>
        0.98,
    };
    final y = switch (anchor) {
      WatermarkAnchor.topLeft ||
      WatermarkAnchor.topCenter ||
      WatermarkAnchor.topRight =>
        0.03,
      WatermarkAnchor.centerLeft ||
      WatermarkAnchor.center ||
      WatermarkAnchor.centerRight =>
        0.38,
      WatermarkAnchor.bottomLeft ||
      WatermarkAnchor.bottomCenter ||
      WatermarkAnchor.bottomRight =>
        0.96,
    };

    final nextLayout = _activeLayout.copyWith(anchor: anchor, x: x, y: y);
    _commitConfig(_replaceActiveLayout(_workingConfig, nextLayout));
  }

  void _nudgePosition(double dx, double dy) {
    final anchor = _activeLayout.anchor;
    final measured = _measureAnchorPoint(_previewCanvasSize, anchor);
    final nextLayout = _activeLayout.copyWith(
      anchor: anchor,
      x: (measured.x + dx).clamp(measured.minX, measured.maxX),
      y: (measured.y + dy).clamp(measured.minY, measured.maxY),
    );
    _commitConfig(_replaceActiveLayout(_workingConfig, nextLayout));
  }

  void _undo() {
    if (!_history.canUndo) return;
    setState(() {
      _workingConfig = _history.undo();
    });
  }

  void _redo() {
    if (!_history.canRedo) return;
    setState(() {
      _workingConfig = _history.redo();
    });
  }

  Future<void> _resetToFactoryDefault() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('恢复出厂默认'),
        content: const Text('确定要将当前模板的横屏与竖屏两套配置（布局、字段、样式与 LOGO）全部恢复为出厂默认吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final factoryConfig = ref
        .read(templateServiceProvider)
        .getFactoryDefaultConfig(widget.template);
    _commitConfig(factoryConfig);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已恢复横屏与竖屏默认配置（点击右上角保存后生效）')),
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(templateServiceProvider)
          .saveConfig(widget.template, _workingConfig);
      if (!mounted) return;
      _savedConfigJson = _workingConfig.toJsonString();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('模板配置已保存')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  WatermarkRenderContext _buildPreviewContext() {
    final currentProject = ref.watch(currentProjectProvider).asData?.value;
    return WatermarkRenderContext(
      projectName: currentProject?.name ?? '市中心医院综合住院楼新建工程',
      partName: '3#楼地上五层核心筒剪力墙',
      remark: '模板配置实时预览',
      shootTime: DateTime.now(),
      address: (currentProject?.address.isNotEmpty ?? false)
          ? currentProject!.address
          : '北京市朝阳区建国路88号施工现场',
      wgs84Lat: 39.908722,
      wgs84Lng: 116.468214,
      altitude: 412.5,
      heading: 68.0,
      locationSource: 'live_gps',
      clientUnit: (currentProject?.clientUnit.isNotEmpty ?? false)
          ? currentProject!.clientUnit
          : '市卫生健康建设发展中心',
      contractorUnit: (currentProject?.contractorUnit.isNotEmpty ?? false)
          ? currentProject!.contractorUnit
          : '中建一局集团建设发展有限公司',
      supervisorUnit: (currentProject?.supervisorUnit.isNotEmpty ?? false)
          ? currentProject!.supervisorUnit
          : '中咨工程管理咨询有限公司',
      manager: (currentProject?.manager.isNotEmpty ?? false)
          ? currentProject!.manager
          : '李明',
      weather: '晴 24°C',
      logoPath: currentProject?.logoPath,
    );
  }

  @override
  Widget build(BuildContext context) {
    final previewContext = _buildPreviewContext();
    final aspectRatio = _isLandscape ? 4.0 / 3.0 : 3.0 / 4.0;

    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmDiscardAndPop();
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: Text(widget.template.name),
        actions: <Widget>[
          IconButton(
            tooltip: '撤销',
            icon: const Icon(Icons.undo),
            onPressed: _history.canUndo ? _undo : null,
          ),
          IconButton(
            tooltip: '重做',
            icon: const Icon(Icons.redo),
            onPressed: _history.canRedo ? _redo : null,
          ),
          IconButton(
            tooltip: '恢复默认',
            icon: const Icon(Icons.restart_alt),
            onPressed: _resetToFactoryDefault,
          ),
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中' : '保存'),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          // 顶部横/竖屏布局切换条
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: SegmentedButton<bool>(
                    segments: const <ButtonSegment<bool>>[
                      ButtonSegment<bool>(
                        value: false,
                        icon: Icon(Icons.stay_current_portrait, size: 18),
                        label: Text('竖屏布局'),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        icon: Icon(Icons.stay_current_landscape, size: 18),
                        label: Text('横屏布局'),
                      ),
                    ],
                    selected: <bool>{_isLandscape},
                    onSelectionChanged: (set) {
                      setState(() {
                        _isLandscape = set.first;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),

          // 中间实时预览画布（单 GestureDetector 仅用 onScale*，严禁 onPanUpdate，遵守红线 3）
          Expanded(
            flex: 5,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: AspectRatio(
                  aspectRatio: aspectRatio,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      _previewCanvasSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onScaleStart: (_) {
                            final anchor = _activeLayout.anchor;
                            final measured = _measureAnchorPoint(
                              _previewCanvasSize,
                              anchor,
                            );
                            _dragMinNormX = measured.minX;
                            _dragMaxNormX = measured.maxX;
                            _dragMinNormY = measured.minY;
                            _dragMaxNormY = measured.maxY;
                            _layoutAtGestureStart = _activeLayout.copyWith(
                              anchor: anchor,
                              x: measured.x,
                              y: measured.y,
                            );
                          },
                          onScaleUpdate: (details) {
                            final start = _layoutAtGestureStart;
                            if (start == null) return;
                            final cur = _activeLayout;

                            // 红线 3：单指拖拽平移，双指缩放，基于当前锚点参考边坐标移动并钳制在画布内
                            if (details.pointerCount == 1 ||
                                details.scale == 1.0) {
                              if (details.focalPointDelta == Offset.zero) {
                                return;
                              }
                              final baseX = cur.anchor == start.anchor
                                  ? cur.x
                                  : start.x;
                              final baseY = cur.anchor == start.anchor
                                  ? cur.y
                                  : start.y;
                              final dxNorm = details.focalPointDelta.dx /
                                  constraints.maxWidth;
                              final dyNorm = details.focalPointDelta.dy /
                                  constraints.maxHeight;
                              final nextLayout = cur.copyWith(
                                anchor: start.anchor,
                                x: (baseX + dxNorm)
                                    .clamp(_dragMinNormX, _dragMaxNormX),
                                y: (baseY + dyNorm)
                                    .clamp(_dragMinNormY, _dragMaxNormY),
                              );
                              _updateLiveConfigWithoutHistory(
                                _replaceActiveLayout(
                                    _workingConfig, nextLayout),
                              );
                            } else {
                              final nextScale =
                                  (start.scale * details.scale).clamp(0.5, 1.8);
                              final nextLayout = cur.copyWith(scale: nextScale);
                              _updateLiveConfigWithoutHistory(
                                _replaceActiveLayout(
                                    _workingConfig, nextLayout),
                              );
                            }
                          },
                          onScaleEnd: (_) {
                            _layoutAtGestureStart = null;
                            _commitConfig(_workingConfig);
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: <Color>[
                                      Color(0xFF1B3554),
                                      Color(0xFF2D5986),
                                      Color(0xFF3E7899),
                                    ],
                                  ),
                                ),
                              ),
                              WatermarkPreviewWidget(
                                config: _workingConfig,
                                renderContext: previewContext,
                              ),
                              Positioned(
                                top: 6,
                                right: 8,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    '单指拖动 · 双指缩放',
                                    style: TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 8),

          // 底部 4-Tab 配置面板
          TabBar(
            controller: _tabController,
            tabs: const <Tab>[
              Tab(text: '位置'),
              Tab(text: '字段'),
              Tab(text: '样式'),
              Tab(text: 'LOGO'),
            ],
          ),
          Expanded(
            flex: 5,
            child: TabBarView(
              controller: _tabController,
              children: <Widget>[
                _buildPositionTab(),
                _buildFieldsTab(),
                _buildStyleTab(),
                _buildLogoTab(),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildPositionTab() {
    final layout = _activeLayout;
    const grid = <List<(String, WatermarkAnchor)>>[
      <(String, WatermarkAnchor)>[
        ('左上', WatermarkAnchor.topLeft),
        ('中上', WatermarkAnchor.topCenter),
        ('右上', WatermarkAnchor.topRight),
      ],
      <(String, WatermarkAnchor)>[
        ('左中', WatermarkAnchor.centerLeft),
        ('居中', WatermarkAnchor.center),
        ('右中', WatermarkAnchor.centerRight),
      ],
      <(String, WatermarkAnchor)>[
        ('左下', WatermarkAnchor.bottomLeft),
        ('中下', WatermarkAnchor.bottomCenter),
        ('右下', WatermarkAnchor.bottomRight),
      ],
    ];

    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // 九宫格停靠
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('九宫格一键停靠', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 6),
                  for (final row in grid)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: <Widget>[
                          for (final item in row)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: OutlinedButton(
                                  style: OutlinedButton.styleFrom(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 6),
                                    backgroundColor: layout.anchor == item.$2
                                        ? Theme.of(context)
                                            .colorScheme
                                            .primaryContainer
                                        : null,
                                  ),
                                  onPressed: () =>
                                      _applyNineGridAnchor(item.$2),
                                  child: Text(
                                    item.$1,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // 1% 微调方向键
            Column(
              children: <Widget>[
                Text('1% 方向微调', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                IconButton.filledTonal(
                  onPressed: () => _nudgePosition(0, -0.01),
                  icon: const Icon(Icons.keyboard_arrow_up),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton.filledTonal(
                      onPressed: () => _nudgePosition(-0.01, 0),
                      icon: const Icon(Icons.keyboard_arrow_left),
                    ),
                    const SizedBox(width: 16),
                    IconButton.filledTonal(
                      onPressed: () => _nudgePosition(0.01, 0),
                      icon: const Icon(Icons.keyboard_arrow_right),
                    ),
                  ],
                ),
                IconButton.filledTonal(
                  onPressed: () => _nudgePosition(0, 0.01),
                  icon: const Icon(Icons.keyboard_arrow_down),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text('整体缩放：${(layout.scale * 100).round()}%'),
        Slider(
          value: layout.scale.clamp(0.5, 1.8),
          min: 0.5,
          max: 1.8,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _replaceActiveLayout(_workingConfig, layout.copyWith(scale: v)),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
        Text('最大宽度占比：${(layout.maxWidth * 100).round()}%'),
        Slider(
          value: layout.maxWidth.clamp(0.30, 0.96),
          min: 0.30,
          max: 0.96,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _replaceActiveLayout(_workingConfig, layout.copyWith(maxWidth: v)),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
      ],
    );
  }

  static const List<(String key, String label, String desc)> _addableFieldSpecs =
      <(String, String, String)>[
    (WatermarkFieldKey.altitude, '海拔高度', '从实时 GPS 读取海拔（米）'),
    (WatermarkFieldKey.heading, '拍摄方位', '方向传感器/GPS 方位角（如 东北 45°）'),
    (WatermarkFieldKey.clientUnit, '建设单位', '当前项目填写的建设单位'),
    (WatermarkFieldKey.contractorUnit, '施工单位', '当前项目填写的施工单位'),
    (WatermarkFieldKey.supervisorUnit, '监理单位', '当前项目填写的监理单位'),
    (WatermarkFieldKey.manager, '现场负责人', '当前项目填写的负责人'),
    (WatermarkFieldKey.weather, '当天天气', '根据定位自动获取的天气'),
    (WatermarkFieldKey.coordinates, '经纬度', '实时 WGS-84 或自定义经纬度'),
    (WatermarkFieldKey.partName, '施工部位', '拍照页快捷选择的施工部位'),
    (WatermarkFieldKey.address, '拍摄地点', '逆地理地址或预设地址'),
    (WatermarkFieldKey.remark, '现场备注', '拍照页输入的现场备注'),
    (WatermarkFieldKey.staticText, '自定义固定文本', '在水印中固定显示一段静态文字'),
  ];

  Widget _buildFieldsTab() {
    final fields = _workingConfig.fields;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: <Widget>[
              Text(
                '共 ${fields.length} 个字段',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: _showAddFieldSheet,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('添加字段'),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            itemCount: fields.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final field = fields[index];
              return ListTile(
                dense: true,
                leading: Switch(
                  value: field.visible,
                  onChanged: (val) {
                    final next = List<WatermarkField>.from(fields);
                    next[index] = field.copyWith(visible: val);
                    _commitConfig(_workingConfig.copyWith(fields: next));
                  },
                ),
                title: Text(field.label.isEmpty ? field.fieldKey : field.label),
                subtitle: Text(
                  field.isHeader
                      ? '标题栏字段 (${field.fieldKey})'
                      : (field.fieldKey == WatermarkFieldKey.staticText
                          ? '固定文本：${field.staticText ?? ""}'
                          : field.fieldKey),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: '编辑标签前缀',
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: () => _editFieldLabel(index, field),
                    ),
                    IconButton(
                      tooltip: '上移',
                      icon: const Icon(Icons.arrow_upward, size: 18),
                      onPressed: index == 0 ? null : () => _moveField(index, -1),
                    ),
                    if (field.fieldKey == WatermarkFieldKey.shootTime)
                      IconButton(
                        tooltip: '时间格式',
                        icon: const Icon(Icons.schedule, size: 18),
                        onPressed: () => _editTimeFormat(index, field),
                      ),
                    IconButton(
                      tooltip: '下移',
                      icon: const Icon(Icons.arrow_downward, size: 18),
                      onPressed: index == fields.length - 1
                          ? null
                          : () => _moveField(index, 1),
                    ),
                    if (!field.isHeader && fields.length > 1)
                      IconButton(
                        tooltip: '移除字段',
                        icon: const Icon(Icons.delete_outline, size: 18),
                        onPressed: () => _removeField(index),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showAddFieldSheet() async {
    final existingKeys = _workingConfig.fields.map((f) => f.fieldKey).toSet();
    final available = _addableFieldSpecs.where((spec) {
      if (spec.$1 == WatermarkFieldKey.staticText) return true;
      return !existingKeys.contains(spec.$1);
    }).toList();

    if (available.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('全部内置字段均已添加')),
      );
      return;
    }

    final picked = await showModalBottomSheet<(String, String, String)>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: <Widget>[
            const ListTile(
              title: Text(
                '添加水印字段',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const Divider(height: 1),
            for (final spec in available)
              ListTile(
                title: Text(spec.$2),
                subtitle: Text(spec.$3),
                trailing: const Icon(Icons.add_circle_outline),
                onTap: () => Navigator.of(ctx).pop(spec),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;

    if (picked.$1 == WatermarkFieldKey.staticText) {
      await _addStaticTextField();
      return;
    }

    final next = List<WatermarkField>.from(_workingConfig.fields)
      ..add(
        WatermarkField(
          fieldKey: picked.$1,
          label: picked.$2,
          visible: true,
        ),
      );
    _commitConfig(_workingConfig.copyWith(fields: next));
  }

  Future<void> _addStaticTextField() async {
    final labelCtrl = TextEditingController(text: '说明');
    final valueCtrl = TextEditingController();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加自定义固定文本'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(
                labelText: '标签前缀（可留空）',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: valueCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '固定显示内容',
                hintText: '如：仅供工程验收留档',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(
              (labelCtrl.text.trim(), valueCtrl.text.trim()),
            ),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    labelCtrl.dispose();
    valueCtrl.dispose();
    if (result == null || result.$2.isEmpty || !mounted) return;

    final next = List<WatermarkField>.from(_workingConfig.fields)
      ..add(
        WatermarkField(
          fieldKey: WatermarkFieldKey.staticText,
          label: result.$1,
          staticText: result.$2,
          visible: true,
        ),
      );
    _commitConfig(_workingConfig.copyWith(fields: next));
  }

  void _removeField(int index) {
    final next = List<WatermarkField>.from(_workingConfig.fields)
      ..removeAt(index);
    _commitConfig(_workingConfig.copyWith(fields: next));
  }

  void _moveField(int index, int delta) {
    final next = List<WatermarkField>.from(_workingConfig.fields);
    final item = next.removeAt(index);
    next.insert(index + delta, item);
    _commitConfig(_workingConfig.copyWith(fields: next));
  }

  Future<void> _editTimeFormat(int index, WatermarkField field) async {
    const formats = <String>[
      'yyyy-MM-dd HH:mm:ss',
      'yyyy-MM-dd HH:mm',
      'yyyy/MM/dd HH:mm:ss',
      'yyyy/MM/dd HH:mm',
      'yyyy-MM-dd',
    ];
    final current = field.timeFormat ?? 'yyyy-MM-dd HH:mm:ss';
    final selected = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('选择时间显示格式'),
        children: formats.map((fmt) {
          final isSelected = fmt == current;
          return ListTile(
            title: Text(fmt),
            trailing: isSelected
                ? Icon(Icons.check, color: Theme.of(ctx).colorScheme.primary)
                : null,
            onTap: () => Navigator.of(ctx).pop(fmt),
          );
        }).toList(),
      ),
    );
    if (selected == null || selected == current) return;
    final next = List<WatermarkField>.from(_workingConfig.fields);
    next[index] = field.copyWith(timeFormat: selected);
    _commitConfig(_workingConfig.copyWith(fields: next));
  }

  Future<void> _editFieldLabel(int index, WatermarkField field) async {
    final ctrl = TextEditingController(text: field.label);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑字段标签前缀'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '标签文字（留空则仅显示值）',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (updated != null) {
      final next = List<WatermarkField>.from(_workingConfig.fields);
      next[index] = field.copyWith(label: updated);
      _commitConfig(_workingConfig.copyWith(fields: next));
    }
  }

  Widget _buildStyleSectionHeader(String title) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: <Widget>[
          Container(
            width: 3,
            height: 15,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStyleTab() {
    final style = _workingConfig.style;
    final layout = _activeLayout;
    final bgOpacity = style.backgroundColor.a.clamp(0.0, 1.0);
    final headerOpacity = style.headerColor.a.clamp(0.0, 1.0);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        // 1. 内容段样式（背景色、背景透明度、正文文字色、标签色）
        _buildStyleSectionHeader('内容段（施工部位、时间、地点、备注等）'),
        const Text('内容段背景颜色'),
        const SizedBox(height: 6),
        _buildColorRow(
          presets: _bgColorPresets,
          selectedHex: style.backgroundColorHex,
          ignoreAlpha: true,
          onSelect: (hex) => _commitConfig(
            _workingConfig.copyWith(
              style: style.copyWith(
                backgroundColorHex: replaceHexRgbKeepingAlpha(
                  style.backgroundColorHex,
                  hex,
                  fallbackArgb: 0x99000000,
                  defaultOpacityIfZero: 0.6,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('内容段背景不透明度：${(bgOpacity * 100).round()}%'),
        Slider(
          value: bgOpacity,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _workingConfig.copyWith(
              style: style.copyWith(
                backgroundColorHex: withHexOpacity(
                  style.backgroundColorHex,
                  v,
                  fallbackArgb: 0x99000000,
                ),
              ),
            ),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
        const Text('内容段文字颜色'),
        const SizedBox(height: 6),
        _buildColorRow(
          presets: _textColorPresets,
          selectedHex: style.effectiveBodyTextColorHex,
          onSelect: (hex) => _commitConfig(
            _workingConfig.copyWith(
              style: style.copyWith(bodyTextColorHex: hex),
            ),
          ),
        ),
        const SizedBox(height: 10),
        const Text('内容段标签颜色'),
        const SizedBox(height: 6),
        _buildColorRow(
          presets: _accentColorPresets,
          selectedHex: style.accentColorHex,
          onSelect: (hex) => _commitConfig(
            _workingConfig.copyWith(
              style: style.copyWith(accentColorHex: hex),
            ),
          ),
        ),

        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Divider(height: 1),
        ),

        // 2. 项目名称与单位栏样式
        _buildStyleSectionHeader('项目名称与单位栏（工程名称、施工/监理单位）'),
        const Text('标题/单位背景颜色'),
        const SizedBox(height: 6),
        _buildColorRow(
          presets: _headerColorPresets,
          selectedHex: style.headerColorHex,
          ignoreAlpha: true,
          onSelect: (hex) => _commitConfig(
            _workingConfig.copyWith(
              style: style.copyWith(
                headerColorHex: replaceHexRgbKeepingAlpha(
                  style.headerColorHex,
                  hex,
                  fallbackArgb: 0xE61565C0,
                  defaultOpacityIfZero: 0.9,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('标题/单位背景不透明度：${(headerOpacity * 100).round()}%'),
        Slider(
          value: headerOpacity,
          min: 0.0,
          max: 1.0,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _workingConfig.copyWith(
              style: style.copyWith(
                headerColorHex: withHexOpacity(
                  style.headerColorHex,
                  v,
                  fallbackArgb: 0xE61565C0,
                ),
              ),
            ),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
        const Text('标题/单位文字颜色'),
        const SizedBox(height: 6),
        _buildColorRow(
          presets: _textColorPresets,
          selectedHex: style.textColorHex,
          onSelect: (hex) => _commitConfig(
            _workingConfig.copyWith(
              style: style.copyWith(
                textColorHex: hex,
                // 保持内容段文字色独立，不随标题文字色变更而意外联动
                bodyTextColorHex: style.bodyTextColorHex ?? style.textColorHex,
              ),
            ),
          ),
        ),

        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Divider(height: 1),
        ),

        // 3. 通用排版
        _buildStyleSectionHeader('通用排版'),
        Text('正文字号（基准短边 1080）：${style.baseFontSize.round()}'),
        Slider(
          value: style.baseFontSize.clamp(20.0, 56.0),
          min: 20.0,
          max: 56.0,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _workingConfig.copyWith(
              style: style.copyWith(baseFontSize: v, titleFontSize: v + 6),
            ),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
        Text('卡片圆角（基准短边 1080）：${style.borderRadius.round()}'),
        Slider(
          value: style.borderRadius.clamp(0.0, 48.0),
          min: 0.0,
          max: 48.0,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _workingConfig.copyWith(
              style: style.copyWith(borderRadius: v),
            ),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
        Text('整体不透明度：${(layout.opacity * 100).round()}%'),
        Slider(
          value: layout.opacity.clamp(0.2, 1.0),
          min: 0.2,
          max: 1.0,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _replaceActiveLayout(_workingConfig, layout.copyWith(opacity: v)),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('文字加粗'),
          value: style.fontWeightName == 'bold',
          onChanged: (v) => _commitConfig(
            _workingConfig.copyWith(
              style: style.copyWith(fontWeightName: v ? 'bold' : 'normal'),
            ),
          ),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('文字阴影（增强强光照片可读性）'),
          value: style.textShadow,
          onChanged: (v) => _commitConfig(
            _workingConfig.copyWith(
              style: style.copyWith(textShadow: v),
            ),
          ),
        ),
      ],
    );
  }

  static bool _sameRgb(Color a, Color b) {
    return (a.r * 255).round() == (b.r * 255).round() &&
        (a.g * 255).round() == (b.g * 255).round() &&
        (a.b * 255).round() == (b.b * 255).round();
  }

  static bool _sameArgb(Color a, Color b) {
    return (a.a * 255).round() == (b.a * 255).round() && _sameRgb(a, b);
  }

  Widget _buildColorRow({
    required List<String> presets,
    required String selectedHex,
    required ValueChanged<String> onSelect,
    bool ignoreAlpha = false,
  }) {
    final selectedColor = parseHexColor(selectedHex, 0x00000000);
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: <Widget>[
        for (final hex in presets)
          Builder(
            builder: (context) {
              final presetColor = parseHexColor(hex, 0x00000000);
              final isTransparentPreset = presetColor.a == 0;
              final isSelected = ignoreAlpha
                  ? (isTransparentPreset
                      ? selectedColor.a <= 0.001
                      : selectedColor.a > 0.001 &&
                          _sameRgb(selectedColor, presetColor))
                  : _sameArgb(selectedColor, presetColor);
              final checkColor = presetColor.computeLuminance() > 0.5
                  ? Colors.black87
                  : Colors.white;
              return GestureDetector(
                onTap: () => onSelect(hex),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: presetColor,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected
                          ? Theme.of(context).colorScheme.primary
                          : Colors.grey.shade400,
                      width: isSelected ? 3 : 1,
                    ),
                  ),
                  child: isTransparentPreset
                      ? const Icon(Icons.block, size: 16, color: Colors.grey)
                      : (isSelected
                          ? Icon(Icons.check, size: 18, color: checkColor)
                          : null),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildLogoTab() {
    final logo = _workingConfig.logoConfig;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: <Widget>[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('显示企业 / 工程 LOGO'),
          subtitle: const Text('使用当前工程在「工程」页上传的 LOGO'),
          value: logo.visible,
          onChanged: (v) => _commitConfig(
            _workingConfig.copyWith(logoConfig: logo.copyWith(visible: v)),
          ),
        ),
        const SizedBox(height: 8),
        const Text('LOGO 位置'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: <Widget>[
            for (final pos in WatermarkLogoPosition.values)
              ChoiceChip(
                label: Text(
                  switch (pos) {
                    WatermarkLogoPosition.topLeft => '左上',
                    WatermarkLogoPosition.topRight => '右上',
                    WatermarkLogoPosition.bottomLeft => '左下',
                    WatermarkLogoPosition.bottomRight => '右下',
                  },
                ),
                selected: logo.position == pos,
                onSelected: (_) => _commitConfig(
                  _workingConfig.copyWith(
                    logoConfig: logo.copyWith(position: pos),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text('LOGO 尺寸（基准短边 1080）：${logo.size.round()}'),
        Slider(
          value: logo.size.clamp(40.0, 160.0),
          min: 40.0,
          max: 160.0,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _workingConfig.copyWith(logoConfig: logo.copyWith(size: v)),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
        Text('LOGO 不透明度：${(logo.opacity * 100).round()}%'),
        Slider(
          value: logo.opacity.clamp(0.2, 1.0),
          min: 0.2,
          max: 1.0,
          onChanged: (v) => _updateLiveConfigWithoutHistory(
            _workingConfig.copyWith(logoConfig: logo.copyWith(opacity: v)),
          ),
          onChangeEnd: (_) => _commitConfig(_workingConfig),
        ),
      ],
    );
  }
}
