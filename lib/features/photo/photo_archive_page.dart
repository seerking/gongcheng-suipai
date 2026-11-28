import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/database/app_database.dart';
import '../project/project_service.dart';
import '../settings/app_settings_service.dart';
import 'photo_archive_service.dart';
import 'photo_detail_page.dart';

/// 照片归档管理页（阶段 6）：
/// - 按工程筛选、按日期（`yyyy-MM-dd`）分组网格缩略图、按施工部位/备注关键词搜索。
/// - 支持手动多选批量导出与按「项目 + 日期范围」批量导出（可自定义命名规范）。
class PhotoArchivePage extends ConsumerStatefulWidget {
  const PhotoArchivePage({super.key});

  @override
  ConsumerState<PhotoArchivePage> createState() => _PhotoArchivePageState();
}

class _PhotoArchivePageState extends ConsumerState<PhotoArchivePage> {
  final TextEditingController _searchController = TextEditingController();
  String? _selectedProjectId; // null 表示全部工程
  bool _selectionMode = false;
  final Set<String> _selectedPhotoIds = <String>{};
  bool _exporting = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Photo> _filterPhotos(List<Photo> all) {
    final query = _searchController.text.trim().toLowerCase();
    return all.where((photo) {
      if (_selectedProjectId != null && photo.projectId != _selectedProjectId) {
        return false;
      }
      if (query.isEmpty) return true;
      return photo.partName.toLowerCase().contains(query) ||
          photo.remark.toLowerCase().contains(query) ||
          photo.addressText.toLowerCase().contains(query);
    }).toList();
  }

  Map<String, List<Photo>> _groupByDate(List<Photo> photos) {
    final groups = <String, List<Photo>>{};
    final fmt = DateFormat('yyyy-MM-dd');
    for (final p in photos) {
      final key = fmt.format(p.shootTime);
      groups.putIfAbsent(key, () => <Photo>[]).add(p);
    }
    return groups;
  }

