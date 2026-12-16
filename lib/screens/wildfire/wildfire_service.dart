import 'dart:convert';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../../service/firestore_service.dart';
import '../../service/shared_preference_service.dart';
import '../../utils/api_constants.dart';
import 'geotiff_decoder.dart';
import 'wildfire_geometry.dart';

class ConfidenceInfo {
  final String label;
  final Color color;
  final int value;

  const ConfidenceInfo({
    required this.label,
    required this.color,
    required this.value,
  });
}

class SeverityClassInfo {
  final int value;
  final String key;
  final String label;
  final Color color;
  final double ha;
  final double share;

  const SeverityClassInfo({
    required this.value,
    required this.key,
    required this.label,
    required this.color,
    this.ha = 0.0,
    this.share = 0.0,
  });

  SeverityClassInfo copyWith({double? ha, double? share}) {
    return SeverityClassInfo(
      value: value,
      key: key,
      label: label,
      color: color,
      ha: ha ?? this.ha,
      share: share ?? this.share,
    );
  }
}

class ImpactLevelConfig {
  final String key;
  final String label;
  final Color color;
  final String rule;

  const ImpactLevelConfig({
    required this.key,
    required this.label,
    required this.color,
    required this.rule,
  });
}

class SeverityCoverage {
  final double measuredHa;
  final double fireHa;
  final int pct;
  final bool partial;

  const SeverityCoverage({
    required this.measuredHa,
    required this.fireHa,
    required this.pct,
    required this.partial,
  });
}

class HottestHotspotSummary {
  final double lat;
  final double lng;
  final double frpMw;
  final String intensity;
  final String seenAt;
  final String pass;

  const HottestHotspotSummary({
    required this.lat,
    required this.lng,
    required this.frpMw,
    required this.intensity,
    required this.seenAt,
    required this.pass,
  });

  factory HottestHotspotSummary.fromJson(Map<String, dynamic> json) {
    return HottestHotspotSummary(
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
      frpMw: (json['frp_mw'] as num?)?.toDouble() ?? 0.0,
      intensity: (json['intensity'] ?? 'low').toString(),
      seenAt: (json['seen_at'] ?? '').toString(),
      pass: (json['pass'] ?? '').toString(),
    );
  }
}

class HotspotSummary {
  final int count;
  final int leftOut;
  final String newestDay;
  final int newestDayCount;
  final Map<String, int> byIntensity;
  final Map<String, double> levelsMw;
  final HottestHotspotSummary? hottest;

  const HotspotSummary({
    required this.count,
    required this.leftOut,
    required this.newestDay,
    required this.newestDayCount,
    this.byIntensity = const {},
    this.levelsMw = const {},
    this.hottest,
  });

  factory HotspotSummary.fromJson(Map<String, dynamic> json) {
    final rawBy = json['by_intensity'] as Map<String, dynamic>?;
    final rawLevels = json['levels_mw'] as Map<String, dynamic>?;
    final rawHottest = json['hottest'] as Map<String, dynamic>?;

    return HotspotSummary(
      count: (json['count'] as num?)?.toInt() ?? 0,
      leftOut: (json['left_out'] as num?)?.toInt() ?? 0,
      newestDay: (json['newest_day'] ?? '').toString(),
      newestDayCount: (json['newest_day_count'] as num?)?.toInt() ?? 0,
      byIntensity: rawBy != null
          ? rawBy.map((k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0))
          : const {},
      levelsMw: rawLevels != null
          ? rawLevels.map((k, v) => MapEntry(k, (v as num?)?.toDouble() ?? 0.0))
          : const {},
      hottest: rawHottest != null
          ? HottestHotspotSummary.fromJson(rawHottest)
          : null,
    );
  }
}

class FireCluster {
  final int clusterRank;
  final double areaKm2;
  final double areaHa;
  final int? maxConfidence;
  final String confidenceLabel;
  final double maxFrpMw;
  final String firstSeenDate;
  final String lastSeenDate;
  final double centroidLat;
  final double centroidLng;
  /// List of polygons; each polygon is a list of rings (outer + holes).
  final List<List<List<LatLng>>> polygonRings;
  /// Flat list of rings for convenience when drawing plain perimeter outlines.
  List<List<LatLng>> get polygons =>
      polygonRings.expand((rings) => rings).toList();

  const FireCluster({
    required this.clusterRank,
    required this.areaKm2,
    required this.areaHa,
    required this.maxConfidence,
    required this.confidenceLabel,
    required this.maxFrpMw,
    required this.firstSeenDate,
    required this.lastSeenDate,
    required this.centroidLat,
    required this.centroidLng,
    required this.polygonRings,
  });
}

enum BurnState {
  burned,
  notBurned,
  noImage,
  pending,
  far,
  unavailable,
}

class PatchData {
  final int columns;
  final int rows;
  final List<int> values; // -2=outside circle, -1=no image, 0..4=severity level
  final double leftM;
  final double topM;
  final double pixelWidthM;
  final double pixelHeightM;

  const PatchData({
    required this.columns,
    required this.rows,
    required this.values,
    required this.leftM,
    required this.topM,
    required this.pixelWidthM,
    required this.pixelHeightM,
  });
}

class BurnSampleResult {
  final BurnState state;
  final double burnedShare;
  final String worstLevelKey;
  final String worstLevelLabel;
  final Color worstLevelColor;
  final double clearShare;
  final double hiddenShare;
  final Map<int, double> levelShares;
  final Map<int, int> counts;
  final int total;
  final int clear;
  final String titleText;
  final String subtitleText;
  final String detailSentence;
  final String cellText;
  final List<String> postDates;
  final String formattedPostDates;
  final PatchData? patch;

  const BurnSampleResult({
    required this.state,
    required this.burnedShare,
    required this.worstLevelKey,
    required this.worstLevelLabel,
    required this.worstLevelColor,
    required this.clearShare,
    required this.hiddenShare,
    required this.levelShares,
    required this.counts,
    required this.total,
    required this.clear,
    required this.titleText,
    required this.subtitleText,
    required this.detailSentence,
    required this.cellText,
    required this.postDates,
    required this.formattedPostDates,
    this.patch,
  });
}

class WildfireLocation {
  final String locationId;
  final String locationName;
  final String sovId;
  final double distanceKm;
  final String impactLevel;
  final double impactScore;
  final double lat;
  final double lng;
  final BurnSampleResult? burnResult;

  const WildfireLocation({
    required this.locationId,
    required this.locationName,
    required this.sovId,
    required this.distanceKm,
    required this.impactLevel,
    required this.impactScore,
    required this.lat,
    required this.lng,
    this.burnResult,
  });

  WildfireLocation copyWith({BurnSampleResult? burnResult}) {
    return WildfireLocation(
      locationId: locationId,
      locationName: locationName,
      sovId: sovId,
      distanceKm: distanceKm,
      impactLevel: impactLevel,
      impactScore: impactScore,
      lat: lat,
      lng: lng,
      burnResult: burnResult ?? this.burnResult,
    );
  }
}

class HexPolygon {
  final String h3Index;
  final String impactLevel;
  final double minDistanceKm;
  final List<LatLng> points;

