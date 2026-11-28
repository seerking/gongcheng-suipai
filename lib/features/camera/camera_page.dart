import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../app/router.dart';
import '../../core/database/app_database.dart';
import '../../core/storage/app_storage_service.dart';
import '../../core/watermark/presets/preset_templates.dart';

/// 拍照页（阶段 1 占位 + 基础架构与数据层自检面板，相机模块将于阶段 4 实现）。
class CameraPage extends ConsumerStatefulWidget {
  const CameraPage({super.key});

  @override
  ConsumerState<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends ConsumerState<CameraPage> {
  StorageDirectorySnapshot? _storageSnapshot;
  List<Template> _templates = const <Template>[];
  String _selfCheckMessage = '尚未执行四表读写自检';
  bool _runningCheck = false;

  @override
  void initState() {
    super.initState();
    _loadDiagnostics();
  }

  Future<void> _loadDiagnostics() async {
    final storage = ref.read(appStorageServiceProvider);
    final templatesDao = ref.read(templatesDaoProvider);

    final snapshot = await storage.ensureInitialized();
    final templates = await templatesDao.getAllTemplates();

    if (!mounted) return;
    setState(() {
      _storageSnapshot = snapshot;
      _templates = templates;
    });
  }

  Future<void> _runDatabaseReadWriteCheck() async {
    if (_runningCheck) return;
    setState(() {
      _runningCheck = true;
      _selfCheckMessage = '正在执行四表读写自检...';
    });

    const uuid = Uuid();
    final projectsDao = ref.read(projectsDaoProvider);
    final photosDao = ref.read(photosDaoProvider);
    final quickPartsDao = ref.read(quickPartsDaoProvider);
    final templatesDao = ref.read(templatesDaoProvider);
    final storage = ref.read(appStorageServiceProvider);

    final projectId = 'selftest_${uuid.v4()}';
    final photoId = 'selftest_${uuid.v4()}';
    final quickPartId = 'selftest_${uuid.v4()}';
    final now = DateTime.now();

    try {
      await projectsDao.insertProject(
        ProjectsCompanion.insert(
          id: projectId,
          name: '阶段1自检测试工程',
          address: const Value('北京市朝阳区测试路1号'),
          contractorUnit: const Value('自检施工单位'),
          createdAt: now,
          updatedAt: now,
        ),
      );

      await quickPartsDao.recordUsage(
        id: quickPartId,
        projectId: projectId,
        partName: '1#楼主体一层剪力墙',
      );

      final originalPath =
          await storage.buildOriginalPhotoPath(projectId, photoId);
      final watermarkedPath =
          await storage.buildWatermarkedPhotoPath(projectId, photoId);

      await photosDao.insertPhoto(
        PhotosCompanion.insert(
          id: photoId,
          projectId: projectId,
          partName: const Value('1#楼主体一层剪力墙'),
          remark: const Value('阶段1数据库读写自检'),
          shootTime: now,
          addressText: const Value('北京市朝阳区测试路1号'),
          locationSource: const Value('project_preset'),
          orientation: const Value('portrait'),
          originalPath: originalPath,
          watermarkedPath: Value(watermarkedPath),
          templateId: PresetTemplates.standardId,
          metadataJson: jsonEncode(<String, Object?>{
            'projectName': '阶段1自检测试工程',
            'partName': '1#楼主体一层剪力墙',
          }),
        ),
      );

      final readProject = await projectsDao.getProjectById(projectId);
      final readParts = await quickPartsDao.getByProject(projectId);
      final readPhoto = await photosDao.getPhotoById(photoId);
      final allTemplates = await templatesDao.getAllTemplates();

      // 清理自检数据与目录
      await projectsDao.deleteProjectById(projectId);
      await storage.deleteProjectFiles(projectId);

      final passed = readProject != null &&
          readParts.length == 1 &&
          readPhoto != null &&
          allTemplates.length >= 4;

      if (!mounted) return;
      setState(() {
        _templates = allTemplates;
        _selfCheckMessage = passed
            ? '自检通过：Projects / Photos / QuickParts / Templates(${allTemplates.length}套) 四表读写与目录生成均正常'
            : '自检异常：请检查数据库初始化状态';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _selfCheckMessage = '自检失败：$e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _runningCheck = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _storageSnapshot;

    return Scaffold(
      appBar: AppBar(
        title: const Text('工程随拍 V1.0'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '阶段 2：水印渲染与离屏合成验收',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text('进入调试页可同屏比对 CustomPaint 实时预览与 PictureRecorder 离屏合成成品，并执行横竖图切换、超长文本折行与 20 张高清连拍压测。'),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(context).pushNamed(AppRoutes.watermarkDebug);
                    },
                    icon: const Icon(Icons.layers),
                    label: const Text('打开水印渲染调试页'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '阶段 1 就绪状态',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  const Text('相机拍照与定位模块将于阶段 4 接入，下方保留阶段 1 存储目录与 Drift 数据层自检面板。'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '私有目录初始化（AppStorageService）',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (snapshot == null)
                    const Text('正在检查私有目录...')
                  else ...<Widget>[
                    Text('状态：${snapshot.allReady ? "已全部就绪" : "未就绪"}'),
                    const SizedBox(height: 4),
                    Text('根目录：${snapshot.rootPath}',
                        style: Theme.of(context).textTheme.bodySmall),
                    Text('数据库：${snapshot.databasePath}',
                        style: Theme.of(context).textTheme.bodySmall),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '预置水印模板（${_templates.length} 套）',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final tpl in _templates)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '• ${tpl.name}${tpl.isDefault ? "（默认）" : ""}${tpl.isPreset ? " [预置]" : ""}',
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Drift 四表读写自检',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(_selfCheckMessage),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed:
                        _runningCheck ? null : _runDatabaseReadWriteCheck,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text(_runningCheck ? '自检中...' : '执行四表读写自检'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
