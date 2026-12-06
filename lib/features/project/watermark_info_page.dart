import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/location/geocoding_service.dart';
import '../../core/location/location_service.dart';
import '../../core/location/weather_service.dart';
import '../../core/storage/app_storage_service.dart';
import '../../core/watermark/engine/watermark_preview_widget.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../../core/watermark/presets/builtin_logos.dart';
import '../settings/app_settings_service.dart';
import '../template/template_editor_page.dart';
import '../template/template_service.dart';
import 'project_service.dart';
import 'quick_parts_page.dart';

export '../../core/watermark/presets/builtin_logos.dart'
    show BuiltinLogoSpec, kBuiltinLogos;

/// 编辑水印页：直接维护当前水印信息（内置/自选 LOGO、工程名、地点、当天天气、经纬度、参建单位、常用部位）。
class WatermarkInfoPage extends ConsumerStatefulWidget {
  const WatermarkInfoPage({super.key});

  /// 本页可直接编辑并控制显隐的标准工程字段及其默认标签。
  static const Map<String, String> standardFieldLabels = <String, String>{
    WatermarkFieldKey.projectName: '工程名称',
    WatermarkFieldKey.address: '拍摄地点',
    WatermarkFieldKey.clientUnit: '建设单位',
    WatermarkFieldKey.contractorUnit: '施工单位',
    WatermarkFieldKey.supervisorUnit: '监理单位',
    WatermarkFieldKey.manager: '现场负责人',
  };

  /// 将字段显隐覆盖表安全合并到模板配置中：
  /// 1. 保留模板原有的布局、样式、LOGO 与字段顺序；
  /// 2. 更新已有字段的 `visible` 状态；
  /// 3. 若用户启用了标准工程字段（如建设单位/现场负责人）而当前模板尚未包含，则自动补齐该字段。
  static WatermarkTemplateConfig mergeFieldVisibility(
    WatermarkTemplateConfig config,
    Map<String, bool> overrides,
  ) {
    if (overrides.isEmpty) return config;

    final existingKeys = <String>{};
    final updatedFields = <WatermarkField>[];
    for (final field in config.fields) {
      existingKeys.add(field.fieldKey);
      if (overrides.containsKey(field.fieldKey)) {
        updatedFields.add(field.copyWith(visible: overrides[field.fieldKey]));
      } else {
        updatedFields.add(field);
      }
    }

    final toInsert = <WatermarkField>[];
    for (final entry in standardFieldLabels.entries) {
      final key = entry.key;
      if (!existingKeys.contains(key) && overrides[key] == true) {
        toInsert.add(
          WatermarkField(
            fieldKey: key,
            label: entry.value,
            visible: true,
          ),
        );
      }
    }

    if (toInsert.isNotEmpty) {
      final remarkIndex = updatedFields.lastIndexWhere(
        (f) => f.fieldKey == WatermarkFieldKey.remark,
      );
      if (remarkIndex >= 0) {
        updatedFields.insertAll(remarkIndex, toInsert);
      } else {
        updatedFields.addAll(toInsert);
      }
    }

    return config.copyWith(fields: updatedFields);
  }

  @override
  ConsumerState<WatermarkInfoPage> createState() => _WatermarkInfoPageState();
}

