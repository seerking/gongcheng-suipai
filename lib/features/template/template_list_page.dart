import 'package:material_ui/material_ui.dart';

/// 水印模板管理页（阶段 5 实现）。
class TemplateListPage extends StatelessWidget {
  const TemplateListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('水印模板')),
      body: const Center(
        child: Text('水印模板配置器模块（阶段 5 实现）'),
      ),
    );
  }
}
