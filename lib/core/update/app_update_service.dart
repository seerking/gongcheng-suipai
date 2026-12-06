import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 远端版本发布信息（来自自有镜像 latest.json 或 GitHub Releases）。
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.versionName,
    required this.tagName,
    required this.releaseNotes,
    required this.apkDownloadUrl,
    required this.apkFileName,
    required this.apkSizeBytes,
    required this.htmlUrl,
    this.apkSha256,
  });

  final String versionName;
  final String tagName;
  final String releaseNotes;
  final String apkDownloadUrl;
  final String apkFileName;
  final int apkSizeBytes;
  final String htmlUrl;

  /// 清单提供的 APK SHA-256 十六进制摘要（小写 64 位，缺省为空）。
  final String? apkSha256;
}

/// 检查更新结果。
class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.currentVersion,
    required this.hasUpdate,
    this.release,
    this.errorMessage,
  });

  final String currentVersion;
  final bool hasUpdate;
  final AppReleaseInfo? release;
  final String? errorMessage;
}

/// 应用内推送升级服务：
/// - 优先直连自有站点 `https://seerking.com/downloads/gongcheng-suipai/latest.json`（国内高速免翻墙）。
/// - 自有站点暂不可达时自动回退 GitHub Releases API。
/// - Android 优先使用原生 `HttpURLConnection` 下载（自动兼容系统代理/VPN 与 302 重定向），并提供「浏览器下载」兜底。
/// - 支持检测未知来源安装权限并通过 FileProvider 拉起系统安装器覆盖升级。
class AppUpdateService {
  AppUpdateService({
    this.primaryManifestUrl =
        'https://seerking.com/downloads/gongcheng-suipai/latest.json',
    this.repoOwner = 'seerking',
    this.repoName = 'gongcheng-suipai',
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client();

  static const MethodChannel _updaterChannel =
      MethodChannel('com.seerking.gongcheng_suipai/app_updater');

  final String primaryManifestUrl;
  final String repoOwner;
  final String repoName;
  final http.Client _httpClient;

  Uri get _latestReleaseApiUri => Uri.parse(
        'https://api.github.com/repos/$repoOwner/$repoName/releases/latest',
      );

  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return info.version;
    } catch (_) {
      return '1.0.0';
    }
  }

