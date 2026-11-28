import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../settings/app_settings_service.dart';
import '../template/template_service.dart';
import 'photo_archive_service.dart';

/// 照片详情页（阶段 6）：
/// - 一键切换对比「水印成品 / 无水印原图」。
/// - 支持独立删除成品（绝不删原图，红线 6）。
/// - 支持基于原图与 `metadataJson` 快照重新合成水印（换模板/改部位不丢失历史项目名）。
class PhotoDetailPage extends ConsumerStatefulWidget {
  const PhotoDetailPage({
    super.key,
    required this.initialPhoto,
  });

  final Photo initialPhoto;

  @override
  ConsumerState<PhotoDetailPage> createState() => _PhotoDetailPageState();
}

class _PhotoDetailPageState extends ConsumerState<PhotoDetailPage> {
  late Photo _photo;
  bool _showOriginal = false;
  bool _busy = false;
  int _imageRevision = 0;

  @override
  void initState() {
    super.initState();
    _photo = widget.initialPhoto;
  }

  Future<void> _reloadPhoto() async {
    final latest = await ref.read(photosDaoProvider).getPhotoById(_photo.id);
    if (latest != null && mounted) {
      setState(() {
        _photo = latest;
        _imageRevision++;
      });
    }
  }

  Future<void> _confirmDeleteWatermarkedOnly() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('仅删除水印成品？'),
        content: const Text('将删除当前带水印成品图，无水印高清原图与拍摄快照会完好保留，随时可重新生成水印。'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认删除成品'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await ref.read(photoArchiveServiceProvider).deleteWatermarkedOnly(_photo);
      await _reloadPhoto();
      if (!mounted) return;
      setState(() => _showOriginal = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已删除水印成品，无水印原图完好保留')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openRecomposeSheet() async {
    final templates = await ref.read(templatesDaoProvider).getAllTemplates();
    if (templates.isEmpty || !mounted) return;

    var selectedTemplate = templates.firstWhere(
      (t) => t.id == _photo.templateId,
      orElse: () => templates.first,
    );

    final snapshot =
        WatermarkRenderContext.fromSnapshotJson(_photo.metadataJson);
    final partCtrl = TextEditingController(text: snapshot.partName);
    final remarkCtrl = TextEditingController(text: snapshot.remark);

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '基于历史快照重新生成水印',
                    style: Theme.of(ctx).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '历史快照工程名：「${snapshot.projectName}」（即使工程已改名，仍严格保持历史快照不失真）',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedTemplate.id,
                    decoration: const InputDecoration(
                      labelText: '选择水印模板',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<String>>[
                      for (final t in templates)
                        DropdownMenuItem<String>(
                          value: t.id,
                          child: Text(t.name),
                        ),
                    ],
                    onChanged: (id) {
                      if (id == null) return;
                      setSheetState(() {
                        selectedTemplate =
                            templates.firstWhere((t) => t.id == id);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: partCtrl,
                    decoration: const InputDecoration(
                      labelText: '施工部位（可微调）',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: remarkCtrl,
                    decoration: const InputDecoration(
                      labelText: '现场备注（可微调）',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      icon: const Icon(Icons.auto_fix_high),
                      label: const Text('立即重新合成水印'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    final nextPart = partCtrl.text.trim();
    final nextRemark = remarkCtrl.text.trim();
    partCtrl.dispose();
    remarkCtrl.dispose();

    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final autoSync = ref.read(appSettingsProvider).autoSyncToGallery;
      final res =
          await ref.read(photoArchiveServiceProvider).recomposeFromSnapshot(
                photo: _photo,
                template: selectedTemplate,
                updatedPartName: nextPart,
                updatedRemark: nextRemark,
                syncToGallery: autoSync,
              );
      await _reloadPhoto();
      if (!mounted) return;
      setState(() => _showOriginal = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('水印重合成成功（${res.elapsedMs} ms）')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('重合成失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasWatermarked = _photo.watermarkedPath.trim().isNotEmpty &&
        File(_photo.watermarkedPath).existsSync();
    final hasOriginal = File(_photo.originalPath).existsSync();
    final displayPath = (_showOriginal || !hasWatermarked)
        ? _photo.originalPath
        : _photo.watermarkedPath;

    final snapshot =
        WatermarkRenderContext.fromSnapshotJson(_photo.metadataJson);
    final templates =
        ref.watch(allTemplatesProvider).asData?.value ?? const <Template>[];
    final currentTemplateName = templates
            .where((t) => t.id == _photo.templateId)
            .map((t) => t.name)
            .firstOrNull ??
        _photo.templateId;

    return Scaffold(
      appBar: AppBar(
        title: Text(_showOriginal || !hasWatermarked ? '无水印原图' : '带水印成品'),
        actions: <Widget>[
          SegmentedButton<bool>(
            segments: <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: false,
                enabled: hasWatermarked,
                label: const Text('成品'),
              ),
              ButtonSegment<bool>(
                value: true,
                enabled: hasOriginal,
                label: const Text('原图'),
              ),
            ],
            selected: <bool>{_showOriginal || !hasWatermarked},
            onSelectionChanged: (set) {
              setState(() => _showOriginal = set.first);
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: Container(
              color: Colors.black,
              width: double.infinity,
              child: File(displayPath).existsSync()
                  ? InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 4.0,
                      child: Image.file(
                        File(displayPath),
                        key: ValueKey<String>('$displayPath#$_imageRevision'),
                        fit: BoxFit.contain,
                      ),
                    )
                  : const Center(
                      child: Text(
                        '图片文件不存在',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '快照工程：${snapshot.projectName}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '施工部位：${_photo.partName.isEmpty ? "未填" : _photo.partName}  ·  '
                    '时间：${DateFormat("yyyy-MM-dd HH:mm:ss").format(_photo.shootTime)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    '模板：$currentTemplateName  ·  定位来源：${_photo.locationSource}  ·  '
                    '${_photo.isImported ? "相册补打" : "现场拍摄"}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : _openRecomposeSheet,
                          icon: const Icon(Icons.auto_fix_high, size: 18),
                          label: Text(_busy ? '处理中...' : '重新生成水印'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed:
                            (_busy || !hasWatermarked)
                                ? null
                                : _confirmDeleteWatermarkedOnly,
                        icon: const Icon(Icons.delete_outline, size: 18),
                        label: const Text('仅删成品'),
                      ),
                    ],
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
