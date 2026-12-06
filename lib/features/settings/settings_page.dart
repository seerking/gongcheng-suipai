import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/storage/app_storage_service.dart';
import '../../core/time/trusted_time_service.dart';
import '../../core/update/app_update_service.dart';
import '../../shared/update_dialog.dart';
import '../photo/photo_records_page.dart';
import 'app_settings_service.dart';
import 'config_transfer_service.dart';
import 'storage_governance_service.dart';

/// 设置页：配置导出/导入（同事一键同步水印配置）、拍摄设置、存储治理、应用版本在线升级与关于信息。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  String _currentVersion = '...';
  bool _checkingUpdate = false;
  bool _transferring = false;
  bool _syncingClock = false;
  bool _cleaningStorage = false;
  String? _updateHint;
  PrivateStorageStats? _storageStats;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _loadStorageStats();
  }

  Future<void> _loadVersion() async {
    final v = await ref.read(appUpdateServiceProvider).getCurrentVersion();
    if (!mounted) return;
    setState(() {
      _currentVersion = v;
    });
  }

  Future<void> _loadStorageStats() async {
    try {
      final stats = await ref.read(storageGovernanceServiceProvider).getStats();
      if (!mounted) return;
      setState(() => _storageStats = stats);
    } catch (_) {}
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    return '${(mb / 1024).toStringAsFixed(2)} GB';
  }

  Future<void> _syncTrustedClock() async {
    if (_syncingClock) return;
    setState(() => _syncingClock = true);
    try {
      final ok = await ref.read(trustedTimeServiceProvider).sync(force: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? '网络校时成功，已建立防篡改单调时钟锚点'
                : '当前离线或校时超时，将暂用本机时间并在联网后自动校时',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _syncingClock = false);
    }
  }

  Future<void> _cleanupWatermarkedCache() async {
    if (_cleaningStorage) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清理成品缓存？'),
        content: const Text(
          '仅清理应用私有目录中的水印成品缓存；无水印原图及已保存至系统相册的照片均会完整保留。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cleaningStorage = true);
    try {
      final result = await ref
          .read(storageGovernanceServiceProvider)
          .cleanupWatermarkedCache();
      await _loadStorageStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已清理 ${result.deletedFiles} 个成品缓存文件，释放 ${_formatBytes(result.freedBytes)}（原图完整保留）',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('清理成品缓存失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _cleaningStorage = false);
    }
  }

  Future<void> _cleanupSyncedPrivatePhotos() async {
    if (_cleaningStorage) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清理已同步私有原图？'),
        content: const Text(
          '将清理已成功同步至系统相册的私有原图与缓存文件；尚未同步到系统相册的照片将自动跳过保护，不会删除。',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cleaningStorage = true);
    try {
      final result = await ref
          .read(storageGovernanceServiceProvider)
          .cleanupSyncedPrivatePhotos();
      await _loadStorageStats();
      if (!mounted) return;
      final skippedHint = result.skippedUnsynced > 0
          ? '，已跳过 ${result.skippedUnsynced} 张未同步相册照片'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '已清理 ${result.deletedFiles} 个私有文件，释放 ${_formatBytes(result.freedBytes)}$skippedHint',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('清理已同步原图失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _cleaningStorage = false);
    }
  }

  Future<void> _exportAndShareFile() async {
    if (_transferring) return;
    setState(() => _transferring = true);
    try {
      final service = ref.read(configTransferServiceProvider);
      final settings = ref.read(appSettingsProvider);
      final bundle = await service.buildCurrentBundle(
        settings: settings,
        includeCustomLogoBytes: true,
      );
      final file = await service.exportBundleToFile(bundle);
      final shared = await service.shareConfigFile(file);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shared
                ? '配置文件已生成并调起系统分享（可直接发给微信/QQ好友）'
                : '配置文件已导出至：${file.path}',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('导出配置失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _copyShareCode() async {
    if (_transferring) return;
    setState(() => _transferring = true);
    try {
      final service = ref.read(configTransferServiceProvider);
      final settings = ref.read(appSettingsProvider);
      final bundle = await service.buildCurrentBundle(
        settings: settings,
        includeCustomLogoBytes: false,
      );
      final code = bundle.encodeShareCode();
      final projectLabel =
          bundle.projectName.trim().isEmpty ? '默认工程' : bundle.projectName.trim();
      final message = '【工程记录水印配置 - $projectLabel】\n'
          '复制本条消息后，打开 App → 设置 → 点击「粘贴口令导入」即可同步相同配置：\n'
          '$code';
      await Clipboard.setData(ClipboardData(text: message));
      if (!mounted) return;
      final hint = bundle.customLogoOmitted
          ? '配置口令已复制（可直接发微信群；自定义相册 LOGO 需用「导出文件分享」携带）'
          : '配置口令已复制，直接发给同事粘贴导入即可使用相同水印';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(hint)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('生成配置口令失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _importFromFile() async {
    if (_transferring) return;
    setState(() => _transferring = true);
    try {
      final service = ref.read(configTransferServiceProvider);
      final rawText = await service.pickConfigFileContent();
      if (!mounted || rawText == null) return;
      final bundle = ConfigTransferBundle.parseAny(rawText);
      await _confirmAndApplyBundle(bundle);
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('无法导入：${e.message}')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('读取配置文件失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Future<void> _importFromCodeOrPaste() async {
    if (_transferring) return;
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    final initialText = (clip?.text ?? '').trim();
    if (!mounted) return;

    // 若剪贴板已包含有效配置口令，直接弹预览确认；否则弹出输入框让用户粘贴
    if (initialText.contains(ConfigTransferBundle.shareCodePrefix)) {
      try {
        final bundle = ConfigTransferBundle.parseAny(initialText);
        await _confirmAndApplyBundle(bundle);
        return;
      } catch (_) {
        // 解析失败则降级到手动粘贴框让用户检查修改
      }
    }
    if (!mounted) return;

    final ctrl = TextEditingController(text: initialText);
    final submitted = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('粘贴配置口令或 JSON'),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '粘贴同事发来的 GCSP1:... 配置口令（可直接粘贴整条微信消息）',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('解析配置'),
          ),
        ],
      ),
    );
    ctrl.dispose();

    if (submitted == null || submitted.trim().isEmpty || !mounted) return;
    try {
      final bundle = ConfigTransferBundle.parseAny(submitted);
      await _confirmAndApplyBundle(bundle);
    } on FormatException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('无法导入：${e.message}')),
      );
    }
  }

  Future<void> _confirmAndApplyBundle(ConfigTransferBundle bundle) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认导入水印配置？'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _previewRow('工程名称', bundle.projectName.isEmpty ? '（未填写）' : bundle.projectName),
              if (bundle.contractorUnit.isNotEmpty)
                _previewRow('施工单位', bundle.contractorUnit),
              if (bundle.supervisorUnit.isNotEmpty)
                _previewRow('监理单位', bundle.supervisorUnit),
              if (bundle.address.isNotEmpty)
                _previewRow('预设地点', bundle.address),
              _previewRow('企业 LOGO', bundle.logoSummary),
              _previewRow(
                '常用部位',
                bundle.quickParts.isEmpty
                    ? '无'
                    : '${bundle.quickParts.length} 个快捷词',
              ),
              _previewRow(
                '布局与样式',
                '含横竖屏位置、颜色/透明度、圆角 ${bundle.templateConfig.style.borderRadius.round()}',
              ),
              _previewRow(
                '显示选项',
                '地址${bundle.addressDetailLevel.label} · '
                    '${bundle.showWeather ? "显示天气" : "隐藏天气"} · '
                    '${bundle.showCoordinates ? "显示经纬度" : "隐藏经纬度"}',
              ),
              const SizedBox(height: 10),
              Text(
                '导入仅覆盖当前水印配置与快捷部位，不会删除手机上已拍的任何照片。',
                style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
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
            child: const Text('确认导入并生效'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _transferring = true);
    try {
      final service = ref.read(configTransferServiceProvider);
      final currentSettings = ref.read(appSettingsProvider);
      await service.applyBundle(
        bundle: bundle,
        currentSettings: currentSettings,
        saveSettings: (next) =>
            ref.read(appSettingsProvider.notifier).updateSettings(next),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('配置已导入并生效，返回拍照页即可使用相同水印')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('应用配置失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _transferring = false);
    }
  }

  Widget _previewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text.rich(
        TextSpan(
          children: <InlineSpan>[
            TextSpan(
              text: '$label：',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }

  Future<void> _manualCheckUpdate() async {
    if (_checkingUpdate) return;
    setState(() {
      _checkingUpdate = true;
      _updateHint = '正在检查最新版本...';
    });

    final result = await ref.read(appUpdateServiceProvider).checkForUpdate();
    if (!mounted) return;

    setState(() {
      _checkingUpdate = false;
      _currentVersion = result.currentVersion;
      if (result.errorMessage != null) {
        _updateHint = result.errorMessage;
      } else if (result.hasUpdate && result.release != null) {
        _updateHint = '发现新版本 v${result.release!.versionName}';
      } else {
        _updateHint = '当前已是最新版本（v${result.currentVersion}）';
      }
    });

    if (result.hasUpdate && result.release != null) {
      await showAppUpdateDialog(
        context,
        release: result.release!,
        currentVersion: result.currentVersion,
      );
      if (mounted) {
        setState(() {
          _updateHint =
              '当前版本：v${result.currentVersion}（可下载 v${result.release!.versionName}）';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置与更新')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          // 1. 配置导出与导入（团队共享水印配置）
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        Icons.sync_alt,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '配置导出与导入',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '将当前工程信息、LOGO、常用施工部位、水印布局/颜色/圆角与定位设置发给同事，对方导入后即可使用完全一致的配置。',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _transferring ? null : _exportAndShareFile,
                          icon: const Icon(Icons.share_outlined, size: 18),
                          label: const Text('导出文件分享'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _transferring ? null : _copyShareCode,
                          icon: const Icon(Icons.copy_all_outlined, size: 18),
                          label: const Text('复制配置口令'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _transferring ? null : _importFromFile,
                          icon: const Icon(Icons.file_open_outlined, size: 18),
                          label: const Text('从文件导入'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed:
                              _transferring ? null : _importFromCodeOrPaste,
                          icon: const Icon(
                            Icons.content_paste_go_outlined,
                            size: 18,
                          ),
                          label: const Text('粘贴口令导入'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 1.5 拍摄与效率设置
          Builder(
            builder: (context) {
              final settings = ref.watch(appSettingsProvider);
              final notifier = ref.read(appSettingsProvider.notifier);
              final timeSynced = ref.read(trustedTimeServiceProvider).isSynced;
              return Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
                      child: Text(
                        '拍摄与效率设置',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.high_quality_outlined),
                      title: const Text('成片画质与分辨率'),
                      subtitle: Text(
                        settings.photoQualityPreset == 'standard'
                            ? '标准（${AppSettingsModel.standardMaxLongSide}px · 快拍省空间）'
                            : '高清（${AppSettingsModel.highMaxLongSide}px · 工程存档）',
                      ),
                      trailing: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'standard', label: Text('标准')),
                          ButtonSegment(value: 'high', label: Text('高清')),
                        ],
                        selected: {settings.photoQualityPreset},
                        onSelectionChanged: (selection) {
                          notifier.updateSettings(
                            settings.copyWith(
                              photoQualityPreset: selection.first,
                            ),
                          );
                        },
                      ),
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.folder_copy_outlined),
                      title: const Text('按工程名分相册目录'),
                      subtitle: const Text(
                        '开启后归档至 DCIM/工程记录/<项目名>/ 并附部位前缀；关闭时写入系统「相机」相册',
                      ),
                      value: settings.gallerySubfolderByProject,
                      onChanged: (v) {
                        notifier.updateSettings(
                          settings.copyWith(gallerySubfolderByProject: v),
                        );
                      },
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.grid_on_outlined),
                      title: const Text('取景九宫格辅助线'),
                      subtitle: const Text('拍照取景时叠加三分构图辅助线，不写入成片'),
                      value: settings.showGridLines,
                      onChanged: (v) {
                        notifier.updateSettings(
                          settings.copyWith(showGridLines: v),
                        );
                      },
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.volume_up_outlined),
                      title: const Text('音量键拍照'),
                      subtitle: const Text('仅在拍照页前台生效，进入设置或后台时自动恢复系统音量调节'),
                      value: settings.volumeKeyShutter,
                      onChanged: (v) {
                        notifier.updateSettings(
                          settings.copyWith(volumeKeyShutter: v),
                        );
                      },
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.exposure_plus_1_outlined),
                      title: const Text('自动递增编号'),
                      subtitle: const Text('每次拍照后，部位/备注末尾数字自动 +1（如 K1+001 → K1+002）'),
                      value: settings.autoIncrementCode,
                      onChanged: (v) {
                        notifier.updateSettings(
                          settings.copyWith(autoIncrementCode: v),
                        );
                      },
                    ),
                    SwitchListTile(
                      secondary: const Icon(Icons.verified_user_outlined),
                      title: const Text('防篡改网络校时'),
                      subtitle: Text(
                        settings.enforceRealTime
                            ? (timeSynced
                                ? '已校时（HTTP 网络时间 + 单调时钟锚定，相册补打同步禁用 EXIF 时间）'
                                : '未校时（离线回退本机时间，联网后自动校时）')
                            : '开启后使用网络时间与单调时钟防系统改表，且相册补打强制使用当前可信时间',
                      ),
                      value: settings.enforceRealTime,
                      onChanged: (v) {
                        notifier.updateSettings(
                          settings.copyWith(enforceRealTime: v),
                        );
                        if (v) {
                          unawaited(_syncTrustedClock());
                        }
                      },
                    ),
                    if (settings.enforceRealTime)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: _syncingClock ? null : _syncTrustedClock,
                            icon: const Icon(Icons.sync, size: 16),
                            label: Text(_syncingClock ? '校时中...' : '立即网络校时'),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 12),

          // 1.7 拍摄记录与无损重打入口
          Card(
            child: ListTile(
              leading: Icon(
                Icons.photo_library_outlined,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: const Text('拍摄记录与无损重打'),
              subtitle: const Text('按工程/日期查看已拍照片、对比原图、无损重打水印与补同步相册'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const PhotoRecordsPage(),
                  ),
                );
                await _loadStorageStats();
              },
            ),
          ),
          const SizedBox(height: 12),

          // 1.8 私有存储空间治理（P0-5）
          Builder(
            builder: (context) {
              final settings = ref.watch(appSettingsProvider);
              final notifier = ref.read(appSettingsProvider.notifier);
              final stats = _storageStats;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Icon(
                            Icons.storage_outlined,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '私有存储空间管理',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: '刷新占用统计',
                            icon: const Icon(Icons.refresh, size: 18),
                            onPressed: _cleaningStorage ? null : _loadStorageStats,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (stats == null)
                        const Text('正在统计私有目录占用...')
                      else ...<Widget>[
                        Text(
                          '私有总占用：${_formatBytes(stats.totalBytes)}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '无水印原图：${stats.originalCount} 张（${_formatBytes(stats.originalBytes)}） · '
                          '成品缓存：${stats.watermarkedCount} 张（${_formatBytes(stats.watermarkedBytes)}）'
                          '${stats.backupBytes > 0 ? " · 配置备份：${_formatBytes(stats.backupBytes)}" : ""}',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        '已同步相册的私有副本自动清理周期',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<int>(
                          segments: const <ButtonSegment<int>>[
                            ButtonSegment<int>(value: 0, label: Text('永久保留')),
                            ButtonSegment<int>(value: 30, label: Text('30 天')),
                            ButtonSegment<int>(value: 7, label: Text('7 天')),
                          ],
                          selected: <int>{settings.privateRetentionDays},
                          onSelectionChanged: (selection) {
                            notifier.updateSettings(
                              settings.copyWith(
                                privateRetentionDays: selection.first,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '仅对已成功写入系统相册的照片执行自动清理，未同步相册的照片始终保留。',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color:
                                  Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _cleaningStorage
                                  ? null
                                  : _cleanupWatermarkedCache,
                              icon: const Icon(
                                Icons.cleaning_services_outlined,
                                size: 17,
                              ),
                              label: const Text('清理成品缓存'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: _cleaningStorage
                                  ? null
                                  : _cleanupSyncedPrivatePhotos,
                              icon: const Icon(
                                Icons.delete_sweep_outlined,
                                size: 17,
                              ),
                              label: const Text('清理已同步原图'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),

          // 2. 应用版本与在线升级
          Card(
            child: ListTile(
              leading: const Icon(Icons.system_update_outlined),
              title: const Text('应用版本与在线升级'),
              subtitle: Text(
                _updateHint ?? '当前版本：v$_currentVersion（直连 seerking.com 高速更新）',
              ),
              trailing: FilledButton.tonal(
                onPressed: _checkingUpdate ? null : _manualCheckUpdate,
                child: Text(_checkingUpdate ? '检查中...' : '检查更新'),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 3. 关于
          const Card(
            child: ListTile(
              leading: Icon(Icons.verified_outlined),
              title: Text('工程记录'),
              subtitle: Text('离线优先工程现场水印相机 · 拍照成品自动保存至系统「相机」相册'),
            ),
          ),
        ],
      ),
    );
  }
}
