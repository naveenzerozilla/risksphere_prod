import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import '../../service/shared_preference_service.dart';
import '../../utils/api_constants.dart';
import 'climate_models.dart';

class ClimateFetchResult<T> {
  final T? data;
  final String? errorReason;

  const ClimateFetchResult({this.data, this.errorReason});
}

class RegionTapReading {
  final double cellLat;
  final double cellLon;
  final int days;
  final double? forecast;
  final double? returnPeriod;
  final bool isLand;
  final bool isSoilDry;

  const RegionTapReading({
    required this.cellLat,
    required this.cellLon,
    required this.days,
    required this.forecast,
    required this.returnPeriod,
    required this.isLand,
    required this.isSoilDry,
  });
}

class ClimateService {
  static final Map<String, ClimateMeta> _metaCache = {};
  static final Map<String, RegionGrid> _regionCache = {};

  static const Map<String, List<String>> variableGroups = {
    'Rain': ['precip'],
    'Heat': ['tmax', 'heat_index'],
    'Cold': ['tmin', 'wind_chill', 'freeze', 'hard_freeze'],
    'Wind': ['wind'],
    'Soil moisture': ['sm5', 'sm25', 'sm70', 'sm150'],
  };

  static const Map<String, String> fallbackLabels = {
    'precip': 'Rainfall',
    'tmax': 'Daily high',
    'heat_index': 'Heat index',
    'tmin': 'Daily low',
    'wind_chill': 'Wind chill',
    'freeze': 'Freezing days',
    'hard_freeze': 'Hard-freeze days',
    'wind': 'Max wind',
    'sm5': '0–10 cm',
    'sm25': '10–40 cm',
    'sm70': '40–100 cm',
    'sm150': '100–200 cm',
  };

  static const Map<String, String> fallbackWhats = {
    'precip': 'Total rainfall',
    'tmax': 'Average daily high',
    'heat_index': 'Average daily max heat index',
    'tmin': 'Average daily low',
    'wind_chill': 'Average daily min wind chill',
    'freeze': 'Share of days at or below 32 °F',
    'hard_freeze': 'Share of days with a hard freeze',
    'wind': 'Average daily max wind',
    'sm5': 'Soil 0–10 cm',
    'sm25': 'Soil 10–40 cm',
    'sm70': 'Soil 40–100 cm',
    'sm150': 'Soil 100–200 cm',
  };

  static const List<Color> wetBandColours = [
    Color(0xFFFED976),
    Color(0xFFFC4E2A),
    Color(0xFF800026),
  ];

  static const List<Color> dryBandColours = [
    Color(0xFFFEC44F),
    Color(0xFFEC7014),
    Color(0xFF662506),
  ];

  static const List<Color> coldBandColours = [
    Color(0xFFC6DBEF),
    Color(0xFF4292C6),
    Color(0xFF08306B),
  ];

  static const Color noEstimateColor = Color(0xFF9E9E9E);

  static bool isSoilVariable(String variable, [ClimateMeta? meta]) {
    if (meta?.variables[variable]?.soil == true) return true;
    return const {'sm5', 'sm25', 'sm70', 'sm150'}.contains(variable);
  }

  static String layerName({
    required String variable,
    required int days,
    required String measure, // 'how_unusual' or 'forecast'
    required String soilSide, // 'wet' or 'dry'
    ClimateMeta? meta,
  }) {
    if (measure == 'forecast') {
      return '${variable}_${days}day_forecast';
    }
    if (isSoilVariable(variable, meta) && soilSide == 'dry') {
      return '${variable}_${days}day_estimated_years_lower';
    }
    return '${variable}_${days}day_estimated_years';
  }

  static int? bandIndex(double? rp) {
    if (rp == null || rp.isNaN || rp < 10.0 || rp > 100.0) return null;
    if (rp >= 50.0) return 2;
    if (rp >= 25.0) return 1;
    return 0;
  }

  static String? levelOf(double? rp) {
    if (rp == null || rp.isNaN || rp < 10.0) return null;
    if (rp >= 50.0) return 'high';
    if (rp >= 25.0) return 'moderate';
    return 'low';
  }

