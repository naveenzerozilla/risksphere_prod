import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../../service/firestore_service.dart';
import '../../utils/api_constants.dart';
import '../../utils/common_headers.dart';

class MmiLegendItem {
  final String mmi;
  final double minPgaG;
  final Color color;
  final String label;

  const MmiLegendItem({
    required this.mmi,
    required this.minPgaG,
    required this.color,
    required this.label,
  });

  factory MmiLegendItem.fromJson(Map<String, dynamic> json) {
    final mmiStr = (json['mmi'] ?? '').toString();
    final pga = (json['min_pga_g'] as num?)?.toDouble() ?? 0.0;
    final colorHex = (json['color'] ?? '#FFFFFF').toString().replaceAll('#', '');
    Color parsedColor;
    try {
      parsedColor = Color(int.parse('FF$colorHex', radix: 16));
    } catch (_) {
      parsedColor = Colors.white;
    }

    String desc = 'Light';
    switch (mmiStr) {
      case 'I':
        desc = 'Not Felt';
        break;
      case 'II-III':
        desc = 'Weak / Light';
        break;
      case 'IV':
        desc = 'Light';
        break;
      case 'V':
        desc = 'Moderate';
        break;
      case 'VI':
        desc = 'Strong';
        break;
      case 'VII':
        desc = 'Very Strong';
        break;
      case 'VIII':
        desc = 'Severe';
        break;
      case 'IX':
        desc = 'Violent';
        break;
      case 'X+':
        desc = 'Extreme';
        break;
    }

    return MmiLegendItem(
      mmi: mmiStr,
      minPgaG: pga,
      color: parsedColor,
      label: desc,
    );
  }
}

class EarthquakeLocationImpact {
  final String locationId;
  final String locationName;
  final String address;
  final String impact; // "High" | "Moderate" | "Low" | "No"
  final double impactScore; // Peak Ground Acceleration (PGA) in g
  final double latitude;
  final double longitude;

  const EarthquakeLocationImpact({
    required this.locationId,
    required this.locationName,
    required this.address,
    required this.impact,
    required this.impactScore,
    required this.latitude,
    required this.longitude,
  });

