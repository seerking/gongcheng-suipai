import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// 可信时间快照：标明该时间是否经过网络校时 + 单调时钟锚定。
class TrustedTimeSnapshot {
  const TrustedTimeSnapshot({
    required this.time,
    required this.isNetworkVerified,
  });

  final DateTime time;
  final bool isNetworkVerified;
}

/// 轻量级防篡改网络校时服务：
/// - 联网时通过 HEAD 请求解析标准 HTTP `Date` 响应头，并以进程单调时钟 `Stopwatch` 锚定；
/// - 后续即使手动修改系统时钟，`now()` 仍按单调偏移量推算真实时间；
/// - 离线或校时失败时诚实回退本机时间并标记 `isNetworkVerified = false`，绝不阻塞拍照。
class TrustedTimeService {
  TrustedTimeService({
    http.Client? httpClient,
    List<Uri>? timeEndpoints,
    DateTime Function()? localClock,
  })  : _httpClient = httpClient ?? http.Client(),
        _endpoints = timeEndpoints ??
            <Uri>[
              Uri.parse('https://seerking.com/downloads/gongcheng-suipai/latest.json'),
              Uri.parse('https://api.open-meteo.com/v1/forecast'),
            ],
        _localClock = localClock ?? DateTime.now;

  final http.Client _httpClient;
  final List<Uri> _endpoints;
  final DateTime Function() _localClock;

  DateTime? _syncedUtcBase;
  Stopwatch? _monotonicWatch;
  bool _syncing = false;

  bool get isSynced => _syncedUtcBase != null && _monotonicWatch != null;

  /// 手动注入校时基点（用于单元测试或自定义校时源）。
  void seedVerifiedUtc(DateTime serverUtc, {Stopwatch? watch}) {
    _syncedUtcBase = serverUtc.toUtc();
    _monotonicWatch = watch ?? (Stopwatch()..start());
  }

  /// 尝试向可信端点同步一次网络时间；成功返回 true，失败静默保持原状态。
  Future<bool> sync({
    Duration timeout = const Duration(seconds: 3),
    bool force = false,
  }) async {
    if (_syncing) return isSynced;
    if (!force &&
        isSynced &&
        _monotonicWatch!.elapsed < const Duration(minutes: 30)) {
      return true;
    }

    _syncing = true;
    try {
      for (final uri in _endpoints) {
        try {
          final rttWatch = Stopwatch()..start();
          final response = await _httpClient
              .head(
                uri,
                headers: const <String, String>{
                  'Cache-Control': 'no-cache',
                  'User-Agent': 'gongcheng-suipai-app',
                },
              )
              .timeout(timeout);
          rttWatch.stop();

          final dateHeader = response.headers['date'];
          if (dateHeader != null && dateHeader.trim().isNotEmpty) {
            final parsedUtc = HttpDate.parse(dateHeader.trim()).toUtc();
            // 补偿单程网络延迟（RTT / 2）
            final adjustedUtc = parsedUtc.add(
              Duration(milliseconds: rttWatch.elapsedMilliseconds ~/ 2),
            );
            _syncedUtcBase = adjustedUtc;
            _monotonicWatch = Stopwatch()..start();
            return true;
          }
        } catch (_) {
          // 尝试下一个备用端点
        }
      }
      return isSynced;
    } finally {
      _syncing = false;
    }
  }

  /// 返回当前时间快照：已校时则按单调时钟推算真实本地时间，否则回退本机时间。
  TrustedTimeSnapshot now() {
    final base = _syncedUtcBase;
    final watch = _monotonicWatch;
    if (base != null && watch != null) {
      return TrustedTimeSnapshot(
        time: base.add(watch.elapsed).toLocal(),
        isNetworkVerified: true,
      );
    }
    return TrustedTimeSnapshot(
      time: _localClock(),
      isNetworkVerified: false,
    );
  }
}

final trustedTimeServiceProvider = Provider<TrustedTimeService>((ref) {
  return TrustedTimeService();
});
