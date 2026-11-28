import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import 'project_service.dart';

/// 常用施工部位（QuickParts）管理页：支持增删改查、频次累加与高频自动置顶排序。
class QuickPartsPage extends ConsumerStatefulWidget {
  const QuickPartsPage({
    super.key,
    required this.project,
  });

  final Project project;

  @override
  ConsumerState<QuickPartsPage> createState() => _QuickPartsPageState();
}

class _QuickPartsPageState extends ConsumerState<QuickPartsPage> {
  final TextEditingController _inputController = TextEditingController();

  static const List<String> _commonSuggestions = <String>[
    '基础垫层',
    '主体结构钢筋',
    '模板加固验收',
    '隐蔽工程验收',
    '防水卷材施工',
    '砌体抹灰工程',
    '管线预埋检查',
    '安全文明施工',
  ];

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _addPart([String? presetName]) async {
    final name = (presetName ?? _inputController.text).trim();
    if (name.isEmpty) return;

    await ref.read(quickPartsServiceProvider).addOrBumpPart(
          projectId: widget.project.id,
          partName: name,
        );
    if (presetName == null) {
      _inputController.clear();
    }
  }

  Future<void> _showRenameDialog(QuickPart part) async {
    final controller = TextEditingController(text: part.partName);
    final updated = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑施工部位'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: '部位名称',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (updated != null && updated.isNotEmpty && updated != part.partName) {
      await ref.read(quickPartsServiceProvider).renamePart(
            id: part.id,
            newName: updated,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final partsAsync =
        ref.watch(quickPartsByProjectProvider(widget.project.id));

    return Scaffold(
      appBar: AppBar(
        title: Text('常用部位 · ${widget.project.name}'),
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _inputController,
                    decoration: const InputDecoration(
                      hintText: '输入常用施工部位（如 1#楼一层剪力墙）',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onSubmitted: (_) => _addPart(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _addPart,
                  child: const Text('添加'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final suggestion in _commonSuggestions)
                    ActionChip(
                      label: Text('+ $suggestion'),
                      onPressed: () => _addPart(suggestion),
                    ),
                ],
              ),
            ),
          ),
          const Divider(height: 16),
          Expanded(
            child: partsAsync.when(
              data: (parts) {
                if (parts.isEmpty) {
                  return const Center(
                    child: Text('暂无常用施工部位，可在上方输入或点选推荐标签快速添加'),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: parts.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final part = parts[index];
                    return ListTile(
                      leading: CircleAvatar(
                        radius: 16,
                        child: Text('${index + 1}'),
                      ),
                      title: Text(part.partName),
                      subtitle: Text('已使用 ${part.useCount} 次（按频次与最近使用排序）'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            tooltip: '频次 +1',
                            icon: const Icon(Icons.exposure_plus_1),
                            onPressed: () => _addPart(part.partName),
                          ),
                          IconButton(
                            tooltip: '编辑',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _showRenameDialog(part),
                          ),
                          IconButton(
                            tooltip: '删除',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('删除常用部位？'),
                                  content: Text('确定删除「${part.partName}」吗？'),
                                  actions: <Widget>[
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(false),
                                      child: const Text('取消'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(true),
                                      child: const Text('删除'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true) {
                                await ref
                                    .read(quickPartsServiceProvider)
                                    .deletePart(part.id);
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('加载失败：$err')),
            ),
          ),
        ],
      ),
    );
  }
}
