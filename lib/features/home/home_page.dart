import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/update/app_update_service.dart';
import '../../shared/update_dialog.dart';
import '../camera/camera_page.dart';

/// 应用主入口：全屏相机页，启动后静默检查新版本并在有更新时推送升级弹窗。
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  bool _checkedUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _silentCheckForUpdate();
    });
  }

  Future<void> _silentCheckForUpdate() async {
    if (_checkedUpdate) return;
    _checkedUpdate = true;
    final result = await ref.read(appUpdateServiceProvider).checkForUpdate();
    if (!mounted || !result.hasUpdate || result.release == null) {
      return;
    }
    await showAppUpdateDialog(
      context,
      release: result.release!,
      currentVersion: result.currentVersion,
    );
  }

  @override
  Widget build(BuildContext context) {
    return const CameraPage();
  }
}
