import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import 'project_edit_page.dart';
import 'project_service.dart';
import 'quick_parts_page.dart';

/// 工程项目管理页（阶段 3 完整实现）：
/// - 支持新建/编辑/删除项目、切换当前默认项目、LOGO 缩略图展示与常用施工部位管理。
/// - 删除项目必须二次弹窗确认，并提供勾选框决定是否同步清理本地照片。
class ProjectListPage extends ConsumerWidget {
  const ProjectListPage({super.key});

  Future<void> _openEditPage(BuildContext context, [Project? project]) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ProjectEditPage(existingProject: project),
      ),
    );
  }

  Future<void> _openQuickPartsPage(
    BuildContext context,
    Project project,
  ) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => QuickPartsPage(project: project),
      ),
    );
  }

  Future<void> _confirmDeleteProject(
    BuildContext context,
    WidgetRef ref,
    Project project,
  ) async {
    var deleteLocalPhotos = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('确认删除工程项目？'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('即将删除工程「${project.name}」的项目记录与常用部位。'),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: deleteLocalPhotos,
                    title: const Text('同时清理该项目本地照片文件'),
                    subtitle: const Text('不勾选则仅删除数据库记录，保留私有目录中的原图与成品图'),
                    onChanged: (checked) {
                      setDialogState(() {
                        deleteLocalPhotos = checked ?? false;
                      });
                    },
                  ),
                ],
              ),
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
                  child: const Text('确认删除'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return;

    await ref.read(projectServiceProvider).deleteProject(
          project: project,
          deleteLocalPhotos: deleteLocalPhotos,
        );

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          deleteLocalPhotos
              ? '已删除「${project.name}」并清理本地照片目录'
              : '已删除「${project.name}」项目记录（本地照片文件已保留）',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projectsAsync = ref.watch(allProjectsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('工程项目'),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditPage(context),
        icon: const Icon(Icons.add),
        label: const Text('新建工程'),
      ),
      body: projectsAsync.when(
        data: (projects) {
          if (projects.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(Icons.business_outlined, size: 56),
                    const SizedBox(height: 12),
                    Text(
                      '尚未创建工程项目',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      '创建工程并配置施工单位、预设地址与 LOGO 后，拍照时会自动带入工程水印信息。',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => _openEditPage(context),
                      icon: const Icon(Icons.add),
                      label: const Text('立即新建工程'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: projects.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final project = projects[index];
              final hasLogo = project.logoPath != null &&
                  project.logoPath!.isNotEmpty &&
                  File(project.logoPath!).existsSync();

              return Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: project.isCurrent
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
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: hasLogo
                                ? Image.file(
                                    File(project.logoPath!),
                                    fit: BoxFit.contain,
                                  )
                                : const Icon(Icons.apartment, size: 28),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        project.name,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    if (project.isCurrent)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .primaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          '当前默认',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelSmall
                                              ?.copyWith(
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onPrimaryContainer,
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                                if (project.address.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 4),
                                  Text(
                                    '预设地址：${project.address}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                                if (project.contractorUnit.isNotEmpty ||
                                    project.manager.isNotEmpty) ...<Widget>[
                                  const SizedBox(height: 2),
                                  Text(
                                    <String>[
                                      if (project.contractorUnit.isNotEmpty)
                                        '施工：${project.contractorUnit}',
                                      if (project.manager.isNotEmpty)
                                        '负责人：${project.manager}',
                                    ].join('  ·  '),
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: <Widget>[
                          if (!project.isCurrent)
                            FilledButton.tonalIcon(
                              onPressed: () async {
                                await ref
                                    .read(projectServiceProvider)
                                    .setCurrentProject(project.id);
                              },
                              icon: const Icon(Icons.check_circle_outline,
                                  size: 18),
                              label: const Text('设为当前'),
                            ),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openQuickPartsPage(context, project),
                            icon: const Icon(Icons.label_outline, size: 18),
                            label: const Text('常用部位'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _openEditPage(context, project),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('编辑'),
                          ),
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor:
                                  Theme.of(context).colorScheme.error,
                            ),
                            onPressed: () =>
                                _confirmDeleteProject(context, ref, project),
                            icon: const Icon(Icons.delete_outline, size: 18),
                            label: const Text('删除'),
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
        error: (err, _) => Center(child: Text('加载工程列表失败：$err')),
      ),
    );
  }
}
