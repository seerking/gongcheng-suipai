import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/database/app_database.dart';
import '../../core/watermark/models/watermark_models.dart';
import '../project/project_service.dart';
import '../settings/app_settings_service.dart';
import 'photo_record_service.dart';

/// 轻量级拍摄记录页：
/// - 按工程/日期/部位检索已拍照片（重启 App 不丢失）；
/// - 支持多选批量转发微信；
/// - 支持原图/成片对比与无损重打水印（红线 6 核心收益）；
/// - 支持未同步系统相册照片一键补推。
class PhotoRecordsPage extends ConsumerStatefulWidget {
  const PhotoRecordsPage({
    super.key,
    this.initialProjectId,
  });

  final String? initialProjectId;

  @override
  ConsumerState<PhotoRecordsPage> createState() => _PhotoRecordsPageState();
}

class _PhotoRecordsPageState extends ConsumerState<PhotoRecordsPage> {
  static final DateFormat _dayFormat = DateFormat('yyyy-MM-dd');
  static final DateFormat _timeFormat = DateFormat('yyyy-MM-dd HH:mm:ss');

  late bool _onlyCurrentProject;
  bool _onlyUnsynced = false;
  bool _selectionMode = false;
  bool _retryingSync = false;
  bool _batchWorking = false;
  int _batchCurrent = 0;
  int _batchTotal = 0;
  final Set<String> _selectedIds = <String>{};
  final TextEditingController _searchController = TextEditingController();
  int _imageRefreshEpoch = 0;

