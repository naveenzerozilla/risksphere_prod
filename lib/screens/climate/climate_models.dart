import 'package:flutter/material.dart';

class ClimateEvent {
  final String id;
  final String? eventId;
  final String hazardName;
  final String eventName;
  final String? eventStatus;
  final String? runId;
  final String? runDtg;
  final String? dataSourceDate;
  final ClimateRegion? region;
  final List<TopSignal> topSignals;
  final Map<String, dynamic>? frontendUrls;
  final List<OtherEvent> otherEvents;
  final int? impactedLocCount;
  final int? locCount;

  ClimateEvent({
    required this.id,
    this.eventId,
    required this.hazardName,
    required this.eventName,
    this.eventStatus,
    this.runId,
    this.runDtg,
    this.dataSourceDate,
    this.region,
    this.topSignals = const [],
    this.frontendUrls,
    this.otherEvents = const [],
    this.impactedLocCount,
    this.locCount,
  });

  factory ClimateEvent.fromJson(Map<String, dynamic> json) {
    final rawName = (json['event_name'] ?? '').toString().trim();
    return ClimateEvent(
      id: (json['id'] ?? json['event_id'] ?? '').toString(),
      eventId: json['event_id']?.toString(),
      hazardName: (json['hazard_name'] ?? 'Climate').toString(),
      eventName: rawName.isNotEmpty ? rawName : 'Weather outlook',
      eventStatus: json['event_status']?.toString(),
      runId: json['run_id']?.toString(),
      runDtg: json['run_dtg']?.toString(),
      dataSourceDate: json['data_source_date']?.toString(),
      region: json['region'] is Map
          ? ClimateRegion.fromJson(Map<String, dynamic>.from(json['region']))
          : null,
      topSignals: json['top_signals'] is List
          ? (json['top_signals'] as List)
              .whereType<Map>()
              .map((x) => TopSignal.fromJson(Map<String, dynamic>.from(x)))
              .toList()
          : const [],
      frontendUrls: json['frontend_urls'] is Map
          ? Map<String, dynamic>.from(json['frontend_urls'])
          : null,
      otherEvents: json['other_events'] is List
          ? (json['other_events'] as List)
              .whereType<Map>()
              .map((x) => OtherEvent.fromJson(Map<String, dynamic>.from(x)))
              .toList()
          : const [],
      impactedLocCount: (json['impacted_loc_count'] as num?)?.toInt(),
      locCount: (json['loc_count'] as num?)?.toInt(),
    );
  }
}

class ClimateRegion {
  final Map<String, dynamic>? place;
  final ClimateBounds? bounds;
  final ClimateCentre? centre;

  ClimateRegion({this.place, this.bounds, this.centre});

  factory ClimateRegion.fromJson(Map<String, dynamic> json) {
    return ClimateRegion(
      place: json['place'] is Map
          ? Map<String, dynamic>.from(json['place'])
          : null,
      bounds: json['bounds'] is Map
          ? ClimateBounds.fromJson(Map<String, dynamic>.from(json['bounds']))
          : null,
      centre: json['centre'] is Map
          ? ClimateCentre.fromJson(Map<String, dynamic>.from(json['centre']))
          : null,
    );
  }
}

class ClimateBounds {
  final double north;
  final double south;
  final double west;
  final double east;

  ClimateBounds({
    required this.north,
    required this.south,
    required this.west,
    required this.east,
  });

  factory ClimateBounds.fromJson(Map<String, dynamic> json) {
    return ClimateBounds(
      north: (json['north'] as num).toDouble(),
      south: (json['south'] as num).toDouble(),
      west: (json['west'] as num).toDouble(),
      east: (json['east'] as num).toDouble(),
    );
  }
}

class ClimateCentre {
  final double lat;
  final double lng;

  ClimateCentre({required this.lat, required this.lng});

  factory ClimateCentre.fromJson(Map<String, dynamic> json) {
    return ClimateCentre(
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
    );
  }
}

class TopSignal {
  final String variable;
  final int days;
  final String tail; // wet, dry, cold
  final double? returnPeriod;
  final double? maxReturnPeriod;
  final double? forecast;
  final int? cellsWithEstimate;
  final int? cells50Plus;