  const HexPolygon({
    required this.h3Index,
    required this.impactLevel,
    required this.minDistanceKm,
    required this.points,
  });
}

class WildfireImpactsResult {
  final int impactedLocCount;
  final int locCount;
  final List<WildfireLocation> locations;
  final List<HexPolygon> hexes;
  final bool failed;

  const WildfireImpactsResult({
    required this.impactedLocCount,
    required this.locCount,
    required this.locations,
    required this.hexes,
    required this.failed,
  });
}

class WildfireEvent {
  final String id;
  final String eventName;
  final String hazardName;
  final String fireStatus; // "active" | "inactive"
  final DateTime? lastUpdateDate;
  final String firstDetectedDate;
  final String lastDetectedDate;
  final double activeAreaKm2;
  final int clusterCount;
  final int? maxConfidence;
  final double maxFrpMw;
  final double? centroidLat;
  final double? centroidLng;
  final List<double> bbox; // [west, south, east, north] or empty
  final String? firePerimeterUrl;
  final String? fireHotspotsUrl;
  final String? uiDataUrl;
  final String? impactHexesUrl;
  final String fireConfidenceStatus;
  final String? fireConfidenceUrl;
  final String burnSeverityStatus;
  final String? burnSeverityUrl;
  final List<String>? burnSeverityPreDates;
  final List<String>? burnSeverityPostDates;
  final String? viewerUrl;
  final HotspotSummary? hotspotSummary;
  final Map<String, dynamic>? impactSummary;
  final List<dynamic>? topImpactedLocations;

  final String? eventKey;
  final int? updateNumber;
  final bool latestUpdate;
  final List<String> previousEventIds;
  final String? dataSourceDate;
  final DateTime? firstUpdateDate;
  final Map<String, dynamic>? place;
  final String placeFormatted;
  final List<Map<String, dynamic>> docClusters;
  final int impactedLocCount;
  final int locCount;

  const WildfireEvent({
    required this.id,
    required this.eventName,
    required this.hazardName,
    required this.fireStatus,
    this.lastUpdateDate,
    required this.firstDetectedDate,
    required this.lastDetectedDate,
    required this.activeAreaKm2,
    required this.clusterCount,
    required this.maxConfidence,
    required this.maxFrpMw,
    this.centroidLat,
    this.centroidLng,
    required this.bbox,
    this.firePerimeterUrl,
    this.fireHotspotsUrl,
    this.uiDataUrl,
    this.impactHexesUrl,
    required this.fireConfidenceStatus,
    this.fireConfidenceUrl,
    required this.burnSeverityStatus,
    this.burnSeverityUrl,
    this.burnSeverityPreDates,
    this.burnSeverityPostDates,
    this.viewerUrl,
    this.hotspotSummary,
    this.impactSummary,
    this.topImpactedLocations,
    this.eventKey,
    this.updateNumber,
    this.latestUpdate = true,
    this.previousEventIds = const [],
    this.dataSourceDate,
    this.firstUpdateDate,
    this.place,
    this.placeFormatted = '',
    this.docClusters = const [],
    this.impactedLocCount = 0,
    this.locCount = 0,
  });

  String get displayName =>
      eventName.trim().isNotEmpty ? eventName.trim() : 'Unnamed fire';

  bool get hasBbox => bbox.length >= 4;
  bool get hasCentroid => centroidLat != null && centroidLng != null;

  WildfireEvent copyWith({
    String? burnSeverityUrl,
    String? fireConfidenceUrl,
    String? burnSeverityStatus,
    String? fireConfidenceStatus,
  }) {
    return WildfireEvent(
      id: id,
      eventName: eventName,
      hazardName: hazardName,
      fireStatus: fireStatus,
      lastUpdateDate: lastUpdateDate,
      firstDetectedDate: firstDetectedDate,
      lastDetectedDate: lastDetectedDate,
      activeAreaKm2: activeAreaKm2,
      clusterCount: clusterCount,
      maxConfidence: maxConfidence,
      maxFrpMw: maxFrpMw,
      centroidLat: centroidLat,
      centroidLng: centroidLng,
      bbox: bbox,
      firePerimeterUrl: firePerimeterUrl,
      fireHotspotsUrl: fireHotspotsUrl,
      uiDataUrl: uiDataUrl,
      impactHexesUrl: impactHexesUrl,
      fireConfidenceStatus: fireConfidenceStatus ?? this.fireConfidenceStatus,
      fireConfidenceUrl: fireConfidenceUrl ?? this.fireConfidenceUrl,
      burnSeverityStatus: burnSeverityStatus ?? this.burnSeverityStatus,
      burnSeverityUrl: burnSeverityUrl ?? this.burnSeverityUrl,
      burnSeverityPreDates: burnSeverityPreDates,
      burnSeverityPostDates: burnSeverityPostDates,
      viewerUrl: viewerUrl,
      hotspotSummary: hotspotSummary,
      impactSummary: impactSummary,
      topImpactedLocations: topImpactedLocations,
      eventKey: eventKey,
      updateNumber: updateNumber,
      latestUpdate: latestUpdate,
      previousEventIds: previousEventIds,
      dataSourceDate: dataSourceDate,
      firstUpdateDate: firstUpdateDate,
      place: place,
      placeFormatted: placeFormatted,
      docClusters: docClusters,
      impactedLocCount: impactedLocCount,
      locCount: locCount,
    );
  }

  static DateTime? _parseTimestamp(dynamic raw) {
    if (raw == null) return null;
    if (raw is Timestamp) return raw.toDate();
    if (raw is DateTime) return raw;
    if (raw is Map) {
      final sec = (raw['_seconds'] ?? raw['seconds']) as num?;
      final nano = (raw['_nanoseconds'] ?? raw['nanoseconds']) as num?;
      if (sec != null) {
        final ms = sec.toInt() * 1000 + ((nano?.toInt() ?? 0) ~/ 1000000);
        return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
      }
    }
    if (raw is num) {
      final v = raw.toInt();
      // Epoch seconds vs ms
      final ms = v.abs() < 100000000000 ? v * 1000 : v;
      return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final trimmed = raw.trim();
      final dt = DateTime.tryParse(trimmed);
      if (dt != null) return dt;
      final n = num.tryParse(trimmed);
      if (n != null) return _parseTimestamp(n);
    }
    return null;
  }