class _WatermarkInfoPageState extends ConsumerState<WatermarkInfoPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _latController = TextEditingController();
  final TextEditingController _lngController = TextEditingController();
  final TextEditingController _clientController = TextEditingController();
  final TextEditingController _contractorController = TextEditingController();
  final TextEditingController _supervisorController = TextEditingController();
  final TextEditingController _managerController = TextEditingController();

  Project? _activeProject;
  String? _logoPath;
  bool _hasValidLogo = false;
  bool _clearLogo = false;
  bool _showWeather = true;
  AddressDetailLevel _addressDetailLevel = AddressDetailLevel.standard;
  bool _showCoordinates = true;
  bool _useCustomCoords = false;
  bool _loaded = false;
  bool _saving = false;
  bool _fetchingGps = false;
  String _initialSnapshot = '';
  Template? _activeTemplate;
  final Map<String, bool> _fieldVisible = <String, bool>{};
  final Set<String> _templateExistingFieldKeys = <String>{};
  final Set<String> _explicitlyToggledFields = <String>{};
  String? _cachedPreviewJson;
  WatermarkTemplateConfig? _cachedPreviewConfig;

  @override
  void initState() {
    super.initState();
    // TextField 的文本变化默认不会触发本页 setState，脏检查会停留在旧值导致返回时静默丢修改。
    for (final controller in <TextEditingController>[
      _nameController,
      _addressController,
      _latController,
      _lngController,
      _clientController,
      _contractorController,
      _supervisorController,
      _managerController,
    ]) {
      controller.addListener(_handleTextChanged);
    }
    _loadInitialData();
  }

  void _handleTextChanged() {
    if (_loaded && mounted) {
      setState(() {});
    }
  }

  Future<bool> _checkLogoExists(String? path, bool cleared) async {
    if (cleared || path == null || path.isEmpty) return false;
    try {
      return await File(path).exists();
    } catch (_) {
      return false;
    }
  }

  String _currentSnapshot() {
    final visKeys = _fieldVisible.keys.toList()..sort();
    final visStr = visKeys.map((k) => '$k:${_fieldVisible[k]}').join(',');
    return '${_nameController.text}|${_addressController.text}|'
        '${_latController.text}|${_lngController.text}|'
        '${_clientController.text}|${_contractorController.text}|'
        '${_supervisorController.text}|${_managerController.text}|'
        '$_logoPath|$_clearLogo|$_showWeather|${_addressDetailLevel.name}|'
        '$_showCoordinates|$_useCustomCoords|$visStr';
  }

  bool get _isDirty => _loaded && _currentSnapshot() != _initialSnapshot;

  void _applyTemplateFieldsState(Template? tpl) {
    _activeTemplate = tpl;
    _fieldVisible.clear();
    _templateExistingFieldKeys.clear();
    _explicitlyToggledFields.clear();
    _cachedPreviewJson = null;
    _cachedPreviewConfig = null;
    if (tpl != null) {
      try {
        final cfg = WatermarkTemplateConfig.fromJsonString(tpl.configJson);
        for (final f in cfg.fields) {
          _fieldVisible[f.fieldKey] = f.visible;
          _templateExistingFieldKeys.add(f.fieldKey);
        }
      } catch (_) {}
    }
    for (final key in WatermarkInfoPage.standardFieldLabels.keys) {
      _fieldVisible.putIfAbsent(key, () => true);
    }
  }

  Map<String, bool> _buildEffectiveVisibilityOverrides() {
    final textByKey = <String, String>{
      WatermarkFieldKey.projectName: _nameController.text.trim(),
      WatermarkFieldKey.address: _addressController.text.trim(),
      WatermarkFieldKey.clientUnit: _clientController.text.trim(),
      WatermarkFieldKey.contractorUnit: _contractorController.text.trim(),
      WatermarkFieldKey.supervisorUnit: _supervisorController.text.trim(),
      WatermarkFieldKey.manager: _managerController.text.trim(),
    };
    final result = <String, bool>{};
    for (final entry in _fieldVisible.entries) {
      final key = entry.key;
      final visible = entry.value;
      final alreadyInTemplate = _templateExistingFieldKeys.contains(key);
      final userToggled = _explicitlyToggledFields.contains(key);
      final hasText = (textByKey[key] ?? '').isNotEmpty;
      if (alreadyInTemplate || userToggled || (hasText && visible)) {
        result[key] = visible;
      }
    }
    return result;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _latController.dispose();
    _lngController.dispose();
    _clientController.dispose();
    _contractorController.dispose();
    _supervisorController.dispose();
    _managerController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    final projectsDao = ref.read(projectsDaoProvider);
    var current = await projectsDao.getCurrentProject();
    if (current == null) {
      final all = await projectsDao.getAllProjects();
      if (all.isNotEmpty) {
        current = all.first;
        await projectsDao.setCurrentProject(current.id);
      }
    }

    final templatesDao = ref.read(templatesDaoProvider);
    final activeTpl = await templatesDao.getDefaultTemplate() ??
        (await templatesDao.getAllTemplates()).firstOrNull;
    final logoValid = await _checkLogoExists(current?.logoPath, false);

    final settings = ref.read(appSettingsProvider);
    if (!mounted) return;
    setState(() {
      _activeProject = current;
      _applyTemplateFieldsState(activeTpl);
      _nameController.text = current?.name ?? '';
      _addressController.text = current?.address ?? '';
      _clientController.text = current?.clientUnit ?? '';
      _contractorController.text = current?.contractorUnit ?? '';
      _supervisorController.text = current?.supervisorUnit ?? '';
      _managerController.text = current?.manager ?? '';
      _logoPath = current?.logoPath;
      _hasValidLogo = logoValid;
      _clearLogo = false;
      _showWeather = settings.showWeather;
      _addressDetailLevel = settings.addressDetailLevel;
      _showCoordinates = settings.showCoordinates;
      _useCustomCoords = settings.useCustomCoordinates;
      _latController.text =
          settings.customLat != null ? settings.customLat!.toStringAsFixed(6) : '';
      _lngController.text =
          settings.customLng != null ? settings.customLng!.toStringAsFixed(6) : '';
      _loaded = true;
      _initialSnapshot = _currentSnapshot();
    });
  }

  Future<void> _selectBuiltinLogo(BuiltinLogoSpec spec) async {
    try {
      final byteData = await rootBundle.load(spec.assetPath);
      final savedPath = await ref
          .read(appStorageServiceProvider)
          .saveLogoBytesToPrivateDir(
            bytes: byteData.buffer.asUint8List(),
            logoKey: spec.key,
          );
      final exists = await _checkLogoExists(savedPath, false);
      if (!mounted) return;
      setState(() {
        _logoPath = savedPath;
        _hasValidLogo = exists;
        _clearLogo = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已选用内置 LOGO：${spec.label}（点击保存生效）')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('加载内置 LOGO 失败：$e')),
      );
    }
  }

  Future<void> _pickLogoFromGallery() async {
    try {
      final path =
          await ref.read(projectServiceProvider).pickLogoFromGallery();
      if (path == null || !mounted) return;
      final exists = await _checkLogoExists(path, false);
      if (!mounted) return;
      setState(() {
        _logoPath = path;
        _hasValidLogo = exists;
        _clearLogo = false;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('选择相册 LOGO 失败：$e')),
      );
    }
  }

  Future<void> _fillCurrentGps() async {
    if (_fetchingGps) return;
    setState(() => _fetchingGps = true);
    try {
      final loc = await ref.read(locationServiceProvider).resolveLocation(
            projectPresetAddress: _addressController.text.trim(),
            requestPermissionIfNeeded: true,
            addressDetailLevel: _addressDetailLevel,
          );
      if (!mounted) return;
      if (loc.wgs84Lat != null && loc.wgs84Lng != null) {
        setState(() {
          _useCustomCoords = true;
          _latController.text = loc.wgs84Lat!.toStringAsFixed(6);
          _lngController.text = loc.wgs84Lng!.toStringAsFixed(6);
          if (_addressController.text.trim().isEmpty &&
              loc.addressText.isNotEmpty &&
              loc.locationSource != LocationSourceType.failed) {
            _addressController.text = loc.addressText;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已获取当前 GPS 经纬度并开启自定义坐标')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(loc.failureReason ?? '暂未获取到 GPS 信号，可手动输入')),
        );
      }
    } finally {
      if (mounted) setState(() => _fetchingGps = false);
    }
  }

  Future<void> _silentFetchWeather() async {
    try {
      double? lat = double.tryParse(_latController.text.trim());
      double? lng = double.tryParse(_lngController.text.trim());
      if (lat == null || lng == null) {
        final loc = await ref.read(locationServiceProvider).resolveLocation(
              requestPermissionIfNeeded: false,
            );
        lat = loc.wgs84Lat;
        lng = loc.wgs84Lng;
      }
      if (lat == null || lng == null) return;

      final weather = await ref.read(weatherServiceProvider).fetchWeatherText(
            lat: lat,
            lng: lng,
          );
      if (!mounted || weather == null || weather.isEmpty) return;
      final latest = ref.read(appSettingsProvider);
      await ref.read(appSettingsProvider.notifier).updateSettings(
            latest.copyWith(
              weatherText: weather,
              weatherFetchedAt: DateTime.now(),
              weatherLat: lat,
              weatherLng: lng,
            ),
          );
    } catch (_) {
      // 网络离线时静默保留上次缓存天气
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim().isEmpty
        ? '默认工程水印'
        : _nameController.text.trim();

    final parsedLat = double.tryParse(_latController.text.trim());
    final parsedLng = double.tryParse(_lngController.text.trim());
    final isLatValid = parsedLat != null &&
        parsedLat.isFinite &&
        parsedLat >= -90.0 &&
        parsedLat <= 90.0;
    final isLngValid = parsedLng != null &&
        parsedLng.isFinite &&
        parsedLng >= -180.0 &&
        parsedLng <= 180.0;

    if (_showCoordinates &&
        _useCustomCoords &&
        (!isLatValid || !isLngValid)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入合法经纬度：纬度 [-90, 90]，经度 [-180, 180]')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final projectService = ref.read(projectServiceProvider);
      if (_activeProject == null) {
        final newId = await projectService.createProject(
          name: name,
          address: _addressController.text,
          clientUnit: _clientController.text,
          contractorUnit: _contractorController.text,
          supervisorUnit: _supervisorController.text,
          manager: _managerController.text,
          sourceLogoPath: _clearLogo ? null : _logoPath,
          setAsCurrent: true,
        );
        _activeProject = await ref.read(projectsDaoProvider).getProjectById(newId);
      } else {
        await projectService.updateProject(
          existing: _activeProject!,
          name: name,
          address: _addressController.text,
          clientUnit: _clientController.text,
          contractorUnit: _contractorController.text,
          supervisorUnit: _supervisorController.text,
          manager: _managerController.text,
          newSourceLogoPath: _clearLogo ? null : _logoPath,
          clearLogo: _clearLogo,
          setAsCurrent: true,
        );
        _activeProject = await ref
            .read(projectsDaoProvider)
            .getProjectById(_activeProject!.id);
      }

      final curSettings = ref.read(appSettingsProvider);
      await ref.read(appSettingsProvider.notifier).updateSettings(
            curSettings.copyWith(
              showWeather: _showWeather,
              addressDetailLevel: _addressDetailLevel,
              showCoordinates: _showCoordinates,
              useCustomCoordinates: _useCustomCoords,
              customLat: isLatValid ? parsedLat : null,
              customLng: isLngValid ? parsedLng : null,
              clearCustomCoords: !_useCustomCoords && (!isLatValid || !isLngValid),
            ),
          );

      final templatesDao = ref.read(templatesDaoProvider);
      final latestTemplate = _activeTemplate != null
          ? (await templatesDao.getTemplateById(_activeTemplate!.id) ??
              await templatesDao.getDefaultTemplate())
          : await templatesDao.getDefaultTemplate();
      if (latestTemplate != null) {
        final cfg =
            WatermarkTemplateConfig.fromJsonString(latestTemplate.configJson);
        final overrides = _buildEffectiveVisibilityOverrides();
        final updatedCfg =
            WatermarkInfoPage.mergeFieldVisibility(cfg, overrides);
        if (updatedCfg.toJsonString() != latestTemplate.configJson) {
          await ref
              .read(templateServiceProvider)
              .saveConfig(latestTemplate, updatedCfg);
        }
        final refreshed =
            await templatesDao.getTemplateById(latestTemplate.id) ??
                latestTemplate;
        _applyTemplateFieldsState(refreshed);
      }

      final savedLogoValid =
          await _checkLogoExists(_activeProject?.logoPath, false);
      if (!mounted) return;
      setState(() {
        _logoPath = _activeProject?.logoPath;
        _hasValidLogo = savedLogoValid;
        _clearLogo = false;
        _initialSnapshot = _currentSnapshot();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('水印信息已保存，回到拍照页即刻生效')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('保存失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openQuickParts() async {
    if (_activeProject == null) {
      await _save();
    }
    if (_activeProject == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => QuickPartsPage(project: _activeProject!),
      ),
    );
  }

  Future<void> _reloadActiveTemplateAfterEditor({Template? fallback}) async {
    final templatesDao = ref.read(templatesDaoProvider);
    final latest = await templatesDao.getDefaultTemplate() ??
        (fallback != null
            ? await templatesDao.getTemplateById(fallback.id)
            : null) ??
        (await templatesDao.getAllTemplates()).firstOrNull;
    if (!mounted) return;
    final wasDirty = _isDirty;
    setState(() {
      _applyTemplateFieldsState(latest);
      if (!wasDirty) {
        _initialSnapshot = _currentSnapshot();
      }
    });
  }

  Future<void> _openTemplateLayoutEditor([Template? target]) async {
    final templatesDao = ref.read(templatesDaoProvider);
    Template? active = target;
    if (active != null) {
      active = await templatesDao.getTemplateById(active.id) ?? active;
    } else {
      active = await templatesDao.getDefaultTemplate() ??
          (await templatesDao.getAllTemplates()).firstOrNull;
    }
    if (active == null || !mounted) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => TemplateEditorPage(template: active!),
      ),
    );
    await _reloadActiveTemplateAfterEditor(fallback: active);
  }

  Future<bool> _confirmDiscardIfDirty({
    String title = '放弃未保存的修改？',
    String content = '当前水印设置尚未保存，继续操作将丢失未保存的修改。',
    String confirmLabel = '放弃并继续',
  }) async {
    if (!_isDirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('继续编辑'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _confirmDiscardAndPop() async {
    final discard = await _confirmDiscardIfDirty(
      content: '当前水印设置尚未保存，返回将丢失本次修改。',
      confirmLabel: '放弃修改',
    );
    if (discard && mounted) {
      setState(() => _initialSnapshot = _currentSnapshot());
      Navigator.of(context).pop();
    }
  }

  Widget _buildFieldInput({
    required TextEditingController controller,
    required String fieldKey,
    required String labelText,
    String? hintText,
  }) {
    final isVisible = _fieldVisible[fieldKey] ?? true;
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        border: const OutlineInputBorder(),
        isDense: true,
        suffixIcon: IconButton(
          tooltip: isVisible ? '当前在水印中显示，点击隐藏' : '当前已隐藏，点击恢复显示',
          icon: Icon(
            isVisible ? Icons.visibility : Icons.visibility_off,
            size: 20,
            color: isVisible ? null : Colors.grey,
          ),
          onPressed: () {
            setState(() {
              _fieldVisible[fieldKey] = !isVisible;
              _explicitlyToggledFields.add(fieldKey);
            });
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final hasValidLogo = !_clearLogo && _hasValidLogo && _logoPath != null;

    return PopScope(
      canPop: !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _confirmDiscardAndPop();
        }
      },
      child: Scaffold(
      appBar: AppBar(
        title: const Text('水印设置'),
        actions: <Widget>[
          TextButton.icon(
            onPressed: _openTemplateLayoutEditor,
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('调整布局'),
          ),
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中...' : '保存'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          _buildProjectSwitcherCard(),
          const SizedBox(height: 10),
          _buildTemplateSwitcherCard(),
          const SizedBox(height: 12),
          _buildLivePreviewCard(),
          const SizedBox(height: 12),
          // 1. 内置企业 LOGO 快捷选择 + 相册自选
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: hasValidLogo
                            ? Image.file(
                                File(_logoPath!),
                                fit: BoxFit.contain,
                                cacheWidth: 180,
                              )
                            : const Icon(Icons.apartment, size: 30),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '水印 LOGO',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 8,
                              children: <Widget>[
                                FilledButton.tonalIcon(
                                  onPressed: _pickLogoFromGallery,
                                  icon: const Icon(Icons.photo_outlined, size: 16),
                                  label: const Text('从相册选'),
                                ),
                                if (hasValidLogo)
                                  TextButton(
                                    onPressed: () {
                                      setState(() {
                                        _logoPath = null;
                                        _hasValidLogo = false;
                                        _clearLogo = true;
                                      });
                                    },
                                    child: const Text('移除'),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '内置企业 LOGO（点一下直接选用）：',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      for (final spec in kBuiltinLogos)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () => _selectBuiltinLogo(spec),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: (_logoPath ?? '')
                                            .split(RegExp(r'[/\\]'))
                                            .last
                                            .contains(spec.key)
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                            .colorScheme
                                            .outlineVariant,
                                    width: (_logoPath ?? '')
                                            .split(RegExp(r'[/\\]'))
                                            .last
                                            .contains(spec.key)
                                        ? 2
                                        : 1,
                                  ),
                                ),
                                child: Column(
                                  children: <Widget>[
                                    Image.asset(
                                      spec.assetPath,
                                      height: 32,
                                      fit: BoxFit.contain,
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      spec.label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. 当天天气显示开关（自动根据定位获取）
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('在水印中显示当天天气'),
                subtitle: Text(
                  _showWeather
                      ? (ref.watch(appSettingsProvider).weatherText.trim().isNotEmpty
                          ? '已自动获取：${ref.watch(appSettingsProvider).weatherText.trim()}'
                          : '将根据当前定位自动获取当天天气')
                      : '关闭后水印将完全隐藏天气行',
                ),
                value: _showWeather,
                onChanged: (v) {
                  setState(() => _showWeather = v);
                  if (v &&
                      ref.read(appSettingsProvider).weatherText.trim().isEmpty) {
                    _silentFetchWeather();
                  }
                },
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3. 定位地址精简度配置卡片
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '定位地址精简度',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<AddressDetailLevel>(
                      segments: <ButtonSegment<AddressDetailLevel>>[
                        for (final level in AddressDetailLevel.values)
                          ButtonSegment<AddressDetailLevel>(
                            value: level,
                            label: Text(level.label),
                          ),
                      ],
                      selected: <AddressDetailLevel>{_addressDetailLevel},
                      onSelectionChanged: (set) {
                        setState(() => _addressDetailLevel = set.first);
                      },
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _addressDetailLevel.description,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4. 经纬度配置卡片
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('在水印中显示经纬度'),
                    subtitle: const Text('关闭后水印将完全隐藏经纬度行'),
                    value: _showCoordinates,
                    onChanged: (v) {
                      setState(() => _showCoordinates = v);
                    },
                  ),
                  if (_showCoordinates) ...<Widget>[
                    const Divider(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('自定义经纬度'),
                      subtitle: const Text('关闭时自动跟随实时 GPS，开启后使用下方填写的经纬度'),
                      value: _useCustomCoords,
                      onChanged: (v) {
                        setState(() => _useCustomCoords = v);
                      },
                    ),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: _latController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: '纬度 (Lat)',
                              hintText: '如 34.341568',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _lngController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: '经度 (Lng)',
                              hintText: '如 108.940175',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _fetchingGps ? null : _fillCurrentGps,
                        icon: const Icon(Icons.my_location, size: 16),
                        label: Text(_fetchingGps ? '定位中...' : '填入当前 GPS 坐标'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 4. 工程与参建信息
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '水印文字内容',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '未填写的字段拍照时自动隐藏；点击右侧眼睛图标可手动控制显隐',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.grey.shade600,
                        ),
                  ),
                  const SizedBox(height: 10),
                  _buildFieldInput(
                    controller: _nameController,
                    fieldKey: WatermarkFieldKey.projectName,
                    labelText: '工程名称',
                  ),
                  const SizedBox(height: 10),
                  _buildFieldInput(
                    controller: _addressController,
                    fieldKey: WatermarkFieldKey.address,
                    labelText: '拍摄地点（预设地址）',
                    hintText: '离线或室内无 GPS 信号时自动降级使用',
                  ),
                  const SizedBox(height: 10),
                  _buildFieldInput(
                    controller: _clientController,
                    fieldKey: WatermarkFieldKey.clientUnit,
                    labelText: '建设单位',
                  ),
                  const SizedBox(height: 10),
                  _buildFieldInput(
                    controller: _contractorController,
                    fieldKey: WatermarkFieldKey.contractorUnit,
                    labelText: '施工单位',
                  ),
                  const SizedBox(height: 10),
                  _buildFieldInput(
                    controller: _supervisorController,
                    fieldKey: WatermarkFieldKey.supervisorUnit,
                    labelText: '监理单位',
                  ),
                  const SizedBox(height: 10),
                  _buildFieldInput(
                    controller: _managerController,
                    fieldKey: WatermarkFieldKey.manager,
                    labelText: '现场负责人',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _openQuickParts,
                    icon: const Icon(Icons.label_outline, size: 18),
                    label: const Text('管理常用施工部位快捷词'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          FilledButton.icon(
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(_saving ? '保存中...' : '保存水印设置'),
          ),
          const SizedBox(height: 24),
        ],
      ),
      ),
    );
  }

  Widget _buildProjectSwitcherCard() {
    final projectName = _nameController.text.trim().isEmpty
        ? (_activeProject?.name ?? '默认工程')
        : _nameController.text.trim();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.folder_special_outlined),
        title: Text(
          projectName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: const Text('当前生效工地项目 · 点击切换、新建或管理'),
        trailing: const Icon(Icons.swap_horiz),
        onTap: _showProjectSwitcherSheet,
      ),
    );
  }

  Widget _buildTemplateSwitcherCard() {
    final templates =
        ref.watch(allTemplatesProvider).asData?.value ?? const <Template>[];
    final active = templates.cast<Template?>().firstWhere(
          (t) => t?.isDefault == true,
          orElse: () => _activeTemplate ?? templates.firstOrNull,
        );
    final label = active?.name ?? '工程标准款';
    final tag = active?.isPreset == false ? '自定义模板' : '内置预置';
    return Card(
      child: ListTile(
        leading: const Icon(Icons.dashboard_customize_outlined),
        title: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text('当前水印模板（$tag）· 点击切换 4 套预置或管理自定义模板'),
        trailing: const Icon(Icons.chevron_right),
        onTap: _showTemplateSwitcherSheet,
      ),
    );
  }

  Future<void> _showTemplateSwitcherSheet() async {
    final templates = await ref.read(templatesDaoProvider).getAllTemplates();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              title: const Text(
                '切换与管理水印模板',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: TextButton.icon(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await _openTemplateLayoutEditor();
                },
                icon: const Icon(Icons.tune, size: 18),
                label: const Text('编辑当前模板'),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: templates.length,
                itemBuilder: (_, index) {
                  final tpl = templates[index];
                  final isCurrent = tpl.isDefault || tpl.id == _activeTemplate?.id;
                  return ListTile(
                    leading: Icon(
                      isCurrent
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: isCurrent
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(tpl.name),
                    subtitle: Text(tpl.isPreset ? '内置预置模板' : '自定义模板'),
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) async {
                        Navigator.of(ctx).pop();
                        if (action == 'edit') {
                          await _openTemplateLayoutEditor(tpl);
                        } else if (action == 'duplicate') {
                          await _duplicateTemplate(tpl);
                        } else if (action == 'rename') {
                          await _renameCustomTemplate(tpl);
                        } else if (action == 'delete') {
                          await _deleteCustomTemplate(tpl);
                        }
                      },
                      itemBuilder: (_) => <PopupMenuEntry<String>>[
                        const PopupMenuItem<String>(
                          value: 'edit',
                          child: Text('调整布局与字段'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'duplicate',
                          child: Text('复制为自定义模板'),
                        ),
                        if (!tpl.isPreset) ...<PopupMenuEntry<String>>[
                          const PopupMenuItem<String>(
                            value: 'rename',
                            child: Text('重命名'),
                          ),
                          const PopupMenuItem<String>(
                            value: 'delete',
                            child: Text('删除模板'),
                          ),
                        ],
                      ],
                    ),
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      if (isCurrent) return;
                      final ok = await _confirmDiscardIfDirty(
                        content: '当前水印设置尚未保存，切换模板将放弃未保存的字段显隐修改。',
                        confirmLabel: '切换模板',
                      );
                      if (!ok || !mounted) return;
                      await ref.read(templateServiceProvider).setDefault(tpl.id);
                      if (!mounted) return;
                      final refreshed = await ref
                          .read(templatesDaoProvider)
                          .getTemplateById(tpl.id);
                      if (!mounted) return;
                      setState(() {
                        _applyTemplateFieldsState(refreshed ?? tpl);
                        _initialSnapshot = _currentSnapshot();
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已切换模板：${tpl.name}')),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _duplicateTemplate(Template source) async {
    final ctrl = TextEditingController(text: '${source.name}（副本）');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('复制为自定义模板'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '新模板名称',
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
            child: const Text('创建并启用'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    final svc = ref.read(templateServiceProvider);
    final newId = await svc.duplicateTemplate(source, customName: name);
    await svc.setDefault(newId);
    final created = await ref.read(templatesDaoProvider).getTemplateById(newId);
    if (!mounted) return;
    final wasDirty = _isDirty;
    setState(() {
      _applyTemplateFieldsState(created);
      if (!wasDirty) _initialSnapshot = _currentSnapshot();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已创建并启用模板：$name')),
    );
  }

  Future<void> _renameCustomTemplate(Template target) async {
    final ctrl = TextEditingController(text: target.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名模板'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '模板名称',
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
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    await ref.read(templateServiceProvider).renameTemplate(target, name);
    await _reloadActiveTemplateAfterEditor(fallback: target);
  }

  Future<void> _deleteCustomTemplate(Template target) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除自定义模板？'),
        content: Text('确定删除「${target.name}」吗？此操作不会影响已拍摄的照片。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(templateServiceProvider).deleteCustomTemplate(target);
    await _reloadActiveTemplateAfterEditor();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已删除模板：${target.name}')),
    );
  }

  Future<void> _showProjectSwitcherSheet() async {
    final projects = await ref.read(allProjectsProvider.future);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text(
                '切换工地项目',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              trailing: TextButton.icon(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  final ok = await _confirmDiscardIfDirty(
                    content: '当前项目有未保存的修改，新建并切换项目将丢失本次修改。',
                    confirmLabel: '放弃并新建',
                  );
                  if (!ok || !mounted) return;
                  await _createNewProject();
                },
                icon: const Icon(Icons.add, size: 18),
                label: const Text('新建项目'),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: projects.length,
                itemBuilder: (_, index) {
                  final p = projects[index];
                  final isCurrent = p.id == _activeProject?.id;
                  return ListTile(
                    leading: Icon(
                      isCurrent
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: isCurrent
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(p.name),
                    subtitle: p.address.isNotEmpty
                        ? Text(
                            p.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    trailing: PopupMenuButton<String>(
                      onSelected: (action) async {
                        Navigator.of(ctx).pop();
                        if (action == 'rename') {
                          await _renameProject(p);
                        } else if (action == 'delete') {
                          await _deleteProject(p, totalCount: projects.length);
                        }
                      },
                      itemBuilder: (_) => <PopupMenuEntry<String>>[
                        const PopupMenuItem<String>(
                          value: 'rename',
                          child: Text('重命名项目'),
                        ),
                        const PopupMenuItem<String>(
                          value: 'delete',
                          child: Text('删除项目'),
                        ),
                      ],
                    ),
                    onTap: () async {
                      Navigator.of(ctx).pop();
                      if (isCurrent) return;
                      final ok = await _confirmDiscardIfDirty(
                        content: '当前项目有未保存的水印修改，切换项目将丢失本次修改。',
                        confirmLabel: '放弃并切换',
                      );
                      if (!ok || !mounted) return;
                      await ref
                          .read(projectServiceProvider)
                          .setCurrentProject(p.id);
                      if (!mounted) return;
                      await _loadInitialData();
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _renameProject(Project target) async {
    final ctrl = TextEditingController(text: target.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名工地项目'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '工程名称',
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
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (newName == null || newName.isEmpty || !mounted) return;
    await ref.read(projectServiceProvider).updateProject(
          existing: target,
          name: newName,
          address: target.address,
          clientUnit: target.clientUnit,
          contractorUnit: target.contractorUnit,
          supervisorUnit: target.supervisorUnit,
          manager: target.manager,
          setAsCurrent: target.isCurrent,
        );
    if (!mounted) return;
    if (target.id == _activeProject?.id) {
      final wasDirty = _isDirty;
      final refreshed =
          await ref.read(projectsDaoProvider).getProjectById(target.id);
      if (!mounted) return;
      setState(() {
        _activeProject = refreshed ?? _activeProject;
        _nameController.text = newName;
        if (!wasDirty) _initialSnapshot = _currentSnapshot();
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已重命名为：$newName')),
    );
  }

  Future<void> _deleteProject(
    Project target, {
    required int totalCount,
  }) async {
    if (totalCount <= 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('至少需保留一个工地项目，无法删除最后一个项目')),
      );
      return;
    }
    if (target.id == _activeProject?.id) {
      final ok = await _confirmDiscardIfDirty(
        content: '当前项目存在未保存的修改，删除该项目将丢失这些修改。',
        confirmLabel: '继续删除',
      );
      if (!ok || !mounted) return;
    }

    var deleteLocalPhotos = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('删除工地项目？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('确定删除项目「${target.name}」吗？'),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteLocalPhotos,
                onChanged: (v) =>
                    setDialogState(() => deleteLocalPhotos = v ?? false),
                title: const Text('同时删除应用私有目录中的该项目照片'),
                subtitle: const Text('不会删除已同步到系统相册的照片'),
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
              child: const Text('确认删除'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(projectServiceProvider).deleteProject(
          project: target,
          deleteLocalPhotos: deleteLocalPhotos,
        );
    if (!mounted) return;
    if (target.id == _activeProject?.id) {
      await _loadInitialData();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已删除项目：${target.name}')),
    );
  }

  Future<void> _createNewProject() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新建工地项目'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '工程名称',
            hintText: '例如：xx高速 K12 标段',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('创建并切换'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty || !mounted) return;
    await ref.read(projectServiceProvider).createProject(
          name: name,
          setAsCurrent: true,
        );
    if (!mounted) return;
    await _loadInitialData();
  }

  Widget _buildLivePreviewCard() {
    final templatesAsync = ref.watch(allTemplatesProvider);
    final templates = templatesAsync.asData?.value ?? const <Template>[];
    final activeTemplate = templates.cast<Template?>().firstWhere(
          (t) => t?.isDefault == true,
          orElse: () => _activeTemplate ?? templates.firstOrNull,
        );
    if (activeTemplate == null) return const SizedBox.shrink();

    if (activeTemplate.configJson != _cachedPreviewJson) {
      _cachedPreviewJson = activeTemplate.configJson;
      try {
        _cachedPreviewConfig =
            WatermarkTemplateConfig.fromJsonString(activeTemplate.configJson);
      } catch (_) {
        _cachedPreviewConfig = null;
      }
    }
    final baseConfig = _cachedPreviewConfig;
    if (baseConfig == null) return const SizedBox.shrink();
    final config = WatermarkInfoPage.mergeFieldVisibility(
      baseConfig,
      _buildEffectiveVisibilityOverrides(),
    );
    final parsedLat = double.tryParse(_latController.text.trim());
    final parsedLng = double.tryParse(_lngController.text.trim());
    final showCoords = _showCoordinates;
    final ctx = WatermarkRenderContext(
      projectName: _nameController.text.trim().isEmpty
          ? '工程名称示例'
          : _nameController.text.trim(),
      partName: 'K1+200 路基压实',
      remark: '实时预览效果',
      shootTime: DateTime.now(),
      address: _addressController.text.trim().isEmpty
          ? '陕西省西安市未央区示例路段'
          : _addressController.text.trim(),
      wgs84Lat: showCoords ? (parsedLat ?? 34.341574) : null,
      wgs84Lng: showCoords ? (parsedLng ?? 108.939770) : null,
      altitude: 412.5,
      heading: 68.0,
      locationSource: LocationSourceType.liveGps,
      clientUnit: _clientController.text.trim(),
      contractorUnit: _contractorController.text.trim(),
      supervisorUnit: _supervisorController.text.trim(),
      manager: _managerController.text.trim(),
      weather: _showWeather ? '晴 24°C' : '',
      logoPath: _clearLogo ? null : _logoPath,
    );

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Container(
        height: 180,
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1E293B), Color(0xFF334155)],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            WatermarkPreviewWidget(
              config: config,
              renderContext: ctx,
            ),
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  '实时预览',
                  style: TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
