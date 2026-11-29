import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/update/app_update_service.dart';

/// 弹出应用内版本升级对话框：支持 Android 原生下载进度条、未知来源安装授权引导与一键浏览器下载兜底。
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppReleaseInfo release,
  required String currentVersion,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) =>
        _AppUpdateDialog(release: release, currentVersion: currentVersion),
  );
}

class _AppUpdateDialog extends ConsumerStatefulWidget {
  const _AppUpdateDialog({required this.release, required this.currentVersion});

  final AppReleaseInfo release;
  final String currentVersion;

  @override
  ConsumerState<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends ConsumerState<_AppUpdateDialog>
    with WidgetsBindingObserver {
  bool _downloading = false;
  double _progress = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _statusError;
  bool _needsInstallPermission = false;
  String? _downloadedApkPath;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _needsInstallPermission &&
        _downloadedApkPath != null) {
      _recheckPermissionAndInstall();
    }
  }

  Future<void> _recheckPermissionAndInstall() async {
    final apkPath = _downloadedApkPath;
    if (apkPath == null) return;
    final updater = ref.read(appUpdateServiceProvider);
    final canInstall = await updater.canRequestPackageInstalls();
    if (!mounted || !canInstall) return;

    setState(() {
      _needsInstallPermission = false;
      _statusError = null;
    });
    try {
      await updater.installApk(apkPath);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusError = '拉起安装失败：$e';
      });
    }
  }

  Future<void> _startDownloadAndInstall() async {
    if (_downloading) return;
    final updater = ref.read(appUpdateServiceProvider);

    // 若已下载完成且文件仍存在，直接检查权限并安装，避免重复下载
    final existingPath = _downloadedApkPath;
    if (existingPath != null && await File(existingPath).exists()) {
      try {
        if (!await _verifyDownloadedApk(existingPath)) {
          _downloadedApkPath = null;
        } else {
          final canInstall = await updater.canRequestPackageInstalls();
          if (!canInstall) {
            if (!mounted) return;
            setState(() {
              _needsInstallPermission = true;
              _statusError = '安装包已就绪，请先在系统设置中允许「工程记录」安装未知应用，授权后返回将自动继续安装。';
            });
            return;
          }
          await updater.installApk(existingPath);
          if (mounted) Navigator.of(context).pop();
          return;
        }
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _statusError = '拉起安装失败：$e';
        });
        return;
      }
    }

    setState(() {
      _downloading = true;
      _progress = 0.0;
      _receivedBytes = 0;
      _totalBytes = widget.release.apkSizeBytes;
      _statusError = null;
      _needsInstallPermission = false;
    });

    try {
      final apkPath = await updater.downloadApk(
        release: widget.release,
        onProgress: (progress, received, total) {
          if (!mounted) return;
          setState(() {
            _progress = progress;
            _receivedBytes = received;
            _totalBytes = total;
          });
        },
      );
      _downloadedApkPath = apkPath;

      if (!await _verifyDownloadedApk(apkPath)) {
        _downloadedApkPath = null;
        if (mounted) setState(() => _downloading = false);
        return;
      }

      final canInstall = await updater.canRequestPackageInstalls();
      if (!canInstall) {
        if (!mounted) return;
        setState(() {
          _downloading = false;
          _needsInstallPermission = true;
          _statusError = '安装包已下载完成，请先在系统设置中允许「工程记录」安装未知应用，授权后返回将自动继续安装。';
        });
        return;
      }

      await updater.installApk(apkPath);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusError = '原生下载失败：$e\n可点击下方「浏览器下载」直接继续下载安装。';
      });
    }
  }

  /// 校验已下载 APK 的完整性：清单声明了大小时必须完全一致，否则删除并要求重下。
  Future<bool> _verifyDownloadedApk(String apkPath) async {
    final file = File(apkPath);
    if (!await file.exists()) {
      if (mounted) {
        setState(() {
          _statusError = '安装包文件已丢失，请重新下载。';
        });
      }
      return false;
    }
    final expected = widget.release.apkSizeBytes;
    if (expected <= 0) return true;

    final actual = await file.length();
    if (actual == expected) return true;

    try {
      await file.delete();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _statusError =
            '安装包不完整（已下载 ${_formatBytes(actual)}，应为 ${_formatBytes(expected)}），已删除，请重新下载。';
      });
    }
    return false;
  }

  Future<void> _openInBrowser() async {
    try {
      await ref
          .read(appUpdateServiceProvider)
          .openDownloadInBrowser(widget.release);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusError = '拉起浏览器失败：$e';
      });
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '未知大小';
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final release = widget.release;
    final percentText = '${(_progress * 100).toStringAsFixed(0)}%';

    return PopScope(
      canPop: !_downloading,
      child: AlertDialog(
        title: Text('发现新版本 v${release.versionName}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '当前版本：v${widget.currentVersion}  →  最新版：v${release.versionName}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (release.apkSizeBytes > 0) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  '安装包大小：${_formatBytes(release.apkSizeBytes)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 12),
              Text('更新内容：', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 6),
              Text(release.releaseNotes),
              if (_downloading) ...<Widget>[
                const SizedBox(height: 16),
                LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                ),
                const SizedBox(height: 8),
                Text(
                  _totalBytes > 0
                      ? '原生下载中 $percentText（${_formatBytes(_receivedBytes)} / ${_formatBytes(_totalBytes)}）'
                      : '原生下载中...',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (_statusError != null) ...<Widget>[
                const SizedBox(height: 12),
                Text(
                  _statusError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
            ],
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: _downloading ? null : () => Navigator.of(context).pop(),
            child: const Text('稍后'),
          ),
          OutlinedButton(onPressed: _openInBrowser, child: const Text('浏览器下载')),
          if (_needsInstallPermission)
            FilledButton(
              onPressed: () => ref
                  .read(appUpdateServiceProvider)
                  .openInstallPermissionSettings(),
              child: const Text('去授权安装'),
            )
          else
            FilledButton(
              onPressed: _downloading ? null : _startDownloadAndInstall,
              child: Text(_downloading ? '下载中...' : '立即更新'),
            ),
        ],
      ),
    );
  }
}
