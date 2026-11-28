import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// 免 API Key 的轻量化天气查询服务（基于 Open-Meteo，断网或超时安全返回 null，绝不阻塞离线使用）。
class WeatherService {
  WeatherService({http.Client? httpClient})
      : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  /// 根据经纬度查询当前天气，返回如 `晴 18℃` 的简洁中文文本。
  Future<String?> fetchWeatherText({
    required double lat,
    required double lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', <String, String>{
      'latitude': lat.toStringAsFixed(4),
      'longitude': lng.toStringAsFixed(4),
      'current_weather': 'true',
      'timezone': 'auto',
    });

    try {
      final response = await _httpClient.get(uri).timeout(timeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return null;
      final current = decoded['current_weather'];
      if (current is! Map) return null;

      final temp = (current['temperature'] as num?)?.round();
      final code = (current['weathercode'] as num?)?.toInt();
      final desc = _describeWmoCode(code);
      if (temp != null) {
        return '$desc $temp℃';
      }
      return desc;
    } catch (_) {
      return null;
    }
  }

  static String _describeWmoCode(int? code) {
    if (code == null) return '晴';
    if (code == 0) return '晴';
    if (code <= 2) return '多云';
    if (code == 3) return '阴';
    if (code == 45 || code == 48) return '雾';
    if (code == 56 || code == 57 || code == 66 || code == 67) return '冻雨';
    if (code >= 51 && code <= 65) return '雨';
    if (code >= 71 && code <= 77) return '雪';
    if (code >= 80 && code <= 82) return '阵雨';
    if (code == 85 || code == 86) return '阵雪';
    if (code >= 95) return '雷阵雨';
    return '多云';
  }
}

final weatherServiceProvider = Provider<WeatherService>((ref) {
  return WeatherService();
});