  TopSignal({
    required this.variable,
    required this.days,
    required this.tail,
    this.returnPeriod,
    this.maxReturnPeriod,
    this.forecast,
    this.cellsWithEstimate,
    this.cells50Plus,
  });

  double? get effectiveReturnPeriod => returnPeriod ?? maxReturnPeriod;

  factory TopSignal.fromJson(Map<String, dynamic> json) {
    return TopSignal(
      variable: (json['variable'] ?? '').toString(),
      days: json['days'] is int
          ? json['days']
          : int.tryParse(json['days']?.toString() ?? '1') ?? 1,
      tail: (json['tail'] ?? 'wet').toString(),
      returnPeriod: (json['return_period'] as num?)?.toDouble(),
      maxReturnPeriod: (json['max_return_period'] as num?)?.toDouble(),
      forecast: (json['forecast'] as num?)?.toDouble(),
      cellsWithEstimate: (json['cells_with_estimate'] as num?)?.toInt(),
      cells50Plus: (json['cells_50_plus'] as num?)?.toInt(),
    );
  }
}

class OtherEvent {
  final String eventId;
  final String? date;

  OtherEvent({required this.eventId, this.date});

  factory OtherEvent.fromJson(Map<String, dynamic> json) {
    return OtherEvent(
      eventId: (json['event_id'] ?? '').toString(),
      date: json['date']?.toString(),
    );
  }
}

class ClimateMeta {
  final String? initialization;
  final String? windowStart;
  final Map<String, MetaVariable> variables;
  final Map<String, MetaLayer> layers;
  final List<ReturnPeriodBand> returnPeriodBands;
  final Map<String, dynamic>? caveats;

  ClimateMeta({
    this.initialization,
    this.windowStart,
    required this.variables,
    required this.layers,
    required this.returnPeriodBands,
    this.caveats,
  });

