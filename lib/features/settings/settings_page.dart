import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/update/app_update_service.dart';
import '../../shared/update_dialog.dart';

/// 系统设置页：已接入版本检查与推送升级，其余配置将于阶段 6 补齐。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  String _currentVersion = '...';
  bool _checkingUpdate = false;
  String? _updateHint;

  @override
  void initState() {
    super.initState();
    _loadVersion();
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
      _updateHint = '正在检查 GitHub Releases 最新版本...';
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Column(
              children: <Widget>[
                ListTile(
                  leading: const Icon(Icons.system_update_outlined),
                  title: const Text('应用版本与在线升级'),
                  subtitle: Text(
                    _updateHint ?? '当前版本：v$_currentVersion（启动时自动检测更新）',
                  ),
                  trailing: FilledButton.tonal(
                    onPressed: _checkingUpdate ? null : _manualCheckUpdate,
                    child: Text(_checkingUpdate ? '检查中...' : '检查更新'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.bug_report_outlined),
                  title: const Text('水印渲染与合成调试页（阶段 2）'),
                  subtitle: const Text('同屏对比实时预览与离屏合成成品，支持 20 张高清压测'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    Navigator.of(context).pushNamed(AppRoutes.watermarkDebug);
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: ListTile(
              leading: Icon(Icons.info_outline),
              title: Text('更多系统配置'),
              subtitle: Text('逆地理编码 API Key、相册同步开关与数据库备份恢复将于阶段 6 实现'),
            ),
          ),
        ],
      ),
    );
  }
}