  @override
  void initState() {
    super.initState();
    _onlyCurrentProject = widget.initialProjectId != null;
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Photo> _filterPhotos(List<Photo> all, String? activeProjectId) {
    final keyword = _searchController.text.trim().toLowerCase();
    return all.where((photo) {
      if (_onlyCurrentProject &&
          activeProjectId != null &&
          photo.projectId != activeProjectId) {
        return false;
      }
      if (_onlyUnsynced && photo.syncedToGallery) {
        return false;
      }
      if (keyword.isNotEmpty) {
        final hitPart = photo.partName.toLowerCase().contains(keyword);
        final hitRemark = photo.remark.toLowerCase().contains(keyword);
        final hitAddr = photo.addressText.toLowerCase().contains(keyword);
        final hitMeta = photo.metadataJson.toLowerCase().contains(keyword);
        if (!hitPart && !hitRemark && !hitAddr && !hitMeta) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  Future<void> _retrySyncAll(String? projectId) async {
    if (_retryingSync) return;
    setState(() => _retryingSync = true);
    try {
      final settings = ref.read(appSettingsProvider);
      final res = await ref
          .read(photoRecordServiceProvider)
          .retrySyncUnsyncedPhotos(
            projectId: _onlyCurrentProject ? projectId : null,
            groupByProject: settings.gallerySubfolderByProject,
            maxLongSide: settings.maxLongSidePx,
            jpegQuality: settings.jpegQuality,
          );
      if (!mounted) return;
      final msg = res.failedCount == 0
          ? '已补同步 ${res.syncedCount} 张照片至系统相册'
          : '补同步完成：成功 ${res.syncedCount} 张，失败 ${res.failedCount} 张（请检查相册权限或原图是否存在）';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      setState(() => _imageRefreshEpoch += 1);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('补同步失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _retryingSync = false);
    }
  }

  Future<void> _shareSelectedPhotos(List<Photo> visiblePhotos) async {
    final chosen = visiblePhotos
        .where((p) => _selectedIds.contains(p.id))
        .toList();
    if (chosen.isEmpty) return;

    final files = <XFile>[];
    var skipped = 0;
    for (final p in chosen) {
      final candidate = p.watermarkedPath.trim().isNotEmpty
          ? p.watermarkedPath
          : p.originalPath;
      if (candidate.isNotEmpty && await File(candidate).exists()) {
        files.add(XFile(candidate));
      } else {
        skipped += 1;
      }
    }
    if (!mounted) return;
    if (files.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('所选照片文件不存在，可点进单张尝试重打水印')),
      );
      return;
    }

    try {
      await SharePlus.instance.share(ShareParams(files: files));
      if (!mounted) return;
      if (skipped > 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已调起转发（跳过 $skipped 张缺失文件）')),
        );
      }
      setState(() {
        _selectionMode = false;
        _selectedIds.clear();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('调起系统分享失败：$e')),
      );
    }
  }

  Future<void> _batchRestampSelected(List<Photo> visiblePhotos) async {
    if (_batchWorking) return;
    final chosen = visiblePhotos
        .where((p) => _selectedIds.contains(p.id))
        .toList();
    if (chosen.isEmpty) return;

    final templates = await ref.read(templatesDaoProvider).getAllTemplates();
    if (!mounted || templates.isEmpty) return;

    String? selectedTemplateId; // null 表示保持各照片原模板
    final projectCtrl = TextEditingController();
    final partCtrl = TextEditingController();
    final remarkCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    var syncAfterRestamp = true;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '批量无损重打水印（已选 ${chosen.length} 张）',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '留空项将保留每张照片原有内容，原始拍摄时间、经纬度、海拔与无水印原图均保持不变。',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: selectedTemplateId,
                  decoration: const InputDecoration(
                    labelText: '水印模板',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: <DropdownMenuItem<String?>>[
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('保持各照片原模板'),
                    ),
                    for (final t in templates)
                      DropdownMenuItem<String?>(
                        value: t.id,
                        child: Text(t.name),
                      ),
                  ],
                  onChanged: (id) =>
                      setSheetState(() => selectedTemplateId = id),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: projectCtrl,
                  decoration: const InputDecoration(
                    labelText: '统一修改工程名称（留空不改）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: partCtrl,
                  decoration: const InputDecoration(
                    labelText: '统一修改施工部位（留空不改）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: remarkCtrl,
                  decoration: const InputDecoration(
                    labelText: '统一修改现场备注（留空不改）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(
                    labelText: '统一修改拍摄地点（留空不改）',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: syncAfterRestamp,
                  onChanged: (v) =>
                      setSheetState(() => syncAfterRestamp = v ?? true),
                  title: const Text('重打后同步写入系统相册'),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    icon: const Icon(Icons.auto_fix_high, size: 18),
                    label: Text('开始批量重打 (${chosen.length} 张)'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final nextProject = projectCtrl.text.trim();
    final nextPart = partCtrl.text.trim();
    final nextRemark = remarkCtrl.text.trim();
    final nextAddr = addressCtrl.text.trim();
    projectCtrl.dispose();
    partCtrl.dispose();
    remarkCtrl.dispose();
    addressCtrl.dispose();

    if (confirmed != true || !mounted) return;
    final overrideTemplate = selectedTemplateId == null
        ? null
        : templates.cast<Template?>().firstWhere(
              (t) => t?.id == selectedTemplateId,
              orElse: () => null,
            );

    setState(() {
      _batchWorking = true;
      _batchCurrent = 0;
      _batchTotal = chosen.length;
    });

    try {
      final settings = ref.read(appSettingsProvider);
      final res =
          await ref.read(photoRecordServiceProvider).batchRestampPhotos(
                photos: chosen,
                overrideTemplate: overrideTemplate,
                projectNameOverride: nextProject,
                partNameOverride: nextPart,
                remarkOverride: nextRemark,
                addressOverride: nextAddr,
                syncToGallery: syncAfterRestamp,
                groupByProject: settings.gallerySubfolderByProject,
                maxLongSide: settings.maxLongSidePx,
                jpegQuality: settings.jpegQuality,
                onProgress: (current, total) {
                  if (!mounted) return;
                  setState(() {
                    _batchCurrent = current;
                    _batchTotal = total;
                  });
                },
              );

      for (final p in chosen) {
        if (p.watermarkedPath.trim().isNotEmpty) {
          await FileImage(File(p.watermarkedPath)).evict();
        }
      }
      if (!mounted) return;
      final summary = res.failedCount == 0
          ? '批量重打完成：成功 ${res.succeededCount} 张'
              '${syncAfterRestamp ? "（已同步相册 ${res.syncedToGalleryCount} 张）" : ""}'
          : '批量重打完成：成功 ${res.succeededCount} 张，失败 ${res.failedCount} 张（原图缺失或损坏）';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(summary)),
      );
      setState(() {
        _selectionMode = false;
        _selectedIds.clear();
        _imageRefreshEpoch += 1;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('批量重打失败：$e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _batchWorking = false;
          _batchCurrent = 0;
          _batchTotal = 0;
        });
      }
    }
  }

  Future<void> _batchDeleteSelected(List<Photo> visiblePhotos) async {
    if (_batchWorking) return;
    final chosen = visiblePhotos
        .where((p) => _selectedIds.contains(p.id))
        .toList();
    if (chosen.isEmpty) return;

    var deleteOriginals = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('删除选中的 ${chosen.length} 条记录？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text('将移除应用内拍摄记录与私有成品缓存，不会删除系统相册中的照片。'),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteOriginals,
                onChanged: (v) =>
                    setDialogState(() => deleteOriginals = v ?? false),
                title: const Text('同时删除私有无水印原图'),
                subtitle: const Text('删除原图后将无法再次重打水印'),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('确认删除'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _batchWorking = true);
    try {
      final svc = ref.read(photoRecordServiceProvider);
      for (final p in chosen) {
        await svc.deletePhotoRecord(p, deleteOriginalFile: deleteOriginals);
      }
      if (!mounted) return;
      setState(() {
        _selectionMode = false;
        _selectedIds.clear();
        _imageRefreshEpoch += 1;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已删除 ${chosen.length} 条拍摄记录')),
      );
    } finally {
      if (mounted) setState(() => _batchWorking = false);
    }
  }

  Future<void> _openPhotoDetail(Photo photo) async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _PhotoDetailDialog(
        photo: photo,
        timeFormat: _timeFormat,
      ),
    );
    if (changed == true && mounted) {
      setState(() => _imageRefreshEpoch += 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentProject = ref.watch(currentProjectProvider).asData?.value;
    final activeProjectId = widget.initialProjectId ?? currentProject?.id;
    final photosAsync = ref.watch(allPhotosProvider);
    final allPhotos = photosAsync.asData?.value ?? const <Photo>[];
    final filtered = _filterPhotos(allPhotos, activeProjectId);
    final unsyncedCount = allPhotos.where((p) {
      if (_onlyCurrentProject &&
          activeProjectId != null &&
          p.projectId != activeProjectId) {
        return false;
      }
      return !p.syncedToGallery;
    }).length;

    // 按日期分组（yyyy-MM-dd）
    final grouped = <String, List<Photo>>{};
    for (final photo in filtered) {
      final key = _dayFormat.format(photo.shootTime);
      grouped.putIfAbsent(key, () => <Photo>[]).add(photo);
    }
    final dateKeys = grouped.keys.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _batchWorking
              ? '处理中 ($_batchCurrent/$_batchTotal)'
              : (_selectionMode ? '已选 ${_selectedIds.length} 张' : '拍摄记录与重打'),
        ),
        actions: <Widget>[
          if (_selectionMode) ...<Widget>[
            TextButton(
              onPressed: _batchWorking
                  ? null
                  : () {
                      setState(() {
                        if (_selectedIds.length == filtered.length) {
                          _selectedIds.clear();
                        } else {
                          _selectedIds
                            ..clear()
                            ..addAll(filtered.map((p) => p.id));
                        }
                      });
                    },
              child: Text(
                _selectedIds.length == filtered.length ? '取消全选' : '全选',
              ),
            ),
            TextButton(
              onPressed: _batchWorking
                  ? null
                  : () {
                      setState(() {
                        _selectionMode = false;
                        _selectedIds.clear();
                      });
                    },
              child: const Text('完成'),
            ),
          ] else if (filtered.isNotEmpty)
            TextButton.icon(
              onPressed: () => setState(() => _selectionMode = true),
              icon: const Icon(Icons.checklist, size: 18),
              label: const Text('多选操作'),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          // 顶部搜索与筛选区
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Column(
              children: <Widget>[
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: '搜索施工部位、备注或地址...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: _searchController.clear,
                          )
                        : null,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    if (activeProjectId != null)
                      FilterChip(
                        label: Text(
                          currentProject?.name.isNotEmpty == true
                              ? '仅当前项目'
                              : '当前项目',
                        ),
                        selected: _onlyCurrentProject,
                        onSelected: (v) =>
                            setState(() => _onlyCurrentProject = v),
                      ),
                    if (activeProjectId != null) const SizedBox(width: 8),
                    FilterChip(
                      label: Text(
                        unsyncedCount > 0 ? '未同步相册 ($unsyncedCount)' : '未同步相册',
                      ),
                      selected: _onlyUnsynced,
                      onSelected: (v) => setState(() => _onlyUnsynced = v),
                    ),
                    const Spacer(),
                    Text(
                      '共 ${filtered.length} 张',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 未同步相册一键补推横幅
          if (unsyncedCount > 0)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: <Widget>[
                  Icon(
                    Icons.cloud_off_outlined,
                    size: 18,
                    color: Theme.of(context).colorScheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '有 $unsyncedCount 张照片未写入系统相册',
                      style: TextStyle(
                        fontSize: 13,
                        color:
                            Theme.of(context).colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: _retryingSync
                        ? null
                        : () => _retrySyncAll(activeProjectId),
                    child: Text(_retryingSync ? '同步中...' : '一键补同步'),
                  ),
                ],
              ),
            ),

          const Divider(height: 1),

          // 照片列表
          Expanded(
            child: photosAsync.isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Icon(
                                Icons.photo_library_outlined,
                                size: 48,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                              const SizedBox(height: 10),
                              const Text('暂无匹配的拍摄记录'),
                              const SizedBox(height: 4),
                              Text(
                                '拍摄后的照片会自动归档在此，支持原图无损重打水印与批量转发',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                        itemCount: dateKeys.length,
                        itemBuilder: (_, sectionIdx) {
                          final day = dateKeys[sectionIdx];
                          final items = grouped[day]!;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  '$day（${items.length} 张）',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 3,
                                  mainAxisSpacing: 6,
                                  crossAxisSpacing: 6,
                                  childAspectRatio: 0.85,
                                ),
                                itemCount: items.length,
                                itemBuilder: (_, itemIdx) {
                                  final photo = items[itemIdx];
                                  final selected =
                                      _selectedIds.contains(photo.id);
                                  final displayPath =
                                      photo.watermarkedPath.trim().isNotEmpty
                                          ? photo.watermarkedPath
                                          : photo.originalPath;
                                  final cacheCleared =
                                      photo.watermarkedPath.trim().isEmpty;

                                  return GestureDetector(
                                    onLongPress: () {
                                      setState(() {
                                        _selectionMode = true;
                                        _selectedIds.add(photo.id);
                                      });
                                    },
                                    onTap: () {
                                      if (_selectionMode) {
                                        setState(() {
                                          if (selected) {
                                            _selectedIds.remove(photo.id);
                                          } else {
                                            _selectedIds.add(photo.id);
                                          }
                                        });
                                      } else {
                                        _openPhotoDetail(photo);
                                      }
                                    },
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: <Widget>[
                                          Image.file(
                                            File(displayPath),
                                            key: ValueKey<String>(
                                              '${photo.id}_${displayPath}_$_imageRefreshEpoch',
                                            ),
                                            fit: BoxFit.cover,
                                            cacheWidth: 260,
                                            errorBuilder: (_, _, _) => Container(
                                              color: Colors.grey.shade800,
                                              alignment: Alignment.center,
                                              child: const Icon(
                                                Icons.broken_image_outlined,
                                                color: Colors.white54,
                                              ),
                                            ),
                                          ),
                                          // 底部施工部位标签
                                          Positioned(
                                            left: 0,
                                            right: 0,
                                            bottom: 0,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 5,
                                                vertical: 3,
                                              ),
                                              color: Colors.black54,
                                              child: Text(
                                                photo.partName.isNotEmpty
                                                    ? photo.partName
                                                    : DateFormat('HH:mm:ss')
                                                        .format(photo.shootTime),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                ),
                                              ),
                                            ),
                                          ),
                                          // 左上角状态角标（未同步 / 仅存原图）
                                          if (!photo.syncedToGallery ||
                                              cacheCleared)
                                            Positioned(
                                              top: 4,
                                              left: 4,
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 5,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: !photo.syncedToGallery
                                                      ? Colors.orange.shade800
                                                      : Colors.blueGrey.shade700,
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  !photo.syncedToGallery
                                                      ? '未同步'
                                                      : '仅原图',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 10,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          // 多选勾选框
                                          if (_selectionMode)
                                            Positioned(
                                              top: 4,
                                              right: 4,
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: selected
                                                      ? Theme.of(context)
                                                          .colorScheme
                                                          .primary
                                                      : Colors.black45,
                                                ),
                                                padding: const EdgeInsets.all(2),
                                                child: Icon(
                                                  selected
                                                      ? Icons.check
                                                      : Icons.circle_outlined,
                                                  size: 16,
                                                  color: Colors.white,
                                                ),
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
                      ),
          ),
        ],
      ),
      bottomNavigationBar: _selectionMode
          ? SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (_batchWorking && _batchTotal > 0)
                    LinearProgressIndicator(
                      value: (_batchCurrent / _batchTotal).clamp(0.0, 1.0),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: (_selectedIds.isEmpty || _batchWorking)
                                ? null
                                : () => _batchRestampSelected(filtered),
                            icon: const Icon(Icons.auto_fix_high, size: 17),
                            label: const Text('批量重打'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: (_selectedIds.isEmpty || _batchWorking)
                                ? null
                                : () => _shareSelectedPhotos(filtered),
                            icon: const Icon(Icons.share, size: 17),
                            label: Text('转发 (${_selectedIds.length})'),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: '批量删除',
                          onPressed: (_selectedIds.isEmpty || _batchWorking)
                              ? null
                              : () => _batchDeleteSelected(filtered),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            )
          : null,
    );
  }
}

class _PhotoDetailDialog extends ConsumerStatefulWidget {
  const _PhotoDetailDialog({
    required this.photo,
    required this.timeFormat,
  });

  final Photo photo;
  final DateFormat timeFormat;

  @override
  ConsumerState<_PhotoDetailDialog> createState() => _PhotoDetailDialogState();
}

class _PhotoDetailDialogState extends ConsumerState<_PhotoDetailDialog> {
  late Photo _photo;
  bool _showOriginal = false;
  bool _busy = false;
  bool _changed = false;
  int _imgVersion = 0;

  @override
  void initState() {
    super.initState();
    _photo = widget.photo;
    if (_photo.watermarkedPath.trim().isEmpty) {
      _showOriginal = true;
    }
  }

  Future<void> _shareCurrent() async {
    final path = _showOriginal
        ? _photo.originalPath
        : (_photo.watermarkedPath.trim().isNotEmpty
            ? _photo.watermarkedPath
            : _photo.originalPath);
    if (!await File(path).exists()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('文件不存在，请先点击「无损重打」重新生成成片')),
      );
      return;
    }
    try {
      await SharePlus.instance.share(ShareParams(files: <XFile>[XFile(path)]));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('调起系统分享失败：$e')),
      );
    }
  }

  Future<void> _openRestampSheet() async {
    final recordSvc = ref.read(photoRecordServiceProvider);
    final meta = recordSvc.parseMetadata(_photo);
    final templates = await ref.read(templatesDaoProvider).getAllTemplates();
    if (!mounted || templates.isEmpty) return;

    Template selectedTemplate = templates.firstWhere(
      (t) => t.id == _photo.templateId,
      orElse: () => templates.firstWhere(
        (t) => t.isDefault,
        orElse: () => templates.first,
      ),
    );
    final projectCtrl = TextEditingController(text: meta.projectName);
    final partCtrl = TextEditingController(text: meta.partName);
    final remarkCtrl = TextEditingController(text: meta.remark);
    final addressCtrl = TextEditingController(text: meta.address);
    var syncAfterRestamp = true;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  '从无水印原图无损重打水印',
                  style: Theme.of(ctx).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '保留原始拍摄时间、经纬度、海拔与原图文件，仅重新合成水印成片。',
                  style: Theme.of(ctx).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedTemplate.id,
                  decoration: const InputDecoration(
                    labelText: '水印模板',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: templates
                      .map(
                        (t) => DropdownMenuItem<String>(
                          value: t.id,
                          child: Text(t.name),
                        ),
                      )
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    final found = templates.firstWhere((t) => t.id == id);
                    setSheetState(() => selectedTemplate = found);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: projectCtrl,
                  decoration: const InputDecoration(
                    labelText: '工程名称',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: partCtrl,
                  decoration: const InputDecoration(
                    labelText: '施工部位',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: remarkCtrl,
                  decoration: const InputDecoration(
                    labelText: '现场备注',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addressCtrl,
                  decoration: const InputDecoration(
                    labelText: '拍摄地点',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: syncAfterRestamp,
                  onChanged: (v) =>
                      setSheetState(() => syncAfterRestamp = v ?? true),
                  title: const Text('重打后同步写入系统相册'),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    icon: const Icon(Icons.auto_fix_high, size: 18),
                    label: const Text('开始无损重打'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final nextProject = projectCtrl.text.trim();
    final nextPart = partCtrl.text.trim();
    final nextRemark = remarkCtrl.text.trim();
    final nextAddr = addressCtrl.text.trim();
    projectCtrl.dispose();
    partCtrl.dispose();
    remarkCtrl.dispose();
    addressCtrl.dispose();

    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      final settings = ref.read(appSettingsProvider);
      final result = await recordSvc.restampPhoto(
        photo: _photo,
        template: selectedTemplate,
        projectName: nextProject.isEmpty ? meta.projectName : nextProject,
        partName: nextPart,
        remark: nextRemark,
        address: nextAddr,
        syncToGallery: syncAfterRestamp,
        groupByProject: settings.gallerySubfolderByProject,
        maxLongSide: settings.maxLongSidePx,
        jpegQuality: settings.jpegQuality,
      );
      await FileImage(File(result.watermarkedPath)).evict();
      final refreshed =
          await ref.read(photosDaoProvider).getPhotoById(_photo.id);
      if (!mounted) return;
      setState(() {
        if (refreshed != null) _photo = refreshed;
        _showOriginal = false;
        _changed = true;
        _imgVersion += 1;
      });
      final syncTip = syncAfterRestamp
          ? (result.syncedToGallery ? '并已写入系统相册' : '（写入系统相册失败）')
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('无损重打完成（${result.elapsedMs}ms）$syncTip')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('重打失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _retrySyncCurrent() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final settings = ref.read(appSettingsProvider);
      final ok = await ref
          .read(photoRecordServiceProvider)
          .retrySyncSinglePhoto(
            _photo,
            groupByProject: settings.gallerySubfolderByProject,
            maxLongSide: settings.maxLongSidePx,
            jpegQuality: settings.jpegQuality,
          );
      final refreshed =
          await ref.read(photosDaoProvider).getPhotoById(_photo.id);
      if (!mounted) return;
      if (refreshed != null) {
        setState(() {
          _photo = refreshed;
          _changed = true;
          _imgVersion += 1;
        });
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok ? '已成功同步至系统相册' : '同步失败，请检查存储/相册权限或原图是否存在',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteCurrent() async {
    var deleteOriginal = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('删除拍摄记录？'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Text('此操作将移除应用内记录与私有成品缓存，不会删除系统相册中的照片。'),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: deleteOriginal,
                onChanged: (v) =>
                    setDialogState(() => deleteOriginal = v ?? false),
                title: const Text('同时删除私有无水印原图'),
                subtitle: const Text('删除原图后将无法再次重打水印'),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('确认删除'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(photoRecordServiceProvider).deletePhotoRecord(
          _photo,
          deleteOriginalFile: deleteOriginal,
        );
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final meta = ref.read(photoRecordServiceProvider).parseMetadata(_photo);
    final hasWatermarked = _photo.watermarkedPath.trim().isNotEmpty;
    final displayPath =
        (_showOriginal || !hasWatermarked) ? _photo.originalPath : _photo.watermarkedPath;

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            // 顶部：成品/原图切换 + 关闭
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 6, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: SegmentedButton<bool>(
                      segments: <ButtonSegment<bool>>[
                        ButtonSegment<bool>(
                          value: false,
                          enabled: hasWatermarked,
                          label: const Text('水印成品'),
                        ),
                        const ButtonSegment<bool>(
                          value: true,
                          label: Text('无水印原图'),
                        ),
                      ],
                      selected: <bool>{_showOriginal || !hasWatermarked},
                      onSelectionChanged: (set) {
                        setState(() => _showOriginal = set.first);
                      },
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(_changed),
                  ),
                ],
              ),
            ),

            // 图片画布
            Expanded(
              child: Container(
                width: double.infinity,
                color: Colors.black,
                child: _busy
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      )
                    : InteractiveViewer(
                        child: Image.file(
                          File(displayPath),
                          key: ValueKey<String>('${displayPath}_$_imgVersion'),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Center(
                            child: Text(
                              '本地文件不存在（可能已被清理）',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ),
                        ),
                      ),
              ),
            ),

            // 拍摄快照元数据摘要
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          meta.projectName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      if (meta.timeVerified)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '已网络校时',
                            style: TextStyle(fontSize: 11, color: Colors.green),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '时间：${widget.timeFormat.format(meta.shootTime)}'
                    '${meta.partName.isNotEmpty ? " · 部位：${meta.partName}" : ""}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (meta.address.isNotEmpty)
                    Text(
                      '地点：${meta.address}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (meta.altitude != null || meta.heading != null)
                    Text(
                      <String>[
                        if (meta.altitude != null)
                          '海拔：${meta.altitude!.toStringAsFixed(1)} m',
                        if (meta.heading != null)
                          '方位：${meta.resolveFieldValue(const WatermarkField(fieldKey: WatermarkFieldKey.heading, label: '', visible: true))}',
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),

            // 底部操作按钮
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: <Widget>[
                  TextButton.icon(
                    onPressed: _busy ? null : _deleteCurrent,
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('删除'),
                  ),
                  if (!_photo.syncedToGallery)
                    OutlinedButton.icon(
                      onPressed: _busy ? null : _retrySyncCurrent,
                      icon: const Icon(Icons.cloud_upload_outlined, size: 17),
                      label: const Text('补同步'),
                    ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _openRestampSheet,
                    icon: const Icon(Icons.auto_fix_high, size: 17),
                    label: const Text('无损重打'),
                  ),
                  FilledButton.icon(
                    onPressed: _busy ? null : _shareCurrent,
                    icon: const Icon(Icons.share, size: 17),
                    label: const Text('转发分享'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
