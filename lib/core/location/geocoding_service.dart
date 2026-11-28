import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 定位地址精简档位。
enum AddressDetailLevel {
  /// 极简：仅市 + 区县（如「南京市江宁区」「北京市朝阳区」）。
  minimal,

  /// 标准（默认）：市 + 区县 + 路名/乡镇（如「南京市江宁区天印大道」）。
  standard,

  /// 详细：保留完整地址（含街道、门牌与周边地标，仅清理「中国」与邮编等冗余前缀）。
  detailed;

  static AddressDetailLevel fromString(String? value) {
    for (final level in AddressDetailLevel.values) {
      if (level.name == value) {
        return level;
      }
    }
    return AddressDetailLevel.standard;
  }

  String get label => switch (this) {
        AddressDetailLevel.minimal => '极简',
        AddressDetailLevel.standard => '标准',
        AddressDetailLevel.detailed => '详细',
      };

  String get description => switch (this) {
        AddressDetailLevel.minimal => '仅显示市/区县（如：南京市江宁区）',
        AddressDetailLevel.standard => '显示市/区县 + 路名，单行清爽（如：南京市江宁区天印大道）',
        AddressDetailLevel.detailed => '显示完整地址（含街道、门牌与附近地标）',
      };
}

/// 逆地理编码返回的结构化地址（兼容 Android 原生 `Address` 与纯文本回退）。
class GeocodedAddress {
  const GeocodedAddress({
    this.adminArea,
    this.locality,
    this.subLocality,
    this.thoroughfare,
    this.subThoroughfare,
    this.featureName,
    this.addressLine,
  });

  factory GeocodedAddress.fromMap(Map<Object?, Object?> map) {
    String? clean(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    return GeocodedAddress(
      adminArea: clean(map['adminArea']),
      locality: clean(map['locality']),
      subLocality: clean(map['subLocality']),
      thoroughfare: clean(map['thoroughfare']),
      subThoroughfare: clean(map['subThoroughfare']),
      featureName: clean(map['featureName']),
      addressLine: clean(map['addressLine']),
    );
  }

  final String? adminArea;
  final String? locality;
  final String? subLocality;
  final String? thoroughfare;
  final String? subThoroughfare;
  final String? featureName;
  final String? addressLine;

  bool get hasStructuredFields =>
      (adminArea?.isNotEmpty ?? false) ||
      (locality?.isNotEmpty ?? false) ||
      (subLocality?.isNotEmpty ?? false) ||
      (thoroughfare?.isNotEmpty ?? false);

  bool get isEmpty =>
      !hasStructuredFields &&
      (subThoroughfare?.isEmpty ?? true) &&
      (featureName?.isEmpty ?? true) &&
      (addressLine?.isEmpty ?? true);
}

/// 工程水印定位地址精简格式化器（纯 Dart，支持离线实时切换档位）。
class AddressFormatter {
  AddressFormatter._();

  static final RegExp _leadingCountryRegex =
      RegExp(r'^(?:中华人民共和国|中国)[,，\s]*');
  static final RegExp _postalCodeRegex = RegExp(r'[,，\s]*\b\d{6}\b[,，\s]*');
  static final RegExp _dupMunicipalityRegex =
      RegExp(r'^(北京市|上海市|天津市|重庆市)\1');
  static final RegExp _parenNoiseRegex = RegExp(r'[（(][^）)]*[）)]');
  static final RegExp _poiTailRegex = RegExp(
    r'(?:靠近|附近|周边|约\s*\d+\s*米|东北方向|西北方向|东南方向|西南方向|正东方向|正西方向|正南方向|正北方向).*$',
  );
  static final RegExp _adminRegex = RegExp(
    r'^([^省市区县]{2,8}?(?:省|自治区|特别行政区))?'
    r'([^省市区县]{2,10}?(?:市|地区|自治州|盟))?'
    r'([^省市区县]{1,8}?(?:区|县|旗|市))?'
    r'(.*)$',
  );
  static final RegExp _leadingSubdistrictRegex =
      RegExp(r'^[^省市区县]{1,10}?(?:街道办事处|街道)(?=.+)');
  static final RegExp _roadRegex = RegExp(
    r'^(.{1,12}?(?:大道|大街|公路|高速|国道|省道|县道|乡道|路|巷|道|街(?!道)))',
  );
  static final RegExp _villageRegex = RegExp(r'^(.{1,10}?村)');
  static final RegExp _townRegex = RegExp(r'^(.{1,10}?(?:街道办事处|街道|镇|乡))');
  static final RegExp _doorNumberTailRegex = RegExp(r'(?:附?\d+[号栋座层室].*)$');
  static final RegExp _pureDigitOrCoordRegex = RegExp(r'^[\d.\-,，°\sNSEW]+$');

