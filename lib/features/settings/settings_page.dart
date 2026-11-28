import 'package:material_ui/material_ui.dart';

/// 系统设置页（阶段 6 实现）。
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: const Center(
        child: Text('系统设置与备份恢复模块（阶段 6 实现）'),
      ),
    );
  }
}
