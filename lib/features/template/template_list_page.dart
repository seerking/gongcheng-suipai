import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import 'template_editor_page.dart';
import 'template_service.dart';

/// 水印模板管理列表页（阶段 5 完整实现）：
/// 展示 4 套预置 + 自定义模板，支持设默认、复制、重命名、删除（预置不可删）、JSON 导出分享与导入校验。
class TemplateListPage extends ConsumerWidget {
  const TemplateListPage({super.key});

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final templatesAsync = ref.watch(allTemplatesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('水印模板'),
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
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final template = templates[index];
              return Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: template.isDefault
                      ? BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 1.5,
                        )
                      : BorderSide.none,
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              template.name,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          if (template.isDefault)
                            _TagChip(
                              label: '默认',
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
                            textColor:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '协议版本 v${template.schemaVersion} · 支持横竖屏独立布局',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          FilledButton.tonalIcon(
                            onPressed: () => _openEditor(context, template),
                            icon: const Icon(Icons.tune, size: 18),
                            label: const Text('配置布局'),
                          ),
                          if (!template.isDefault)
                            OutlinedButton(
                              onPressed: () => ref
                                  .read(templateServiceProvider)
                                  .setDefault(template.id),
                              child: const Text('设为默认'),
                            ),
                          OutlinedButton(
                            onPressed: () async {
                              await ref
                                  .read(templateServiceProvider)
                                  .duplicateTemplate(template);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text('已复制为「${template.name}（副本）」'),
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
