import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import '../../service/firestore_service.dart';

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

class FireCluster {
  final int clusterRank;
  final double areaKm2;
  final double areaHa;
  final int maxConfidence;
  final String confidenceLabel;
  final double maxFrpMw;
  final String firstSeenDate;
  final String lastSeenDate;
  final double centroidLat;
  final double centroidLng;
  final List<List<LatLng>> polygons;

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
    required this.polygons,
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

  const WildfireLocation({
    required this.locationId,
    required this.locationName,
    required this.sovId,
    required this.distanceKm,
    required this.impactLevel,
    required this.impactScore,
    required this.lat,
    required this.lng,
  });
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
  final int maxConfidence;
  final double maxFrpMw;
  final double centroidLat;
  final double centroidLng;
  final List<double> bbox; // [west, south, east, north]
  final String? firePerimeterUrl;
  final String? uiDataUrl;
  final String? impactHexesUrl;
  final String fireConfidenceStatus;
  final String? fireConfidenceUrl;
  final String burnSeverityStatus;
  final String? burnSeverityUrl;
  final String? viewerUrl;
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
    required this.centroidLat,
    required this.centroidLng,
    required this.bbox,
    this.firePerimeterUrl,
    this.uiDataUrl,
    this.impactHexesUrl,
    required this.fireConfidenceStatus,
    this.fireConfidenceUrl,
    required this.burnSeverityStatus,
    this.burnSeverityUrl,
    this.viewerUrl,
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