  factory WildfireEvent.fromJson(Map<String, dynamic> json, String id) {
    final fire = (json['fire'] as Map<String, dynamic>?) ?? {};
    final centroid = fire['centroid'] as Map<String, dynamic>?;
    final bboxRaw = fire['bbox'] as List<dynamic>?;
    final List<double> bbox = (bboxRaw != null && bboxRaw.length >= 4)
        ? bboxRaw.map((e) => (e as num).toDouble()).toList()
        : const [];

    final frontendUrls = (json['frontend_urls'] as Map<String, dynamic>?) ?? {};
    final geotiffs = (json['geotiffs'] as Map<String, dynamic>?) ?? {};

    final fireConfObj = geotiffs['fire_confidence'] as Map<String, dynamic>?;
    final burnSevObj = geotiffs['burn_severity'] as Map<String, dynamic>?;

    final DateTime? updateDt = _parseTimestamp(json['last_update_date']);
    final DateTime? firstUpDt = _parseTimestamp(json['first_update_date']);

    final placeMap = fire['place'] as Map<String, dynamic>?;
    String formattedPlace = '';
    if (placeMap != null) {
      final loc = (placeMap['locality'] ?? placeMap['county'] ?? '').toString();
      final st = (placeMap['state'] ?? '').toString();
      if (loc.isNotEmpty && st.isNotEmpty) {
        formattedPlace = '$loc, $st';
      } else if (loc.isNotEmpty) {
        formattedPlace = loc;
      } else if (st.isNotEmpty) {
        formattedPlace = st;
      }
    }

    final rawClusters = json['clusters'] as List<dynamic>?;
    final List<Map<String, dynamic>> parsedClusters = [];
    if (rawClusters != null) {
      for (final c in rawClusters) {
        if (c is Map) {
          parsedClusters.add(Map<String, dynamic>.from(c));
        }
      }
    }

    final rawPrevIds = json['previous_event_ids'] as List<dynamic>?;
    final List<String> prevIds =
        rawPrevIds != null ? rawPrevIds.map((e) => e.toString()).toList() : [];

    final rawHotspotsSummary = fire['hotspots'] as Map<String, dynamic>?;

    final String resolvedId =
        id.isNotEmpty ? id : (json['id'] ?? json['event_id'] ?? '').toString();

    return WildfireEvent(
      id: resolvedId,
      eventName: (json['event_name'] ?? json['name'] ?? '').toString(),
      hazardName: (json['hazard_name'] ?? 'Wildfire').toString(),
      fireStatus: (json['fire_status'] ?? 'active').toString(),
      lastUpdateDate: updateDt,
      firstDetectedDate: (json['first_detected_date'] ?? '').toString(),
      lastDetectedDate: (json['last_detected_date'] ?? '').toString(),
      activeAreaKm2: (fire['active_area_km2'] as num?)?.toDouble() ?? 0.0,
      clusterCount: (fire['cluster_count'] as num?)?.toInt() ?? 1,
      maxConfidence: (fire['max_confidence'] as num?)?.toInt(),
      maxFrpMw: (fire['max_frp_mw'] as num?)?.toDouble() ?? 0.0,
      centroidLat: (centroid?['lat'] as num?)?.toDouble(),
      centroidLng: (centroid?['lng'] as num?)?.toDouble(),
      bbox: bbox,
      firePerimeterUrl: frontendUrls['fire_perimeter.geojson'] as String?,
      fireHotspotsUrl: frontendUrls['fire_hotspots.geojson'] as String?,
      uiDataUrl: frontendUrls['ui_data.geojson'] as String?,
      impactHexesUrl: frontendUrls['impact_hexes.geojson'] as String?,
      fireConfidenceStatus:
          (fireConfObj?['status'] as String? ?? 'not_available').toLowerCase().trim(),
      fireConfidenceUrl: (fireConfObj?['url'] ??
              fireConfObj?['fire_confidence_url'] ??
              fireConfObj?['geotiff_url'] ??
              frontendUrls['fire_confidence.tif'] ??
              (fireConfObj?['urls'] is List &&
                      (fireConfObj!['urls'] as List).isNotEmpty
                  ? fireConfObj['urls'][0]
                  : null))
          ?.toString(),
      burnSeverityStatus:
          (burnSevObj?['status'] as String? ?? 'not_available').toLowerCase().trim(),
      burnSeverityUrl: (burnSevObj?['url'] ??
              burnSevObj?['burn_severity_url'] ??
              burnSevObj?['geotiff_url'] ??
              frontendUrls['burn_severity.tif'] ??
              (burnSevObj?['urls'] is List &&
                      (burnSevObj!['urls'] as List).isNotEmpty
                  ? burnSevObj['urls'][0]
                  : null))
          ?.toString(),
      burnSeverityPreDates:
          ((burnSevObj?['windows'] as Map<String, dynamic>?)?['pre']
                  as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(),
      burnSeverityPostDates:
          ((burnSevObj?['windows'] as Map<String, dynamic>?)?['post']
                  as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList(),
      viewerUrl: json['viewer_url'] as String?,
      hotspotSummary: rawHotspotsSummary != null
          ? HotspotSummary.fromJson(rawHotspotsSummary)
          : null,
      impactSummary: json['impact_summary'] as Map<String, dynamic>?,
      topImpactedLocations: (json['top_impacted_locations'] ??
          json['impacted_locations'] ??
          json['facilities'] ??
          json['top_locations'] ??
          json['impacted_facilities']) as List<dynamic>?,
      eventKey: json['event_key'] as String?,
      updateNumber: (json['update_number'] as num?)?.toInt(),
      latestUpdate: json['latest_update'] as bool? ?? true,
      previousEventIds: prevIds,
      dataSourceDate: (json['data_source_date'] ?? json['run_dtg'])?.toString(),
      firstUpdateDate: firstUpDt,
      place: placeMap,
      placeFormatted: formattedPlace,
      docClusters: parsedClusters,
      impactedLocCount: (json['impacted_loc_count'] as num?)?.toInt() ?? 0,
      locCount: (json['loc_count'] as num?)?.toInt() ?? 0,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WildfireEvent &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}

class _UrlCacheEntry<T> {
  final T value;
  _UrlCacheEntry(this.value);
}

class WildfireService {
  static final NumberFormat _haFormat = NumberFormat('#,##0.#', 'en_US');
  static final NumberFormat _mwFormat = NumberFormat('#,##0.#', 'en_US');

  // URL-keyed in-memory caches (Section 2.9)
  static final Map<String, _UrlCacheEntry<List<FireCluster>>> _perimeterCache =
      {};
  static final Map<String, _UrlCacheEntry<List<FireHotspot>>> _hotspotsCache =
      {};
  static final Map<String, _UrlCacheEntry<GeoTiffRaster>> _geotiffCache = {};

  static const Map<int, ConfidenceInfo> confidenceLevels = {
    7: ConfidenceInfo(label: 'Low', color: Color(0xFFFFD43B), value: 7),
    8: ConfidenceInfo(label: 'Normal', color: Color(0xFFFF922B), value: 8),
    9: ConfidenceInfo(label: 'High', color: Color(0xFFE03131), value: 9),
  };

  static const List<SeverityClassInfo> severityClasses = [
    SeverityClassInfo(
        value: 4, key: 'high', label: 'High', color: Color(0xFFA50026)),
    SeverityClassInfo(
        value: 3,
        key: 'mod_high',
        label: 'Medium-High',
        color: Color(0xFFF46D43)),
    SeverityClassInfo(
        value: 2,
        key: 'mod_low',
        label: 'Medium-Low',
        color: Color(0xFFFEE08B)),
    SeverityClassInfo(
        value: 1, key: 'low', label: 'Low', color: Color(0xFF91CF60)),
    SeverityClassInfo(
        value: 0,
        key: 'unburned',
        label: 'Unburned',
        color: Color(0xFF1A9850)),
  ];

  static const Color hotspotColor = Color(0xFFFF4500);

  static const Map<String, String> layerStatusText = {
    'pending': 'Processing — ready after the next run (≤ 6 h)',
    'failed': 'Unavailable for this update',
    'timeout': 'Unavailable for this update',
    'no_imagery': 'No clear satellite image for this update',
    'no_locations': 'No impacted locations',
    'no_hotspots': 'No hotspot data for this update',
    'not_available': 'Not enabled',
    'ready': 'Ready',
  };

  static String statusNoteFor(String? status) {
    if (status == null || status.trim().isEmpty) return 'Not enabled';
    final key = status.toLowerCase().trim();
    return layerStatusText[key] ?? layerStatusText[status] ?? 'Not enabled';
  }

  static String formatLatLng(double? lat, double? lng) {
    if (lat == null || lng == null) return '—';
    final latDir = lat >= 0 ? 'N' : 'S';
    final lngDir = lng >= 0 ? 'E' : 'W';
    return '${lat.abs().toStringAsFixed(4)}° $latDir, ${lng.abs().toStringAsFixed(4)}° $lngDir';
  }

  static String formatHa(double? ha) {
    if (ha == null || ha.isNaN || !ha.isFinite) return '—';
    return '${_haFormat.format(double.parse(ha.toStringAsFixed(1)))} ha';
  }

  static String formatMw(double? mw) {
    if (mw == null || mw.isNaN || !mw.isFinite) return '—';
    return '${_mwFormat.format(double.parse(mw.toStringAsFixed(1)))} MW';
  }

  static String shortHa(double ha) {
    if (ha <= 0) return '0';
    if (ha >= 1000) {
      final k = ha / 1000.0;
      return k >= 10 ? '${k.round()}k' : '${k.toStringAsFixed(1)}k';
    }
    if (ha >= 10) return '${ha.round()}';
    if (ha >= 1) {
      final str = ha.toStringAsFixed(1);
      return str.endsWith('.0') ? '${ha.round()}' : str;
    }
    return ha.toStringAsPrecision(1);
  }

  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec'
  ];

  /// Formats ISO UTC timestamp as "Nov 12, 09:38 UTC", or "—" if missing (Section 8).
  static String utcText(String? iso) {
    if (iso == null || iso.trim().isEmpty) return '—';
    final dt = DateTime.tryParse(iso.trim())?.toUtc();
    if (dt == null) return '—';
    final m = _months[dt.month - 1];
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$m ${dt.day}, $hh:$mm UTC';
  }

  /// Formats YYYY-MM-DD (or ISO) as "Nov 12" in UTC (Section 7.1, 9).
  static String dayText(String? ymdOrIso) {
    if (ymdOrIso == null || ymdOrIso.trim().isEmpty) return '';
    final str = ymdOrIso.trim();
    final parsed = str.length == 10
        ? DateTime.tryParse('${str}T00:00:00Z')
        : DateTime.tryParse(str)?.toUtc();
    if (parsed == null) return '';
    return '${_months[parsed.month - 1]} ${parsed.day}';
  }

  /// Converts ["2026-09-12", "2026-10-27"] to "Sep 12 – Oct 26" (end minus 1 day, UTC).
  static String windowText(List<String>? dates) {
    if (dates == null || dates.length < 2) return '';
    try {
      final startDt = DateTime.parse('${dates[0].substring(0, 10)}T00:00:00Z');
      final rawEndDt =
          DateTime.parse('${dates[1].substring(0, 10)}T00:00:00Z');
      final endDt = rawEndDt.subtract(const Duration(days: 1));
      final startStr = '${_months[startDt.month - 1]} ${startDt.day}';
      final endStr = '${_months[endDt.month - 1]} ${endDt.day}';
      return '$startStr – $endStr';
    } catch (_) {
      return dates.join(' – ');
    }
  }

  /// Header time: "LIVE Nov 18, 2026 • 15:30 GMT+5:30 • 10:00 UTC" or "—" (Section 1.2).
  static String formatLiveTimestamp(DateTime? date) {
    if (date == null) return '—';
    final utc = date.toUtc();
    final ist = utc.add(const Duration(hours: 5, minutes: 30));

    final month = _months[ist.month - 1];
    final day = ist.day;
    final year = ist.year;
    final hour = ist.hour.toString().padLeft(2, '0');
    final min = ist.minute.toString().padLeft(2, '0');
    final utcHour = utc.hour.toString().padLeft(2, '0');
    final utcMin = utc.minute.toString().padLeft(2, '0');

    return 'LIVE $month $day, $year • $hour:$min GMT+5:30 • $utcHour:$utcMin UTC';
  }

  static Color getImpactColor(String impactLevel) {
    switch (impactLevel.toLowerCase()) {
      case 'critical':
      case 'crit':
        return const Color(0xFFC92A2A);
      case 'high':
        return const Color(0xFFE8590C);
      case 'moderate':
      case 'mod':
      case 'medium':
        return const Color(0xFFE0A800);
      case 'low':
        return const Color(0xFF1C7ED6);
      default:
        return const Color(0xFF9E9E9E);
    }
  }

  static int getImpactRank(String impactLevel) {
    switch (impactLevel.toLowerCase()) {
      case 'critical':
      case 'crit':
        return 0;
      case 'high':
        return 1;
      case 'moderate':
      case 'mod':
      case 'medium':
        return 2;
      case 'low':
        return 3;
      default:
        return 4;
    }
  }

  static String getImpactLabel(String impactLevel) {
    switch (impactLevel.toLowerCase()) {
      case 'critical':
      case 'crit':
        return 'Critical';
      case 'high':
        return 'High';
      case 'moderate':
      case 'mod':
      case 'medium':
        return 'Moderate';
      case 'low':
        return 'Low';
      default:
        return impactLevel.isEmpty ? 'Low' : impactLevel;
    }
  }

  static Future<Map<String, String>> _getAuthHeaders() async {
    final Map<String, String> headers = {'Content-Type': 'application/json'};
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final idToken = await user.getIdToken();
        if (idToken != null && idToken.isNotEmpty) {
          headers['Authorization'] = 'Bearer $idToken';
        }
      }
    } catch (e) {
      debugPrint('Error getting auth headers for WildfireService: $e');
    }
    return headers;
  }

  static Future<String> _getEffectiveSovId(String? sovId) async {
    try {
      final String? monitoringsovId =
          await SharedPreferenceService.getDefaultMonitoringSov();
      if (monitoringsovId != null && monitoringsovId.trim().isNotEmpty) {
        return monitoringsovId.trim();
      }
      if (sovId != null && sovId.trim().isNotEmpty) {
        return sovId.trim();
      }
    } catch (e) {
      debugPrint('Error reading getDefaultMonitoringSov: $e');
    }
    return '';
  }

  /// Fetch Wildfire Events associated with an SOV ID via backend API (Section 2.1).
  static Future<List<WildfireEvent>> fetchWildfireEventsBySovId(
      String? sovId) async {
    final String cleanSovId = await _getEffectiveSovId(sovId);
    if (cleanSovId.isEmpty) return [];

    try {
      final url =
          '${AppConstant.GET_EVENET_SOV_LIST_BY_SOV}/$cleanSovId?page=1&pageSize=50&event_type=Wildfire';
      final headers = await _getAuthHeaders();
      final res = await http.get(Uri.parse(url), headers: headers);
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final eventsList = data['events'] as List<dynamic>?;
        if (eventsList != null) {
          final List<WildfireEvent> parsed = [];
          for (final item in eventsList) {
            if (item is Map) {
              final itemMap = Map<String, dynamic>.from(item);
              if (itemMap['is_soft_deleted'] == true) continue;
              final id =
                  (itemMap['id'] ?? itemMap['event_id'] ?? '').toString();
              parsed.add(WildfireEvent.fromJson(itemMap, id));
            }
          }
          return parsed;
        }
      }
    } catch (e) {
      debugPrint('Error fetchWildfireEventsBySovId: $e');
    }
    return [];
  }