  static Color levelColor(String? level) {
    switch (level?.toLowerCase()) {
      case 'high':
        return const Color(0xFFC92A2A);
      case 'moderate':
        return const Color(0xFFE8590C);
      case 'low':
        return const Color(0xFFE0A800);
      default:
        return noEstimateColor;
    }
  }

  static List<Color> bandColoursFor({
    MetaLayer? metaLayer,
    String tail = 'wet',
    String soilSide = 'wet',
    bool isSoil = false,
  }) {
    if (metaLayer != null && metaLayer.bandColours.length >= 3) {
      return metaLayer.bandColours;
    }
    if ((isSoil && soilSide == 'dry') || tail == 'dry') {
      return dryBandColours;
    }
    if (tail == 'cold') {
      return coldBandColours;
    }
    return wetBandColours;
  }

  static Color pillTextColor({
    required String side,
    required int? bandIdx,
  }) {
    if (bandIdx == 0 && (side == 'wet' || side == 'dry')) {
      return const Color(0xFF2B1D00);
    }
    return Colors.white;
  }

  static String variablePickerLabel(String varKey, ClimateMeta? meta) {
    final mv = meta?.variables[varKey];
    final isSoil = isSoilVariable(varKey, meta);
    if (isSoil) {
      final lbl = mv?.label.trim().isNotEmpty == true
          ? mv!.label.trim()
          : (fallbackLabels[varKey] ?? varKey);
      return lbl.startsWith('Soil') ? lbl : 'Soil $lbl';
    }
    if (mv?.what.trim().isNotEmpty == true) return mv!.what.trim();
    return fallbackWhats[varKey] ?? varKey;
  }

  static String formatValue(double? val, String units) {
    if (val == null || val.isNaN || !val.isFinite) return '—';
    if (units == 'mm') {
      return val < 10.0
          ? '${val.toStringAsFixed(1)} mm'
          : '${val.round()} mm';
    }
    if (units == '°F') return '${val.round()} °F';
    if (units == 'mph') return '${val.round()} mph';
    if (units == 'share of days') return '${(val * 100).round()}% of days';
    return units.isNotEmpty
        ? '${val.toStringAsFixed(2)} $units'
        : val.toStringAsFixed(2);
  }

  static String formatYears(double? val) {
    if (val == null || val.isNaN || !val.isFinite || val < 10.0) return '—';
    return '${val.round()} yr';
  }

  static String signalText(TopSignal? signal, ClimateMeta? meta) {
    if (signal == null) return '—';
    final mv = meta?.variables[signal.variable];
    String name = mv?.label.trim().isNotEmpty == true
        ? mv!.label.trim()
        : (fallbackLabels[signal.variable] ?? signal.variable);
    if (isSoilVariable(signal.variable, meta) && !name.startsWith('Soil')) {
      name = 'Soil $name';
    }
    final dryStr = signal.tail == 'dry' ? ' (dry)' : '';
    final daysStr = '${signal.days} day${signal.days > 1 ? 's' : ''}';
    final yearsStr = formatYears(signal.effectiveReturnPeriod);
    return '$name$dryStr · $daysStr · $yearsStr';
  }

  static String signalFirstTwoParts(TopSignal? signal, ClimateMeta? meta) {
    if (signal == null) return '';
    final full = signalText(signal, meta);
    final parts = full.split(' · ');
    if (parts.length >= 2) return '${parts[0]} · ${parts[1]}';
    return full;
  }

  /// Formats `run_dtg` (UTC, no Z) as "GFS run 19 Nov 2026, 00 UTC" (Section 6.3).
  static String runLabel(String? runDtg) {
    if (runDtg == null || runDtg.trim().isEmpty) return 'GFS run —';
    try {
      final raw = runDtg.trim();
      final dt = DateTime.parse(raw.endsWith('Z') ? raw : '${raw}Z').toUtc();
      return 'GFS run ${DateFormat('d MMM yyyy, HH').format(dt)} UTC';
    } catch (_) {
      return 'GFS run $runDtg';
    }
  }

