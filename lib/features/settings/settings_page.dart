import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/update/app_update_service.dart';
import '../../shared/update_dialog.dart';

/// 极简设置页：仅保留应用版本在线升级与关于信息。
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
      if (mounted) {
        setState(() {
          _updateHint =
              '当前版本：v${result.currentVersion}（可下载 v${result.release!.versionName}）';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置与更新')),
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
          const Card(
            child: ListTile(
              leading: Icon(Icons.verified_outlined),
              title: Text('工程记录'),
              subtitle: Text('离线优先工程现场水印相机 · 拍照成品自动保存至系统「相机」相册'),
            ),
          ),
        ],
      ),
    );
  }
}