  /// Fetch single wildfire update via GET /vendor_management/single_event/{eventId} (Section 2.1).
  static Future<WildfireEvent?> fetchSingleEventApi(String eventId) async {
    if (eventId.trim().isEmpty) return null;
    try {
      final url = '${AppConstant.GET_SINGLE_EVENT}/${eventId.trim()}';
      final headers = await _getAuthHeaders();
      final res = await http.get(Uri.parse(url), headers: headers);
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final rawEvent = data['event'] is Map
            ? Map<String, dynamic>.from(data['event'] as Map)
            : data;
        if (rawEvent['is_soft_deleted'] == true) return null;
        if ((rawEvent['hazard_name'] ?? '').toString() != 'Wildfire') {
          return null;
        }
        final id = (rawEvent['id'] ?? rawEvent['event_id'] ?? eventId)
            .toString();
        return WildfireEvent.fromJson(rawEvent, id);
      }
    } catch (e) {
      debugPrint('Error fetchSingleEventApi($eventId): $e');
    }
    return null;
  }

  /// Load Wildfire Events from backend API with Firestore fallback.
  static Future<List<WildfireEvent>> fetchWildfireEvents({String? sovId}) async {
    final apiEvents = await fetchWildfireEventsBySovId(sovId);
    if (apiEvents.isNotEmpty) return apiEvents;

    try {
      final snap = await FirestoreService.db
          .collection('vendor_assets')
          .where('hazard_name', isEqualTo: 'Wildfire')
          .where('is_soft_deleted', isEqualTo: false)
          .where('latest_update', isEqualTo: true)
          .where('purpose', isEqualTo: 'event')
          .orderBy('last_update_date', descending: true)
          .limit(20)
          .get();

      if (snap.docs.isNotEmpty) {
        return snap.docs
            .map((doc) => WildfireEvent.fromJson(doc.data(), doc.id))
            .toList();
      }
    } catch (e) {
      debugPrint('Firestore fetchWildfireEvents error: $e');
    }

    return [];
  }

  /// Fetch public asset directly (native HTTP needs no CORS proxy, Section 2.9).
  static Future<http.Response?> _fetchAssetDirect(String url) async {
    if (url.isEmpty) return null;
    String formattedUrl = url.trim();
    if (formattedUrl.startsWith('gs://')) {
      formattedUrl =
          formattedUrl.replaceFirst('gs://', 'https://storage.googleapis.com/');
    }

    try {
      final res = await http.get(Uri.parse(formattedUrl));
      if (res.statusCode == 200) return res;
    } catch (e) {
      debugPrint('Direct asset fetch failed for $formattedUrl: $e');
    }

    // Fallback proxy if direct URL fails
    try {
      final proxyUrl =
          '${AppConstant.baseURL}/api/wildfire-asset?url=${Uri.encodeComponent(formattedUrl)}';
      final headers = await _getAuthHeaders();
      final res = await http.get(Uri.parse(proxyUrl), headers: headers);
      if (res.statusCode == 200) return res;
    } catch (e) {
      debugPrint('Proxy asset fetch failed for $formattedUrl: $e');
    }
    return null;
  }

  /// Fetch and parse fire_perimeter.geojson (cached by URL).
  static Future<List<FireCluster>> fetchFirePerimeter(String url) async {
    if (url.isEmpty) return [];
    final cached = _perimeterCache[url];
    if (cached != null) return cached.value;

    try {
      final res = await _fetchAssetDirect(url);
      if (res != null && res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final features = (data['features'] as List<dynamic>?) ?? [];
        final List<FireCluster> clusters = [];

        for (final f in features) {
          final props = (f['properties'] as Map<String, dynamic>?) ?? {};
          final geom = (f['geometry'] as Map<String, dynamic>?) ?? {};
          final geomType = geom['type'] as String? ?? 'Polygon';
          final coords = geom['coordinates'] as List<dynamic>?;

          final List<List<List<LatLng>>> polygonRings = [];
          if (coords != null) {
            if (geomType == 'Polygon') {
              final List<List<LatLng>> rings = [];
              for (final ring in coords) {
                final ringList = (ring as List<dynamic>)
                    .map((pt) => LatLng(
                          (pt[1] as num).toDouble(),
                          (pt[0] as num).toDouble(),
                        ))
                    .toList();
                if (ringList.length >= 3) rings.add(ringList);
              }
              if (rings.isNotEmpty) polygonRings.add(rings);
            } else if (geomType == 'MultiPolygon') {
              for (final poly in coords) {
                final List<List<LatLng>> rings = [];
                for (final ring in (poly as List<dynamic>)) {
                  final ringList = (ring as List<dynamic>)
                      .map((pt) => LatLng(
                            (pt[1] as num).toDouble(),
                            (pt[0] as num).toDouble(),
                          ))
                      .toList();
                  if (ringList.length >= 3) rings.add(ringList);
                }
                if (rings.isNotEmpty) polygonRings.add(rings);
              }
            }
          }

          final centroidMap = props['centroid'] as Map<String, dynamic>?;
          double centLat = 0.0;
          double centLng = 0.0;
          if (centroidMap != null) {
            centLat = (centroidMap['lat'] as num?)?.toDouble() ?? 0.0;
            centLng = (centroidMap['lng'] as num?)?.toDouble() ?? 0.0;
          } else if (polygonRings.isNotEmpty &&
              polygonRings.first.isNotEmpty &&
              polygonRings.first.first.isNotEmpty) {
            centLat = polygonRings.first.first.first.latitude;
            centLng = polygonRings.first.first.first.longitude;
          }

          final areaKm2 = (props['area_km2'] as num?)?.toDouble() ?? 0.0;
          final int? maxConf = (props['max_confidence'] as num?)?.toInt();
          final confLabel = confidenceLevels[maxConf]?.label ?? '—';

          clusters.add(FireCluster(
            clusterRank: (props['cluster_rank'] as num?)?.toInt() ??
                (clusters.length + 1),
            areaKm2: areaKm2,
            areaHa: areaKm2 * 100.0,
            maxConfidence: maxConf,
            confidenceLabel: confLabel,
            maxFrpMw: (props['max_frp_mw'] as num?)?.toDouble() ?? 0.0,
            firstSeenDate: (props['first_seen_date'] ?? '').toString(),
            lastSeenDate: (props['last_seen_date'] ?? '').toString(),
            centroidLat: centLat,
            centroidLng: centLng,
            polygonRings: polygonRings,
          ));
        }

        clusters.sort((a, b) => a.clusterRank.compareTo(b.clusterRank));
        _perimeterCache[url] = _UrlCacheEntry(clusters);
        return clusters;
      }
    } catch (e) {
      debugPrint('Error fetchFirePerimeter: $e');
    }
    return [];
  }

  /// Fetch and parse fire_hotspots.geojson (Section 2.4, cached by URL).
  static Future<List<FireHotspot>> fetchFireHotspots(String url) async {
    if (url.isEmpty) return [];
    final cached = _hotspotsCache[url];
    if (cached != null) return cached.value;

    try {
      final res = await _fetchAssetDirect(url);
      if (res != null && res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final features = (data['features'] as List<dynamic>?) ?? [];
        final List<FireHotspot> hotspots = [];
        for (final f in features) {
          if (f is Map<String, dynamic>) {
            hotspots.add(FireHotspot.fromGeoJsonFeature(f));
          } else if (f is Map) {
            hotspots
                .add(FireHotspot.fromGeoJsonFeature(Map<String, dynamic>.from(f)));
          }
        }
        _hotspotsCache[url] = _UrlCacheEntry(hotspots);
        return hotspots;
      }
    } catch (e) {
      debugPrint('Error fetchFireHotspots: $e');
    }
    return [];
  }

  /// Fetch and decode a GeoTIFF file (fire_confidence.tif or burn_severity.tif), cached by URL.
  static Future<GeoTiffRaster?> fetchAndDecodeGeoTiff(String url) async {
    if (url.isEmpty) return null;
    final cached = _geotiffCache[url];
    if (cached != null) return cached.value;

    try {
      final res = await _fetchAssetDirect(url);
      if (res != null && res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        final Uint8List bytes = res.bodyBytes;
        final raster = await compute(_decodeGeoTiffIsolate, bytes);
        _geotiffCache[url] = _UrlCacheEntry(raster);
        return raster;
      }
    } catch (e) {
      debugPrint('Error fetchAndDecodeGeoTiff($url): $e');
    }
    return null;
  }

  static GeoTiffRaster _decodeGeoTiffIsolate(Uint8List bytes) {
    return GeoTiffDecoder.decode(bytes);
  }

  /// Fetch impacted locations & hexes via GET /vendor_management/wildfire_impacts/{eventId}?sov_id={sovId} (Section 2.1, 2.7).
  static Future<WildfireImpactsResult> fetchWildfireImpactsFull(
    String eventId, {
    String? sovId,
  }) async {
    if (eventId.isEmpty) {
      return const WildfireImpactsResult(
        impactedLocCount: 0,
        locCount: 0,
        locations: [],
        hexes: [],
        failed: false,
      );
    }

    final String effectiveSovId = await _getEffectiveSovId(sovId);
    final query = effectiveSovId.isNotEmpty ? '?sov_id=$effectiveSovId' : '';
    final url = '${AppConstant.GET_WILDFIRE_IMPACTS}/$eventId$query';

    try {
      final headers = await _getAuthHeaders();
      final res = await http.get(Uri.parse(url), headers: headers);
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final int impactedLocCount =
            (data['impacted_loc_count'] as num?)?.toInt() ?? 0;
        final int locCount = (data['loc_count'] as num?)?.toInt() ?? 0;

        final List<WildfireLocation> locations = [];
        final uiData = data['ui_data'];
        final rawFeatures =
            (uiData is Map ? uiData['features'] : null) as List<dynamic>?;
        if (rawFeatures != null) {
          for (int i = 0; i < rawFeatures.length; i++) {
            final f = rawFeatures[i];
            if (f is! Map) continue;
            final props = (f['properties'] as Map<String, dynamic>?) ??
                Map<String, dynamic>.from(f);
            final geom = (f['geometry'] as Map<String, dynamic>?) ?? {};
            final coords = geom['coordinates'] as List<dynamic>?;

            final double lng = (coords != null && coords.isNotEmpty)
                ? (coords[0] as num).toDouble()
                : ((props['longitude'] ?? props['lng'] ?? props['lon'])
                            as num?)
                        ?.toDouble() ??
                    0.0;
            final double lat = (coords != null && coords.length > 1)
                ? (coords[1] as num).toDouble()
                : ((props['latitude'] ?? props['lat']) as num?)?.toDouble() ??
                    0.0;

            final locId = (props['location_id'] ??
                    props['id'] ??
                    props['sov_id'] ??
                    'loc_${i + 1}')
                .toString();
            final rawName =
                (props['location_name'] ?? props['name'] ?? '').toString();
            final locName =
                rawName.trim().isNotEmpty ? rawName.trim() : 'Unnamed location';
            final distKm =
                (props['distance_km'] ?? props['distance'] as num?)?.toDouble() ??
                    0.0;
            final impactLvl =
                (props['impact_level'] ?? props['impact'] ?? 'low')
                    .toString()
                    .toLowerCase();

            locations.add(WildfireLocation(
              locationId: locId,
              locationName: locName,
              sovId: (props['sov_id'] ?? '').toString(),
              distanceKm: distKm,
              impactLevel: impactLvl,
              impactScore: (props['impact_score'] as num?)?.toDouble() ?? 1.0,
              lat: lat,
              lng: lng,
            ));
          }
        }

        final List<HexPolygon> hexes = [];
        final impactHexes = data['impact_hexes'];
        final rawHexFeatures = (impactHexes is Map
            ? impactHexes['features']
            : null) as List<dynamic>?;
        if (rawHexFeatures != null) {
          for (final f in rawHexFeatures) {
            if (f is! Map) continue;
            final props = (f['properties'] as Map<String, dynamic>?) ?? {};
            final geom = (f['geometry'] as Map<String, dynamic>?) ?? {};
            final coords = geom['coordinates'] as List<dynamic>?;
            if (coords != null && coords.isNotEmpty) {
              final ring = coords[0] as List<dynamic>;
              final pts = ring
                  .map((pt) => LatLng(
                        (pt[1] as num).toDouble(),
                        (pt[0] as num).toDouble(),
                      ))
                  .toList();
              hexes.add(HexPolygon(
                h3Index: (props['h3_index'] ?? '').toString(),
                impactLevel:
                    (props['impact_level'] ?? 'low').toString().toLowerCase(),
                minDistanceKm:
                    (props['min_distance_km'] as num?)?.toDouble() ?? 0.0,
                points: pts,
              ));
            }
          }
        }

        return WildfireImpactsResult(
          impactedLocCount:
              impactedLocCount > 0 ? impactedLocCount : locations.length,
          locCount: locCount,
          locations: locations,
          hexes: hexes,
          failed: false,
        );
      }
    } catch (e) {
      debugPrint('Error fetchWildfireImpactsFull($url): $e');
    }

    return const WildfireImpactsResult(
      impactedLocCount: 0,
      locCount: 0,
      locations: [],
      hexes: [],
      failed: true,
    );
  }

  /// Format post-fire image dates ("2026-10-28", "2026-11-09" -> "Oct 28 – Nov 8").
  static String formatPostDates(List<String>? postDates) =>
      windowText(postDates);

  /// Samples the 100 m circle around a site from [burnRaster] (Section 13.2 & 13.3).
  static BurnSampleResult sampleSite({
    required double distanceKm,
    required String burnSeverityStatus,
    required List<String>? postDates,
    required double? lat,
    required double? lng,
    GeoTiffRaster? burnRaster,
  }) {
    final formattedDates = formatPostDates(postDates);

    // 1. distance_km > 1 -> far
    if (distanceKm > 1.0) {
      final distStr = distanceKm <= 0.05
          ? '0 km'
          : '${double.parse(distanceKm.toStringAsFixed(1)).toString().replaceAll(RegExp(r'\.0$'), '')} km';
      return BurnSampleResult(
        state: BurnState.far,
        burnedShare: 0.0,
        worstLevelKey: 'unburned',
        worstLevelLabel: 'Unburned',
        worstLevelColor: const Color(0xFF1A9850),
        clearShare: 0.0,
        hiddenShare: 0.0,
        levelShares: const {0: 1.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0},
        counts: const {0: 0, 1: 0, 2: 0, 3: 0, 4: 0},
        total: 0,
        clear: 0,
        titleText: 'No burn reading',
        subtitleText: '',
        detailSentence:
            'The fire is $distStr away. Burn is only read within 1 km of the fire; farther out, a change is more likely a harvest or a drying field.',
        cellText: '—',
        postDates: postDates ?? const [],
        formattedPostDates: formattedDates,
      );
    }

    // 2. burn_severity.status != "ready"
    final statusNorm = burnSeverityStatus.toLowerCase().trim();
    if (statusNorm != 'ready') {
      final bool isPending =
          statusNorm == 'pending' || statusNorm == 'no_imagery';
      final reason = statusNoteFor(statusNorm);
      return BurnSampleResult(
        state: isPending ? BurnState.pending : BurnState.unavailable,
        burnedShare: 0.0,
        worstLevelKey: 'unburned',
        worstLevelLabel: 'Unburned',
        worstLevelColor: const Color(0xFF1A9850),
        clearShare: 0.0,
        hiddenShare: 0.0,
        levelShares: const {0: 1.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0},
        counts: const {0: 0, 1: 0, 2: 0, 3: 0, 4: 0},
        total: 0,
        clear: 0,
        titleText:
            isPending ? 'Burn severity is not ready yet' : 'No burn reading',
        subtitleText: '',
        detailSentence: isPending ? '$reason.' : 'Burn severity: $reason.',
        cellText: isPending ? 'Pending' : '—',
        postDates: postDates ?? const [],
        formattedPostDates: formattedDates,
      );
    }

    // 3. No coordinates -> unavailable
    if (lat == null || lng == null || (lat == 0.0 && lng == 0.0)) {
      return BurnSampleResult(
        state: BurnState.unavailable,
        burnedShare: 0.0,
        worstLevelKey: 'unburned',
        worstLevelLabel: 'Unburned',
        worstLevelColor: const Color(0xFF1A9850),
        clearShare: 0.0,
        hiddenShare: 0.0,
        levelShares: const {0: 1.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0},
        counts: const {0: 0, 1: 0, 2: 0, 3: 0, 4: 0},
        total: 0,
        clear: 0,
        titleText: 'No burn reading',
        subtitleText: '',
        detailSentence: 'This location has no coordinates.',
        cellText: '—',
        postDates: postDates ?? const [],
        formattedPostDates: formattedDates,
      );
    }

    // 4. Outside file's bbox or raster missing -> unavailable
    if (burnRaster == null || !burnRaster.containsLatLng(lat, lng)) {
      return BurnSampleResult(
        state: BurnState.unavailable,
        burnedShare: 0.0,
        worstLevelKey: 'unburned',
        worstLevelLabel: 'Unburned',
        worstLevelColor: const Color(0xFF1A9850),
        clearShare: 0.0,
        hiddenShare: 0.0,
        levelShares: const {0: 1.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0},
        counts: const {0: 0, 1: 0, 2: 0, 3: 0, 4: 0},
        total: 0,
        clear: 0,
        titleText: 'No burn reading',
        subtitleText: '',
        detailSentence: burnRaster == null
            ? 'Burn severity: Unavailable for this update.'
            : 'This site is outside the burn severity map.',
        cellText: '—',
        postDates: postDates ?? const [],
        formattedPostDates: formattedDates,
      );
    }

    // 5. Sample 100 m circle (Section 13.3)
    final double cx = (lng - burnRaster.west) / burnRaster.resX;
    final double cy = (burnRaster.north - lat) / burnRaster.resY;
    final double pixelWidthM =
        burnRaster.resX * 111320.0 * math.cos(lat * math.pi / 180.0);
    final double pixelHeightM = burnRaster.resY * 110574.0;
    final double rx = 100.0 / pixelWidthM;
    final double ry = 100.0 / pixelHeightM;

    final int x0 = math.max(0, (cx - rx).floor());
    final int x1 = math.min(burnRaster.width - 1, (cx + rx).floor());
    final int y0 = math.max(0, (cy - ry).floor());
    final int y1 = math.min(burnRaster.height - 1, (cy + ry).floor());

    final int cols = math.max(1, x1 - x0 + 1);
    final int rows = math.max(1, y1 - y0 + 1);
    final List<int> patchValues = [];
    int total = 0;
    int clear = 0;
    final Map<int, int> counts = {0: 0, 1: 0, 2: 0, 3: 0, 4: 0};

    for (int y = y0; y <= y1; y++) {
      final rowOffset = y * burnRaster.width;
      for (int x = x0; x <= x1; x++) {
        final dx = (x + 0.5 - cx) / rx;
        final dy = (y + 0.5 - cy) / ry;
        if (dx * dx + dy * dy > 1.0) {
          patchValues.add(-2);
          continue;
        }
        final int v = burnRaster.band1[rowOffset + x];
        if (v < 0 || v > 4) {
          patchValues.add(-1);
          total++;
        } else {
          patchValues.add(v);
          total++;
          clear++;
          counts[v] = (counts[v] ?? 0) + 1;
        }
      }
    }

    if (total == 0) {
      final int sx = cx.floor().clamp(0, burnRaster.width - 1);
      final int sy = cy.floor().clamp(0, burnRaster.height - 1);
      final int v = burnRaster.band1[sy * burnRaster.width + sx];
      total = 1;
      patchValues.clear();
      if (v < 0 || v > 4) {
        patchValues.add(-1);
      } else {
        patchValues.add(v);
        clear = 1;
        counts[v] = 1;
      }
    }

    final patch = PatchData(
      columns: cols,
      rows: rows,
      values: patchValues,
      leftM: (x0 - cx) * pixelWidthM,
      topM: (y0 - cy) * pixelHeightM,
      pixelWidthM: pixelWidthM,
      pixelHeightM: pixelHeightM,
    );

    return buildSampledBurnResult(
      distanceKm: distanceKm,
      counts: counts,
      total: total,
      clear: clear,
      postDates: postDates ?? const [],
      formattedDates: formattedDates,
      patch: patch,
    );
  }

  /// Legacy alias for callers without raster loaded yet.
  static BurnSampleResult evaluateBurnForSite({
    required double distanceKm,
    required String burnSeverityStatus,
    required List<String>? postDates,
    required double? lat,
    required double? lng,
    GeoTiffRaster? burnRaster,
  }) =>
      sampleSite(
        distanceKm: distanceKm,
        burnSeverityStatus: burnSeverityStatus,
        postDates: postDates,
        lat: lat,
        lng: lng,
        burnRaster: burnRaster,
      );

  static BurnSampleResult buildSampledBurnResult({
    required double distanceKm,
    required Map<int, int> counts,
    required int total,
    required int clear,
    required List<String> postDates,
    required String formattedDates,
    PatchData? patch,
  }) {
    final double clearShare = total > 0 ? (clear / total) : 0.0;
    final double hiddenShare = 1.0 - clearShare;
    final String imgSuffix =
        formattedDates.isNotEmpty ? ' Sentinel-2 images $formattedDates.' : '';

    // 6. clear < total * 0.5 -> no_image
    if (total > 0 && clear < total * 0.5) {
      final hPct = (hiddenShare * 100).round();
      final sentence =
          'No clear satellite image for $hPct% of the land within 100 m (cloud, smoke, or no picture yet).$imgSuffix';

      return BurnSampleResult(
        state: BurnState.noImage,
        burnedShare: 0.0,
        worstLevelKey: 'unburned',
        worstLevelLabel: 'Unburned',
        worstLevelColor: const Color(0xFF1A9850),
        clearShare: clearShare,
        hiddenShare: hiddenShare,
        levelShares: const {0: 1.0, 1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0},
        counts: counts,
        total: total,
        clear: clear,
        titleText: 'No clear image for $hPct%',
        subtitleText:
            'Cloud, smoke, or no satellite picture yet over the land within 100 m.',
        detailSentence: sentence,
        cellText: 'No image',
        postDates: postDates,
        formattedPostDates: formattedDates,
        patch: patch,
      );
    }

    final double burnedShare =
        clear > 0 ? ((clear - (counts[0] ?? 0)) / clear) : 0.0;
    final Map<int, double> levelShares = {
      4: clear > 0 ? ((counts[4] ?? 0) / clear) : 0.0,
      3: clear > 0 ? ((counts[3] ?? 0) / clear) : 0.0,
      2: clear > 0 ? ((counts[2] ?? 0) / clear) : 0.0,
      1: clear > 0 ? ((counts[1] ?? 0) / clear) : 0.0,
      0: clear > 0 ? ((counts[0] ?? 0) / clear) : 1.0,
    };

    int worstLevel = 0;
    int worseSum = 0;
    for (final lvl in [4, 3, 2, 1]) {
      worseSum += counts[lvl] ?? 0;
      if (clear > 0 && worseSum >= clear * 0.10) {
        worstLevel = lvl;
        break;
      }
    }

    final pPct = (burnedShare * 100).round();
    final hPct = (hiddenShare * 100).round();
    final String hiddenNote = hPct >= 5
        ? ' No clear image for $hPct% of the land within 100 m.'
        : '';

    if (worstLevel > 0) {
      final config = severityClasses.firstWhere((c) => c.value == worstLevel);
      final highPct = ((levelShares[4] ?? 0) * 100).round();
      final modHighPct = ((levelShares[3] ?? 0) * 100).round();
      final modLowPct = ((levelShares[2] ?? 0) * 100).round();
      final lowPct = ((levelShares[1] ?? 0) * 100).round();
      final unbPct = ((levelShares[0] ?? 0) * 100).round();

      final sentence =
          '$pPct% of the clear land within 100 m burned. Worst level covering 10% or more: ${config.label}. '
          'By level: High $highPct% · Medium-High $modHighPct% · Medium-Low $modLowPct% · Low $lowPct% · Unburned $unbPct%.$hiddenNote$imgSuffix';

      return BurnSampleResult(
        state: BurnState.burned,
        burnedShare: burnedShare,
        worstLevelKey: config.key,
        worstLevelLabel: config.label,
        worstLevelColor: config.color,
        clearShare: clearShare,
        hiddenShare: hiddenShare,
        levelShares: levelShares,
        counts: counts,
        total: total,
        clear: clear,
        titleText: '$pPct% burned',
        subtitleText: 'Worst level covering 10% or more: ${config.label}',
        detailSentence: sentence,
        cellText: '$pPct%',
        postDates: postDates,
        formattedPostDates: formattedDates,
        patch: patch,
      );
    }

    final bool hasSomeBurn = burnedShare > 0;
    final String titleText = hasSomeBurn ? 'Only $pPct% burned' : 'No burn';
    final String subtitleText = hasSomeBurn
        ? 'Under the 10% needed to count it'
        : 'No burn on the land within 100 m';
    final String sentence = (hasSomeBurn
            ? 'Only $pPct% of the clear land within 100 m shows burn, under the 10% needed to count it.'
            : 'No burn on the land within 100 m.') +
        hiddenNote +
        imgSuffix;

    return BurnSampleResult(
      state: BurnState.notBurned,
      burnedShare: burnedShare,
      worstLevelKey: 'unburned',
      worstLevelLabel: 'Unburned',
      worstLevelColor: const Color(0xFF1A9850),
      clearShare: clearShare,
      hiddenShare: hiddenShare,
      levelShares: levelShares,
      counts: counts,
      total: total,
      clear: clear,
      titleText: titleText,
      subtitleText: subtitleText,
      detailSentence: sentence,
      cellText: 'None',
      postDates: postDates,
      formattedPostDates: formattedDates,
      patch: patch,
    );
  }

  static const List<ImpactLevelConfig> impactLevels = [
    ImpactLevelConfig(
      key: 'critical',
      label: 'Critical',
      color: Color(0xFFC92A2A),
      rule: '≤ 5 km, or fire in its hexagon',
    ),
    ImpactLevelConfig(
      key: 'high',
      label: 'High',
      color: Color(0xFFE8590C),
      rule: '5–15 km',
    ),
    ImpactLevelConfig(
      key: 'moderate',
      label: 'Moderate',
      color: Color(0xFFE0A800),
      rule: '15–30 km',
    ),
    ImpactLevelConfig(
      key: 'low',
      label: 'Low',
      color: Color(0xFF1C7ED6),
      rule: '30–50 km',
    ),
  ];

  /// Retained for event_visualisations.dart compatibility.
  static List<SeverityClassInfo> getSeverityBreakdown(
    double totalHa, {
    bool isAvailable = true,
  }) {
    if (!isAvailable || totalHa <= 0) return [];
    return [
      severityClasses[0].copyWith(ha: totalHa * 0.011, share: 0.011),
      severityClasses[1].copyWith(ha: totalHa * 0.104, share: 0.104),
      severityClasses[2].copyWith(ha: totalHa * 0.168, share: 0.168),
      severityClasses[3].copyWith(ha: totalHa * 0.135, share: 0.135),
      severityClasses[4].copyWith(ha: totalHa * 0.582, share: 0.582),
    ];
  }
}
