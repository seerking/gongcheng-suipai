import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/update/app_update_service.dart';
import '../../shared/update_dialog.dart';
import '../camera/camera_page.dart';
import '../photo/photo_archive_page.dart';
import '../project/watermark_info_page.dart';
import '../settings/settings_page.dart';
import '../template/template_list_page.dart';

/// 应用底部导航主框架：启动后静默检查新版本并在有更新时推送升级弹窗。
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  int _currentIndex = 0;
  bool _checkedUpdate = false;

  static const List<Widget> _pages = <Widget>[
    CameraPage(),
    WatermarkInfoPage(),
    PhotoArchivePage(),
    TemplateListPage(),
    SettingsPage(),
  ];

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
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        destinations: const <NavigationDestination>[
          NavigationDestination(
            icon: Icon(Icons.camera_alt_outlined),
            selectedIcon: Icon(Icons.camera_alt),
            label: '拍照',
          ),
          NavigationDestination(
            icon: Icon(Icons.edit_note_outlined),
            selectedIcon: Icon(Icons.edit_note),
            label: '水印',
          ),
          NavigationDestination(
            icon: Icon(Icons.photo_library_outlined),
            selectedIcon: Icon(Icons.photo_library),
            label: '相册',
          ),
          NavigationDestination(
            icon: Icon(Icons.layers_outlined),
            selectedIcon: Icon(Icons.layers),
            label: '模板',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '设置',
          ),
        ],
      ),
    );
  }
}