  /// 检查更新：优先请求自有站点 `latest.json`，失败或未部署时自动回退 GitHub Releases。
  Future<AppUpdateCheckResult> checkForUpdate({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final currentVersion = await getCurrentVersion();

    // 1. 优先检查 seerking.com 自有服务器清单（国内高速直连）
    final primaryRelease = await _fetchFromPrimaryManifest(timeout: timeout);
    if (primaryRelease != null) {
      return AppUpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: isNewerVersion(primaryRelease.versionName, currentVersion),
        release: primaryRelease,
      );
    }

    // 2. 自动回退 GitHub Releases API
    try {
      final response = await _httpClient.get(
        _latestReleaseApiUri,
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'gongcheng-suipai-app',
        },
      ).timeout(timeout);

      if (response.statusCode == 404) {
        return AppUpdateCheckResult(
          currentVersion: currentVersion,
          hasUpdate: false,
        );
      }
      if (response.statusCode != 200) {
        return AppUpdateCheckResult(
          currentVersion: currentVersion,
          hasUpdate: false,
          errorMessage: '检查更新失败（HTTP ${response.statusCode}）',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        return AppUpdateCheckResult(
          currentVersion: currentVersion,
          hasUpdate: false,
          errorMessage: '版本数据格式异常',
        );
      }

      final data = Map<String, dynamic>.from(decoded);
      final tagName = (data['tag_name'] as String? ?? '').trim();
      final remoteVersion = normalizeVersion(tagName);
      final releaseNotes = (data['body'] as String? ?? '').trim();
      final htmlUrl = (data['html_url'] as String? ?? '').trim();

      String? apkUrl;
      String? apkName;
      var apkSize = 0;

      final assets = data['assets'];
      if (assets is List) {
        for (final item in assets) {
          if (item is Map) {
            final name = (item['name'] as String? ?? '').trim();
            if (name.toLowerCase().endsWith('.apk')) {
              apkName = name;
              apkUrl = (item['browser_download_url'] as String? ?? '').trim();
              apkSize = (item['size'] as num?)?.toInt() ?? 0;
              break;
            }
          }
        }
      }

      if (remoteVersion.isEmpty || apkUrl == null || apkUrl.isEmpty) {
        return AppUpdateCheckResult(
          currentVersion: currentVersion,
          hasUpdate: false,
        );
      }

      final hasUpdate = isNewerVersion(remoteVersion, currentVersion);
      return AppUpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: hasUpdate,
        release: AppReleaseInfo(
          versionName: remoteVersion,
          tagName: tagName,
          releaseNotes: releaseNotes.isEmpty ? '包含功能优化与稳定性改进。' : releaseNotes,
          apkDownloadUrl: apkUrl,
          apkFileName: apkName ?? 'gongcheng_suipai_$remoteVersion.apk',
          apkSizeBytes: apkSize,
          htmlUrl: htmlUrl,
        ),
      );
    } catch (_) {
      return AppUpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
        errorMessage: '当前无法连接更新服务器（离线模式下不影响正常使用）',
      );
    }
  }

  Future<AppReleaseInfo?> _fetchFromPrimaryManifest({
    required Duration timeout,
  }) async {
    final trimmedUrl = primaryManifestUrl.trim();
    if (trimmedUrl.isEmpty) return null;
    try {
      final baseUri = Uri.parse(trimmedUrl);
      final uri = baseUri.replace(
        queryParameters: <String, String>{
          ...baseUri.queryParameters,
          't': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );
      final response = await _httpClient.get(
        uri,
        headers: const <String, String>{
          'Cache-Control': 'no-cache',
          'User-Agent': 'gongcheng-suipai-app',
        },
      ).timeout(timeout);
      if (response.statusCode != 200) return null;
      return parseManifestJson(response.body);
    } catch (_) {
      return null;
    }
  }

  /// 解析自有服务器 `latest.json` 清单。
  static AppReleaseInfo? parseManifestJson(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) return null;
    final data = Map<String, dynamic>.from(decoded);

    final rawVersion =
        (data['version'] as String? ?? data['tagName'] as String? ?? '').trim();
    final versionName = normalizeVersion(rawVersion);
    final apkUrl = (data['apkUrl'] as String? ?? '').trim();
    if (versionName.isEmpty || apkUrl.isEmpty) return null;

    final tagName = (data['tagName'] as String? ?? 'v$versionName').trim();
    final apkFileName = (data['apkFileName'] as String? ??
            'gongcheng-suipai-$tagName-arm64.apk')
        .trim();
    final sizeBytes = (data['sizeBytes'] as num?)?.toInt() ?? 0;
    final releaseNotes = (data['releaseNotes'] as String? ?? '').trim();
    final rawSha256 = (data['sha256'] as String? ?? '').trim().toLowerCase();
    final validSha256 = RegExp(r'^[a-f0-9]{64}$').hasMatch(rawSha256)
        ? rawSha256
        : null;

    return AppReleaseInfo(
      versionName: versionName,
      tagName: tagName,
      releaseNotes: releaseNotes.isEmpty ? '包含功能优化与稳定性改进。' : releaseNotes,
      apkDownloadUrl: apkUrl,
      apkFileName: apkFileName,
      apkSizeBytes: sizeBytes,
      htmlUrl: 'https://seerking.com/downloads.html',
      apkSha256: validSha256,
    );
  }

  /// 流式计算本地文件的 SHA-256 十六进制摘要（小写 64 位），避免一次性读入整包 APK。
  static Future<String> computeFileSha256(String filePath) async {
    final digest = await sha256.bind(File(filePath).openRead()).first;
    return digest.toString().toLowerCase();
  }

  /// 校验已下载 APK 的大小与 SHA-256 摘要，返回 null 表示校验通过，否则返回中文错误原因。
  static Future<String?> verifyApkFile(
    String apkPath,
    AppReleaseInfo release,
  ) async {
    final file = File(apkPath);
    if (!await file.exists()) {
      return '安装包文件已丢失，请重新下载。';
    }
    if (release.apkSizeBytes > 0) {
      final actualSize = await file.length();
      if (actualSize != release.apkSizeBytes) {
        return '安装包大小不匹配（实测 $actualSize B，应为 ${release.apkSizeBytes} B），已删除，请重新下载。';
      }
    }
    final expectedSha = release.apkSha256?.trim().toLowerCase();
    if (expectedSha != null && expectedSha.isNotEmpty) {
      final actualSha = await computeFileSha256(apkPath);
      if (actualSha != expectedSha) {
        return '安装包 SHA-256 校验失败（文件可能损坏或被篡改），已删除，请重新下载。';
      }
    }
    return null;
  }

  Future<String>? _activeDownloadFuture;
  final List<void Function(double progress, int receivedBytes, int totalBytes)>
      _progressListeners = [];

  /// 下载 APK：Android 走原生 HttpURLConnection（兼容系统代理与重定向），非 Android 走 Dart HTTP。
  Future<String> downloadApk({
    required AppReleaseInfo release,
    required void Function(double progress, int receivedBytes, int totalBytes)
        onProgress,
  }) async {
    _progressListeners.add(onProgress);
    final inflight = _activeDownloadFuture;
    if (inflight != null) {
      try {
        return await inflight;
      } finally {
        _progressListeners.remove(onProgress);
      }
    }

    final future = _downloadApkInternal(
      release: release,
      onProgress: (progress, received, total) {
        for (final listener in List.of(_progressListeners)) {
          listener(progress, received, total);
        }
      },
    );
    _activeDownloadFuture = future;
    try {
      return await future;
    } finally {
      _progressListeners.remove(onProgress);
      if (identical(_activeDownloadFuture, future)) {
        _activeDownloadFuture = null;
      }
    }
  }

  Future<String> _downloadApkInternal({
    required AppReleaseInfo release,
    required void Function(double progress, int receivedBytes, int totalBytes)
        onProgress,
  }) async {
    final cacheDir = await getTemporaryDirectory();
    final safeName =
        release.apkFileName.replaceAll(RegExp(r'[^a-zA-Z0-9._\-]'), '_');
    final targetPath = p.join(cacheDir.path, safeName);

    if (Platform.isAndroid) {
      _updaterChannel.setMethodCallHandler((call) async {
        if (call.method == 'onDownloadProgress') {
          final args = call.arguments;
          if (args is Map) {
            final received = (args['received'] as num?)?.toInt() ?? 0;
            final total = (args['total'] as num?)?.toInt() ?? release.apkSizeBytes;
            final progress =
                total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
            onProgress(progress, received, total);
          }
        }
      });

      try {
        final savedPath = await _updaterChannel.invokeMethod<String>(
          'downloadApkNative',
          <String, Object?>{
            'url': release.apkDownloadUrl,
            'outputPath': targetPath,
          },
        );
        if (savedPath == null || savedPath.isEmpty) {
          throw StateError('原生下载未返回有效文件路径');
        }
        return savedPath;
      } finally {
        _updaterChannel.setMethodCallHandler(null);
      }
    }

    // 非 Android 回退流式下载
    final file = File(targetPath);
    final request = http.Request('GET', Uri.parse(release.apkDownloadUrl));
    request.headers['User-Agent'] = 'gongcheng-suipai-app';
    final response = await _httpClient
        .send(request)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw HttpException('下载失败（HTTP ${response.statusCode}）');
    }

    final totalBytes = response.contentLength ?? release.apkSizeBytes;
    var receivedBytes = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        final progress = totalBytes > 0
            ? (receivedBytes / totalBytes).clamp(0.0, 1.0)
            : 0.0;
        onProgress(progress, receivedBytes, totalBytes);
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    return targetPath;
  }

  /// 拉起系统浏览器直接下载 APK（万能兜底方案）。
  Future<void> openDownloadInBrowser(AppReleaseInfo release) async {
    final targetUrl = release.apkDownloadUrl.isNotEmpty
        ? release.apkDownloadUrl
        : release.htmlUrl;
    if (targetUrl.isEmpty) return;
    await _updaterChannel.invokeMethod<bool>(
      'openUrlInBrowser',
      <String, Object?>{'url': targetUrl},
    );
  }

  /// 检查是否已授予「安装未知应用」权限。
  Future<bool> canRequestPackageInstalls() async {
    if (!Platform.isAndroid) return true;
    final allowed =
        await _updaterChannel.invokeMethod<bool>('canRequestPackageInstalls');
    return allowed ?? true;
  }

  /// 跳转系统「允许安装未知应用」授权页。
  Future<void> openInstallPermissionSettings() async {
    if (!Platform.isAndroid) return;
    await _updaterChannel.invokeMethod<bool>('openInstallPermissionSettings');
  }

  /// 调用 Android 原生 FileProvider 拉起系统 APK 安装界面。
  Future<void> installApk(String apkPath) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('应用内 APK 安装仅支持 Android 设备。');
    }
    await _updaterChannel.invokeMethod<bool>(
      'installApk',
      <String, Object?>{'apkPath': apkPath},
    );
  }

  /// 清理前缀 `v` 与构建号后缀（如 `v1.2.3+4` -> `1.2.3`）。
  static String normalizeVersion(String raw) {
    var v = raw.trim();
    if (v.startsWith('v') || v.startsWith('V')) {
      v = v.substring(1);
    }
    final plusIndex = v.indexOf('+');
    if (plusIndex >= 0) {
      v = v.substring(0, plusIndex);
    }
    final dashIndex = v.indexOf('-');
    if (dashIndex >= 0) {
      v = v.substring(0, dashIndex);
    }
    return v.trim();
  }

  static String _extractPreRelease(String raw) {
    var v = raw.trim();
    final plusIndex = v.indexOf('+');
    if (plusIndex >= 0) {
      v = v.substring(0, plusIndex);
    }
    final dashIndex = v.indexOf('-');
    if (dashIndex < 0) return '';
    return v.substring(dashIndex + 1).trim().toLowerCase();
  }

  /// 语义化版本号比较：当 `remote > current` 时返回 `true`（正式版 > 预发布版）。
  static bool isNewerVersion(String remote, String current) {
    final rParts = normalizeVersion(remote)
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
    final cParts = normalizeVersion(current)
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();

    final maxLen = rParts.length > cParts.length ? rParts.length : cParts.length;
    for (var i = 0; i < maxLen; i++) {
      final r = i < rParts.length ? rParts[i] : 0;
      final c = i < cParts.length ? cParts[i] : 0;
      if (r > c) return true;
      if (r < c) return false;
    }

    final rPre = _extractPreRelease(remote);
    final cPre = _extractPreRelease(current);
    if (rPre.isEmpty && cPre.isNotEmpty) return true;
    if (rPre.isNotEmpty && cPre.isEmpty) return false;
    if (rPre.isNotEmpty && cPre.isNotEmpty) {
      return rPre.compareTo(cPre) > 0;
    }
    return false;
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService();
});
