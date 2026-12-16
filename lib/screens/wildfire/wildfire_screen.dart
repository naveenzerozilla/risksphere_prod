import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../design_system/components/custom_drawer.dart';
import 'geotiff_decoder.dart';
import 'widgets/wildfire_cards.dart';
import 'widgets/wildfire_chart_widget.dart';
import 'widgets/wildfire_map_overlays.dart';
import 'wildfire_geometry.dart';
import 'wildfire_service.dart';
import 'wildfire_tile_providers.dart';

class WildfireScreen extends StatefulWidget {
  final WildfireEvent? initialEvent;
  final String? initialEventId;
  final String? initialEventName;

  const WildfireScreen({
    super.key,
    this.initialEvent,
    this.initialEventId,
    this.initialEventName,
  });

  @override
  State<WildfireScreen> createState() => _WildfireScreenState();
}

class _WildfireScreenState extends State<WildfireScreen> {
  static const String _prefBasemapKey = 'wildfire.basemap';
  static const String _prefFireViewKey = 'wildfire.fireView';
  static const String _prefOldHotspotViewKey = 'wildfire.hotspotView';
  static const String _prefScaleUnitKey = 'wildfire.scaleUnit';
  static const Set<String> _knownHeatKeys = {
    'low',
    'medium',
    'high',
    'very_high',
  };

  // Events & selection
  List<WildfireEvent> _events = [];
  WildfireEvent? _selectedEvent;
  FireCluster? _selectedCluster;
  FireHotspot? _tappedHotspot;
  bool _isLoadingEvents = true;
  bool _isLoadingFiles = false;
  bool _isLoadingImpacts = false;
  bool _impactsFailed = false;
  bool _isLoadingBurnFile = false;

  // Tabs: 0 = Overview, 1 = Impacted Locations
  int _selectedTab = 0;

  // Map & camera state
  GoogleMapController? _mapController;
  MapType _currentMapType = MapType.hybrid;
  bool _isBasemapListOpen = false;
  bool _isMapKeyOpen = false;
  bool _isFullScreen = false;
  bool _useImperialScale = false;
  double _currentZoom = 11.0;
  double _cameraLat = 37.5;
  double _cameraLng = -119.9;
  bool _pendingFitBounds = false;

  // Layer toggles (reset on open per Section 4, 5 & 19)
  bool _showFireHotspots = true;
  WildfireColorKey _colorKey = WildfireColorKey.confidence;
  WildfirePeriod _period = WildfirePeriod.latestPass;
  bool _showLocations = false;
  bool _showAreasAround = false;
  Set<String> _hiddenHeatLevels = {};

  // Loaded data for active event
  List<FireCluster> _clusters = [];
  List<FireHotspot> _hotspots = [];
  String _newestDayYmd = '';
  String _firstDayYmd = '';
  GeoTiffRaster? _confidenceRaster;
  GeoTiffRaster? _burnRaster;
  Uint8List? _burnFireMask;
  BytesMapBitmap? _burnOverlayBitmap;
  ConfidenceGrid? _confidenceGrid;
  List<ConfidenceEdgeSegment> _confidenceEdges = [];
  ConfidenceGrid? _allDaysConfidenceGrid;
  List<ConfidenceEdgeSegment> _allDaysConfidenceEdges = [];
  List<WildfireLocation> _impactedLocations = [];
  List<HexPolygon> _hexPolygons = [];
  int _impactedLocCount = 0;
  int _locCount = 0;

  // Google Maps primitives
  Set<Polygon> _polygons = {};
  Set<Polyline> _polylines = {};
  Set<Marker> _markers = {};
  Set<TileOverlay> _tileOverlays = {};
  Set<GroundOverlay> _groundOverlays = {};

  // Icon caches
  final Map<String, BitmapDescriptor> _iconCache = {};