  factory ClimateMeta.fromJson(Map<String, dynamic> json) {
    final vars = <String, MetaVariable>{};
    if (json['variables'] is Map) {
      (json['variables'] as Map).forEach((k, v) {
        if (v is Map) {
          vars[k.toString()] =
              MetaVariable.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }

    final lyrs = <String, MetaLayer>{};
    if (json['layers'] is Map) {
      (json['layers'] as Map).forEach((k, v) {
        if (v is Map) {
          lyrs[k.toString()] = MetaLayer.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }

    final bands = <ReturnPeriodBand>[];
    if (json['return_period_bands'] is List) {
      for (final b in json['return_period_bands']) {
        if (b is Map) {
          bands.add(ReturnPeriodBand.fromJson(Map<String, dynamic>.from(b)));
        }
      }
    }

    return ClimateMeta(
      initialization: json['initialization']?.toString(),
      windowStart: json['window_start']?.toString(),
      variables: vars,
      layers: lyrs,
      returnPeriodBands: bands,
      caveats: json['caveats'] is Map
          ? Map<String, dynamic>.from(json['caveats'])
          : null,
    );
  }
}

class MetaVariable {
  final String label;
  final String what;
  final String units;
  final List<Color> ramp;
  final double lo;
  final dynamic hi; // double or Map<String, double>
  final dynamic floor; // double or Map<String, double> or null
  final String tail;
  final bool soil;

  MetaVariable({
    required this.label,
    required this.what,
    required this.units,
    required this.ramp,
    required this.lo,
    required this.hi,
    this.floor,
    required this.tail,
    this.soil = false,
  });

  factory MetaVariable.fromJson(Map<String, dynamic> json) {
    final rawRamp = json['ramp'] as List?;
    final rampCols = <Color>[];
    if (rawRamp != null) {
      for (final hex in rawRamp) {
        final c = parseClimateHexColor(hex.toString());
        if (c != null) rampCols.add(c);
      }
    }

    return MetaVariable(
      label: (json['label'] ?? '').toString(),
      what: (json['what'] ?? '').toString(),
      units: (json['units'] ?? '').toString(),
      ramp: rampCols.isNotEmpty
          ? rampCols
          : [Colors.yellow, Colors.orange, Colors.red],
      lo: (json['lo'] as num?)?.toDouble() ?? 0.0,
      hi: json['hi'],
      floor: json['floor'],
      tail: (json['tail'] ?? 'wet').toString(),
      soil: json['soil'] == true,
    );
  }

  double getHiForDays(int days) {
    if (hi is Map) {
      final map = hi as Map;
      final val = map[days.toString()] ?? map[days];
      if (val is num) return val.toDouble();
    } else if (hi is num) {
      return (hi as num).toDouble();
    }
    return 100.0;
  }

  double? getFloorForDays(int days) {
    if (floor is Map) {
      final map = floor as Map;
      final val = map[days.toString()] ?? map[days];
      if (val is num) return val.toDouble();
      return null;
    } else if (floor is num) {
      return (floor as num).toDouble();
    }
    return null;
  }
}

class LayerColourRange {
  final double? lo;
  final double? hi;
  final double? floor;

  const LayerColourRange({this.lo, this.hi, this.floor});

  factory LayerColourRange.fromJson(Map<String, dynamic> json) {
    return LayerColourRange(
      lo: (json['lo'] as num?)?.toDouble(),
      hi: (json['hi'] as num?)?.toDouble(),
      floor: (json['floor'] as num?)?.toDouble(),
    );
  }
}

class MetaLayer {
  final String variable;
  final int days;
  final String kind;
  final List<Color> bandColours;
  final List<double> bandLandShare;
  final LayerColourRange? colourRange;

  MetaLayer({
    required this.variable,
    required this.days,
    required this.kind,
    required this.bandColours,
    required this.bandLandShare,
    this.colourRange,
  });

  factory MetaLayer.fromJson(Map<String, dynamic> json) {
    final rawBands = json['band_colours'] as List?;
    final bandCols = <Color>[];
    if (rawBands != null) {
      for (final hex in rawBands) {
        final c = parseClimateHexColor(hex.toString());
        if (c != null) bandCols.add(c);
      }
    }

    final shares = <double>[];
    if (json['stats'] is Map && json['stats']['band_land_share'] is List) {
      for (final s in json['stats']['band_land_share']) {
        if (s is num) shares.add(s.toDouble());
      }
    }

    final cr = json['colour_range'] is Map
        ? LayerColourRange.fromJson(
            Map<String, dynamic>.from(json['colour_range']))
        : null;

    return MetaLayer(
      variable: (json['variable'] ?? '').toString(),
      days: json['days'] is int
          ? json['days']
          : int.tryParse(json['days']?.toString() ?? '1') ?? 1,
      kind: (json['kind'] ?? '').toString(),
      bandColours: bandCols,
      bandLandShare: shares,
      colourRange: cr,
    );
  }
}

class ReturnPeriodBand {
  final String label;
  final double lo;
  final double hi;

  ReturnPeriodBand({
    required this.label,
    required this.lo,
    required this.hi,
  });

  factory ReturnPeriodBand.fromJson(Map<String, dynamic> json) {
    return ReturnPeriodBand(
      label: (json['label'] ?? '').toString(),
      lo: (json['lo'] as num?)?.toDouble() ?? 10.0,
      hi: (json['hi'] as num?)?.toDouble() ?? 100.0,
    );
  }
}

class RegionGrid {
  final String run;
  final int rows;
  final int cols;
  final List<double> lat;
  final List<double> lon;
  final ClimateBounds bounds;
  final List<int> land;
  final Map<String, dynamic> v; // variable -> days -> { f, r, rd }

  RegionGrid({
    required this.run,
    required this.rows,
    required this.cols,
    required this.lat,
    required this.lon,
    required this.bounds,
    required this.land,
    required this.v,
  });

  factory RegionGrid.fromJson(Map<String, dynamic> json) {
    return RegionGrid(
      run: (json['run'] ?? '').toString(),
      rows: (json['rows'] as num).toInt(),
      cols: (json['cols'] as num).toInt(),
      lat: (json['lat'] as List).map((x) => (x as num).toDouble()).toList(),
      lon: (json['lon'] as List).map((x) => (x as num).toDouble()).toList(),
      bounds: ClimateBounds.fromJson(
          Map<String, dynamic>.from(json['bounds'] as Map)),
      land: (json['land'] as List).map((x) => (x as num).toInt()).toList(),
      v: json['v'] is Map
          ? Map<String, dynamic>.from(json['v'])
          : const {},
    );
  }
}

class ClimateImpacts {
  final int impactedLocCount;
  final int locCount;
  final Map<String, dynamic>? impactSummary;
  final List<ClimateLocationFeature> locations;
  final bool failed;

  ClimateImpacts({
    required this.impactedLocCount,
    required this.locCount,
    this.impactSummary,
    required this.locations,
    this.failed = false,
  });

  factory ClimateImpacts.fromJson(Map<String, dynamic> json) {
    final locs = <ClimateLocationFeature>[];
    if (json['ui_data'] is Map && json['ui_data']['features'] is List) {
      for (final f in json['ui_data']['features']) {
        if (f is Map) {
          locs.add(
              ClimateLocationFeature.fromJson(Map<String, dynamic>.from(f)));
        }
      }
    }

    return ClimateImpacts(
      impactedLocCount: (json['impacted_loc_count'] as num?)?.toInt() ?? 0,
      locCount: (json['loc_count'] as num?)?.toInt() ?? 0,
      impactSummary: json['impact_summary'] is Map
          ? Map<String, dynamic>.from(json['impact_summary'])
          : null,
      locations: locs,
      failed: false,
    );
  }
}

class ClimateLocationFeature {
  final String locationId;
  final String locationName;
  final String? city;
  final String? state;
  final String? country;
  final String? impactLevel; // high, moderate, low, null
  final double? returnPeriod;
  final TopSignal? worst;
  final List<TopSignal> signals;
  final double lat;
  final double lng;
  final Map<String, dynamic>? cell;
  final Map<String, dynamic>? grid;

  ClimateLocationFeature({
    required this.locationId,
    required this.locationName,
    this.city,
    this.state,
    this.country,
    this.impactLevel,
    this.returnPeriod,
    this.worst,
    required this.signals,
    required this.lat,
    required this.lng,
    this.cell,
    this.grid,
  });

  factory ClimateLocationFeature.fromJson(Map<String, dynamic> json) {
    final props = json['properties'] is Map
        ? Map<String, dynamic>.from(json['properties'])
        : <String, dynamic>{};
    final geom = json['geometry'] is Map
        ? Map<String, dynamic>.from(json['geometry'])
        : <String, dynamic>{};
    final coords = geom['coordinates'] as List? ?? [0.0, 0.0];

    final sigs = <TopSignal>[];
    if (props['signals'] is List) {
      for (final s in props['signals']) {
        if (s is Map) {
          sigs.add(TopSignal.fromJson(Map<String, dynamic>.from(s)));
        }
      }
    }

    return ClimateLocationFeature(
      locationId: (props['location_id'] ?? '').toString(),
      locationName: (props['location_name'] ?? 'Location').toString(),
      city: props['city']?.toString(),
      state: props['state']?.toString(),
      country: props['country']?.toString(),
      impactLevel: props['impact_level']?.toString(),
      returnPeriod: (props['return_period'] as num?)?.toDouble(),
      worst: props['worst'] is Map
          ? TopSignal.fromJson(Map<String, dynamic>.from(props['worst']))
          : null,
      signals: sigs,
      lat: (coords.length > 1 ? (coords[1] as num).toDouble() : 0.0),
      lng: (coords.isNotEmpty ? (coords[0] as num).toDouble() : 0.0),
      cell: props['cell'] is Map
          ? Map<String, dynamic>.from(props['cell'])
          : null,
      grid: props['grid'] is Map
          ? Map<String, dynamic>.from(props['grid'])
          : null,
    );
  }
}

Color? parseClimateHexColor(String hex) {
  try {
    var cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      cleaned = 'FF$cleaned';
    }
    return Color(int.parse(cleaned, radix: 16));
  } catch (_) {
    return null;
  }
}
