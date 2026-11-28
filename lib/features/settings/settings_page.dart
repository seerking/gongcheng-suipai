import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/update/app_update_service.dart';
import '../../shared/update_dialog.dart';
import 'app_settings_service.dart';

/// 精简版系统设置页：仅保留导出命名规范与应用版本在线升级。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final TextEditingController _patternController = TextEditingController();

  String _currentVersion = '...';
  bool _checkingUpdate = false;
  String? _updateHint;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _patternController.text = ref.read(appSettingsProvider).exportNamingPattern;
  }

  @override
  void dispose() {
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

  Future<void> _saveExportPattern() async {
    final current = ref.read(appSettingsProvider);
    final nextPattern = _patternController.text.trim().isEmpty
        ? '{date}_{project}_{part}_{seq}'
        : _patternController.text.trim();
    await ref.read(appSettingsProvider.notifier).updateSettings(
          current.copyWith(exportNamingPattern: nextPattern),
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('导出命名规则已保存')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: ListTile(
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('应用版本与在线升级'),
              subtitle: Text(
                _updateHint ?? '当前版本：v$_currentVersion（直连 seerking.com 高速更新）',
              ),
              trailing: FilledButton.tonal(
                onPressed: _checkingUpdate ? null : _manualCheckUpdate,
                child: Text(_checkingUpdate ? '检查中...' : '检查更新'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '批量导出文件命名规则',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _patternController,
                    decoration: const InputDecoration(
                      helperText: '支持占位符：{date} {project} {part} {seq}',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      onPressed: _saveExportPattern,
                      child: const Text('保存命名规则'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: ListTile(
              leading: Icon(Icons.verified_outlined),
              title: Text('工程随拍'),
              subtitle: Text('离线优先工程现场水印相机 · 拍照成品自动保存至系统相册'),
            ),
          ),
        ],
      ),
    );
  }
}
