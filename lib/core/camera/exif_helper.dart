import 'dart:typed_data';

import 'package:exif/exif.dart';

/// 解析后的 EXIF 基础元数据（方向、拍摄时间、WGS-84 经纬度）。
class ExifMetadata {
  const ExifMetadata({
    required this.orientation,
    required this.quarterTurns,
    this.shootTime,
    this.wgs84Lat,
    this.wgs84Lng,
  });

  /// EXIF Orientation 原始值（1~8，默认 1 表示正向）。
  final int orientation;

  /// 若需要手动矫正方向时的顺时针 90° 旋转次数（0 / 1 / 2 / 3）。
  final int quarterTurns;

  final DateTime? shootTime;
  final double? wgs84Lat;
  final double? wgs84Lng;
}

/// EXIF 方向矫正与拍摄时间 / GPS 解析工具。
class ExifHelper {
  ExifHelper._();

  /// 从图片字节中解析 EXIF 方向、拍摄时间与 GPS 坐标（安全容错，无 EXIF 不抛异常）。
  static Future<ExifMetadata> parseFromBytes(Uint8List bytes) async {
    final Map<String, IfdTag> tags;
    try {
      tags = await readExifFromBytes(bytes);
    } catch (_) {
      return const ExifMetadata(orientation: 1, quarterTurns: 0);
    }
    if (tags.isEmpty) {
      return const ExifMetadata(orientation: 1, quarterTurns: 0);
    }

    var orientation = 1;
    var quarterTurns = 0;
    try {
      orientation = _parseOrientation(tags['Image Orientation']);
      quarterTurns = quarterTurnsForOrientation(orientation);
    } catch (_) {
      orientation = 1;
      quarterTurns = 0;
    }

    DateTime? shootTime;
    try {
      shootTime = _parseExifDateTime(
        tags['EXIF DateTimeOriginal']?.printable ??
            tags['Image DateTime']?.printable,
      );
    } catch (_) {
      shootTime = null;
    }

    double? lat;
    double? lng;
    try {
      final parsedLat = _parseGpsCoord(
        tags['GPS GPSLatitude'],
        tags['GPS GPSLatitudeRef']?.printable,
      );
      final parsedLng = _parseGpsCoord(
        tags['GPS GPSLongitude'],
        tags['GPS GPSLongitudeRef']?.printable,
      );
      if (parsedLat != null &&
          parsedLng != null &&
          parsedLat.isFinite &&
          parsedLng.isFinite &&
          parsedLat >= -90.0 &&
          parsedLat <= 90.0 &&
          parsedLng >= -180.0 &&
          parsedLng <= 180.0) {
        lat = parsedLat;
        lng = parsedLng;
      }
    } catch (_) {
      lat = null;
      lng = null;
    }

    return ExifMetadata(
      orientation: orientation,
      quarterTurns: quarterTurns,
      shootTime: shootTime,
      wgs84Lat: lat,
      wgs84Lng: lng,
    );
  }

  /// 将 EXIF Orientation（1~8）映射为顺时针 90° 旋转次数。
  static int quarterTurnsForOrientation(int orientation) {
    switch (orientation) {
      case 3:
      case 4:
        return 2;
      case 5:
      case 6:
        return 1;
      case 7:
      case 8:
        return 3;
      default:
        return 0;
    }
  }

  static int _parseOrientation(IfdTag? tag) {
    if (tag == null) return 1;
    final values = tag.values.toList();
    if (values.isNotEmpty) {
      final first = values.first;
      if (first is int) return first;
      if (first is num) return first.toInt();
    }
    final text = tag.printable.toLowerCase();
    if (text.contains('90 cw')) return 6;
    if (text.contains('180')) return 3;
    if (text.contains('90 ccw') || text.contains('270')) return 8;
    return 1;
  }

  static DateTime? _parseExifDateTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    // 标准 EXIF 时间格式：YYYY:MM:DD HH:MM:SS
    final match = RegExp(
      r'^(\d{4}):(\d{2}):(\d{2})\s+(\d{2}):(\d{2}):(\d{2})$',
    ).firstMatch(raw.trim());
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.parse(match.group(6)!);

    if (year < 1970 ||
        year > 2100 ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31 ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59 ||
        second < 0 ||
        second > 59) {
      return null;
    }

    final dt = DateTime(year, month, day, hour, minute, second);
    if (dt.year != year || dt.month != month || dt.day != day) {
      return null;
    }
    return dt;
  }

  static double? _parseGpsCoord(IfdTag? coordTag, String? ref) {
    if (coordTag == null) return null;
    final values = coordTag.values.toList();
    if (values.length < 3) return null;

    double toDouble(Object v) {
      if (v is Ratio) {
        return v.denominator == 0 ? 0.0 : v.numerator / v.denominator;
      }
      if (v is num) return v.toDouble();
      return 0.0;
    }

    final deg = toDouble(values[0]);
    final min = toDouble(values[1]);
    final sec = toDouble(values[2]);
    // 分/秒必须在合法区间内，否则会拼出“看似合法”的错误坐标。
    if (!deg.isFinite || !min.isFinite || !sec.isFinite) return null;
    if (min < 0 || min >= 60 || sec < 0 || sec >= 60) return null;
    var result = deg + (min / 60.0) + (sec / 3600.0);

    final normalizedRef = (ref ?? '').trim().toUpperCase();
    if (normalizedRef == 'S' || normalizedRef == 'W') {
      result = -result;
    }
    return result;
  }
}