  static Future<String?> _getIdToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return await user.getIdToken();
  }

  static Future<String> _getSovId() async {
    final sov = await SharedPreferenceService.getDefaultMonitoringSov();
    if (sov != null && sov.trim().isNotEmpty) return sov.trim();
    return '';
  }

  static Future<List<ClimateEvent>> fetchClimateEvents(
      [String? customSovId]) async {
    final sovId = (customSovId != null && customSovId.isNotEmpty)
        ? customSovId
        : await _getSovId();
    if (sovId.isEmpty) return [];

    final idToken = await _getIdToken();
    final url =
        '${AppConstant.baseURL}/vendor_management/event_based_on_monitoring_sov/$sovId?page=1&pageSize=50&event_type=Climate';

    final response = await http.get(
      Uri.parse(url),
      headers: {
        if (idToken != null) 'Authorization': 'Bearer $idToken',
        'Accept': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final events = <ClimateEvent>[];
      if (decoded['events'] is List) {
        for (final item in decoded['events']) {
          if (item is Map && item['is_soft_deleted'] != true) {
            events.add(ClimateEvent.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      return events;
    }
    return [];
  }

  static Future<ClimateEvent?> fetchSingleEvent(String eventId) async {
    if (eventId.trim().isEmpty) return null;
    final idToken = await _getIdToken();
    final url =
        '${AppConstant.baseURL}/vendor_management/single_event/${eventId.trim()}';

    final response = await http.get(
      Uri.parse(url),
      headers: {
        if (idToken != null) 'Authorization': 'Bearer $idToken',
        'Accept': 'application/json',
      },
    );

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final raw = decoded['event'];
      if (raw is Map && raw['is_soft_deleted'] != true) {
        final evt = ClimateEvent.fromJson(Map<String, dynamic>.from(raw));
        if (evt.hazardName == 'Climate') return evt;
      }
    }
    return null;
  }

  static Future<ClimateImpacts> fetchClimateImpacts(String eventId,
      [String? customSovId]) async {
    final sovId = (customSovId != null && customSovId.isNotEmpty)
        ? customSovId
        : await _getSovId();
    final idToken = await _getIdToken();
    final url =
        '${AppConstant.baseURL}/vendor_management/climate_impacts/$eventId?sov_id=$sovId';

    try {
      final response = await http.get(
        Uri.parse(url),
        headers: {
          if (idToken != null) 'Authorization': 'Bearer $idToken',
          'Accept': 'application/json',
        },
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return ClimateImpacts.fromJson(decoded);
        }
      }
    } catch (e) {
      debugPrint('Error fetchClimateImpacts: $e');
    }
    return ClimateImpacts(
      impactedLocCount: 0,
      locCount: 0,
      locations: const [],
      failed: true,
    );
  }

  /// Plain GET without auth header, cached by URL (Section 4).
  static Future<ClimateFetchResult<ClimateMeta>> fetchMetaJson(
      String url) async {
    if (url.isEmpty) {
      return const ClimateFetchResult(errorReason: 'missing URL');
    }
    final cached = _metaCache[url];
    if (cached != null) return ClimateFetchResult(data: cached);

    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final meta = ClimateMeta.fromJson(jsonDecode(response.body));
        _metaCache[url] = meta;
        return ClimateFetchResult(data: meta);
      }
      return ClimateFetchResult(errorReason: 'HTTP ${response.statusCode}');
    } catch (e) {
      return ClimateFetchResult(errorReason: '$e');
    }
  }

  static Future<ClimateFetchResult<RegionGrid>> fetchRegionJson(
      String url) async {
    if (url.isEmpty) {
      return const ClimateFetchResult(errorReason: 'missing URL');
    }
    final cached = _regionCache[url];
    if (cached != null) return ClimateFetchResult(data: cached);

    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final grid = RegionGrid.fromJson(jsonDecode(response.body));
        _regionCache[url] = grid;
        return ClimateFetchResult(data: grid);
      }
      return ClimateFetchResult(errorReason: 'HTTP ${response.statusCode}');
    } catch (e) {
      return ClimateFetchResult(errorReason: '$e');
    }
  }

  /// Reads square values at [tapLat], [tapLng] inside [grid] (Section 8).
  static RegionTapReading? regionValueAt({
    required RegionGrid grid,
    required double tapLat,
    required double tapLng,
    required String variable,
    required int days,
    required String soilSide,
    required bool isSoil,
  }) {
    final bounds = grid.bounds;
    if (tapLat > bounds.north ||
        tapLat < bounds.south ||
        tapLng < bounds.west ||
        tapLng > bounds.east) {
      return null;
    }
    if (grid.lat.isEmpty || grid.lon.isEmpty) return null;

    final double latStep = grid.lat.length > 1
        ? (grid.lat[1] - grid.lat[0]).abs()
        : 0.25;
    final double lonStep = grid.lon.length > 1
        ? (grid.lon[1] - grid.lon[0]).abs()
        : 0.25;

    final row = ((grid.lat.first - tapLat).abs() / latStep)
        .round()
        .clamp(0, grid.rows - 1);
    final col = ((tapLng - grid.lon.first).abs() / lonStep)
        .round()
        .clamp(0, grid.cols - 1);
    final idx = row * grid.cols + col;
    final bool isLand = idx < grid.land.length ? grid.land[idx] == 1 : true;
    final bool isSoilDry = isSoil && soilSide == 'dry';

    double? fVal;
    double? rVal;
    final varData = grid.v[variable];
    if (varData is Map) {
      final daysData = varData[days.toString()] ?? varData[days];
      if (daysData is Map) {
        final fList = daysData['f'] as List?;
        final rList = isSoilDry
            ? (daysData['rd'] as List?)
            : (daysData['r'] as List?);
        if (fList != null && idx < fList.length && fList[idx] is num) {
          fVal = (fList[idx] as num).toDouble();
        }
        if (rList != null && idx < rList.length && rList[idx] is num) {
          rVal = (rList[idx] as num).toDouble();
        }
      }
    }

    return RegionTapReading(
      cellLat: grid.lat[row],
      cellLon: grid.lon[col],
      days: days,
      forecast: fVal,
      returnPeriod: rVal,
      isLand: isLand,
      isSoilDry: isSoilDry,
    );
  }

  static double mercY(double lat) {
    final clamped = lat.clamp(-85.0511, 85.0511);
    return math.log(math.tan(math.pi / 4.0 + clamped * math.pi / 360.0));
  }

  /// Builds a Web-Mercator-aligned PNG bitmap for GroundOverlay.fromBounds (Section 7.4).
  static Uint8List? buildRegionOverlayPng({
    required RegionGrid grid,
    required String variable,
    required int days,
    required String measure, // 'how_unusual' or 'forecast'
    required String soilSide, // 'wet' or 'dry'
    required MetaVariable? metaVar,
    required MetaLayer? metaLayer,
    required String levelFilter, // 'All', '50+', '25–50', '10–25'
  }) {
    if (grid.rows <= 0 ||
        grid.cols <= 0 ||
        grid.lat.length < grid.rows ||
        grid.lon.length < grid.cols) {
      return null;
    }

    final int width = grid.cols * 8;
    final double scale = width / (grid.cols * 0.25 * math.pi / 180.0);
    final double top = mercY(grid.bounds.north);
    final int height =
        math.max(1, ((top - mercY(grid.bounds.south)) * scale).round());

    final image = img.Image(width: width, height: height, numChannels: 4);

    final varData = grid.v[variable];
    if (varData is! Map) {
      return Uint8List.fromList(img.encodePng(image));
    }
    final daysData = varData[days.toString()] ?? varData[days];
    if (daysData is! Map) {
      return Uint8List.fromList(img.encodePng(image));
    }

    final fList = daysData['f'] as List?;
    final rList = daysData['r'] as List?;
    final rdList = daysData['rd'] as List?;

    final bool isForecast = measure == 'forecast';
    final bool isSoil = isSoilVariable(variable);
    final String tail = metaVar?.tail ?? 'wet';
    final bandCols = bandColoursFor(
      metaLayer: metaLayer,
      tail: tail,
      soilSide: soilSide,
      isSoil: isSoil,
    );

    final double lo = metaLayer?.colourRange?.lo ?? metaVar?.lo ?? 0.0;
    final double hi =
        metaLayer?.colourRange?.hi ?? metaVar?.getHiForDays(days) ?? 100.0;
    final double? floor =
        metaLayer?.colourRange?.floor ?? metaVar?.getFloorForDays(days);
    final ramp =
        metaVar?.ramp ?? const [Colors.yellow, Colors.orange, Colors.red];

    final List? activeRpList = (isSoil && soilSide == 'dry') ? rdList : rList;

    for (int r = 0; r < grid.rows; r++) {
      final double halfStep = grid.lat.length > 1
          ? (grid.lat[1] - grid.lat[0]).abs() / 2.0
          : 0.125;
      final double latN = grid.lat[r] + halfStep;
      final double latS = grid.lat[r] - halfStep;
      int y0 = ((top - mercY(latN)) * scale).round().clamp(0, height);
      int y1 = ((top - mercY(latS)) * scale).round().clamp(0, height);
      if (y0 > y1) {
        final tmp = y0;
        y0 = y1;
        y1 = tmp;
      }
      if (y1 == y0) y1 = math.min(height, y0 + 1);

      for (int c = 0; c < grid.cols; c++) {
        final idx = r * grid.cols + c;
        if (idx < grid.land.length && grid.land[idx] == 0) continue;

        Color? col;
        if (isForecast) {
          final rawF = (fList != null && idx < fList.length) ? fList[idx] : null;
          if (rawF is num) {
            final val = rawF.toDouble();
            if (!val.isNaN && (floor == null || val >= floor)) {
              col = interpolateRamp(val, lo, hi, ramp);
            }
          }
        } else {
          final rawR = (activeRpList != null && idx < activeRpList.length)
              ? activeRpList[idx]
              : null;
          if (rawR is num) {
            final band = bandIndex(rawR.toDouble());
            if (band != null && band < bandCols.length) {
              bool allow = true;
              if (levelFilter == '50+' && band != 2) allow = false;
              if (levelFilter == '25–50' && band != 1) allow = false;
              if (levelFilter == '10–25' && band != 0) allow = false;
              if (allow) col = bandCols[band];
            }
          }
        }

        if (col == null) continue;
        final int rByte = (col.r * 255).round();
        final int gByte = (col.g * 255).round();
        final int bByte = (col.b * 255).round();

        final int x0 = c * 8;
        final int x1 = math.min(width, x0 + 8);
        for (int py = y0; py < y1; py++) {
          for (int px = x0; px < x1; px++) {
            image.setPixelRgba(px, py, rByte, gByte, bByte, 255);
          }
        }
      }
    }

    return Uint8List.fromList(img.encodePng(image));
  }

  static Color interpolateRamp(
      double val, double lo, double hi, List<Color> ramp) {
    if (ramp.isEmpty) return Colors.red;
    if (hi <= lo) return ramp.last;

    final double t = ((val - lo) / (hi - lo)).clamp(0.0, 1.0);
    if (t <= 0.0) return ramp.first;
    if (t >= 1.0) return ramp.last;

    final segmentLength = 1.0 / (ramp.length - 1);
    final index = math.min((t / segmentLength).floor(), ramp.length - 2);
    final localT = (t - (index * segmentLength)) / segmentLength;

    final c1 = ramp[index];
    final c2 = ramp[index + 1];

    return Color.fromARGB(
      255,
      ((c1.r + (c2.r - c1.r) * localT) * 255).round(),
      ((c1.g + (c2.g - c1.g) * localT) * 255).round(),
      ((c1.b + (c2.b - c1.b) * localT) * 255).round(),
    );
  }
}