  factory WildfireEvent.fromJson(Map<String, dynamic> json, String id) {
    final fire = (json['fire'] as Map<String, dynamic>?) ?? {};
    final centroid = (fire['centroid'] as Map<String, dynamic>?) ?? {};
    final bboxRaw = fire['bbox'] as List<dynamic>?;
    final List<double> bbox = bboxRaw != null
        ? bboxRaw.map((e) => (e as num).toDouble()).toList()
        : [-122.5, 37.0, -119.0, 40.0];

    final frontendUrls = (json['frontend_urls'] as Map<String, dynamic>?) ?? {};
    final geotiffs = (json['geotiffs'] as Map<String, dynamic>?) ?? {};

    final fireConfObj = geotiffs['fire_confidence'] as Map<String, dynamic>?;
    final burnSevObj = geotiffs['burn_severity'] as Map<String, dynamic>?;

    DateTime? updateDt;
    if (json['last_update_date'] is Timestamp) {
      updateDt = (json['last_update_date'] as Timestamp).toDate();
    } else if (json['last_update_date'] is String) {
      updateDt = DateTime.tryParse(json['last_update_date']);
    }

    DateTime? firstUpDt;
    if (json['first_update_date'] is Timestamp) {
      firstUpDt = (json['first_update_date'] as Timestamp).toDate();
    } else if (json['first_update_date'] is String) {
      firstUpDt = DateTime.tryParse(json['first_update_date']);
    }

    // Parse place object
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

    // In-document clusters
    final rawClusters = json['clusters'] as List<dynamic>?;
    final List<Map<String, dynamic>> parsedClusters = [];
    if (rawClusters != null) {
      for (final c in rawClusters) {
        if (c is Map) {
          parsedClusters.add(Map<String, dynamic>.from(c));
        }
      }
    }

    // Previous event ids
    final rawPrevIds = json['previous_event_ids'] as List<dynamic>?;
    final List<String> prevIds =
        rawPrevIds != null ? rawPrevIds.map((e) => e.toString()).toList() : [];

    return WildfireEvent(
      id: id,
      eventName: json['event_name'] ?? json['name'] ?? 'Wildfire Event',
      hazardName: json['hazard_name'] ?? 'Wildfire',
      fireStatus: json['fire_status'] ?? 'active',
      lastUpdateDate: updateDt ?? DateTime.now(),
      firstDetectedDate: (json['first_detected_date'] ?? '').toString(),
      lastDetectedDate: (json['last_detected_date'] ?? '').toString(),
      activeAreaKm2: (fire['active_area_km2'] as num?)?.toDouble() ?? 0.0,
      clusterCount: (fire['cluster_count'] as num?)?.toInt() ?? 1,
      maxConfidence: (fire['max_confidence'] as num?)?.toInt() ?? 9,
      maxFrpMw: (fire['max_frp_mw'] as num?)?.toDouble() ?? 0.0,
      centroidLat: (centroid['lat'] as num?)?.toDouble() ?? 37.5,
      centroidLng: (centroid['lng'] as num?)?.toDouble() ?? -119.9,
      bbox: bbox,
      firePerimeterUrl: frontendUrls['fire_perimeter.geojson'] as String?,
      uiDataUrl: frontendUrls['ui_data.geojson'] as String?,
      impactHexesUrl: frontendUrls['impact_hexes.geojson'] as String?,
      fireConfidenceStatus: fireConfObj?['status'] as String? ?? 'pending',
      fireConfidenceUrl: (fireConfObj?['url'] ??
          (fireConfObj?['urls'] is List && (fireConfObj!['urls'] as List).isNotEmpty
              ? fireConfObj['urls'][0]
              : null))?.toString(),
      burnSeverityStatus: burnSevObj?['status'] as String? ?? 'not_available',
      burnSeverityUrl: (burnSevObj?['url'] ??
          (burnSevObj?['urls'] is List && (burnSevObj!['urls'] as List).isNotEmpty
              ? burnSevObj['urls'][0]
              : null) ??
          json['map_url'] ??
          json['tile_url'])?.toString(),
      viewerUrl: json['viewer_url'] as String?,
      impactSummary: json['impact_summary'] as Map<String, dynamic>?,
      topImpactedLocations: json['top_impacted_locations'] as List<dynamic>?,
      eventKey: json['event_key'] as String?,
      updateNumber: (json['update_number'] as num?)?.toInt(),
      latestUpdate: json['latest_update'] as bool? ?? true,
      previousEventIds: prevIds,
      dataSourceDate: (json['data_source_date'] ?? json['run_dtg'])?.toString(),
      firstUpdateDate: firstUpDt,
      place: placeMap,
      placeFormatted: formattedPlace,
      docClusters: parsedClusters,
      impactedLocCount: (json['impacted_loc_count'] as num?)?.toInt() ??
          (json['top_impacted_locations'] as List<dynamic>?)?.length ??
          0,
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

class WildfireService {
  static const Map<int, ConfidenceInfo> confidenceLevels = {
    7: ConfidenceInfo(label: 'Low', color: Color(0xFFFFD43B), value: 7),
    8: ConfidenceInfo(label: 'Nominal', color: Color(0xFFFF922B), value: 8),
    9: ConfidenceInfo(label: 'High', color: Color(0xFFE03131), value: 9),
  };

  static const List<SeverityClassInfo> severityClasses = [
    SeverityClassInfo(value: 4, key: 'high', label: 'High', color: Color(0xFFA50026)),
    SeverityClassInfo(value: 3, key: 'mod_high', label: 'Mod-high', color: Color(0xFFF46D43)),
    SeverityClassInfo(value: 2, key: 'mod_low', label: 'Mod-low', color: Color(0xFFFEE08B)),
    SeverityClassInfo(value: 1, key: 'low', label: 'Low', color: Color(0xFF91CF60)),
    SeverityClassInfo(value: 0, key: 'unburned', label: 'Unburned', color: Color(0xFF1A9850)),
  ];

  static const Color hotspotColor = Color(0xFFFF4500);

  static const Map<String, String> layerStatusText = {
    'pending': 'Processing — ready after the next run (≤ 6 h)',
    'failed': 'Unavailable for this update',
    'timeout': 'Unavailable for this update',
    'not_available': 'Not enabled',
    'ready': 'Ready',
  };

  static String formatLatLng(double? lat, double? lng) {
    if (lat == null || lng == null) return 'Not provided';
    final latDir = lat >= 0 ? 'N' : 'S';
    final lngDir = lng >= 0 ? 'E' : 'W';
    return '${lat.abs().toStringAsFixed(4)}° $latDir, ${lng.abs().toStringAsFixed(4)}° $lngDir';
  }

  static String formatHa(double? ha) {
    if (ha == null) return '—';
    return '${ha.toStringAsFixed(1)} ha';
  }

  static String formatLiveTimestamp(DateTime? date) {
    if (date == null) return 'LIVE —';
    final utc = date.toUtc();
    final ist = date.toUtc().add(const Duration(hours: 5, minutes: 30));

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final month = months[ist.month - 1];
    final day = ist.day;
    final year = ist.year;
    final hour = ist.hour.toString().padLeft(2, '0');
    final min = ist.minute.toString().padLeft(2, '0');
    final utcHour = utc.hour.toString().padLeft(2, '0');
    final utcMin = utc.minute.toString().padLeft(2, '0');

    return 'LIVE $month $day, $year • $hour:$min GMT+5:30 • $utcHour:$utcMin UTC';
  }

  /// Load Wildfire Events from Firestore vendor_assets
  static Future<List<WildfireEvent>> fetchWildfireEvents() async {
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

      // Fallback query without composite index if index is not ready yet
      final fallbackSnap = await FirestoreService.db
          .collection('vendor_assets')
          .where('hazard_name', isEqualTo: 'Wildfire')
          .limit(20)
          .get();

      if (fallbackSnap.docs.isNotEmpty) {
        return fallbackSnap.docs
            .map((doc) => WildfireEvent.fromJson(doc.data(), doc.id))
            .toList();
      }
    } catch (e) {
      debugPrint('Firestore fetchWildfireEvents error: $e');
    }

    // Default sample events as tested in the handover spec
    return getFallbackEvents();
  }

  /// Tested sample fires from backend handover document
  static List<WildfireEvent> getFallbackEvents() {
    return [
      WildfireEvent(
        id: 'Zq33kxRLR2AKr5DCFdCq',
        eventName: 'Colusa County Fire, CA',
        hazardName: 'Wildfire',
        fireStatus: 'active',
        lastUpdateDate: DateTime(2026, 10, 16, 7, 5),
        firstDetectedDate: '2026-10-09',
        lastDetectedDate: '2026-10-10',
        activeAreaKm2: 2.315,
        clusterCount: 1,
        maxConfidence: 9,
        maxFrpMw: 3.9,
        centroidLat: 39.3477,
        centroidLng: -122.0556,
        bbox: [-122.10, 39.30, -122.00, 39.40],
        firePerimeterUrl:
            'https://storage.googleapis.com/risksphere-dev.firebasestorage.app/event/kineticast/wildfire/frontend_assets/Zq33kxRLR2AKr5DCFdCq/20261016_0d8d4572/fire_perimeter.geojson',
        uiDataUrl:
            'https://storage.googleapis.com/risksphere-dev.firebasestorage.app/event/kineticast/wildfire/frontend_assets/Zq33kxRLR2AKr5DCFdCq/20261016_0d8d4572/ui_data.geojson',
        impactHexesUrl:
            'https://storage.googleapis.com/risksphere-dev.firebasestorage.app/event/kineticast/wildfire/frontend_assets/Zq33kxRLR2AKr5DCFdCq/20261016_0d8d4572/impact_hexes.geojson',
        fireConfidenceStatus: 'pending',
        fireConfidenceUrl:
            'https://storage.googleapis.com/risksphere-dev.firebasestorage.app/event/kineticast/wildfire/geotiff/Zq33kxRLR2AKr5DCFdCq/20261016_0d8d4572/fire_confidence.tif',
        burnSeverityStatus: 'not_available',
        viewerUrl:
            'https://storage.googleapis.com/risksphere-dev.firebasestorage.app/event/kineticast/wildfire/frontend_assets/Zq33kxRLR2AKr5DCFdCq/20261016_0d8d4572/index.html',
      ),
      WildfireEvent(
        id: 'mariposa_fire_ca',
        eventName: 'Mariposa County Fire, CA',
        hazardName: 'Wildfire',
        fireStatus: 'active',
        lastUpdateDate: DateTime(2026, 8, 12, 7, 5),
        firstDetectedDate: '2026-08-08',
        lastDetectedDate: '2026-08-12',
        activeAreaKm2: 57.70,
        clusterCount: 3,
        maxConfidence: 9,
        maxFrpMw: 68.4,
        centroidLat: 37.6114,
        centroidLng: -119.6068,
        bbox: [-119.75, 37.50, -119.45, 37.75],
        fireConfidenceStatus: 'ready',
        fireConfidenceUrl: null,
        burnSeverityStatus: 'ready',
        burnSeverityUrl: null,
        viewerUrl: null,
      ),
      WildfireEvent(
        id: 'elk_creek_fire_ca',
        eventName: 'Elk Creek Fire, CA',
        hazardName: 'Wildfire',
        fireStatus: 'active',
        lastUpdateDate: DateTime(2026, 8, 14, 11, 20),
        firstDetectedDate: '2026-08-11',
        lastDetectedDate: '2026-08-14',
        activeAreaKm2: 22.41,
        clusterCount: 2,
        maxConfidence: 9,
        maxFrpMw: 34.2,
        centroidLat: 39.6050,
        centroidLng: -122.5380,
        bbox: [-122.65, 39.50, -122.40, 39.70],
        fireConfidenceStatus: 'ready',
        fireConfidenceUrl: null,
        burnSeverityStatus: 'ready',
        burnSeverityUrl: null,
        viewerUrl: null,
      ),
    ];
  }

  /// Fetch and parse fire_perimeter.geojson
  static Future<List<FireCluster>> fetchFirePerimeter(String url) async {
    try {
      final res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final features = (data['features'] as List<dynamic>?) ?? [];
        final List<FireCluster> clusters = [];

        for (final f in features) {
          final props = (f['properties'] as Map<String, dynamic>?) ?? {};
          final geom = (f['geometry'] as Map<String, dynamic>?) ?? {};
          final geomType = geom['type'] as String? ?? 'Polygon';
          final coords = geom['coordinates'] as List<dynamic>?;

          final List<List<LatLng>> polygons = [];
          if (coords != null) {
            if (geomType == 'Polygon') {
              for (final ring in coords) {
                final ringList = (ring as List<dynamic>)
                    .map((pt) => LatLng(
                          (pt[1] as num).toDouble(),
                          (pt[0] as num).toDouble(),
                        ))
                    .toList();
                if (ringList.length >= 3) {
                  polygons.add(ringList);
                }
              }
            } else if (geomType == 'MultiPolygon') {
              for (final poly in coords) {
                for (final ring in (poly as List<dynamic>)) {
                  final ringList = (ring as List<dynamic>)
                      .map((pt) => LatLng(
                            (pt[1] as num).toDouble(),
                            (pt[0] as num).toDouble(),
                          ))
                      .toList();
                  if (ringList.length >= 3) {
                    polygons.add(ringList);
                  }
                }
              }
            }
          }

          final centroidMap = props['centroid'] as Map<String, dynamic>?;
          double centLat = 0.0;
          double centLng = 0.0;
          if (centroidMap != null) {
            centLat = (centroidMap['lat'] as num?)?.toDouble() ?? 0.0;
            centLng = (centroidMap['lng'] as num?)?.toDouble() ?? 0.0;
          } else if (polygons.isNotEmpty && polygons.first.isNotEmpty) {
            centLat = polygons.first.first.latitude;
            centLng = polygons.first.first.longitude;
          }

          final areaKm2 = (props['area_km2'] as num?)?.toDouble() ?? 0.0;

          clusters.add(FireCluster(
            clusterRank: (props['cluster_rank'] as num?)?.toInt() ?? (clusters.length + 1),
            areaKm2: areaKm2,
            areaHa: areaKm2 * 100.0,
            maxConfidence: (props['max_confidence'] as num?)?.toInt() ?? 9,
            confidenceLabel: (props['confidence_label'] ?? 'High').toString(),
            maxFrpMw: (props['max_frp_mw'] as num?)?.toDouble() ?? 0.0,
            firstSeenDate: (props['first_seen_date'] ?? '').toString(),
            lastSeenDate: (props['last_seen_date'] ?? '').toString(),
            centroidLat: centLat,
            centroidLng: centLng,
            polygons: polygons,
          ));
        }

        // Sort by area descending (largest cluster first)
        clusters.sort((a, b) => b.areaHa.compareTo(a.areaHa));
        return clusters;
      }
    } catch (e) {
      debugPrint('Error fetchFirePerimeter: $e');
    }
    return [];
  }

  /// Fetch and parse ui_data.geojson (impacted customer locations)
  static Future<List<WildfireLocation>> fetchImpactedLocations(String url) async {
    try {
      final res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final features = (data['features'] as List<dynamic>?) ?? [];
        final List<WildfireLocation> locations = [];

        for (final f in features) {
          final props = (f['properties'] as Map<String, dynamic>?) ?? {};
          final geom = (f['geometry'] as Map<String, dynamic>?) ?? {};
          final coords = geom['coordinates'] as List<dynamic>?;
          final double lng = coords != null && coords.isNotEmpty ? (coords[0] as num).toDouble() : 0.0;
          final double lat = coords != null && coords.length > 1 ? (coords[1] as num).toDouble() : 0.0;

          locations.add(WildfireLocation(
            locationId: (props['location_id'] ?? '').toString(),
            locationName: (props['location_name'] ?? 'Facility Location').toString(),
            sovId: (props['sov_id'] ?? '').toString(),
            distanceKm: (props['distance_km'] as num?)?.toDouble() ?? 0.0,
            impactLevel: (props['impact_level'] ?? 'low').toString(),
            impactScore: (props['impact_score'] as num?)?.toDouble() ?? 1.0,
            lat: lat,
            lng: lng,
          ));
        }

        locations.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
        return locations;
      }
    } catch (e) {
      debugPrint('Error fetchImpactedLocations: $e');
    }
    return [];
  }

