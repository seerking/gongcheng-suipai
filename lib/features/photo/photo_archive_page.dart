import 'package:material_ui/material_ui.dart';

/// 照片归档管理页（阶段 6 实现）。
class PhotoArchivePage extends StatelessWidget {
  const PhotoArchivePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('工程相册')),
      body: const Center(
        child: Text('照片归档与批量导出模块（阶段 6 实现）'),
      ),
    );
  }
}
