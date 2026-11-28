import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/update/app_update_service.dart';

/// 弹出应用内版本升级对话框：支持流式下载 APK 进度展示与自动拉起安装器。
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required AppReleaseInfo release,
  required String currentVersion,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _AppUpdateDialog(
      release: release,
      currentVersion: currentVersion,
    ),
  );
}

class _AppUpdateDialog extends ConsumerStatefulWidget {
  const _AppUpdateDialog({
    required this.release,
    required this.currentVersion,
  });

  final AppReleaseInfo release;
  final String currentVersion;

  @override
  ConsumerState<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends ConsumerState<_AppUpdateDialog> {
  bool _downloading = false;
  double _progress = 0.0;
  int _receivedBytes = 0;
  int _totalBytes = 0;
  String? _statusError;

  Future<void> _startDownloadAndInstall() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _progress = 0.0;
      _receivedBytes = 0;
      _totalBytes = widget.release.apkSizeBytes;
      _statusError = null;
    });

    final updater = ref.read(appUpdateServiceProvider);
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
      await updater.installApk(apkPath);
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _statusError = '升级失败：$e';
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

    return AlertDialog(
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
            Text(
              '更新内容：',
              style: Theme.of(context).textTheme.titleSmall,
            ),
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
                    ? '正在下载 $percentText（${_formatBytes(_receivedBytes)} / ${_formatBytes(_totalBytes)}）'
                    : '正在下载安装包...',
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
          child: const Text('稍后提醒'),
        ),
        FilledButton(
          onPressed: _downloading ? null : _startDownloadAndInstall,
          child: Text(_downloading ? '下载中...' : '立即更新'),
        ),
      ],
    );
  }
}
