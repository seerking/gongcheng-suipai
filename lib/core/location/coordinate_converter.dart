import 'dart:math' as math;

/// 经纬度坐标点。
class GeoPoint {
  const GeoPoint({
    required this.latitude,
    required this.longitude,
  });

  final double latitude;
  final double longitude;
}

/// 国内坐标系合规转换工具（WGS-84 与 GCJ-02 火星坐标系互转，遵守红线 5）。
///
/// - 数据库统一存储 GPS 原始 WGS-84 经纬度。
/// - 调用国内逆地理编码服务（高德 / 腾讯）前，必须先通过 `wgs84ToGcj02` 转换。
class CoordinateConverter {
  CoordinateConverter._();

  static const double _pi = math.pi;
  static const double _a = 6378245.0; // Krasovsky 1940 长半轴
  static const double _ee = 0.00669342162296594323; // 扁率

  /// 判断坐标是否在中国大陆及周边偏移范围之外。
  static bool isOutOfChina(double lat, double lng) {
    return lng < 72.004 || lng > 137.8347 || lat < 0.8293 || lat > 55.8271;
  }

  /// WGS-84（GPS 原始坐标）转 GCJ-02（火星坐标系）。
  static GeoPoint wgs84ToGcj02(double wgsLat, double wgsLng) {
    if (isOutOfChina(wgsLat, wgsLng)) {
      return GeoPoint(latitude: wgsLat, longitude: wgsLng);
    }
    final d = _delta(wgsLat, wgsLng);
    return GeoPoint(
      latitude: wgsLat + d.latitude,
      longitude: wgsLng + d.longitude,
    );
  }

  /// GCJ-02（火星坐标系）近似逆转为 WGS-84。
  static GeoPoint gcj02ToWgs84(double gcjLat, double gcjLng) {
    if (isOutOfChina(gcjLat, gcjLng)) {
      return GeoPoint(latitude: gcjLat, longitude: gcjLng);
    }
    final d = _delta(gcjLat, gcjLng);
    return GeoPoint(
      latitude: gcjLat - d.latitude,
      longitude: gcjLng - d.longitude,
    );
  }

  static GeoPoint _delta(double lat, double lng) {
    var dLat = _transformLat(lng - 105.0, lat - 35.0);
    var dLng = _transformLng(lng - 105.0, lat - 35.0);
    final radLat = lat / 180.0 * _pi;
    var magic = math.sin(radLat);
    magic = 1 - _ee * magic * magic;
    final sqrtMagic = math.sqrt(magic);
    dLat = (dLat * 180.0) / ((_a * (1 - _ee)) / (magic * sqrtMagic) * _pi);
    dLng = (dLng * 180.0) / (_a / sqrtMagic * math.cos(radLat) * _pi);
    return GeoPoint(latitude: dLat, longitude: dLng);
  }

  static double _transformLat(double x, double y) {
    var ret = -100.0 +
        2.0 * x +
        3.0 * y +
        0.2 * y * y +
        0.1 * x * y +
        0.2 * math.sqrt(x.abs());
    ret += (20.0 * math.sin(6.0 * x * _pi) + 20.0 * math.sin(2.0 * x * _pi)) *
        2.0 /
        3.0;
    ret += (20.0 * math.sin(y * _pi) + 40.0 * math.sin(y / 3.0 * _pi)) *
        2.0 /
        3.0;
    ret += (160.0 * math.sin(y / 12.0 * _pi) +
            320.0 * math.sin(y * _pi / 30.0)) *
        2.0 /
        3.0;
    return ret;
  }

  static double _transformLng(double x, double y) {
    var ret = 300.0 +
        x +
        2.0 * y +
        0.1 * x * x +
        0.1 * x * y +
        0.1 * math.sqrt(x.abs());
    ret += (20.0 * math.sin(6.0 * x * _pi) + 20.0 * math.sin(2.0 * x * _pi)) *
        2.0 /
        3.0;
    ret += (20.0 * math.sin(x * _pi) + 40.0 * math.sin(x / 3.0 * _pi)) *
        2.0 /
        3.0;
    ret += (150.0 * math.sin(x / 12.0 * _pi) +
            300.0 * math.sin(x / 30.0 * _pi)) *
        2.0 /
        3.0;
    return ret;
  }
}
