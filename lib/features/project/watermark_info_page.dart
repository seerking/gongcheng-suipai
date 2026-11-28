import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/location/location_service.dart';
import '../../core/location/weather_service.dart';
import '../../core/storage/app_storage_service.dart';
import '../settings/app_settings_service.dart';
import 'project_service.dart';
import 'quick_parts_page.dart';

/// 内置企业 LOGO 规格。
class BuiltinLogoSpec {
  const BuiltinLogoSpec({
    required this.key,
    required this.label,
    required this.assetPath,
  });

  final String key;
  final String label;
  final String assetPath;
}

const List<BuiltinLogoSpec> kBuiltinLogos = <BuiltinLogoSpec>[
  BuiltinLogoSpec(
    key: 'huaruicheng',
    label: '华睿诚',
    assetPath: 'assets/logos/huaruicheng.png',
  ),
  BuiltinLogoSpec(
    key: 'lantian',
    label: '兰天项目管理',
    assetPath: 'assets/logos/lantian.png',
  ),
  BuiltinLogoSpec(
    key: 'shaanjian',
    label: '陕建',
    assetPath: 'assets/logos/shaanjian.png',
  ),
];

/// 编辑水印页：直接维护当前水印信息（内置/自选 LOGO、工程名、地点、当天天气、经纬度、参建单位、常用部位）。
class WatermarkInfoPage extends ConsumerStatefulWidget {
  const WatermarkInfoPage({super.key});

  @override
  ConsumerState<WatermarkInfoPage> createState() => _WatermarkInfoPageState();
}