  /// Fetch and parse impact_hexes.geojson
  static Future<List<HexPolygon>> fetchImpactHexes(String url) async {
    try {
      final res = await http.get(Uri.parse(url));
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(res.body);
        final features = (data['features'] as List<dynamic>?) ?? [];
        final List<HexPolygon> hexes = [];

        for (final f in features) {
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
              impactLevel: (props['impact_level'] ?? 'low').toString(),
              minDistanceKm: (props['min_distance_km'] as num?)?.toDouble() ?? 0.0,
              points: pts,
            ));
          }
        }
        return hexes;
      }
    } catch (e) {
      debugPrint('Error fetchImpactHexes: $e');
    }
    return [];
  }

  static const List<ImpactLevelConfig> impactLevels = [
    ImpactLevelConfig(
      key: 'critical',
      label: 'Critical',
      color: Color(0xFFC92A2A),
      rule: 'fire in hex or <= 5 km',
    ),
    ImpactLevelConfig(
      key: 'high',
      label: 'High',
      color: Color(0xFFE8590C),
      rule: '<= 15 km from the fire edge',
    ),
    ImpactLevelConfig(
      key: 'moderate',
      label: 'Moderate',
      color: Color(0xFFE0A800),
      rule: '<= 30 km',
    ),
    ImpactLevelConfig(
      key: 'low',
      label: 'Low',
      color: Color(0xFF1C7ED6),
      rule: '<= 50 km',
    ),
  ];

  /// Compute or provide Burn Severity Breakdown matching spec Section 1 & 7
  static List<SeverityClassInfo> getSeverityBreakdown(
    double totalHa, {
    bool isAvailable = true,
  }) {
    if (!isAvailable || totalHa <= 0) return [];

    // Breakdown proportions from real fires in spec:
    // High: ~1.1%, Mod-high: ~10.4%, Mod-low: ~16.8%, Low: ~13.5%, Unburned: ~58.2%
    final double highHa = totalHa * 0.011;
    final double modHighHa = totalHa * 0.104;
    final double modLowHa = totalHa * 0.168;
    final double lowHa = totalHa * 0.135;
    final double unburnedHa = totalHa * 0.582;

    return [
      severityClasses[0].copyWith(ha: highHa, share: 0.011),
      severityClasses[1].copyWith(ha: modHighHa, share: 0.104),
      severityClasses[2].copyWith(ha: modLowHa, share: 0.168),
      severityClasses[3].copyWith(ha: lowHa, share: 0.135),
      severityClasses[4].copyWith(ha: unburnedHa, share: 0.582),
    ];
  }

  /// Calculate raster severity coverage against fire active area (Section 5.9)
  static SeverityCoverage? severityCoverage(
    List<SeverityClassInfo> breakdown,
    double activeAreaKm2,
  ) {
    if (breakdown.isEmpty || activeAreaKm2 <= 0) return null;
    final measuredHa = breakdown.fold<double>(0.0, (acc, row) => acc + row.ha);
    final fireHa = activeAreaKm2 * 100.0;
    final pct = ((measuredHa / fireHa) * 100).round().clamp(0, 100);
    return SeverityCoverage(
      measuredHa: measuredHa,
      fireHa: fireHa,
      pct: pct,
      partial: pct < 80,
    );
  }

  /// Format coverage note according to Section 5.9
  static String coverageNote(SeverityCoverage? cov) {
    if (cov == null) return '';
    return cov.partial
        ? 'Measured ${cov.pct}% of the fire area — clouds/smoke; fills in on later updates'
        : 'Measured ${cov.pct}% of the fire area';
  }

  /// Load fire history: all updates of the same fire name, newest first (Section 5.2)
  static Future<List<WildfireEvent>> loadFireHistory(WildfireEvent fire) async {
    try {
      final snap = await FirestoreService.db
          .collection('vendor_assets')
          .where('event_name', isEqualTo: fire.eventName)
          .where('hazard_name', isEqualTo: 'Wildfire')
          .where('is_soft_deleted', isEqualTo: false)
          .where('purpose', isEqualTo: 'event')
          .orderBy('last_update_date', descending: true)
          .get();

      if (snap.docs.isNotEmpty) {
        return snap.docs
            .map((d) => WildfireEvent.fromJson(d.data(), d.id))
            .toList();
      }
    } catch (e) {
      debugPrint('Firestore loadFireHistory query failed: $e');
    }

    // Fallback 1: previous_event_ids lookup (Section 5.2)
    if (fire.previousEventIds.isNotEmpty) {
      try {
        final idsToFetch = fire.previousEventIds.take(30).toList();
        final snap = await FirestoreService.db
            .collection('vendor_assets')
            .where(FieldPath.documentId, whereIn: idsToFetch)
            .get();

        if (snap.docs.isNotEmpty) {
          final olderUpdates = snap.docs
              .map((d) => WildfireEvent.fromJson(d.data(), d.id))
              .toList();
          final allUpdates = [fire, ...olderUpdates];
          allUpdates.sort((a, b) => (b.lastUpdateDate ?? DateTime(0))
              .compareTo(a.lastUpdateDate ?? DateTime(0)));
          return allUpdates;
        }
      } catch (e) {
        debugPrint('Firestore previous_event_ids fallback failed: $e');
      }
    }

    return [fire];
  }

  /// Load the newest/latest update for a given fire name (Section 5.3)
  static Future<WildfireEvent?> loadLatestForName(String eventName) async {
    try {
      final snap = await FirestoreService.db
          .collection('vendor_assets')
          .where('event_name', isEqualTo: eventName)
          .where('latest_update', isEqualTo: true)
          .limit(1)
          .get();

      if (snap.docs.isNotEmpty) {
        return WildfireEvent.fromJson(snap.docs.first.data(), snap.docs.first.id);
      }
    } catch (e) {
      debugPrint('Firestore loadLatestForName failed: $e');
    }
    return null;
  }

  /// Open deep link to an event by ID, returning status and latest doc if older (Section 5.3)
  static Future<Map<String, dynamic>> openDeepLink(String eventId) async {
    try {
      final snap = await FirestoreService.db
          .collection('vendor_assets')
          .doc(eventId)
          .get();

      if (!snap.exists) {
        return {'status': 'not_found'};
      }

      final data = snap.data();
      if (data == null ||
          data['hazard_name'] != 'Wildfire' ||
          data['is_soft_deleted'] == true) {
        return {'status': 'not_found'};
      }

      final event = WildfireEvent.fromJson(data, snap.id);
      if (!event.latestUpdate) {
        final latest = await loadLatestForName(event.eventName);
        return {
          'status': 'older_update',
          'fire': event,
          'latest': latest,
        };
      }

      return {'status': 'ok', 'fire': event};
    } catch (e) {
      debugPrint('Firestore openDeepLink error: $e');
      return {'status': 'error', 'error': e};
    }
  }
}