  factory EarthquakeLocationImpact.fromJson(Map<String, dynamic> json) {
    return EarthquakeLocationImpact(
      locationId: (json['location_id'] ?? '').toString(),
      locationName: (json['location_name'] ?? 'Facility Location').toString(),
      address: (json['address'] ?? '').toString(),
      impact: (json['impact'] ?? json['impact_level'] ?? 'Low').toString(),
      impactScore: (json['impact_score'] ?? json['impact_value'] as num?)?.toDouble() ?? 0.0,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0.0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class EarthquakeEvent {
  final String eventId;
  final String eventName;
  final String hazardName;
  final String vendorName;
  final String status; // "EE_ASSET_TASK_CREATED" | "READY" | "ASSET_NOT_READY" | etc.
  final double magnitude;
  final double depthM; // in metres
  final double? latitude;
  final double? longitude;
  final DateTime? dataSourceDate;
  final String? dataSourceDateRaw;
  final String? mapUrl;
  final String? tileUrl;
  final List<String> sovIds;
  final int impactedLocationsCount;
  final List<String> allImpactedLocations;
  final Map<String, List<EarthquakeLocationImpact>> impactWiseData;
  final List<MmiLegendItem> legend;
  final String usgsUrl;

  const EarthquakeEvent({
    required this.eventId,
    required this.eventName,
    required this.hazardName,
    required this.vendorName,
    required this.status,
    required this.magnitude,
    required this.depthM,
    this.latitude,
    this.longitude,
    this.dataSourceDate,
    this.dataSourceDateRaw,
    this.mapUrl,
    this.tileUrl,
    this.sovIds = const [],
    this.impactedLocationsCount = 0,
    this.allImpactedLocations = const [],
    this.impactWiseData = const {},
    this.legend = const [],
    required this.usgsUrl,
  });

  String get depthKm => '${(depthM / 1000.0).toStringAsFixed(1)} km';

  String get formattedTitle => 'M ${magnitude.toStringAsFixed(1)} – $eventName';

  EarthquakeEvent copyWith({
    String? status,
    String? mapUrl,
    String? tileUrl,
    List<MmiLegendItem>? legend,
    Map<String, List<EarthquakeLocationImpact>>? impactWiseData,
    int? impactedLocationsCount,
  }) {
    return EarthquakeEvent(
      eventId: eventId,
      eventName: eventName,
      hazardName: hazardName,
      vendorName: vendorName,
      status: status ?? this.status,
      magnitude: magnitude,
      depthM: depthM,
      latitude: latitude,
      longitude: longitude,
      dataSourceDate: dataSourceDate,
      dataSourceDateRaw: dataSourceDateRaw,
      mapUrl: mapUrl ?? this.mapUrl,
      tileUrl: tileUrl ?? this.tileUrl,
      sovIds: sovIds,
      impactedLocationsCount: impactedLocationsCount ?? this.impactedLocationsCount,
      allImpactedLocations: allImpactedLocations,
      impactWiseData: impactWiseData ?? this.impactWiseData,
      legend: legend ?? this.legend,
      usgsUrl: usgsUrl,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EarthquakeEvent &&
          runtimeType == other.runtimeType &&
          eventId == other.eventId;

  @override
  int get hashCode => eventId.hashCode;

  factory EarthquakeEvent.fromJson(Map<String, dynamic> json, String id) {
    final eventId = (json['event_id'] ?? json['vendor_asset_id'] ?? id).toString();
    final eventName = (json['event_name'] ?? json['name'] ?? 'Earthquake Event').toString();
    final hazardName = (json['hazard_name'] ?? 'Earthquake').toString();
    final vendorName = (json['vendor_name'] ?? 'USGS').toString();
    final status = (json['status'] ?? 'EE_ASSET_TASK_CREATED').toString();

    // Magnitude: can be string "7.7" or number 7.7
    double mag = 5.0;
    final rawMag = json['magnitude'] ?? json['mag'] ?? json['mag_val'] ?? json['magValue'];
    if (rawMag is num) {
      mag = rawMag.toDouble();
    } else if (rawMag is String) {
      mag = double.tryParse(rawMag) ?? 5.0;
    }

    // Depth: string or number in metres ("12647" -> 12647)
    double depth = 10000.0;
    final rawDepth = json['depth'] ?? json['depth_m'] ?? json['depth_km'];
    if (rawDepth is num) {
      depth = rawDepth.toDouble();
      if (json.containsKey('depth_km') || depth < 1000.0) {
        depth = depth * 1000.0;
      }
    } else if (rawDepth is String) {
      final parsed = double.tryParse(rawDepth) ?? 10.0;
      depth = parsed < 1000.0 ? parsed * 1000.0 : parsed;
    }

    // Location coordinates {latitude, longitude}
    final coords = json['location_coordinates'] as Map<String, dynamic>?;
    final lat = (coords?['latitude'] as num?)?.toDouble() ??
        (json['lat'] as num?)?.toDouble() ??
        (json['latitude'] as num?)?.toDouble();
    final lng = (coords?['longitude'] as num?)?.toDouble() ??
        (json['lng'] as num?)?.toDouble() ??
        (json['long'] as num?)?.toDouble() ??
        (json['longitude'] as num?)?.toDouble();

    // Origin date (ISO string)
    final dateStr = (json['data_source_date'] ?? json['last_update_date'] ?? json['created_at'])?.toString();
    DateTime? dt;
    if (json['data_source_date'] is Timestamp) {
      dt = (json['data_source_date'] as Timestamp).toDate();
    } else if (dateStr != null && dateStr.isNotEmpty) {
      dt = DateTime.tryParse(dateStr);
    }

    // SOV IDs
    final rawSovIds = json['sov_ids'] as List<dynamic>?;
    final List<String> sovIds =
        rawSovIds != null ? rawSovIds.map((e) => e.toString()).toList() : [];

    // All impacted locations
    final rawAllLocs = json['all_impacted_locations'] as List<dynamic>?;
    final List<String> allLocs =
        rawAllLocs != null ? rawAllLocs.map((e) => e.toString()).toList() : [];

    // Parse impact_wise_data
    final Map<String, List<EarthquakeLocationImpact>> impactWise = {};
    final rawImpactWise = json['impact_wise_data'] as Map<String, dynamic>?;
    if (rawImpactWise != null) {
      rawImpactWise.forEach((key, list) {
        if (list is List) {
          impactWise[key] = list
              .whereType<Map<String, dynamic>>()
              .map((item) => EarthquakeLocationImpact.fromJson(item))
              .toList();
        }
      });
    }

    // Legend
    final List<MmiLegendItem> legendItems = [];
    final rawLegend = json['legend'] as List<dynamic>?;
    if (rawLegend != null) {
      for (final item in rawLegend) {
        if (item is Map<String, dynamic>) {
          legendItems.add(MmiLegendItem.fromJson(item));
        }
      }
    }

    final mapUrl = (json['map_url'] ?? json['mapurl'])?.toString();
    String? tileUrl = json['tile_url']?.toString();
    if (tileUrl == null && mapUrl != null && mapUrl.isNotEmpty) {
      tileUrl = mapUrl.endsWith('/') ? '$mapUrl{z}/{x}/{y}' : '$mapUrl/{z}/{x}/{y}';
    }

    return EarthquakeEvent(
      eventId: eventId,
      eventName: eventName,
      hazardName: hazardName,
      vendorName: vendorName,
      status: status,
      magnitude: mag,
      depthM: depth,
      latitude: lat,
      longitude: lng,
      dataSourceDate: dt,
      dataSourceDateRaw: dateStr,
      mapUrl: mapUrl,
      tileUrl: tileUrl,
      sovIds: sovIds,
      impactedLocationsCount: (json['impacted_locations'] as num?)?.toInt() ?? allLocs.length,
      allImpactedLocations: allLocs,
      impactWiseData: impactWise,
      legend: legendItems.isNotEmpty ? legendItems : EarthquakeService.defaultLegend,
      usgsUrl: 'https://earthquake.usgs.gov/earthquakes/eventpage/$eventId',
    );
  }
}

class EarthquakeService {
  /// Default MMI shaking intensity scale (MMI II-III to X+, MMI I skipped per Section 4)
  static const List<MmiLegendItem> defaultLegend = [
    MmiLegendItem(mmi: "II-III", minPgaG: 0.0005, color: Color(0xFFBFCCFF), label: "Weak / Light"),
    MmiLegendItem(mmi: "IV", minPgaG: 0.003, color: Color(0xFFA0E6FF), label: "Light"),
    MmiLegendItem(mmi: "V", minPgaG: 0.028, color: Color(0xFF80FFFF), label: "Moderate"),
    MmiLegendItem(mmi: "VI", minPgaG: 0.062, color: Color(0xFF7AFF93), label: "Strong"),
    MmiLegendItem(mmi: "VII", minPgaG: 0.12, color: Color(0xFFFFFF00), label: "Very Strong"),
    MmiLegendItem(mmi: "VIII", minPgaG: 0.22, color: Color(0xFFFFC800), label: "Severe"),
    MmiLegendItem(mmi: "IX", minPgaG: 0.4, color: Color(0xFFFF9100), label: "Violent"),
    MmiLegendItem(mmi: "X+", minPgaG: 0.75, color: Color(0xFFFF0000), label: "Extreme"),
  ];

  /// PGA Classification thresholds (g)
  static const Map<String, Color> pgaColors = {
    'High': Color(0xFFE53935),
    'Moderate': Color(0xFFFB8C00),
    'Low': Color(0xFFFDD835),
    'No': Color(0xFF43A047),
  };

  static String formatLatLng(double? lat, double? lng) {
    if (lat == null || lng == null) return 'Epicentre coordinates unavailable';
    final latDir = lat >= 0 ? 'N' : 'S';
    final lngDir = lng >= 0 ? 'E' : 'W';
    return '${lat.abs().toStringAsFixed(4)}° $latDir, ${lng.abs().toStringAsFixed(4)}° $lngDir';
  }

  static String formatTimestamp(DateTime? date) {
    if (date == null) return '—';
    final utc = date.toUtc();
    final local = date.toLocal();

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final month = months[local.month - 1];
    final day = local.day;
    final year = local.year;
    final hour = local.hour.toString().padLeft(2, '0');
    final min = local.minute.toString().padLeft(2, '0');
    final utcHour = utc.hour.toString().padLeft(2, '0');
    final utcMin = utc.minute.toString().padLeft(2, '0');

    return '$month $day, $year · $hour:$min local · $utcHour:$utcMin UTC';
  }

  /// Load Earthquake Events from Firestore vendor_assets
  static Future<List<EarthquakeEvent>> fetchEarthquakeEvents() async {
    try {
      final snap = await FirestoreService.db
          .collection('vendor_assets')
          .where('hazard_name', whereIn: ['Earthquake', 'earthquake', 'earthquake_usgs', 'usgs_earthquake', 'USGS'])
          .limit(50)
          .get();

      if (snap.docs.isNotEmpty) {
        final Map<String, EarthquakeEvent> uniqueEvents = {};
        for (final doc in snap.docs) {
          final event = EarthquakeEvent.fromJson(doc.data(), doc.id);
          if (event.eventId.isNotEmpty && !uniqueEvents.containsKey(event.eventId)) {
            uniqueEvents[event.eventId] = event;
          }
        }
        final list = uniqueEvents.values.toList();
        list.sort((a, b) => (b.dataSourceDate ?? DateTime(0))
            .compareTo(a.dataSourceDate ?? DateTime(0)));
        if (list.isNotEmpty) return list;
      }
    } catch (e) {
      debugPrint('Firestore fetchEarthquakeEvents error: $e');
    }

    try {
      final snapAll = await FirestoreService.db
          .collection('vendor_assets')
          .limit(50)
          .get();

      if (snapAll.docs.isNotEmpty) {
        final Map<String, EarthquakeEvent> uniqueEvents = {};
        for (final doc in snapAll.docs) {
          final data = doc.data();
          final hName = (data['hazard_name'] ?? '').toString().toLowerCase();
          final eName = (data['event_name'] ?? data['name'] ?? '').toString().toLowerCase();
          final vName = (data['vendor_name'] ?? '').toString().toLowerCase();

          if (hName.contains('earthquake') ||
              hName.contains('quake') ||
              eName.contains('earthquake') ||
              eName.contains('quake') ||
              vName.contains('usgs')) {
            final event = EarthquakeEvent.fromJson(data, doc.id);
            if (event.eventId.isNotEmpty && !uniqueEvents.containsKey(event.eventId)) {
              uniqueEvents[event.eventId] = event;
            }
          }
        }
        final list = uniqueEvents.values.toList();
        list.sort((a, b) => (b.dataSourceDate ?? DateTime(0))
            .compareTo(a.dataSourceDate ?? DateTime(0)));
        if (list.isNotEmpty) return list;
      }
    } catch (e) {
      debugPrint('Firestore fallback fetchEarthquakeEvents error: $e');
    }

    return getFallbackEvents();
  }

  /// Fetch a single Earthquake Event specifically by ID using GET /vendor_management/single_event/:eventId
  static Future<EarthquakeEvent?> fetchEarthquakeEventById(
    String eventId, {
    String? eventName,
  }) async {
    final cleanId = eventId.trim();
    if (cleanId.isNotEmpty) {
      try {
        final headers = await CommonHeaders.createHeaders1();
        final url = Uri.parse('${AppConstant.GET_SINGLE_EVENT}/$cleanId');
        debugPrint('Fetching single earthquake event API: $url');
        final response = await http.get(url, headers: headers);
        if (response.statusCode == 200) {
          final Map<String, dynamic> body = jsonDecode(response.body);
          final eventMap = (body['event'] ?? body['result'] ?? body) as Map<String, dynamic>?;
          if (eventMap != null && eventMap.isNotEmpty) {
            final id = (eventMap['id'] ?? eventMap['event_id'] ?? cleanId).toString();
            return EarthquakeEvent.fromJson(eventMap, id);
          }
        }
      } catch (e) {
        debugPrint('EarthquakeService.fetchEarthquakeEventById API error: $e');
      }

      // Firestore fallback
      try {
        final docSnap = await FirestoreService.db
            .collection('vendor_assets')
            .doc(cleanId)
            .get();

        if (docSnap.exists && docSnap.data() != null) {
          return EarthquakeEvent.fromJson(docSnap.data()!, docSnap.id);
        }
      } catch (e) {
        debugPrint('Firestore fallback error: $e');
      }
    }

    if (cleanId.isNotEmpty || (eventName != null && eventName.isNotEmpty)) {
      return EarthquakeEvent(
        eventId: cleanId.isNotEmpty ? cleanId : 'eq_${DateTime.now().millisecondsSinceEpoch}',
        eventName: eventName ?? 'Earthquake Event ($cleanId)',
        hazardName: 'Earthquake',
        vendorName: 'USGS',
        status: 'EE_ASSET_TASK_CREATED',
        magnitude: 5.0,
        depthM: 10000.0,
        legend: defaultLegend,
        usgsUrl: cleanId.isNotEmpty ? 'https://earthquake.usgs.gov/earthquakes/eventpage/$cleanId' : '',
      );
    }

    return null;
  }

  /// Real dev test events from the handover spec
  static List<EarthquakeEvent> getFallbackEvents() {
    return [
      EarthquakeEvent(
        eventId: 'us6000u18k',
        eventName: '12 km WSW of Pitaloza Arriba, Panama',
        hazardName: 'Earthquake',
        vendorName: 'USGS',
        status: 'EE_ASSET_TASK_CREATED',
        magnitude: 7.7,
        depthM: 12647.0,
        latitude: 7.5868,
        longitude: -80.769,
        dataSourceDate: DateTime.parse('2026-10-09T17:56:06.036Z'),
        dataSourceDateRaw: '2026-10-09T17:56:06.036Z',
        mapUrl: 'https://earthengine.googleapis.com/v1/projects/risksphere-dev/maps/us6000u18k/tiles',
        tileUrl: 'https://earthengine.googleapis.com/v1/projects/risksphere-dev/maps/us6000u18k/tiles/{z}/{x}/{y}',
        sovIds: ['DUMMY_SOV_PANAMA_01'],
        impactedLocationsCount: 4,
        allImpactedLocations: [
          'DUMMY_LOC_LAS_TABLAS',
          'DUMMY_LOC_CHITRE',
          'DUMMY_LOC_SANTIAGO',
          'DUMMY_LOC_PANAMA_CITY'
        ],
        impactWiseData: {
          'High': [
            const EarthquakeLocationImpact(
              locationId: 'DUMMY_LOC_LAS_TABLAS',
              locationName: 'Las Tablas Distribution Centre',
              address: 'Av. Belisario Porras, Las Tablas, Los Santos, Panama',
              impact: 'High',
              impactScore: 0.26,
              latitude: 7.7667,
              longitude: -80.2750,
            ),
          ],
          'Moderate': [
            const EarthquakeLocationImpact(
              locationId: 'DUMMY_LOC_CHITRE',
              locationName: 'Chitré Retail Store',
              address: 'Calle Manuel María Correa, Chitré, Herrera, Panama',
              impact: 'Moderate',
              impactScore: 0.17,
              latitude: 7.9611,
              longitude: -80.4297,
            ),
          ],
          'Low': [
            const EarthquakeLocationImpact(
              locationId: 'DUMMY_LOC_SANTIAGO',
              locationName: 'Santiago Warehouse',
              address: 'Vía Interamericana, Santiago de Veraguas, Panama',
              impact: 'Low',
              impactScore: 0.08,
              latitude: 8.1000,
              longitude: -80.9833,
            ),
          ],
          'No': [
            const EarthquakeLocationImpact(
              locationId: 'DUMMY_LOC_PANAMA_CITY',
              locationName: 'Panama City Head Office',
              address: 'Calle 50, Obarrio, Panama City, Panama',
              impact: 'No',
              impactScore: 0.015,
              latitude: 8.9833,
              longitude: -79.5167,
            ),
          ],
        },
        legend: defaultLegend,
        usgsUrl: 'https://earthquake.usgs.gov/earthquakes/eventpage/us6000u18k',
      ),
      EarthquakeEvent(
        eventId: 'us6000u2y1',
        eventName: '48 km WNW of Khuzdar, Pakistan',
        hazardName: 'Earthquake',
        vendorName: 'USGS',
        status: 'EE_ASSET_TASK_CREATED',
        magnitude: 5.7,
        depthM: 10000.0,
        latitude: 27.8500,
        longitude: 66.2500,
        dataSourceDate: DateTime.parse('2026-10-12T04:22:15.000Z'),
        dataSourceDateRaw: '2026-10-12T04:22:15.000Z',
        mapUrl: 'https://earthengine.googleapis.com/v1/projects/risksphere-dev/maps/us6000u2y1/tiles',
        tileUrl: 'https://earthengine.googleapis.com/v1/projects/risksphere-dev/maps/us6000u2y1/tiles/{z}/{x}/{y}',
        sovIds: [],
        impactedLocationsCount: 0,
        legend: defaultLegend,
        usgsUrl: 'https://earthquake.usgs.gov/earthquakes/eventpage/us6000u2y1',
      ),
    ];
  }

  /// Request a fresh Earth Engine map URL via POST /get_map_url (Section 4)
  /// Note: Handles HTTP 409 when asset is still processing (ASSET_NOT_READY)
  static Future<Map<String, dynamic>> fetchFreshMapUrl(String eventId) async {
    final cleanId = eventId.trim();
    if (cleanId.isEmpty || cleanId.startsWith('eq_')) {
      return {'status': 'SKIPPED', 'tile_url': null};
    }
    try {
      final headers = await CommonHeaders.createHeaders1();
      final url = Uri.parse(AppConstant.GET_MAP_URL);

      final response = await http.post(
        url,
        headers: headers,
        body: jsonEncode({'event_id': cleanId}),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        return {
          'status': data['status'] ?? 'READY',
          'tile_url': data['tile_url'] ?? data['map_url'],
          'map_url': data['map_url'],
          'legend': data['legend'],
          'data': data,
        };
      } else if (response.statusCode == 409) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        return {
          'status': 'ASSET_NOT_READY',
          'tile_url': null,
          'data': data,
        };
      } else {
        debugPrint('Earthquake fetchFreshMapUrl status: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      debugPrint('Earthquake fetchFreshMapUrl error: $e');
    }

    return {'status': 'ERROR', 'tile_url': null};
  }

  /// Fetch Impacted Locations for this event via GET /eventinfo/:eventId
  static Future<List<EarthquakeLocationImpact>> fetchImpactedLocations(String eventId) async {
    try {
      final headers = await CommonHeaders.createHeaders1();
      final url = Uri.parse('${AppConstant.baseURL}/user_management_new/eventinfo/$eventId');

      final response = await http.get(url, headers: headers);
      if (response.statusCode == 200) {
        final Map<String, dynamic> body = jsonDecode(response.body);
        final result = body['result'] as Map<String, dynamic>? ?? body;
        final locList = result['locations_data'] as List<dynamic>? ?? [];

        final List<EarthquakeLocationImpact> impacts = [];
        for (final item in locList) {
          if (item is Map) {
            final Map<String, dynamic> itemMap = Map<String, dynamic>.from(item);
            final eventsMap = itemMap['event'] as Map<String, dynamic>?;
            Map<String, dynamic>? eventDetails;
            if (eventsMap != null) {
              if (eventsMap.containsKey(eventId)) {
                eventDetails = eventsMap[eventId] as Map<String, dynamic>?;
              } else if (eventsMap.isNotEmpty) {
                eventDetails = eventsMap.values.first as Map<String, dynamic>?;
              }
            }

            final impactStr = (eventDetails?['impact'] ?? itemMap['impact'] ?? 'Low').toString();
            if (impactStr.toLowerCase() == 'no') continue; // Skip "No" class per spec!

            impacts.add(EarthquakeLocationImpact(
              locationId: (itemMap['location_id'] ?? itemMap['id'] ?? '').toString(),
              locationName: (itemMap['location_name'] ?? itemMap['name'] ?? 'Facility Location').toString(),
              address: (itemMap['address'] ?? '').toString(),
              impact: impactStr,
              impactScore: (eventDetails?['impact_value'] ?? itemMap['impact_value'] ?? itemMap['impact_score'] as num?)?.toDouble() ?? 0.0,
              latitude: (itemMap['latitude'] as num?)?.toDouble() ?? 0.0,
              longitude: (itemMap['longitude'] as num?)?.toDouble() ?? 0.0,
            ));
          }
        }
        return impacts;
      }
    } catch (e) {
      debugPrint('Earthquake fetchImpactedLocations error: $e');
    }
    return [];
  }
}
