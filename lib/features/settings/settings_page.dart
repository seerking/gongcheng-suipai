import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/location/geocoding_service.dart';
import '../../core/update/app_update_service.dart';
import '../../shared/update_dialog.dart';
import 'app_settings_service.dart';

/// 系统设置页（阶段 6 完整实现）：
/// - 国内逆地理编码服务商（高德/腾讯）与 API Key 配置
/// - 自动同步系统相册开关
/// - 批量导出默认命名规则
/// - 数据库与模板一键备份 / 恢复
/// - 应用版本检测与原生在线升级
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _patternController = TextEditingController();

  String _currentVersion = '...';
  bool _checkingUpdate = false;
  String? _updateHint;
  bool _backupBusy = false;
  bool _testingGeocoding = false;
  String? _geocodingTestHint;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    final current = ref.read(appSettingsProvider);
    _apiKeyController.text = current.geocodingApiKey;
    _patternController.text = current.exportNamingPattern;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _patternController.dispose();
    super.dispose();
  }

  Future<void> _loadVersion() async {
    final v = await ref.read(appUpdateServiceProvider).getCurrentVersion();
    if (!mounted) return;
    setState(() {
      _currentVersion = v;
    });
  }

  Future<void> _manualCheckUpdate() async {
    if (_checkingUpdate) return;
    setState(() {
      _checkingUpdate = true;
      _updateHint = '正在检查最新版本...';
    });

    final result = await ref.read(appUpdateServiceProvider).checkForUpdate();
    if (!mounted) return;

    setState(() {
      _checkingUpdate = false;
      _currentVersion = result.currentVersion;
      if (result.errorMessage != null) {
        _updateHint = result.errorMessage;
      } else if (result.hasUpdate && result.release != null) {
        _updateHint = '发现新版本 v${result.release!.versionName}';
      } else {
        _updateHint = '当前已是最新版本（v${result.currentVersion}）';
      }
    });

    if (result.hasUpdate && result.release != null) {
      await showAppUpdateDialog(
        context,
        release: result.release!,
        currentVersion: result.currentVersion,
      );
    }
  }

  Future<void> _saveGeocodingAndExportConfig() async {
    final current = ref.read(appSettingsProvider);
    final nextPattern = _patternController.text.trim().isEmpty
        ? '{date}_{project}_{part}_{seq}'
        : _patternController.text.trim();
    await ref.read(appSettingsProvider.notifier).updateSettings(
          current.copyWith(
            geocodingApiKey: _apiKeyController.text.trim(),
            exportNamingPattern: nextPattern,
          ),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('设置已保存并立即生效')),
    );
  }

  Future<void> _testGeocoding() async {
    if (_testingGeocoding) return;
    await _saveGeocodingAndExportConfig();
    if (!mounted) return;
    setState(() {
      _testingGeocoding = true;
      _geocodingTestHint = '正在测试地址解析...';
    });

    final res = await ref
        .read(geocodingServiceProvider)
        .reverseGeocodeWithDiagnostic(
          wgs84Lat: 39.908722,
          wgs84Lng: 116.397499,
        );
    if (!mounted) return;
    setState(() {
      _testingGeocoding = false;
      _geocodingTestHint = res.isSuccess
          ? '解析成功（${res.sourceName}）：${res.address}'
          : '解析失败（${res.sourceName}）：${res.errorDetail ?? "未知错误"}';
    });
  }

  Future<void> _runBackup() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final summary = await ref
          .read(backupRestoreServiceProvider)
          .createBackup(shareAfter: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '备份成功：${summary.projectsCount} 个工程、${summary.templatesCount} 套模板、${summary.quickPartsCount} 条部位',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('备份失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _runRestore() async {
    if (_backupBusy) return;
    setState(() => _backupBusy = true);
    try {
      final summary = await ref
          .read(backupRestoreServiceProvider)
          .pickAndRestoreBackup();
      if (summary == null || !mounted) return;
      final refreshed = ref.read(appSettingsProvider);
      _apiKeyController.text = refreshed.geocodingApiKey;
      _patternController.text = refreshed.exportNamingPattern;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '恢复成功：${summary.projectsCount} 个工程、${summary.templatesCount} 套模板、${summary.quickPartsCount} 条部位',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('恢复失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          // 1. 相册同步与导出命名
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '拍照与归档设置',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('自动同步成品至系统相册'),
                    subtitle: const Text('开启后每次拍照将同步一份至系统相册「工程随拍/项目名」防卸载丢失'),
                    value: settings.autoSyncToGallery,
                    onChanged: (v) {
                      ref.read(appSettingsProvider.notifier).updateSettings(
                            settings.copyWith(autoSyncToGallery: v),
                          );
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _patternController,
                    decoration: const InputDecoration(
                      labelText: '批量导出默认命名规则',
                      helperText: '支持：{date} {project} {part} {seq}',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. 国内逆地理编码 API Key（高德/腾讯）
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '国内逆地理编码配置（可选）',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '未配置 Key 或离线时安全跳过，严格按四级定位降级显示（自动执行 WGS-84 转 GCJ-02）。',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<GeocodingProviderType>(
                    segments: const <ButtonSegment<GeocodingProviderType>>[
                      ButtonSegment<GeocodingProviderType>(
                        value: GeocodingProviderType.amap,
                        label: Text('高德地图'),
                      ),
                      ButtonSegment<GeocodingProviderType>(
                        value: GeocodingProviderType.tencent,
                        label: Text('腾讯位置'),
                      ),
                    ],
                    selected: <GeocodingProviderType>{
                      settings.geocodingProvider,
                    },
                    onSelectionChanged: (set) {
                      ref.read(appSettingsProvider.notifier).updateSettings(
                            settings.copyWith(geocodingProvider: set.first),
                          );
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _apiKeyController,
                    decoration: const InputDecoration(
                      labelText: 'Web 服务 API Key',
                      hintText: '留空则离线跳过逆地理编码',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      OutlinedButton(
                        onPressed: _testingGeocoding ? null : _testGeocoding,
                        child: Text(_testingGeocoding ? '测试中...' : '测试地址解析'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonal(
                        onPressed: _saveGeocodingAndExportConfig,
                        child: const Text('保存配置'),
                      ),
                    ],
                  ),
                  if (_geocodingTestHint != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      _geocodingTestHint!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3. 数据库与模板一键备份恢复
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('一键备份工程与模板数据'),
                  subtitle: const Text('导出项目、自定义模板、高频部位与系统配置 JSON 备份包并分享'),
                  trailing: FilledButton.tonal(
                    onPressed: _backupBusy ? null : _runBackup,
                    child: const Text('备份'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore_outlined),
                  title: const Text('从备份文件恢复'),
                  subtitle: const Text('选取历史导出的备份 JSON 文件一键还原'),
                  trailing: OutlinedButton(
                    onPressed: _backupBusy ? null : _runRestore,
                    child: const Text('恢复'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 4. 应用版本与调试工具
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.system_update_outlined),
                  title: const Text('应用版本与在线升级'),
                  subtitle: Text(
                    _updateHint ?? '当前版本：v$_currentVersion（支持原生下载与浏览器兜底）',
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: _checkingUpdate ? null : _manualCheckUpdate,
                    child: Text(_checkingUpdate ? '检查中...' : '检查更新'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bug_report_outlined),
                  title: const Text('水印渲染与合成调试页'),
                  subtitle: const Text('同屏对比实时预览与离屏合成成品，支持 20 张高清压测'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).pushNamed(AppRoutes.watermarkDebug);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
