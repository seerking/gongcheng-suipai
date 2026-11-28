import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/location/location_service.dart';
import '../../core/watermark/engine/watermark_preview_widget.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../project/project_service.dart';
import '../settings/app_settings_service.dart';
import 'template_editor_page.dart';
import 'template_service.dart';

/// 水印模板选择与管理页：
/// 直观预览每套水印样式效果，支持一键切换当前拍照使用的水印样式，
/// 同时保留布局微调、复制、重命名、JSON 导入导出与删除能力。
class TemplateListPage extends ConsumerWidget {
  const TemplateListPage({super.key});

  Future<void> _selectTemplate(
    BuildContext context,
    WidgetRef ref,
    Template template,
  ) async {
    if (template.isDefault) return;
    await ref.read(templateServiceProvider).setDefault(template.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text('已切换水印样式为「${template.name}」'),
        ),
      );
  }

  Future<void> _openEditor(BuildContext context, Template template) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TemplateEditorPage(template: template),
      ),
    );
  }

  Future<void> _renameTemplate(
    BuildContext context,
    WidgetRef ref,
    Template template,
  ) async {
    final ctrl = TextEditingController(text: template.name);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重命名模板'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '模板名称',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (nextName != null && nextName.isNotEmpty && nextName != template.name) {
      await ref
          .read(templateServiceProvider)
          .renameTemplate(template, nextName);
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Template template,
  ) async {
    if (template.isPreset) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除自定义模板？'),
        content: Text('确定删除模板「${template.name}」吗？删除后无法恢复。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(templateServiceProvider).deleteCustomTemplate(template);
    }
  }

  Future<void> _importJson(BuildContext context, WidgetRef ref) async {
    try {
      final importedId =
          await ref.read(templateServiceProvider).pickAndImportTemplateJson();
      if (importedId == null || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('模板 JSON 导入成功！')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导入失败：$e')),
      );
    }
  }

  Future<void> _exportAndShare(
    BuildContext context,
    WidgetRef ref,
    Template template,
  ) async {
    try {
      final file = await ref
          .read(templateServiceProvider)
          .exportAndShareTemplate(template);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已导出模板至：${file.path}')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导出失败：$e')),
      );
    }
  }

  WatermarkRenderContext _buildPreviewContext(
    Project? project,
    AppSettingsModel settings,
  ) {
    final address = (project?.address ?? '').trim();
    return WatermarkRenderContext(
      projectName: (project?.name ?? '').trim().isNotEmpty
          ? project!.name
          : '示例工程水印项目',
      partName: '1#楼三层剪力墙钢筋绑扎',
      remark: '现场验收留存',
      shootTime: DateTime.now(),
      address: address.isNotEmpty ? address : '陕西省西安市雁塔区施工现场',
      wgs84Lat: settings.showCoordinates
          ? (settings.useCustomCoordinates && settings.customLat != null
              ? settings.customLat
              : 34.2225)
          : null,
      wgs84Lng: settings.showCoordinates
          ? (settings.useCustomCoordinates && settings.customLng != null
              ? settings.customLng
              : 108.9480)
          : null,
      locationSource: LocationSourceType.liveGps,
      clientUnit: project?.clientUnit ?? '',
      contractorUnit: project?.contractorUnit ?? '',
      supervisorUnit: project?.supervisorUnit ?? '',
      manager: project?.manager ?? '',
      weather: settings.showWeather ? settings.weatherText : '',
      logoPath: project?.logoPath,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templatesAsync = ref.watch(allTemplatesProvider);
    final currentProject = ref.watch(currentProjectProvider).asData?.value;
    final settings = ref.watch(appSettingsProvider);
    final previewContext = _buildPreviewContext(currentProject, settings);

    return Scaffold(
      appBar: AppBar(
        title: const Text('选择水印模板'),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () => _importJson(context, ref),
            icon: const Icon(Icons.file_download_outlined, size: 18),
            label: const Text('导入 JSON'),
          ),
        ],
      ),
      body: templatesAsync.when(
        data: (templates) {
          if (templates.isEmpty) {
            return const Center(child: Text('暂无水印模板'));
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: templates.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final template = templates[index];
              final config =
                  WatermarkTemplateConfig.fromJsonString(template.configJson);
              return Card(
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: template.isDefault
                      ? BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        )
                      : BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                ),
                child: InkWell(
                  onTap: () => _selectTemplate(context, ref, template),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Icon(
                              template.isDefault
                                  ? Icons.check_circle
                                  : Icons.radio_button_unchecked,
                              size: 20,
                              color: template.isDefault
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                template.name,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            if (template.isDefault)
                              _TagChip(
                                label: '当前使用',
                                color: Theme.of(context)
                                    .colorScheme
                                    .primaryContainer,
                                textColor: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                              ),
                            const SizedBox(width: 6),
                            _TagChip(
                              label: template.isPreset ? '预置' : '自定义',
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              textColor: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // 实时可视化水印样式预览框（点击整卡即可一键选用）
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: AspectRatio(
                            aspectRatio: 16 / 10,
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: <Color>[
                                    Color(0xFF2B3544),
                                    Color(0xFF1A2029),
                                  ],
                                ),
                              ),
                              child: IgnorePointer(
                                child: WatermarkPreviewWidget(
                                  config: config,
                                  renderContext: previewContext,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: <Widget>[
                            if (template.isDefault)
                              FilledButton.icon(
                                onPressed: null,
                                icon: const Icon(Icons.check, size: 18),
                                label: const Text('使用中'),
                              )
                            else
                              FilledButton.icon(
                                onPressed: () =>
                                    _selectTemplate(context, ref, template),
                                icon: const Icon(
                                  Icons.check_circle_outline,
                                  size: 18,
                                ),
                                label: const Text('使用此样式'),
                              ),
                            FilledButton.tonalIcon(
                              onPressed: () => _openEditor(context, template),
                              icon: const Icon(Icons.tune, size: 18),
                              label: const Text('配置布局'),
                            ),
                            OutlinedButton(
                              onPressed: () async {
                                await ref
                                    .read(templateServiceProvider)
                                    .duplicateTemplate(template);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        '已复制为「${template.name}（副本）」',
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: const Text('复制'),
                            ),
                            OutlinedButton(
                              onPressed: () =>
                                  _renameTemplate(context, ref, template),
                              child: const Text('重命名'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _exportAndShare(context, ref, template),
                              icon: const Icon(Icons.ios_share, size: 16),
                              label: const Text('导出 JSON'),
                            ),
                            if (!template.isPreset)
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor:
                                      Theme.of(context).colorScheme.error,
                                ),
                                onPressed: () =>
                                    _confirmDelete(context, ref, template),
                                child: const Text('删除'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('加载模板失败：$err')),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.color,
    required this.textColor,
  });

  final String label;
  final Color color;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: textColor,
            ),
      ),
    );
  }
}