  Future<void> _runBatchExportDialog({
    required List<Photo> candidatePhotos,
    required List<Project> projects,
  }) async {
    if (candidatePhotos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('当前没有可导出的照片')),
      );
      return;
    }

    final defaultPattern = ref.read(appSettingsProvider).exportNamingPattern;
    final patternCtrl = TextEditingController(text: defaultPattern);
    var syncToGallery = true;
    var shareAfter = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text('批量导出（${candidatePhotos.length} 张）'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                TextField(
                  controller: patternCtrl,
                  decoration: const InputDecoration(
                    labelText: '文件命名规则',
                    helperText: '支持占位符：{date} {project} {part} {seq}',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: syncToGallery,
                  title: const Text('同步导出至系统相册'),
                  onChanged: (v) =>
                      setDlgState(() => syncToGallery = v ?? true),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: shareAfter,
                  title: const Text('导出后拉起系统分享/打包发送'),
                  onChanged: (v) => setDlgState(() => shareAfter = v ?? true),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('开始导出'),
            ),
          ],
        ),
      ),
    );

    final pattern = patternCtrl.text.trim().isEmpty
        ? '{date}_{project}_{part}_{seq}'
        : patternCtrl.text.trim();
    patternCtrl.dispose();

    if (confirmed != true || !mounted) return;

    setState(() => _exporting = true);
    try {
      final projectMap = <String, String>{
        for (final p in projects) p.id: p.name,
      };
      final result =
          await ref.read(photoArchiveServiceProvider).batchExportPhotos(
                photos: candidatePhotos,
                projectNameById: projectMap,
                namingPattern: pattern,
                syncToGallery: syncToGallery,
                shareFiles: shareAfter,
              );
      if (!mounted) return;
      setState(() {
        _selectionMode = false;
        _selectedPhotoIds.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '批量导出完成：共 ${result.exportedFiles.length} 张'
            '${syncToGallery ? "（已同步相册 ${result.syncedToGalleryCount} 张）" : ""}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('批量导出失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photosAsync = ref.watch(allPhotosProvider);
    final projects =
        ref.watch(allProjectsProvider).asData?.value ?? const <Project>[];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selectionMode ? '已选 ${_selectedPhotoIds.length} 张' : '工程相册',
        ),
        actions: <Widget>[
          if (_selectionMode) ...<Widget>[
            TextButton(
              onPressed: () {
                setState(() {
                  _selectionMode = false;
                  _selectedPhotoIds.clear();
                });
              },
              child: const Text('取消'),
            ),
          ],
          photosAsync.maybeWhen(
            data: (all) {
              final filtered = _filterPhotos(all);
              final targets = _selectionMode
                  ? filtered
                      .where((p) => _selectedPhotoIds.contains(p.id))
                      .toList()
                  : filtered;
              return TextButton.icon(
                onPressed: _exporting
                    ? null
                    : () => _runBatchExportDialog(
                          candidatePhotos: targets,
                          projects: projects,
                        ),
                icon: const Icon(Icons.ios_share, size: 18),
                label: Text(_selectionMode ? '导出已选' : '批量导出'),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          // 关键词搜索框
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: '搜索施工部位、备注或地址关键词...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),

          // 按工程筛选 Chip 栏
          if (projects.isNotEmpty)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('全部工程'),
                      selected: _selectedProjectId == null,
                      onSelected: (_) {
                        setState(() => _selectedProjectId = null);
                      },
                    ),
                  ),
                  for (final proj in projects)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(proj.name),
                        selected: _selectedProjectId == proj.id,
                        onSelected: (_) {
                          setState(() => _selectedProjectId = proj.id);
                        },
                      ),
                    ),
                ],
              ),
            ),

          // 按日期分组缩略图网格
          Expanded(
            child: photosAsync.when(
              data: (allPhotos) {
                final filtered = _filterPhotos(allPhotos);
                if (filtered.isEmpty) {
                  return const Center(
                    child: Text('暂无匹配的工程照片，前往「拍照」页拍摄或相册补打后将自动归档在此'),
                  );
                }

                final grouped = _groupByDate(filtered);
                final dateKeys = grouped.keys.toList();

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  itemCount: dateKeys.length,
                  itemBuilder: (context, groupIndex) {
                    final dateKey = dateKeys[groupIndex];
                    final items = grouped[dateKey]!;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: <Widget>[
                              Text(
                                '$dateKey（${items.length} 张）',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const Spacer(),
                              if (!_selectionMode)
                                TextButton(
                                  onPressed: () => _runBatchExportDialog(
                                    candidatePhotos: items,
                                    projects: projects,
                                  ),
                                  child: const Text('导出本日'),
                                ),
                            ],
                          ),
                        ),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 6,
                            mainAxisSpacing: 6,
                          ),
                          itemCount: items.length,
                          itemBuilder: (context, idx) {
                            final photo = items[idx];
                            final thumbPath =
                                photo.watermarkedPath.trim().isNotEmpty &&
                                        File(photo.watermarkedPath).existsSync()
                                    ? photo.watermarkedPath
                                    : photo.originalPath;
                            final isSelected =
                                _selectedPhotoIds.contains(photo.id);

                            return GestureDetector(
                              onLongPress: () {
                                setState(() {
                                  _selectionMode = true;
                                  _selectedPhotoIds.add(photo.id);
                                });
                              },
                              onTap: () {
                                if (_selectionMode) {
                                  setState(() {
                                    if (isSelected) {
                                      _selectedPhotoIds.remove(photo.id);
                                      if (_selectedPhotoIds.isEmpty) {
                                        _selectionMode = false;
                                      }
                                    } else {
                                      _selectedPhotoIds.add(photo.id);
                                    }
                                  });
                                } else {
                                  Navigator.of(context).push<void>(
                                    MaterialPageRoute<void>(
                                      builder: (_) => PhotoDetailPage(
                                        initialPhoto: photo,
                                      ),
                                    ),
                                  );
                                }
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: <Widget>[
                                    if (File(thumbPath).existsSync())
                                      Image.file(
                                        File(thumbPath),
                                        fit: BoxFit.cover,
                                        cacheWidth: 360,
                                      )
                                    else
                                      const ColoredBox(
                                        color: Colors.black12,
                                        child: Icon(Icons.broken_image),
                                      ),
                                    if (photo.partName.isNotEmpty)
                                      Positioned(
                                        left: 0,
                                        right: 0,
                                        bottom: 0,
                                        child: Container(
                                          color: Colors.black54,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 4,
                                            vertical: 2,
                                          ),
                                          child: Text(
                                            photo.partName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (_selectionMode)
                                      Positioned(
                                        top: 4,
                                        right: 4,
                                        child: Icon(
                                          isSelected
                                              ? Icons.check_circle
                                              : Icons.radio_button_unchecked,
                                          color: isSelected
                                              ? Colors.lightBlueAccent
                                              : Colors.white,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(child: Text('加载照片失败：$err')),
            ),
          ),
        ],
      ),
    );
  }
}