class _WatermarkInfoPageState extends ConsumerState<WatermarkInfoPage> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _addressController = TextEditingController();
  final TextEditingController _weatherController = TextEditingController();
  final TextEditingController _latController = TextEditingController();
  final TextEditingController _lngController = TextEditingController();
  final TextEditingController _clientController = TextEditingController();
  final TextEditingController _contractorController = TextEditingController();
  final TextEditingController _supervisorController = TextEditingController();
  final TextEditingController _managerController = TextEditingController();

  static const List<String> _weatherPresets = <String>[
    '晴',
    '多云',
    '阴',
    '小雨',
    '大雨',
    '雪',
    '大风',
  ];

  Project? _activeProject;
  String? _logoPath;
  bool _clearLogo = false;
  bool _showWeather = true;
  bool _showCoordinates = true;
  bool _useCustomCoords = false;
  bool _loaded = false;
  bool _saving = false;
  bool _fetchingWeather = false;
  bool _fetchingGps = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _weatherController.dispose();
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

    final settings = ref.read(appSettingsProvider);
    if (!mounted) return;
    setState(() {
      _activeProject = current;
      _nameController.text = current?.name ?? '';
      _addressController.text = current?.address ?? '';
      _clientController.text = current?.clientUnit ?? '';
      _contractorController.text = current?.contractorUnit ?? '';
      _supervisorController.text = current?.supervisorUnit ?? '';
      _managerController.text = current?.manager ?? '';
      _logoPath = current?.logoPath;
      _showWeather = settings.showWeather;
      _weatherController.text = settings.weatherText;
      _showCoordinates = settings.showCoordinates;
      _useCustomCoords = settings.useCustomCoordinates;
      if (settings.customLat != null) {
        _latController.text = settings.customLat!.toStringAsFixed(6);
      }
      if (settings.customLng != null) {
        _lngController.text = settings.customLng!.toStringAsFixed(6);
      }
      _loaded = true;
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
      if (!mounted) return;
      setState(() {
        _logoPath = savedPath;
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
      setState(() {
        _logoPath = path;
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
          );
      if (!mounted) return;
      if (loc.wgs84Lat != null && loc.wgs84Lng != null) {
        setState(() {
          _latController.text = loc.wgs84Lat!.toStringAsFixed(6);
          _lngController.text = loc.wgs84Lng!.toStringAsFixed(6);
          if (_addressController.text.trim().isEmpty &&
              loc.addressText.isNotEmpty &&
              loc.locationSource != LocationSourceType.failed) {
            _addressController.text = loc.addressText;
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已获取当前 GPS 经纬度并填入')),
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

  Future<void> _autoFetchWeather() async {
    if (_fetchingWeather) return;
    setState(() => _fetchingWeather = true);
    try {
      double? lat = double.tryParse(_latController.text.trim());
      double? lng = double.tryParse(_lngController.text.trim());
      if (lat == null || lng == null) {
        final loc = await ref.read(locationServiceProvider).resolveLocation(
              requestPermissionIfNeeded: true,
            );
        lat = loc.wgs84Lat;
        lng = loc.wgs84Lng;
      }
      if (lat == null || lng == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未获取到经纬度，无法自动查询天气，请直接点选下方天气标签')),
        );
        return;
      }

      final weather = await ref.read(weatherServiceProvider).fetchWeatherText(
            lat: lat,
            lng: lng,
          );
      if (!mounted) return;
      if (weather != null && weather.isNotEmpty) {
        setState(() {
          _weatherController.text = weather;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已获取当天天气：$weather')),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('当前网络无法获取天气，可直接点选或手动输入')),
        );
      }
    } finally {
      if (mounted) setState(() => _fetchingWeather = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim().isEmpty
        ? '默认工程水印'
        : _nameController.text.trim();

    final parsedLat = double.tryParse(_latController.text.trim());
    final parsedLng = double.tryParse(_lngController.text.trim());
    if (_showCoordinates &&
        _useCustomCoords &&
        (parsedLat == null || parsedLng == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已开启自定义经纬度，请输入有效的数字纬度与经度')),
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
              weatherText: _weatherController.text.trim(),
              showCoordinates: _showCoordinates,
              useCustomCoordinates: _useCustomCoords,
              customLat: parsedLat,
              customLng: parsedLng,
              clearCustomCoords: !_useCustomCoords &&
                  parsedLat == null &&
                  parsedLng == null,
            ),
          );

      if (!mounted) return;
      setState(() {
        _logoPath = _activeProject?.logoPath;
        _clearLogo = false;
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

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final hasValidLogo = !_clearLogo &&
        _logoPath != null &&
        _logoPath!.isNotEmpty &&
        File(_logoPath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: const Text('编辑水印'),
        actions: <Widget>[
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中...' : '保存'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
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
                                    color: (_logoPath ?? '').contains(spec.key)
                                        ? Theme.of(context).colorScheme.primary
                                        : Theme.of(context)
                                            .colorScheme
                                            .outlineVariant,
                                    width: (_logoPath ?? '').contains(spec.key)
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

          // 2. 当天天气配置卡片
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('在水印中显示当天天气'),
                    subtitle: const Text('关闭后水印将完全隐藏天气行'),
                    value: _showWeather,
                    onChanged: (v) {
                      setState(() => _showWeather = v);
                    },
                  ),
                  if (_showWeather) ...<Widget>[
                    const Divider(height: 12),
                    Row(
                      children: <Widget>[
                        Text(
                          '天气内容',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed:
                              _fetchingWeather ? null : _autoFetchWeather,
                          icon: const Icon(Icons.wb_sunny_outlined, size: 16),
                          label: Text(_fetchingWeather ? '获取中...' : '自动获取天气'),
                        ),
                      ],
                    ),
                    TextField(
                      controller: _weatherController,
                      decoration: const InputDecoration(
                        hintText: '例如：晴 18℃',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: <Widget>[
                        for (final w in _weatherPresets)
                          ActionChip(
                            label: Text(w),
                            onPressed: () {
                              setState(() {
                                _weatherController.text = w;
                              });
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3. 经纬度配置卡片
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
                  const SizedBox(height: 10),
                  TextField(
                    controller: _nameController,
                    decoration: const InputDecoration(
                      labelText: '工程名称',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _addressController,
                    decoration: const InputDecoration(
                      labelText: '拍摄地点（预设地址）',
                      hintText: '离线或室内无 GPS 信号时自动降级使用',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _clientController,
                    decoration: const InputDecoration(
                      labelText: '建设单位',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _contractorController,
                    decoration: const InputDecoration(
                      labelText: '施工单位',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _supervisorController,
                    decoration: const InputDecoration(
                      labelText: '监理单位',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _managerController,
                    decoration: const InputDecoration(
                      labelText: '现场负责人',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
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
    );
  }
}
