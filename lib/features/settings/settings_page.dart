import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/update/app_update_service.dart';
import '../../shared/update_dialog.dart';
import 'app_settings_service.dart';
import 'config_transfer_service.dart';

/// 设置页：配置导出/导入（同事一键同步水印配置）、应用版本在线升级与关于信息。
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  String _currentVersion = '...';
  bool _checkingUpdate = false;
  bool _transferring = false;
  String? _updateHint;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final v = await ref.read(appUpdateServiceProvider).getCurrentVersion();
    if (!mounted) return;
    setState(() {
      _currentVersion = v;
    });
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
                            ? '标准（1920px · 快拍省空间）'
                            : '高清（3000px · 工程存档）',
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
                      secondary: const Icon(Icons.volume_up_outlined),
                      title: const Text('音量键拍照'),
                      subtitle: const Text('支持使用手机物理音量键充当快门'),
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
                      title: const Text('防篡改时间校验'),
                      subtitle: const Text('强制使用真实系统时间，禁止手动修改拍摄时间'),
                      value: settings.enforceRealTime,
                      onChanged: (v) {
                        notifier.updateSettings(
                          settings.copyWith(enforceRealTime: v),
                        );
                      },
                    ),
                  ],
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
