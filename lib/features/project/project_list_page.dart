import 'package:material_ui/material_ui.dart';

/// 工程项目管理页（阶段 3 实现）。
class ProjectListPage extends StatelessWidget {
  const ProjectListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('工程项目')),
      body: const Center(
        child: Text('工程项目管理模块（阶段 3 实现）'),
      ),
    );
  }
}