  /// 按指定精简档位格式化结构化地址。
  static String format(
    GeocodedAddress addr,
    AddressDetailLevel level,
  ) {
    if (addr.isEmpty) return '';

    final rawLine = (addr.addressLine ?? '').trim();
    if (!addr.hasStructuredFields) {
      return formatRawAddress(rawLine, level);
    }

    final admin = (addr.adminArea ?? '').trim();
    final locality = (addr.locality ?? '').trim();
    final subLocality = (addr.subLocality ?? '').trim();
    final thoroughfare = (addr.thoroughfare ?? '').trim();
    final subThoroughfare = (addr.subThoroughfare ?? '').trim();
    final featureName = (addr.featureName ?? '').trim();

    if (level == AddressDetailLevel.detailed) {
      if (rawLine.isNotEmpty) {
        return _cleanBase(rawLine);
      }
      return _joinDeduped(<String>[
        admin,
        locality,
        subLocality,
        thoroughfare,
        subThoroughfare,
        featureName,
      ]);
    }

    // 优先使用「市 + 区县」；直辖市或缺失市级时回退省级
    final city = locality.isNotEmpty ? locality : admin;
    final minimalParts = <String>[
      if (city.isNotEmpty) city,
      if (subLocality.isNotEmpty && subLocality != city) subLocality,
    ];
    if (minimalParts.isEmpty && admin.isNotEmpty) {
      minimalParts.add(admin);
    }
    final minimalText = _joinDeduped(minimalParts);

    if (level == AddressDetailLevel.minimal) {
      return minimalText.isNotEmpty
          ? minimalText
          : formatRawAddress(rawLine, AddressDetailLevel.minimal);
    }

    // 标准档：市 + 区县 + 路名（缺失路名时从完整地址或地标中提取精简路段/乡镇）
    var road = _cleanRoadSegment(
      thoroughfare,
      prefixesToStrip: <String>[admin, locality, subLocality],
    );
    if (road.isEmpty && rawLine.isNotEmpty) {
      final fromRaw = formatRawAddress(rawLine, AddressDetailLevel.standard);
      if (minimalText.isNotEmpty && fromRaw.startsWith(minimalText)) {
        road = fromRaw.substring(minimalText.length).trim();
      } else if (minimalText.isEmpty && fromRaw.isNotEmpty) {
        return fromRaw;
      }
    }
    if (road.isEmpty && featureName.isNotEmpty) {
      final candidate = _cleanRoadSegment(
        featureName,
        prefixesToStrip: <String>[admin, locality, subLocality],
      );
      if (candidate.isNotEmpty &&
          candidate.length <= 10 &&
          !_pureDigitOrCoordRegex.hasMatch(candidate)) {
        road = candidate;
      }
    }

    final standardText = _joinDeduped(<String>[minimalText, road]);
    return standardText.isNotEmpty
        ? standardText
        : formatRawAddress(rawLine, AddressDetailLevel.standard);
  }

  /// 对纯文本地址按指定档位做智能精简（用于旧缓存、非结构化来源或单测回退）。
  static String formatRawAddress(
    String raw,
    AddressDetailLevel level,
  ) {
    final cleaned = _cleanBase(raw);
    if (cleaned.isEmpty) return '';
    if (level == AddressDetailLevel.detailed) return cleaned;

    final withoutNoise = cleaned
        .replaceAll(_parenNoiseRegex, '')
        .replaceAll(_poiTailRegex, '')
        .trim();
    if (withoutNoise.isEmpty) return cleaned;

    final match = _adminRegex.firstMatch(withoutNoise);
    if (match == null) return withoutNoise;

    final province = (match.group(1) ?? '').trim();
    final city = (match.group(2) ?? '').trim();
    final district = (match.group(3) ?? '').trim();
    final rest = (match.group(4) ?? '').trim();

    if (province.isEmpty && city.isEmpty && district.isEmpty) {
      return withoutNoise;
    }

    final primaryCity = city.isNotEmpty ? city : province;
    final minimalParts = <String>[
      if (primaryCity.isNotEmpty) primaryCity,
      if (district.isNotEmpty && district != primaryCity) district,
    ];
    final minimalText = _joinDeduped(minimalParts);

    if (level == AddressDetailLevel.minimal) {
      return minimalText.isNotEmpty ? minimalText : withoutNoise;
    }

    // 标准档：从剩余片段中提取路名（优先）或乡镇/村
    final roadOrTown = _extractRoadOrTown(rest);
    final standardText = _joinDeduped(<String>[minimalText, roadOrTown]);
    return standardText.isNotEmpty ? standardText : withoutNoise;
  }

  static String _cleanBase(String raw) {
    var text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    text = text.replaceFirst(_leadingCountryRegex, '');
    text = text.replaceAll(_postalCodeRegex, '');
    text = text.replaceFirstMapped(
      _dupMunicipalityRegex,
      (m) => m.group(1)!,
    );
    return text.trim();
  }