  @override
  void initState() {
    super.initState();
    _initPrefsAndLoad();
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _initPrefsAndLoad() async {
    await _loadDevicePrefs();
    await _loadEvents();
  }

  Future<void> _loadDevicePrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // Basemap preference (Section 3.3)
      final savedBasemap = prefs.getString(_prefBasemapKey);
      if (savedBasemap != null) {
        final match = kBasemapOptions.where((o) => o.key == savedBasemap);
        if (match.isNotEmpty) {
          _currentMapType = match.first.mapType;
        }
      }

      // Scale unit preference (Section 3.4)
      _useImperialScale = prefs.getString(_prefScaleUnitKey) == 'imperial';

      // Heat settings only from wildfire.fireView (Section 5)
      String? fireViewRaw = prefs.getString(_prefFireViewKey);
      if (fireViewRaw == null || fireViewRaw.isEmpty) {
        fireViewRaw = prefs.getString(_prefOldHotspotViewKey);
      }
      if (fireViewRaw != null && fireViewRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(fireViewRaw);
          if (decoded is Map) {
            final rawHidden = decoded['hidden'];
            if (rawHidden is List) {
              _hiddenHeatLevels = rawHidden
                  .map((e) => e.toString())
                  .where((k) => _knownHeatKeys.contains(k))
                  .toSet();
            }
          }
        } catch (_) {
          _hiddenHeatLevels = {};
        }
      }
    } catch (e) {
      debugPrint('Error loading wildfire prefs: $e');
    }
  }

  Future<void> _saveBasemapPref(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefBasemapKey, key);
    } catch (_) {}
  }

  Future<void> _saveFireViewPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefFireViewKey,
        jsonEncode({
          'hidden': _hiddenHeatLevels.toList(),
        }),
      );
    } catch (_) {}
  }

  Future<void> _saveScaleUnitPref() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefScaleUnitKey,
        _useImperialScale ? 'imperial' : 'metric',
      );
    } catch (_) {}
  }

  Future<void> _loadEvents() async {
    setState(() => _isLoadingEvents = true);
    try {
      final targetId = widget.initialEventId ?? widget.initialEvent?.id;
      final targetName =
          widget.initialEventName ?? widget.initialEvent?.eventName;

      final List<WildfireEvent> loaded =
          await WildfireService.fetchWildfireEvents();

      if (!mounted) return;

      WildfireEvent? target;
      if (targetId != null && targetId.isNotEmpty) {
        for (final e in loaded) {
          if (e.id.toLowerCase() == targetId.toLowerCase()) {
            target = e;
            break;
          }
        }
        // If not in the list, load via single-event API (Section 2.1)
        target ??= await WildfireService.fetchSingleEventApi(targetId);
      }

      if (target == null && targetName != null && targetName.isNotEmpty) {
        final tLower = targetName.toLowerCase();
        for (final e in loaded) {
          if (e.eventName.toLowerCase() == tLower ||
              e.eventName.toLowerCase().contains(tLower)) {
            target = e;
            break;
          }
        }
      }

      target ??= widget.initialEvent;
      if (target == null && loaded.isNotEmpty) {
        target = loaded.first;
      }

      if (target != null && !loaded.any((e) => e.id == target!.id)) {
        loaded.insert(0, target);
      }

      if (!mounted) return;
      setState(() {
        _events = loaded;
        _isLoadingEvents = false;
      });

      if (target != null) {
        await _selectEvent(target);
      }
    } catch (e) {
      debugPrint('Error loading wildfire events: $e');
      if (mounted) setState(() => _isLoadingEvents = false);
    }
  }

  Future<void> _selectEvent(WildfireEvent event) async {
    setState(() {
      _selectedEvent = event;
      _selectedCluster = null;
      _tappedHotspot = null;
      _period = WildfirePeriod.latestPass;
      _isLoadingFiles = true;
      _isLoadingImpacts = true;
      _impactsFailed = false;
      _isLoadingBurnFile = event.burnSeverityStatus.toLowerCase() == 'ready' &&
          (event.burnSeverityUrl ?? '').isNotEmpty;
      _clusters = [];
      _hotspots = [];
      _newestDayYmd = event.hotspotSummary?.newestDay.isNotEmpty == true
          ? event.hotspotSummary!.newestDay
          : event.lastDetectedDate;
      _firstDayYmd = '';
      _confidenceRaster = null;
      _burnRaster = null;
      _burnFireMask = null;
      _burnOverlayBitmap = null;
      _confidenceGrid = null;
      _confidenceEdges = [];
      _allDaysConfidenceGrid = null;
      _allDaysConfidenceEdges = [];
      _impactedLocations = [];
      _hexPolygons = [];
      _impactedLocCount = event.impactedLocCount;
      _locCount = event.locCount;
      _polygons = {};
      _polylines = {};
      _markers = {};
      _tileOverlays = {};
      _groundOverlays = {};
      _pendingFitBounds = true;
      _cameraLat = event.centroidLat ?? 37.5;
      _cameraLng = event.centroidLng ?? -119.9;
      _currentZoom = event.hasCentroid ? 13.0 : 6.0;
    });

    // Fit map immediately when opening fire (Section 2.2)
    _fitMapToEvent(event);

    // Fetch all files & impacts in parallel
    final perimFuture = (event.firePerimeterUrl ?? '').isNotEmpty
        ? WildfireService.fetchFirePerimeter(event.firePerimeterUrl!)
        : Future.value(<FireCluster>[]);

    final hotspotsFuture = (event.fireHotspotsUrl ?? '').isNotEmpty
        ? WildfireService.fetchFireHotspots(event.fireHotspotsUrl!)
        : Future.value(<FireHotspot>[]);

    final confFuture = (event.fireConfidenceStatus.toLowerCase() == 'ready' &&
            (event.fireConfidenceUrl ?? '').isNotEmpty)
        ? WildfireService.fetchAndDecodeGeoTiff(event.fireConfidenceUrl!)
        : Future.value(null);

    final burnFuture = (event.burnSeverityStatus.toLowerCase() == 'ready' &&
            (event.burnSeverityUrl ?? '').isNotEmpty)
        ? WildfireService.fetchAndDecodeGeoTiff(event.burnSeverityUrl!)
        : Future.value(null);

    final impactsFuture = WildfireService.fetchWildfireImpactsFull(
      event.id,
    );

    final results = await Future.wait([
      perimFuture,
      hotspotsFuture,
      confFuture,
      burnFuture,
      impactsFuture,
    ]);

    if (!mounted || _selectedEvent?.id != event.id) return;

    final clusters = results[0] as List<FireCluster>;
    final hotspots = results[1] as List<FireHotspot>;
    final confRaster = results[2] as GeoTiffRaster?;
    final burnRaster = results[3] as GeoTiffRaster?;
    final impacts = results[4] as WildfireImpactsResult;

    // Fallback clusters from event document if GeoJSON returned empty
    List<FireCluster> finalClusters = clusters;
    if (finalClusters.isEmpty && event.docClusters.isNotEmpty) {
      finalClusters = [
        for (int i = 0; i < event.docClusters.length; i++)
          FireCluster(
            clusterRank: i + 1,
            areaKm2: (event.docClusters[i]['area_km2'] as num?)?.toDouble() ?? 0.0,
            areaHa: ((event.docClusters[i]['area_km2'] as num?)?.toDouble() ?? 0.0) * 100.0,
            maxConfidence: (event.docClusters[i]['max_confidence'] as num?)?.toInt(),
            confidenceLabel: WildfireService
                    .confidenceLevels[
                        (event.docClusters[i]['max_confidence'] as num?)?.toInt()]
                    ?.label ??
                '—',
            maxFrpMw: (event.docClusters[i]['max_frp_mw'] as num?)?.toDouble() ?? 0.0,
            firstSeenDate: (event.docClusters[i]['first_seen_date'] ?? '').toString(),
            lastSeenDate: (event.docClusters[i]['last_seen_date'] ?? '').toString(),
            centroidLat: (event.docClusters[i]['lat'] as num?)?.toDouble() ??
                (event.centroidLat ?? 37.5),
            centroidLng: (event.docClusters[i]['lng'] as num?)?.toDouble() ??
                (event.centroidLng ?? -119.9),
            polygonRings: const [],
          ),
      ];
    }

    final perimeterPolygons = finalClusters
        .where((c) => c.polygonRings.isNotEmpty)
        .expand((c) => c.polygonRings)
        .toList();

    final confGrid = buildConfidenceGrid(
      raster: confRaster,
      hotspots: hotspots,
      perimeterPolygons: perimeterPolygons,
    );
    final confEdges = confGrid != null
        ? traceConfidenceEdges(confGrid)
        : <ConfidenceEdgeSegment>[];

    // All days outline: unmasked hotspot grid (Section 19.4)
    final allDaysConfGrid = hotspots.isNotEmpty
        ? buildConfidenceGrid(
            raster: null,
            hotspots: hotspots,
            perimeterPolygons: const [],
          )
        : confGrid;
    final allDaysConfEdges = allDaysConfGrid != null
        ? traceConfidenceEdges(allDaysConfGrid)
        : confEdges;

    // Newest day & earliest first-seen day among hotspots
    String newestDay = '';
    String firstDay = '';
    for (final h in hotspots) {
      if (h.seenDay.compareTo(newestDay) > 0) newestDay = h.seenDay;
      final fd = h.firstBurnedDay;
      if (fd.isNotEmpty && (firstDay.isEmpty || fd.compareTo(firstDay) < 0)) {
        firstDay = fd;
      }
    }
    if (newestDay.isEmpty) {
      newestDay = event.hotspotSummary?.newestDay.isNotEmpty == true
          ? event.hotspotSummary!.newestDay
          : event.lastDetectedDate;
    }
    if (firstDay.isEmpty) {
      firstDay = event.firstDetectedDate.length >= 10
          ? event.firstDetectedDate.substring(0, 10)
          : newestDay;
    }

    // Sample Burn for every impacted location (Section 13)
    final sampledLocations = impacts.locations.map((loc) {
      final res = WildfireService.sampleSite(
        distanceKm: loc.distanceKm,
        burnSeverityStatus: event.burnSeverityStatus,
        postDates: event.burnSeverityPostDates,
        lat: loc.lat,
        lng: loc.lng,
        burnRaster: burnRaster,
      );
      return loc.copyWith(burnResult: res);
    }).toList();

    // Compute 1 km near-fire mask and Burn GroundOverlay PNG in background isolate
    Uint8List? burnMask;
    BytesMapBitmap? burnOverlayBitmap;
    if (burnRaster != null) {
      final effectivePolys = perimeterPolygons.isNotEmpty
          ? perimeterPolygons
          : (hotspots.isNotEmpty
              ? [
                  for (final h in hotspots)
                    [
                      [
                        LatLng(h.lat - 0.001684, h.lng - 0.001684),
                        LatLng(h.lat + 0.001684, h.lng - 0.001684),
                        LatLng(h.lat + 0.001684, h.lng + 0.001684),
                        LatLng(h.lat - 0.001684, h.lng + 0.001684),
                        LatLng(h.lat - 0.001684, h.lng - 0.001684),
                      ]
                    ]
                ]
              : const <List<List<LatLng>>>[]);

      double? minLat, maxLat, minLng, maxLng;
      if (hotspots.isNotEmpty) {
        for (final h in hotspots) {
          if (minLat == null || h.lat < minLat) minLat = h.lat;
          if (maxLat == null || h.lat > maxLat) maxLat = h.lat;
          if (minLng == null || h.lng < minLng) minLng = h.lng;
          if (maxLng == null || h.lng > maxLng) maxLng = h.lng;
        }
        if (minLat != null) {
          minLat -= 0.003;
          maxLat = maxLat! + 0.003;
          minLng = minLng! - 0.003;
          maxLng = maxLng! + 0.003;
        }
      } else if (event.hasBbox) {
        minLng = event.bbox[0];
        minLat = event.bbox[1];
        maxLng = event.bbox[2];
        maxLat = event.bbox[3];
      }

      final assets = await compute(
        _computeBurnAssetsIsolate,
        _BurnAssetsArgs(
          raster: burnRaster,
          perimeterPolygons: effectivePolys,
          minLat: minLat,
          maxLat: maxLat,
          minLng: minLng,
          maxLng: maxLng,
        ),
      );
      if (!mounted || _selectedEvent?.id != event.id) return;
      burnMask = assets.mask;
      if (assets.pngBytes != null && assets.pngBytes!.isNotEmpty) {
        burnOverlayBitmap = BitmapDescriptor.bytes(
          assets.pngBytes!,
          bitmapScaling: MapBitmapScaling.none,
        );
      }
    }

    setState(() {
      _clusters = finalClusters;
      _hotspots = hotspots;
      _newestDayYmd = newestDay;
      _firstDayYmd = firstDay;
      _confidenceRaster = confRaster;
      _burnRaster = burnRaster;
      _burnFireMask = burnMask;
      _burnOverlayBitmap = burnOverlayBitmap;
      _confidenceGrid = confGrid;
      _confidenceEdges = confEdges;
      _allDaysConfidenceGrid = allDaysConfGrid;
      _allDaysConfidenceEdges = allDaysConfEdges;
      _impactedLocations = sampledLocations;
      _hexPolygons = impacts.hexes;
      _impactedLocCount = impacts.impactedLocCount;
      _locCount = impacts.locCount;
      _impactsFailed = impacts.failed;
      _isLoadingImpacts = false;
      _isLoadingBurnFile = false;
      _isLoadingFiles = false;
    });

    await _rebuildMapElements();
  }

  static _BurnAssetsResult _computeBurnAssetsIsolate(_BurnAssetsArgs args) {
    final mask = args.perimeterPolygons.isNotEmpty
        ? computeNearFireMask(args.raster, args.perimeterPolygons)
        : null;
    final pngBytes = BurnTileProvider.renderGroundOverlayPng(
      raster: args.raster,
      fireMask: mask,
      minLat: args.minLat,
      maxLat: args.maxLat,
      minLng: args.minLng,
      maxLng: args.maxLng,
    );
    return _BurnAssetsResult(mask: mask, pngBytes: pngBytes);
  }

  void _fitMapToEvent(WildfireEvent event) {
    if (_mapController == null || !_pendingFitBounds) return;
    try {
      if (event.hasBbox) {
        final bounds = LatLngBounds(
          southwest: LatLng(event.bbox[1], event.bbox[0]),
          northeast: LatLng(event.bbox[3], event.bbox[2]),
        );
        _mapController!
            .animateCamera(CameraUpdate.newLatLngBounds(bounds, 40))
            .then((_) async {
          if (!mounted || _mapController == null) return;
          final z = await _mapController!.getZoomLevel();
          // Zoom no closer than 13 (Section 2.2)
          if (z > 13.0) {
            await _mapController!.moveCamera(CameraUpdate.zoomTo(13.0));
          }
        });
      } else if (event.hasCentroid) {
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(event.centroidLat!, event.centroidLng!),
            13.0,
          ),
        );
      } else {
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(const LatLng(37.5, -119.9), 6.0),
        );
      }
    } catch (e) {
      debugPrint('Error fitting map bounds: $e');
    }
  }

  bool get _zoomedIn {
    final squareWidth =
        kViirsSquareDeg * 256.0 * math.pow(2.0, _currentZoom) / 360.0;
    return squareWidth >= 14.0;
  }

  double get _metresPerPoint {
    final latRad = _cameraLat * math.pi / 180.0;
    return 156543.03392 * math.cos(latRad) / math.pow(2.0, _currentZoom);
  }

  double get _hotspotRadius {
    final mpp = _metresPerPoint;
    if (mpp <= 0 || !mpp.isFinite) return 3.0;
    return (375.0 / mpp * 0.3).clamp(2.5, 6.0);
  }

  bool get _hasConfidenceData =>
      _confidenceRaster != null || _confidenceGrid != null;

  bool get _hasHotspotsData => _hotspots.isNotEmpty;

  bool get _hasBurnData =>
      _selectedEvent?.burnSeverityStatus.toLowerCase() == 'ready' &&
      (_isLoadingBurnFile || _burnRaster != null);

  bool get _hasAnyFireData =>
      _clusters.isNotEmpty || _hasConfidenceData || _hasHotspotsData || _hasBurnData;

  List<List<List<LatLng>>> get _perimeterPolygons => _clusters
      .where((c) => c.polygonRings.isNotEmpty)
      .expand((c) => c.polygonRings)
      .toList();

  ConfidenceGrid? get _activeConfidenceGrid =>
      (_period == WildfirePeriod.allDays && _allDaysConfidenceGrid != null)
          ? _allDaysConfidenceGrid
          : _confidenceGrid;

  List<ConfidenceEdgeSegment> get _activeConfidenceEdges =>
      (_period == WildfirePeriod.allDays && _allDaysConfidenceEdges.isNotEmpty)
          ? _allDaysConfidenceEdges
          : _confidenceEdges;

  String get _latestPassPeriodLine {
    final newestLabel = WildfireService.dayText(_newestDayYmd);
    return newestLabel.isNotEmpty ? 'Latest pass · $newestLabel' : 'Latest pass';
  }

  String get _periodLine {
    if (_period == WildfirePeriod.latestPass) return _latestPassPeriodLine;
    final newestLabel = WildfireService.dayText(_newestDayYmd);
    final firstLabel = WildfireService.dayText(_firstDayYmd);
    if (firstLabel.isNotEmpty && newestLabel.isNotEmpty) {
      if (_firstDayYmd != _newestDayYmd && firstLabel != newestLabel) {
        return 'All days · $firstLabel – $newestLabel';
      }
      return 'All days · to $newestLabel';
    }
    if (newestLabel.isNotEmpty) {
      return 'All days · to $newestLabel';
    }
    return 'All days';
  }

  List<FireHotspot> _visibleHotspots() {
    final cutoffs = _selectedEvent?.hotspotSummary?.levelsMw;
    return _hotspots.where((h) {
      if (_colorKey == WildfireColorKey.heat) {
        final spec = h.levelSpec(cutoffs: cutoffs);
        if (_hiddenHeatLevels.contains(spec.key)) return false;
      }
      return true;
    }).toList();
  }

  Set<String> _presentAgeBands() {
    final set = <String>{};
    for (final h in _hotspots) {
      final age = computeAgeDays(h.firstBurnedDay, _newestDayYmd);
      set.add(ageBandForDays(age).key);
    }
    return set;
  }

  Future<BitmapDescriptor> _getDotIcon({
    required Color fillColor,
    required double radiusPt,
    required Color borderColor,
    required double borderPt,
  }) async {
    final key =
        'dot_${fillColor.toARGB32()}_${radiusPt.toStringAsFixed(2)}_${borderColor.toARGB32()}_${borderPt.toStringAsFixed(2)}';
    if (_iconCache.containsKey(key)) return _iconCache[key]!;

    const double scale = 2.0; // crisp retina rendering
    final double r = radiusPt * scale;
    final double b = borderPt * scale;
    final int size = ((r + b) * 2 + 4).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = Offset(size / 2.0, size / 2.0);

    if (fillColor.a > 0) {
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = fillColor
          ..style = PaintingStyle.fill,
      );
    }
    if (b > 0 && borderColor.a > 0) {
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = borderColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = b,
      );
    }

    final img = await recorder.endRecording().toImage(size, size);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final desc = BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      imagePixelRatio: scale,
    );
    _iconCache[key] = desc;
    return desc;
  }

  Future<BitmapDescriptor> _getClusterPin(int rank) async {
    final key = 'pin_$rank';
    if (_iconCache.containsKey(key)) return _iconCache[key]!;

    const double scale = 2.0;
    const double sizePt = 32.0; // 26 pt circle + shadow room
    final int pxSize = (sizePt * scale).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = Offset(pxSize / 2.0, pxSize / 2.0);
    const double radius = 13.0 * scale;

    canvas.drawCircle(
      center.translate(0, 1.5 * scale),
      radius,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.4)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.0),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = const Color(0xFFE03131)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0 * scale,
    );

    final tp = TextPainter(
      text: TextSpan(
        text: '$rank',
        style: TextStyle(
          color: Colors.white,
          fontSize: 13.0 * scale,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));

    final img = await recorder.endRecording().toImage(pxSize, pxSize);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final desc = BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      imagePixelRatio: scale,
    );
    _iconCache[key] = desc;
    return desc;
  }

  Future<void> _rebuildMapElements() async {
    final Set<Polygon> newPolygons = {};
    final Set<Polyline> newPolylines = {};
    final Set<Marker> newMarkers = {};
    final Set<TileOverlay> newTileOverlays = {};
    final Set<GroundOverlay> newGroundOverlays = {};

    final event = _selectedEvent;
    if (event == null) return;

    final bool zoomedIn = _zoomedIn;
    final double baseR = _hotspotRadius;
    final cutoffs = event.hotspotSummary?.levelsMw;

    if (_showFireHotspots && _hasAnyFireData) {
      // 1. Always on: Confidence outlines (or plain #FF4500 perimeter if no confidence & no hotspots)
      final activeEdges = _activeConfidenceEdges;
      if (activeEdges.isNotEmpty) {
        for (int i = 0; i < activeEdges.length; i++) {
          final seg = activeEdges[i];
          final color = WildfireService.confidenceLevels[seg.level]?.color ??
              const Color(0xFFFF922B);
          newPolylines.add(
            Polyline(
              polylineId: PolylineId('conf_edge_${_period.name}_$i'),
              points: [seg.start, seg.end],
              color: color,
              width: 2,
              zIndex: 80 + seg.level,
              consumeTapEvents: false,
            ),
          );
        }
      } else {
        // Plain #FF4500 outline below dots (Section 6.1)
        for (int cIdx = 0; cIdx < _clusters.length; cIdx++) {
          final cluster = _clusters[cIdx];
          for (int rIdx = 0; rIdx < cluster.polygons.length; rIdx++) {
            newPolygons.add(
              Polygon(
                polygonId: PolygonId('plain_perim_${cIdx}_$rIdx'),
                points: cluster.polygons[rIdx],
                fillColor: Colors.transparent,
                strokeColor: WildfireService.hotspotColor,
                strokeWidth: 2,
                zIndex: 1,
                consumeTapEvents: false,
              ),
            );
          }
        }
      }

      // 2. Always on: Cluster pins on top of everything
      for (final cluster in _clusters) {
        if (cluster.centroidLat == 0.0 && cluster.centroidLng == 0.0) continue;
        final icon = await _getClusterPin(cluster.clusterRank);
        newMarkers.add(
          Marker(
            markerId: MarkerId('cluster_pin_${cluster.clusterRank}'),
            position: LatLng(cluster.centroidLat, cluster.centroidLng),
            icon: icon,
            anchor: const Offset(0.5, 0.5),
            zIndexInt: 100,
            onTap: () {
              setState(() {
                _selectedCluster = cluster;
                _tappedHotspot = null;
              });
            },
          ),
        );
      }

      // 3. Per-key hotspot / raster layers (Section 6.3 - 6.8)
      final visible = _visibleHotspots();

      if (_colorKey == WildfireColorKey.burn &&
          _hasBurnData &&
          _burnRaster != null &&
          _burnOverlayBitmap != null &&
          _burnRaster!.south < _burnRaster!.north &&
          _burnRaster!.west < _burnRaster!.east) {
        final rasterHash =
            identityHashCode(_burnRaster) ^ identityHashCode(_burnFireMask);
        newGroundOverlays.add(
          GroundOverlay.fromBounds(
            groundOverlayId: GroundOverlayId('burn_${event.id}_$rasterHash'),
            image: _burnOverlayBitmap!,
            bounds: LatLngBounds(
              southwest: LatLng(_burnRaster!.south, _burnRaster!.west),
              northeast: LatLng(_burnRaster!.north, _burnRaster!.east),
            ),
            transparency: 0.0, // Alpha baked into PNG (191 = 75%, 58 = 23% >1km)
            zIndex: 1,
            clickable: false,
          ),
        );
      }

      if (_colorKey == WildfireColorKey.heat && !zoomedIn && visible.isNotEmpty) {
        // Zoomed-out Heat map (Section 6.6 & 19.5): Latest pass uses newestDay only
        final heatMapHotspots = _period == WildfirePeriod.latestPass
            ? visible.where((h) => h.newestDay).toList()
            : visible;
        if (heatMapHotspots.isNotEmpty) {
          newTileOverlays.add(
            TileOverlay(
              tileOverlayId: TileOverlayId(
                'heat_${event.id}_${_hiddenHeatLevels.join(",")}_${_period.name}_${heatMapHotspots.length}',
              ),
              tileProvider: HeatTileProvider(
                hotspots: heatMapHotspots,
                cutoffs: cutoffs,
              ),
              zIndex: 2,
            ),
          );
        }
      } else {
        for (int i = 0; i < visible.length; i++) {
          final h = visible[i];
          final spec = h.levelSpec(cutoffs: cutoffs);
          final bool fullStrength =
              _period == WildfirePeriod.allDays || h.newestDay;

          if (_colorKey == WildfireColorKey.confidence ||
              _colorKey == WildfireColorKey.burn) {
            // Heat-colour dot (Section 6.4 & 19.5)
            final radius = (zoomedIn ? 4.0 : math.max(2.5, 0.8 * baseR)) +
                spec.dotSizeExtra;
            final dotIcon = await _getDotIcon(
              fillColor:
                  spec.color.withValues(alpha: fullStrength ? 1.0 : 0.35),
              radiusPt: radius,
              borderColor:
                  Colors.white.withValues(alpha: fullStrength ? 0.90 : 0.35),
              borderPt: 1.2,
            );
            newMarkers.add(
              Marker(
                markerId: MarkerId('hs_dot_$i'),
                position: LatLng(h.lat, h.lng),
                icon: dotIcon,
                anchor: const Offset(0.5, 0.5),
                zIndexInt: (fullStrength ? 10 : 5) + spec.index,
                onTap: () => _openHotspotCard(h),
              ),
            );

            // Clear 375m square under each dot when zoomed in (Section 6.4)
            if (zoomedIn) {
              newPolygons.add(
                Polygon(
                  polygonId: PolygonId('hs_clear_sq_$i'),
                  points: _squarePoints(h.lat, h.lng),
                  fillColor: const Color(0x03000000), // ~1% fill to catch taps
                  strokeColor: Colors.transparent,
                  strokeWidth: 0,
                  zIndex: 4,
                  consumeTapEvents: true,
                  onTap: () => _openHotspotCard(h),
                ),
              );
            }
          } else if (_colorKey == WildfireColorKey.heat && zoomedIn) {
            // Heat zoomed in: filled squares + white centre dot (Section 6.5 & 19.5)
            newPolygons.add(
              Polygon(
                polygonId: PolygonId('hs_heat_sq_$i'),
                points: _squarePoints(h.lat, h.lng),
                fillColor:
                    spec.color.withValues(alpha: fullStrength ? 0.78 : 0.32),
                strokeColor:
                    Colors.white.withValues(alpha: fullStrength ? 0.55 : 0.25),
                strokeWidth: 1,
                zIndex: (fullStrength ? 10 : 1) + spec.index,
                consumeTapEvents: true,
                onTap: () => _openHotspotCard(h),
              ),
            );

            final centreIcon = await _getDotIcon(
              fillColor:
                  Colors.white.withValues(alpha: fullStrength ? 1.0 : 0.60),
              radiusPt: 3.0,
              borderColor:
                  Colors.black.withValues(alpha: fullStrength ? 0.45 : 0.27),
              borderPt: 1.0,
            );
            newMarkers.add(
              Marker(
                markerId: MarkerId('hs_heat_dot_$i'),
                position: LatLng(h.lat, h.lng),
                icon: centreIcon,
                anchor: const Offset(0.5, 0.5),
                zIndexInt: (fullStrength ? 30 : 20) + spec.index,
                onTap: () => _openHotspotCard(h),
              ),
            );
          } else if (_colorKey == WildfireColorKey.spread) {
            final ageDays = computeAgeDays(h.firstBurnedDay, _newestDayYmd);
            final band = ageBandForDays(ageDays);

            if (!zoomedIn) {
              // Spread zoomed out: age-band dots (Section 6.7 & 19.5)
              final radius = baseR + 0.5 * spec.index;
              final dotIcon = await _getDotIcon(
                fillColor:
                    band.color.withValues(alpha: fullStrength ? 1.0 : 0.35),
                radiusPt: radius,
                borderColor:
                    Colors.white.withValues(alpha: fullStrength ? 0.85 : 0.35),
                borderPt: 1.2,
              );
              newMarkers.add(
                Marker(
                  markerId: MarkerId('hs_spread_dot_$i'),
                  position: LatLng(h.lat, h.lng),
                  icon: dotIcon,
                  anchor: const Offset(0.5, 0.5),
                  zIndexInt: (fullStrength ? 30 : 5) +
                      band.orderIndex * 4 +
                      spec.index,
                  onTap: () => _openHotspotCard(h),
                ),
              );
            } else {
              // Spread zoomed in: filled age-band squares + white centre dot (Section 6.5 & 19.5)
              newPolygons.add(
                Polygon(
                  polygonId: PolygonId('hs_spread_sq_$i'),
                  points: _squarePoints(h.lat, h.lng),
                  fillColor:
                      band.color.withValues(alpha: fullStrength ? 0.78 : 0.32),
                  strokeColor:
                      Colors.white.withValues(alpha: fullStrength ? 0.55 : 0.25),
                  strokeWidth: 1,
                  zIndex: (fullStrength ? 25 : 1) +
                      band.orderIndex * 4 +
                      spec.index,
                  consumeTapEvents: true,
                  onTap: () => _openHotspotCard(h),
                ),
              );

              final centreIcon = await _getDotIcon(
                fillColor:
                    Colors.white.withValues(alpha: fullStrength ? 1.0 : 0.60),
                radiusPt: 3.0,
                borderColor:
                    Colors.black.withValues(alpha: fullStrength ? 0.45 : 0.27),
                borderPt: 1.0,
              );
              newMarkers.add(
                Marker(
                  markerId: MarkerId('hs_spread_centre_$i'),
                  position: LatLng(h.lat, h.lng),
                  icon: centreIcon,
                  anchor: const Offset(0.5, 0.5),
                  zIndexInt: (fullStrength ? 60 : 40) +
                      band.orderIndex * 4 +
                      spec.index,
                  onTap: () => _openHotspotCard(h),
                ),
              );
            }
          }
        }
      }
    }

    // 4. Areas around them (impact_hexes, Section 11)
    if (_showAreasAround && _hexPolygons.isNotEmpty) {
      for (int i = 0; i < _hexPolygons.length; i++) {
        final hex = _hexPolygons[i];
        final c = WildfireService.getImpactColor(hex.impactLevel);
        newPolygons.add(
          Polygon(
            polygonId: PolygonId('impact_hex_$i'),
            points: hex.points,
            fillColor: c.withValues(alpha: 0.20),
            strokeColor: c,
            strokeWidth: 2,
            zIndex: 2,
          ),
        );
      }
    }

    // 5. Locations (Section 11)
    if (_showLocations && _impactedLocations.isNotEmpty) {
      for (final loc in _impactedLocations) {
        if (loc.lat == 0.0 && loc.lng == 0.0) continue;
        final c = WildfireService.getImpactColor(loc.impactLevel);
        final rank = WildfireService.getImpactRank(loc.impactLevel);
        final icon = await _getDotIcon(
          fillColor: c,
          radiusPt: 6.0,
          borderColor: Colors.white,
          borderPt: 1.5,
        );
        newMarkers.add(
          Marker(
            markerId: MarkerId('site_${loc.locationId}'),
            position: LatLng(loc.lat, loc.lng),
            icon: icon,
            anchor: const Offset(0.5, 0.5),
            zIndexInt: 50 - rank, // worse impact on top
            infoWindow: InfoWindow(
              title: loc.locationName,
              snippet: 'Impact: ${WildfireService.getImpactLabel(loc.impactLevel)}',
            ),
          ),
        );
      }
    }

    if (!mounted) return;
    setState(() {
      _polygons = newPolygons;
      _polylines = newPolylines;
      _markers = newMarkers;
      _tileOverlays = newTileOverlays;
      _groundOverlays = newGroundOverlays;
    });
  }

  List<LatLng> _squarePoints(double lat, double lng) {
    const double half = kViirsSquareDeg / 2.0;
    return [
      LatLng(lat + half, lng - half),
      LatLng(lat + half, lng + half),
      LatLng(lat - half, lng + half),
      LatLng(lat - half, lng - half),
    ];
  }

  void _openHotspotCard(FireHotspot hotspot) {
    setState(() {
      _tappedHotspot = hotspot;
    });
  }

  void _showHottestOnMap() {
    FireHotspot? targetHotspot;
    if (_hotspots.isNotEmpty) {
      if (_period == WildfirePeriod.latestPass) {
        final newest = _hotspots.where((h) => h.newestDay).toList();
        if (newest.isNotEmpty) {
          targetHotspot = newest.first;
          for (final h in newest) {
            if (h.frpMw > targetHotspot!.frpMw) targetHotspot = h;
          }
        }
      } else {
        targetHotspot = _hotspots.first;
        double bestMw = targetHotspot.peakFrpMw > 0
            ? targetHotspot.peakFrpMw
            : targetHotspot.frpMw;
        for (final h in _hotspots) {
          final mw = h.peakFrpMw > 0 ? h.peakFrpMw : h.frpMw;
          if (mw > bestMw) {
            bestMw = mw;
            targetHotspot = h;
          }
        }
      }
    }

    final summaryHottest = _selectedEvent?.hotspotSummary?.hottest;
    if (targetHotspot == null && summaryHottest == null) return;

    // 1. Tick Fire hotspots if off
    if (!_showFireHotspots) {
      _showFireHotspots = true;
    }

    // 2. Find dot nearest target point
    FireHotspot? nearest = targetHotspot;
    if (nearest == null && summaryHottest != null) {
      double bestDistSq = double.infinity;
      for (final h in _hotspots) {
        final dLat = h.lat - summaryHottest.lat;
        final dLng = h.lng - summaryHottest.lng;
        final dSq = dLat * dLat + dLng * dLng;
        if (dSq < bestDistSq) {
          bestDistSq = dSq;
          nearest = h;
        }
      }
    }

    final targetLat = nearest?.lat ?? summaryHottest!.lat;
    final targetLng = nearest?.lng ?? summaryHottest!.lng;
    final targetZoom = math.max(_currentZoom, 14.0);

    // 5. Cancel any pending fit-the-whole-fire zoom
    _pendingFitBounds = false;

    setState(() {
      _currentZoom = targetZoom;
      _cameraLat = targetLat;
      _cameraLng = targetLng;
      if (nearest != null) {
        _tappedHotspot = nearest;
      }
    });

    _mapController?.animateCamera(
      CameraUpdate.newLatLngZoom(LatLng(targetLat, targetLng), targetZoom),
    );
    _rebuildMapElements();
  }

  void _zoomToLocationRow(WildfireLocation loc) {
    _pendingFitBounds = false;
    setState(() {
      if (!_showLocations && _impactedLocations.isNotEmpty) {
        _showLocations = true;
      }
      _cameraLat = loc.lat;
      _cameraLng = loc.lng;
      _currentZoom = 12.0;
    });
    _rebuildMapElements();
    if (_mapController != null && (loc.lat != 0.0 || loc.lng != 0.0)) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(LatLng(loc.lat, loc.lng), 12.0),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = _selectedEvent;
    final String titleName = event?.displayName ?? 'Wildfire';
    final String liveText = WildfireService.formatLiveTimestamp(
      event?.lastUpdateDate,
    );

    return PopScope(
      canPop: !_isMapKeyOpen && !_isBasemapListOpen && !_isFullScreen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_isBasemapListOpen) {
          setState(() => _isBasemapListOpen = false);
        } else if (_isMapKeyOpen) {
          setState(() => _isMapKeyOpen = false);
        } else if (_isFullScreen) {
          setState(() => _isFullScreen = false);
        }
      },
      child: Scaffold(
        drawer: const CustomDrawer(),
        backgroundColor: const Color(0xFF121316),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E2024),
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      titleName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_events.length > 1)
                    PopupMenuButton<WildfireEvent>(
                      icon: const Icon(Icons.arrow_drop_down,
                          color: Colors.white70, size: 22),
                      color: const Color(0xFF25282E),
                      onSelected: _selectEvent,
                      itemBuilder: (ctx) => _events
                          .map((e) => PopupMenuItem<WildfireEvent>(
                                value: e,
                                child: Text(
                                  e.displayName,
                                  style: TextStyle(
                                    color: e.id == event?.id
                                        ? const Color(0xFF38B6FF)
                                        : Colors.white,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
                ],
              ),
              Text(
                liveText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60, fontSize: 11),
              ),
            ],
          ),
        ),
        body: _isLoadingEvents
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xFF38B6FF)),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  if (_isFullScreen) {
                    return _buildMapView(
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                    );
                  }

                  final bool isWide = constraints.maxWidth >= 840;
                  if (isWide) {
                    final double panelWidth =
                        constraints.maxWidth >= 1280 ? 440.0 : 380.0;
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _buildMapView(
                            width: constraints.maxWidth - panelWidth,
                            height: constraints.maxHeight,
                          ),
                        ),
                        SizedBox(
                          width: panelWidth,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(12),
                            child: _buildCardsColumn(isWide: true),
                          ),
                        ),
                      ],
                    );
                  }

                  // Phone layout: Map on top, then 2 tabs (Overview & Impacted Locations)
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 360,
                        child: _buildMapView(
                          width: constraints.maxWidth,
                          height: 360,
                        ),
                      ),
                      _buildWildfireTabBar(),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(12),
                          child: _selectedTab == 0
                              ? _buildOverviewTabContent(event)
                              : _buildImpactedTabContent(event),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _buildWildfireTabBar() {
    final locCount = _impactedLocCount > 0
        ? _impactedLocCount
        : _impactedLocations.length;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1E2024),
        border: Border(
          bottom: BorderSide(color: Colors.white12, width: 1),
        ),
      ),
      child: Row(
        children: [
          _buildTabItem('Overview', 0),
          _buildTabItem('Impacted Locations ($locCount)', 1),
        ],
      ),
    );
  }

  Widget _buildTabItem(String title, int index) {
    final isSelected = _selectedTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedTab = index),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: isSelected ? const Color(0xFF38B6FF) : Colors.white60,
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ),
            Container(
              height: 2.5,
              width: 64,
              decoration: BoxDecoration(
                color:
                    isSelected ? const Color(0xFF38B6FF) : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTabContent(WildfireEvent? event) {
    if (event == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: Text(
            'No wildfires near your monitored locations',
            style: TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FireClusterCard(
          event: event,
          selectedCluster: _selectedCluster,
          period: _period,
          onPeriodChanged: (p) {
            setState(() => _period = p);
            _rebuildMapElements();
          },
          hotspots: _hotspots,
          newestDayYmd: _newestDayYmd,
          firstDayYmd: _firstDayYmd,
          onShowOnMap: _showHottestOnMap,
        ),
        if (_showFireHotspots && _hasAnyFireData) ...[
          const SizedBox(height: 12),
          WildfireChartCard(
            event: event,
            colorKey: _colorKey,
            period: _period,
            periodLine: _periodLine,
            latestPassPeriodLine: _latestPassPeriodLine,
            isLoadingFiles: _isLoadingFiles,
            confidenceGrid: _activeConfidenceGrid,
            hotspots: _hotspots,
            newestDayYmd: _newestDayYmd,
            burnRaster: _burnRaster,
            perimeterPolygons: _perimeterPolygons,
          ),
        ],
      ],
    );
  }

  Widget _buildImpactedTabContent(WildfireEvent? event) {
    return ImpactedLocationsCard(
      event: event,
      locations: _impactedLocations,
      impactedLocCount: _impactedLocCount,
      locCount: _locCount,
      isLoading: _isLoadingImpacts,
      loadFailed: _impactsFailed,
      isLoadingBurnFile: _isLoadingBurnFile,
      burnRaster: _burnRaster,
      onTapRow: _zoomToLocationRow,
    );
  }

  Widget _buildCardsColumn({required bool isWide}) {
    final event = _selectedEvent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (event != null) ...[
          FireClusterCard(
            event: event,
            selectedCluster: _selectedCluster,
            period: _period,
            onPeriodChanged: (p) {
              setState(() => _period = p);
              _rebuildMapElements();
            },
            hotspots: _hotspots,
            newestDayYmd: _newestDayYmd,
            firstDayYmd: _firstDayYmd,
            onShowOnMap: _showHottestOnMap,
          ),
          const SizedBox(height: 12),
          if (_showFireHotspots && _hasAnyFireData) ...[
            WildfireChartCard(
              event: event,
              colorKey: _colorKey,
              period: _period,
              periodLine: _periodLine,
              latestPassPeriodLine: _latestPassPeriodLine,
              isLoadingFiles: _isLoadingFiles,
              confidenceGrid: _activeConfidenceGrid,
              hotspots: _hotspots,
              newestDayYmd: _newestDayYmd,
              burnRaster: _burnRaster,
              perimeterPolygons: _perimeterPolygons,
            ),
            const SizedBox(height: 12),
          ],
        ],
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: isWide ? 350 : 0),
          child: ImpactedLocationsCard(
            event: event,
            locations: _impactedLocations,
            impactedLocCount: _impactedLocCount,
            locCount: _locCount,
            isLoading: _isLoadingImpacts,
            loadFailed: _impactsFailed,
            isLoadingBurnFile: _isLoadingBurnFile,
            burnRaster: _burnRaster,
            onTapRow: _zoomToLocationRow,
          ),
        ),
      ],
    );
  }

  Widget _buildMapView({required double width, required double height}) {
    final event = _selectedEvent;
    final String hotspotsStatus = _hasHotspotsData
        ? 'ready'
        : ((event?.fireHotspotsUrl ?? '').isEmpty ? 'no_hotspots' : 'failed');
    final String rawBurnStatus =
        event?.burnSeverityStatus.toLowerCase().trim() ?? 'not_available';
    final String burnStatus = (rawBurnStatus == 'ready' &&
            !_isLoadingBurnFile &&
            _burnRaster == null)
        ? 'failed'
        : rawBurnStatus;
    final String fireUnavailableStatus = event?.fireConfidenceStatus ?? 'failed';

    final String locationsStatus =
        _impactsFailed ? 'failed' : 'no_locations';
    final String areasStatus = _impactsFailed ? 'failed' : 'no_locations';

    final String newestDayLabel = WildfireService.dayText(_newestDayYmd);

    return Stack(
      children: [
        GoogleMap(
          mapType: _currentMapType,
          initialCameraPosition: CameraPosition(
            target: LatLng(_cameraLat, _cameraLng),
            zoom: _currentZoom,
          ),
          polygons: _polygons,
          polylines: _polylines,
          markers: _markers,
          tileOverlays: _tileOverlays,
          groundOverlays: _groundOverlays,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          compassEnabled: false,
          mapToolbarEnabled: false,
          onMapCreated: (ctrl) {
            _mapController = ctrl;
            if (event != null && _pendingFitBounds) {
              _fitMapToEvent(event);
            }
          },
          onTap: (_) {
            if (_isBasemapListOpen || _tappedHotspot != null) {
              setState(() {
                _isBasemapListOpen = false;
                _tappedHotspot = null;
              });
            }
          },
          onCameraMove: (pos) {
            final prevZoomedIn = _zoomedIn;
            _currentZoom = pos.zoom;
            _cameraLat = pos.target.latitude;
            _cameraLng = pos.target.longitude;
            final nowZoomedIn = _zoomedIn;
            if (prevZoomedIn && !nowZoomedIn && _tappedHotspot != null) {
              _tappedHotspot = null;
            }
            setState(() {});
          },
          onCameraIdle: () {
            _rebuildMapElements();
          },
        ),

        // Loading veil (28% black, Section 1.3)
        if (_isLoadingFiles)
          Container(
            color: Colors.black.withValues(alpha: 0.28),
            child: const Center(
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2.5,
              ),
            ),
          ),

        // Basemap button & list (top-left, 10 pt)
        Positioned(
          top: 10,
          left: 10,
          child: WildfireBasemapControl(
            currentMapType: _currentMapType,
            isOpen: _isBasemapListOpen,
            onToggle: () =>
                setState(() => _isBasemapListOpen = !_isBasemapListOpen),
            onSelect: (opt) {
              setState(() {
                _currentMapType = opt.mapType;
                _isBasemapListOpen = false;
              });
              _saveBasemapPref(opt.key);
            },
          ),
        ),

        // Fullscreen button (top-right, 10 pt)
        Positioned(
          top: 10,
          right: 10,
          child: WildfireMapButton(
            icon: _isFullScreen
                ? Icons.fullscreen_exit
                : Icons.fullscreen,
            semanticLabel:
                _isFullScreen ? 'Exit full screen' : 'Full screen',
            onTap: () => setState(() => _isFullScreen = !_isFullScreen),
          ),
        ),

        // Map key button ☰ or Map key panel (bottom-left, 12 pt left, 36 pt bottom)
        Positioned(
          left: 12,
          bottom: 36,
          child: _isMapKeyOpen
              ? WildfireMapKeyPanel(
                  mapWidth: width,
                  mapHeight: height,
                  showFireHotspots: _showFireHotspots,
                  hasAnyFireData: _hasAnyFireData,
                  fireUnavailableStatus: fireUnavailableStatus,
                  colorKey: _colorKey,
                  hasConfidenceData: _hasConfidenceData,
                  hasConfidenceGrid: _activeConfidenceGrid != null,
                  hasOutlineData: _clusters.isNotEmpty,
                  hasHotspotsData: _hasHotspotsData,
                  hotspotsStatus: hotspotsStatus,
                  hasBurnData: _hasBurnData,
                  burnStatus: burnStatus,
                  hiddenHeatLevels: _hiddenHeatLevels,
                  period: _period,
                  newestDayLabel: newestDayLabel,
                  presentAgeBands: _presentAgeBands(),
                  showLocations: _showLocations,
                  hasLocationsData: _impactedLocations.isNotEmpty,
                  locationsStatus: locationsStatus,
                  showAreasAround: _showAreasAround,
                  hasAreasData: _hexPolygons.isNotEmpty,
                  areasStatus: areasStatus,
                  onClose: () => setState(() => _isMapKeyOpen = false),
                  onToggleFireHotspots: (val) {
                    setState(() {
                      _showFireHotspots = val;
                      if (!val) _tappedHotspot = null;
                    });
                    _rebuildMapElements();
                  },
                  onSelectColorKey: (key) {
                    setState(() => _colorKey = key);
                    _rebuildMapElements();
                  },
                  onToggleHeatLevel: (lvlKey) {
                    setState(() {
                      if (_hiddenHeatLevels.contains(lvlKey)) {
                        _hiddenHeatLevels.remove(lvlKey);
                      } else {
                        _hiddenHeatLevels.add(lvlKey);
                      }
                    });
                    _saveFireViewPrefs();
                    _rebuildMapElements();
                  },
                  onToggleLocations: (val) {
                    setState(() => _showLocations = val);
                    _rebuildMapElements();
                  },
                  onToggleAreasAround: (val) {
                    setState(() => _showAreasAround = val);
                    _rebuildMapElements();
                  },
                )
              : WildfireMapButton(
                  icon: Icons.menu,
                  semanticLabel: 'Show map key',
                  onTap: () => setState(() => _isMapKeyOpen = true),
                ),
        ),

        // Scale bar (bottom edge, left of zoom buttons, clear of Google logo)
        Positioned(
          right: 60,
          bottom: 12,
          child: WildfireScaleBar(
            metersPerPoint: _metresPerPoint,
            useImperial: _useImperialScale,
            onToggleUnits: () {
              setState(() => _useImperialScale = !_useImperialScale);
              _saveScaleUnitPref();
            },
          ),
        ),

        // Zoom + / - buttons (bottom-right)
        Positioned(
          right: 10,
          bottom: 24,
          child: WildfireZoomControls(
            onZoomIn: () => _mapController?.animateCamera(CameraUpdate.zoomIn()),
            onZoomOut: () =>
                _mapController?.animateCamera(CameraUpdate.zoomOut()),
          ),
        ),

        // Hotspot tap card (Section 8)
        if (_tappedHotspot != null && event != null)
          Positioned(
            left: 12,
            right: 12,
            top: 56,
            child: Center(
              child: HotspotTapCard(
                hotspot: _tappedHotspot!,
                event: event,
                burnRaster: _burnRaster,
                onClose: () => setState(() => _tappedHotspot = null),
              ),
            ),
          ),
      ],
    );
  }
}

class _BurnAssetsArgs {
  final GeoTiffRaster raster;
  final List<List<List<LatLng>>> perimeterPolygons;
  final double? minLat;
  final double? maxLat;
  final double? minLng;
  final double? maxLng;
  const _BurnAssetsArgs({
    required this.raster,
    required this.perimeterPolygons,
    this.minLat,
    this.maxLat,
    this.minLng,
    this.maxLng,
  });
}

class _BurnAssetsResult {
  final Uint8List? mask;
  final Uint8List? pngBytes;
  const _BurnAssetsResult({required this.mask, required this.pngBytes});
}