  static String _cleanRoadSegment(
    String segment, {
    required List<String> prefixesToStrip,
  }) {
    var text = _cleanBase(segment)
        .replaceAll(_parenNoiseRegex, '')
        .replaceAll(_poiTailRegex, '')
        .trim();
    for (final p in prefixesToStrip) {
      if (p.isNotEmpty && text.startsWith(p)) {
        text = text.substring(p.length).trim();
      }
    }
    text = text.replaceFirst(_doorNumberTailRegex, '').trim();
    if (text.isEmpty || _pureDigitOrCoordRegex.hasMatch(text)) {
      return '';
    }
    return text;
  }

  static String _extractRoadOrTown(String rest) {
    var text = rest.trim();
    if (text.isEmpty) return '';

    // 若包含「XX街道+路名」，先去掉街道办前缀再取路名
    final strippedSubdistrict = text.replaceFirst(_leadingSubdistrictRegex, '');
    final roadMatch = _roadRegex.firstMatch(strippedSubdistrict);
    if (roadMatch != null) {
      return roadMatch.group(1)!.trim();
    }

    // 无路名时保留村名或乡镇/街道名
    final villageMatch = _villageRegex.firstMatch(text);
    if (villageMatch != null) {
      return villageMatch.group(1)!.trim();
    }
    final townMatch = _townRegex.firstMatch(text);
    if (townMatch != null) {
      return townMatch.group(1)!.trim();
    }

    text = text.replaceFirst(_doorNumberTailRegex, '').trim();
    if (text.length <= 8 && !_pureDigitOrCoordRegex.hasMatch(text)) {
      return text;
    }
    return '';
  }

  static String _joinDeduped(List<String> parts) {
    final buf = StringBuffer();
    for (final raw in parts) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      final current = buf.toString();
      if (current.endsWith(part) || current.contains(part)) continue;
      buf.write(part);
    }
    return buf.toString();
  }
}

/// 国内逆地理编码抽象接口（严禁接入 Google Geocoding API，遵守红线 5）。
abstract class GeocodingService {
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  });

  /// 返回结构化地址（默认回退至 [reverseGeocode] 文本，保持测试与自定义实现兼容）。
  Future<GeocodedAddress?> reverseGeocodeStructured({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final text = await reverseGeocode(
      wgs84Lat: wgs84Lat,
      wgs84Lng: wgs84Lng,
      timeout: timeout,
    );
    if (text == null || text.trim().isEmpty) return null;
    return GeocodedAddress(addressLine: text.trim());
  }
}

/// Android 系统内置原生 Geocoder 实现（免 API Key，国内机型自动调用厂商位置服务）。
///
/// 注意：Android `Geocoder.getFromLocation()` 按 AOSP 契约接收 **WGS-84** 坐标，
/// 国内手机系统自带的厂商位置服务会在内部完成 WGS-84 -> GCJ-02/BD-09 纠偏；
/// 若在此处提前做 `wgs84ToGcj02` 会导致双重偏移（约 400~700 米）。
class NativeAndroidGeocodingService extends GeocodingService {
  static const MethodChannel _channel =
      MethodChannel('com.seerking.gongcheng_suipai/geocoder');

  @override
  Future<GeocodedAddress?> reverseGeocodeStructured({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    if (!Platform.isAndroid) return null;
    try {
      final raw = await _channel
          .invokeMethod<Map<Object?, Object?>>(
            'reverseGeocodeStructured',
            <String, Object?>{
              'lat': wgs84Lat,
              'lng': wgs84Lng,
            },
          )
          .timeout(timeout);
      if (raw == null) return null;
      final parsed = GeocodedAddress.fromMap(raw);
      return parsed.isEmpty ? null : parsed;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> reverseGeocode({
    required double wgs84Lat,
    required double wgs84Lng,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final structured = await reverseGeocodeStructured(
      wgs84Lat: wgs84Lat,
      wgs84Lng: wgs84Lng,
      timeout: timeout,
    );
    if (structured != null) {
      final formatted =
          AddressFormatter.format(structured, AddressDetailLevel.standard);
      if (formatted.isNotEmpty) return formatted;
    }
    if (!Platform.isAndroid) return null;
    try {
      final addr = await _channel
          .invokeMethod<String>(
            'reverseGeocodeNative',
            <String, Object?>{
              'lat': wgs84Lat,
              'lng': wgs84Lng,
            },
          )
          .timeout(timeout);
      if (addr != null && addr.trim().isNotEmpty) {
        return AddressFormatter.formatRawAddress(
          addr.trim(),
          AddressDetailLevel.standard,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }
}

final geocodingServiceProvider = Provider<GeocodingService>((ref) {
  return NativeAndroidGeocodingService();
});
