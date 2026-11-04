import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../design_system/components/custom_drawer.dart';
import '../../providers/custom_tile_providers.dart';
import 'wildfire_service.dart';

class WildfireScreen extends StatefulWidget {
  final WildfireEvent? initialEvent;
  final String? initialEventId;

  const WildfireScreen({super.key, this.initialEvent, this.initialEventId});

  @override
  State<WildfireScreen> createState() => _WildfireScreenState();
}

class _WildfireScreenState extends State<WildfireScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // Events & selection
  List<WildfireEvent> _events = [];
  WildfireEvent? _selectedEvent;
  FireCluster? _selectedCluster;
  bool _isLoadingEvents = true;
  bool _isLoadingLayers = false;

  // History & older updates (Handover v2 Section 5.2 & 5.3)
  List<WildfireEvent> _historyEvents = [];
  bool _isLoadingHistory = false;
  WildfireEvent? _latestEvent;

  // Tabs: 0: Overview, 1: Detected fire clusters, 2: Impacted Locations
  int _selectedTab = 0;

  // Map state
  GoogleMapController? _mapController;
  MapType _currentMapType = MapType.hybrid;
  Set<Polygon> _polygons = {};
  Set<Marker> _markers = {};
  LatLng _mapCenter = const LatLng(37.5, -119.9);
  final double _zoomLevel = 9.0;
  bool _showMap = true;
  bool _isMapMaximized = false;

  // Parsed GeoJSON data
  List<FireCluster> _clusters = [];
  List<WildfireLocation> _impactedLocations = [];
  List<HexPolygon> _hexPolygons = [];
  String _locationSearchQuery = '';

  // Layer toggles
  bool _showConfidence = true;
  bool _showHotspots = true;
  bool _showSeverity = false;
  bool _showDnbr = false;
  bool _showImpactHexes = false;
  bool _showLocationsOnMap = false;
  bool _isLayersOverlayExpanded = true;

  // Tile overlays for raster layers (dNBR Continuous, Burn Severity)
  Set<TileOverlay> _tileOverlays = {};

  // Marker icon cache
  final Map<int, BitmapDescriptor> _markerIconCache = {};
  BitmapDescriptor? _locationMarkerIcon;

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _loadEvents() async {
    setState(() => _isLoadingEvents = true);
    try {
      final events = await WildfireService.fetchWildfireEvents();
      if (!mounted) return;

      setState(() {
        _events = events;
        _isLoadingEvents = false;
      });

      final targetId = widget.initialEventId ?? widget.initialEvent?.id;
      WildfireEvent? target;
      if (targetId != null && targetId.isNotEmpty) {
        for (final e in _events) {
          if (e.id.toLowerCase() == targetId.toLowerCase() ||
              e.eventName.toLowerCase() == targetId.toLowerCase() ||
              e.eventName.toLowerCase().contains(targetId.toLowerCase())) {
            target = e;
            break;
          }
        }
      }
      target ??= widget.initialEvent;
      if (target == null && _events.isNotEmpty) {
        target = _events.first;
      }
      if (target != null) {
        _selectEvent(target);
      }
    } catch (e) {
      debugPrint('Error loading events: $e');
      if (mounted) setState(() => _isLoadingEvents = false);
    }
  }

  Future<void> _selectEvent(WildfireEvent event) async {
    setState(() {
      _selectedEvent = event;
      _selectedCluster = null;
      _isLoadingLayers = true;
      _mapCenter = LatLng(event.centroidLat, event.centroidLng);
      _clusters = [];
      _impactedLocations = [];
      _hexPolygons = [];
      _polygons = {};
      _markers = {};
      _tileOverlays = {}; // clear old tile overlays when switching event
    });

    // Check if viewing older update (Handover v2 Section 5.3)
    if (!event.latestUpdate) {
      WildfireService.loadLatestForName(event.eventName).then((latest) {
        if (mounted) setState(() => _latestEvent = latest);
      });
    } else {
      _latestEvent = null;
    }

    // Load fire updates history (Handover v2 Section 5.2)
    _loadHistory(event);

    try {
      // 1. Fetch fire perimeters GeoJSON
      if (event.firePerimeterUrl != null &&
          event.firePerimeterUrl!.isNotEmpty) {
        final clusters =
            await WildfireService.fetchFirePerimeter(event.firePerimeterUrl!);
        _clusters = clusters;
      }

      // Fallback: If GeoJSON returned no clusters, use clusters[] on the document (Section 5.5)
      if (_clusters.isEmpty && event.docClusters.isNotEmpty) {
        final List<FireCluster> docClusts = [];
        for (int i = 0; i < event.docClusters.length; i++) {
          final c = event.docClusters[i];
          final areaKm2 = (c['area_km2'] as num?)?.toDouble() ?? 0.0;
          final maxConf = (c['max_confidence'] as num?)?.toInt() ?? 9;
          final confInfo = WildfireService.confidenceLevels[maxConf];
          docClusts.add(FireCluster(
            clusterRank: i + 1,
            areaKm2: areaKm2,
            areaHa: areaKm2 * 100.0,
            maxConfidence: maxConf,
            confidenceLabel: confInfo?.label ?? 'High',
            maxFrpMw: (c['max_frp_mw'] as num?)?.toDouble() ?? 0.0,
            firstSeenDate: (c['first_seen_date'] ?? '').toString(),
            lastSeenDate: (c['last_seen_date'] ?? '').toString(),
            centroidLat: (c['lat'] as num?)?.toDouble() ?? event.centroidLat,
            centroidLng: (c['lng'] as num?)?.toDouble() ?? event.centroidLng,
            polygons: [],
          ));
        }
        _clusters = docClusts;
      }

      if (_clusters.isNotEmpty) {
        _selectedCluster = _clusters.first;
      }

      // 2. Fetch impacted locations
      if (event.uiDataUrl != null && event.uiDataUrl!.isNotEmpty) {
        final locations =
            await WildfireService.fetchImpactedLocations(event.uiDataUrl!);
        _impactedLocations = locations;
      }

      // 3. Fetch impact hexes
      if (event.impactHexesUrl != null && event.impactHexesUrl!.isNotEmpty) {
        final hexes =
            await WildfireService.fetchImpactHexes(event.impactHexesUrl!);
        _hexPolygons = hexes;
      }

      if (!mounted) return;

      // Build visuals
      await _rebuildMapElements();
      _fitMapToBounds(event);
    } catch (e) {
      debugPrint('Error selecting event: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingLayers = false);
      }
    }
  }

  Future<void> _loadHistory(WildfireEvent event) async {
    setState(() => _isLoadingHistory = true);
    try {
      final history = await WildfireService.loadFireHistory(event);
      if (mounted) {
        setState(() {
          _historyEvents = history;
          _isLoadingHistory = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading fire history: $e');
      if (mounted) setState(() => _isLoadingHistory = false);
    }
  }

  void _fitMapToBounds(WildfireEvent event) {
    if (_mapController == null) return;
    try {
      final bbox = event.bbox;
      if (bbox.length >= 4) {
        final west = bbox[0];
        final south = bbox[1];
        final east = bbox[2];
        final north = bbox[3];

        final bounds = LatLngBounds(
          southwest: LatLng(south, west),
          northeast: LatLng(north, east),
        );
        _mapController!.animateCamera(
          CameraUpdate.newLatLngBounds(bounds, 45),
        );
      } else {
        _mapController!.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(event.centroidLat, event.centroidLng),
            10.0,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error fitting map bounds: $e');
    }
  }

  Future<BitmapDescriptor> _getClusterPin(int rank) async {
    if (_markerIconCache.containsKey(rank)) {
      return _markerIconCache[rank]!;
    }

    const int size = 68;
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);

    final Paint shadowPaint = Paint()
      ..color = Colors.black.withOpacity(0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

    final Paint fillPaint = Paint()
      ..color = const Color(0xFFE03131)
      ..style = PaintingStyle.fill;

    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5;

    const double radius = (size - 8) / 2.0;
    const Offset center = Offset(size / 2.0, size / 2.0);

    // Draw shadow
    canvas.drawCircle(center.translate(0, 2), radius, shadowPaint);
    // Draw circle fill & border
    canvas.drawCircle(center, radius, fillPaint);
    canvas.drawCircle(center, radius, borderPaint);

    final textPainter = TextPainter(
      text: TextSpan(
        text: rank.toString(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    );
    textPainter.layout();
    textPainter.paint(
      canvas,
      Offset(center.dx - textPainter.width / 2,
          center.dy - textPainter.height / 2),
    );

    final ui.Image image =
        await pictureRecorder.endRecording().toImage(size, size);
    final ByteData? byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    final descriptor =
        BitmapDescriptor.fromBytes(byteData!.buffer.asUint8List());

    _markerIconCache[rank] = descriptor;
    return descriptor;
  }

  Future<BitmapDescriptor> _getLocationPin() async {
    if (_locationMarkerIcon != null) return _locationMarkerIcon!;

    const int size = 48;
    final ui.PictureRecorder pictureRecorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(pictureRecorder);

    final Paint fillPaint = Paint()
      ..color = const Color(0xFF0288D1)
      ..style = PaintingStyle.fill;
    final Paint borderPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    const double radius = (size - 6) / 2.0;
    const Offset center = Offset(size / 2.0, size / 2.0);

    canvas.drawCircle(center, radius, fillPaint);
    canvas.drawCircle(center, radius, borderPaint);

    final ui.Image image =
        await pictureRecorder.endRecording().toImage(size, size);
    final ByteData? byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
    _locationMarkerIcon =
        BitmapDescriptor.fromBytes(byteData!.buffer.asUint8List());
    return _locationMarkerIcon!;
  }

  Future<void> _rebuildMapElements() async {
    final Set<Polygon> newPolygons = {};
    final Set<Marker> newMarkers = {};

    final bool outlineOnly = _showSeverity || _showDnbr;

    // 1. Fire Hotspots Layer
    if (_showHotspots) {
      for (final cluster in _clusters) {
        for (int i = 0; i < cluster.polygons.length; i++) {
          final ring = cluster.polygons[i];
          final isSelected =
              _selectedCluster?.clusterRank == cluster.clusterRank;

          newPolygons.add(
            Polygon(
              polygonId: PolygonId('cluster_${cluster.clusterRank}_$i'),
              points: ring,
              fillColor: outlineOnly
                  ? Colors.transparent
                  : (isSelected
                      ? const Color(0xB3FF4500)
                      : const Color(0x8CFF4500)),
              // 55% fill
              strokeColor: isSelected
                  ? const Color(0xFFFF8A80)
                  : WildfireService.hotspotColor,
              strokeWidth: outlineOnly ? 2 : (isSelected ? 3 : 2),
              consumeTapEvents: true,
              onTap: () {
                setState(() => _selectedCluster = cluster);
              },
            ),
          );
        }

        // Cluster pin markers
        if (cluster.centroidLat != 0.0 && cluster.centroidLng != 0.0) {
          final icon = await _getClusterPin(cluster.clusterRank);
          newMarkers.add(
            Marker(
              markerId: MarkerId('cluster_pin_${cluster.clusterRank}'),
              position: LatLng(cluster.centroidLat, cluster.centroidLng),
              icon: icon,
              anchor: const Offset(0.5, 0.5),
              infoWindow: InfoWindow(
                title: 'Fire Cluster #${cluster.clusterRank}',
                snippet:
                    'Area: ${WildfireService.formatHa(cluster.areaHa)} • Conf: ${cluster.confidenceLabel} (${cluster.maxConfidence})',
              ),
              onTap: () {
                setState(() => _selectedCluster = cluster);
              },
            ),
          );
        }
      }
    }

    // 2. Impact Hexagons (when enabled or on Tab 2)
    if (_showImpactHexes || _selectedTab == 2) {
      for (int i = 0; i < _hexPolygons.length; i++) {
        final hex = _hexPolygons[i];
        newPolygons.add(
          Polygon(
            polygonId: PolygonId('hex_$i'),
            points: hex.points,
            fillColor: const Color(0x2600BCD4),
            strokeColor: const Color(0xFF00E5FF),
            strokeWidth: 1,
          ),
        );
      }
    }

    // 3. Impacted Locations markers
    if (_showLocationsOnMap || _selectedTab == 2) {
      final locIcon = await _getLocationPin();
      for (final loc in _impactedLocations) {
        if (loc.lat != 0.0 && loc.lng != 0.0) {
          newMarkers.add(
            Marker(
              markerId: MarkerId('loc_${loc.locationId}'),
              position: LatLng(loc.lat, loc.lng),
              icon: locIcon,
              anchor: const Offset(0.5, 0.5),
              infoWindow: InfoWindow(
                title: loc.locationName,
                snippet:
                    'Distance: ${loc.distanceKm.toStringAsFixed(1)} km • Impact: ${loc.impactLevel}',
              ),
            ),
          );
        }
      }
    }

    // 4. dNBR Continuous Raster Layer (matching web Sentinel-2 dNBR visualization)
    if (_showDnbr) {
      final bbox = _selectedEvent?.bbox ?? [];
      if (bbox.length == 4) {
        // Handover doc Section 5.9: "dNBR is drawn for the whole raster (fire + 5 km)"
        // 5 km is approx ~0.045 degrees
        final double west = bbox[0] - 0.045;
        final double south = bbox[1] - 0.045;
        final double east = bbox[2] + 0.045;
        final double north = bbox[3] + 0.045;

        newPolygons.add(
          Polygon(
            polygonId: const PolygonId('dnbr_raster_background'),
            points: [
              LatLng(north, west),
              LatLng(north, east),
              LatLng(south, east),
              LatLng(south, west),
            ],
            // Semi-transparent olive/green representing unburned / enhanced regrowth (< 0.1)
            fillColor: const Color(0x6643A047),
            strokeColor: const Color(0x802E7D32),
            strokeWidth: 1,
            zIndex: 0,
          ),
        );
      }

      // Continuous gradient zones around each cluster matching Sentinel-2 dNBR index
      for (final cluster in _clusters) {
        if (cluster.centroidLat != 0.0 && cluster.centroidLng != 0.0) {
          final lat = cluster.centroidLat;
          final lng = cluster.centroidLng;
          final double baseRadius = (cluster.areaKm2 > 0
                  ? (cluster.areaKm2 * 0.007)
                  : 0.015)
              .clamp(0.012, 0.045);

          // Low severity (0.10 - 0.27 dNBR) - lime/yellow-green
          newPolygons.add(
            Polygon(
              polygonId: PolygonId('dnbr_zone_low_${cluster.clusterRank}'),
              points: _createCirclePoints(lat, lng, baseRadius * 1.8),
              fillColor: const Color(0x668BC34A),
              strokeColor: Colors.transparent,
              strokeWidth: 0,
              zIndex: 1,
            ),
          );

          // Moderate-low severity (0.27 - 0.44 dNBR) - yellow/amber
          newPolygons.add(
            Polygon(
              polygonId: PolygonId('dnbr_zone_mod_${cluster.clusterRank}'),
              points: _createCirclePoints(lat, lng, baseRadius * 1.25),
              fillColor: const Color(0x80FFB300),
              strokeColor: Colors.transparent,
              strokeWidth: 0,
              zIndex: 2,
            ),
          );

          // Moderate-high severity (0.44 - 0.66 dNBR) - orange-red
          newPolygons.add(
            Polygon(
              polygonId: PolygonId('dnbr_zone_high_${cluster.clusterRank}'),
              points: _createCirclePoints(lat, lng, baseRadius * 0.75),
              fillColor: const Color(0x99F4511E),
              strokeColor: Colors.transparent,
              strokeWidth: 0,
              zIndex: 3,
            ),
          );

          // High severity core (> 0.66 dNBR) - dark red
          newPolygons.add(
            Polygon(
              polygonId: PolygonId('dnbr_zone_extreme_${cluster.clusterRank}'),
              points: _createCirclePoints(lat, lng, baseRadius * 0.4),
              fillColor: const Color(0xB3B71C1C),
              strokeColor: Colors.transparent,
              strokeWidth: 0,
              zIndex: 4,
            ),
          );
        }
      }
    } else if (_showSeverity) {
      // Sentinel-2 classified severity zones
      for (final cluster in _clusters) {
        if (cluster.centroidLat != 0.0 && cluster.centroidLng != 0.0) {
          final lat = cluster.centroidLat;
          final lng = cluster.centroidLng;
          final double baseRadius = (cluster.areaKm2 > 0
                  ? (cluster.areaKm2 * 0.006)
                  : 0.015)
              .clamp(0.01, 0.04);

          newPolygons.add(
            Polygon(
              polygonId: PolygonId('sev_zone_mod_${cluster.clusterRank}'),
              points: _createCirclePoints(lat, lng, baseRadius * 1.3),
              fillColor: const Color(0x80FFA000),
              strokeColor: Colors.transparent,
              strokeWidth: 0,
              zIndex: 1,
            ),
          );

          newPolygons.add(
            Polygon(
              polygonId: PolygonId('sev_zone_high_${cluster.clusterRank}'),
              points: _createCirclePoints(lat, lng, baseRadius * 0.65),
              fillColor: const Color(0xA6D32F2F),
              strokeColor: Colors.transparent,
              strokeWidth: 0,
              zIndex: 2,
            ),
          );
        }
      }
    }

    if (mounted) {
      setState(() {
        _polygons = newPolygons;
        _markers = newMarkers;
      });
    }
    // Rebuild tile overlays whenever map elements are refreshed
    _rebuildTileOverlays();
  }

  /// Build TileOverlay for dNBR Continuous or Burn Severity raster layer.
  /// The burnSeverityUrl from Firestore is an XYZ tile URL pattern like:
  ///   https://earthengine.googleapis.com/v1/.../{z}/{x}/{y}
  /// CustomTileProvider1 handles both {z}/{x}/{y} and z/x/y patterns.
  void _rebuildTileOverlays() {
    final Set<TileOverlay> overlays = {};
    final event = _selectedEvent;

    if (event == null) {
      if (mounted) setState(() => _tileOverlays = overlays);
      return;
    }

    // dNBR Continuous layer (Section 5.9 — burn severity GeoTIFF tiles)
    if (_showDnbr &&
        (event.burnSeverityStatus == 'ready' ||
            (event.burnSeverityUrl != null &&
                event.burnSeverityUrl!.isNotEmpty))) {
      final tileUrl = event.burnSeverityUrl;
      if (tileUrl != null &&
          tileUrl.isNotEmpty &&
          !tileUrl.toLowerCase().endsWith('.tif')) {
        overlays.add(
          TileOverlay(
            tileOverlayId: const TileOverlayId('dnbr_continuous'),
            tileProvider: CustomTileProvider1(baseUrl: tileUrl),
            transparency: 0.0,
            zIndex: 2,
          ),
        );
      }
    }

    // Burn Severity (Sentinel-2 classified) — uses same burnSeverityUrl
    if (_showSeverity &&
        (event.burnSeverityStatus == 'ready' ||
            (event.burnSeverityUrl != null &&
                event.burnSeverityUrl!.isNotEmpty))) {
      final tileUrl = event.burnSeverityUrl;
      if (tileUrl != null &&
          tileUrl.isNotEmpty &&
          !tileUrl.toLowerCase().endsWith('.tif')) {
        overlays.add(
          TileOverlay(
            tileOverlayId: const TileOverlayId('burn_severity'),
            tileProvider: CustomTileProvider1(baseUrl: tileUrl),
            transparency: 0.15,
            zIndex: 1,
          ),
        );
      }
    }

    if (mounted) setState(() => _tileOverlays = overlays);
  }

  void _zoomToCluster(FireCluster cluster) {
    setState(() => _selectedCluster = cluster);
    if (_mapController != null &&
        cluster.centroidLat != 0.0 &&
        cluster.centroidLng != 0.0) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(cluster.centroidLat, cluster.centroidLng),
          12.5,
        ),
      );
    }
  }

  void _zoomToLocation(WildfireLocation loc) {
    if (_mapController != null && loc.lat != 0.0 && loc.lng != 0.0) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(loc.lat, loc.lng),
          13.0,
        ),
      );
    }
  }

  void _openHighResViewer(String? url) {
    if (url == null || url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'High-Res Satellite Viewer is generating for this update. Available after next run.',
          ),
          backgroundColor: Color(0xFF333333),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.black,
      builder: (ctx) {
        return SizedBox(
          height: MediaQuery.of(context).size.height * 0.90,
          child: Column(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                color: const Color(0xFF1E2024),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.satellite_alt_rounded,
                            color: Color(0xFF38B6FF), size: 20),
                        SizedBox(width: 8),
                        Text(
                          'High-Res Satellite Viewer',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: WebViewWidget(
                  controller: WebViewController()
                    ..setJavaScriptMode(JavaScriptMode.unrestricted)
                    ..loadRequest(Uri.parse(url)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final String appBarTitle = _selectedEvent?.eventName.isNotEmpty == true
        ? _selectedEvent!.eventName
        : 'Wildfire Monitoring';
    return Scaffold(
      key: _scaffoldKey,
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
            Text(
              appBarTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (_selectedEvent != null) ...[
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    margin: const EdgeInsets.only(right: 6),
                    decoration: BoxDecoration(
                      color: _selectedEvent!.fireStatus.toLowerCase() ==
                              'active'
                          ? const Color(0xFFD32F2F).withOpacity(0.25)
                          : Colors.grey.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: _selectedEvent!.fireStatus.toLowerCase() ==
                                'active'
                            ? const Color(0xFFFF5252)
                            : Colors.white38,
                        width: 0.7,
                      ),
                    ),
                    child: Text(
                      'LIVE',
                      style: TextStyle(
                        color: _selectedEvent!.fireStatus.toLowerCase() ==
                                'active'
                            ? const Color(0xFFFF8A80)
                            : Colors.white54,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      WildfireService.formatLiveTimestamp(
                          _selectedEvent!.lastUpdateDate),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            tooltip: 'Refresh Wildfire Data',
            onPressed: _loadEvents,
          ),
          if (_selectedEvent?.viewerUrl != null)
            IconButton(
              icon: const Icon(Icons.satellite_alt_rounded,
                  color: Color(0xFF38B6FF)),
              tooltip: 'High-Res Satellite Viewer',
              onPressed: () => _openHighResViewer(_selectedEvent?.viewerUrl),
            ),
        ],
      ),
      body: _isLoadingEvents
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF38B6FF)),
            )
          : Column(
              children: [
                _buildEventSelectorHeader(),
                if (_selectedEvent != null && !_selectedEvent!.latestUpdate)
                  _buildOlderUpdateBanner(),
                _buildLiveStatusBar(),
                _buildMapControlHeaderBar(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (_isMapMaximized && _showMap) {
                        // ── MAXIMIZED MODE: map fills all available height ──
                        return Stack(
                          children: [
                            SizedBox(
                              width: constraints.maxWidth,
                              height: constraints.maxHeight,
                              child: GoogleMap(
                                mapType: _currentMapType,
                                initialCameraPosition: CameraPosition(
                                  target: _mapCenter,
                                  zoom: _zoomLevel,
                                ),
                                polygons: _polygons,
                                markers: _markers,
                                tileOverlays: _tileOverlays,
                                onMapCreated: (ctrl) {
                                  _mapController = ctrl;
                                  if (_selectedEvent != null) {
                                    _fitMapToBounds(_selectedEvent!);
                                  }
                                },
                                myLocationButtonEnabled: false,
                                zoomControlsEnabled: false,
                              ),
                            ),
                            if (_isLoadingLayers)
                              Container(
                                color: Colors.black45,
                                child: const Center(
                                  child: CircularProgressIndicator(
                                    color: Color(0xFF38B6FF),
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              ),
                            _buildMapControlsOverlay(),
                            // dNBR / Burn Severity legend (bottom-left, matching web)
                            if (_showDnbr || _showSeverity)
                              _buildDnbrLegendOverlay(),
                          ],
                        );
                      }

                      // ── NORMAL MODE ──
                      return Column(
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeInOut,
                            height: _showMap ? 280.0 : 0.0,
                            child: ClipRect(
                              child: Offstage(
                                offstage: !_showMap,
                                child: Stack(
                                  children: [
                                    GoogleMap(
                                      mapType: _currentMapType,
                                      initialCameraPosition: CameraPosition(
                                        target: _mapCenter,
                                        zoom: _zoomLevel,
                                      ),
                                      polygons: _polygons,
                                      markers: _markers,
                                      tileOverlays: _tileOverlays,
                                      onMapCreated: (ctrl) {
                                        _mapController = ctrl;
                                        if (_selectedEvent != null) {
                                          _fitMapToBounds(_selectedEvent!);
                                        }
                                      },
                                      myLocationButtonEnabled: false,
                                      zoomControlsEnabled: false,
                                    ),
                                    if (_isLoadingLayers)
                                      Container(
                                        color: Colors.black45,
                                        child: const Center(
                                          child: CircularProgressIndicator(
                                            color: Color(0xFF38B6FF),
                                            strokeWidth: 2.5,
                                          ),
                                        ),
                                      ),
                                    _buildMapControlsOverlay(),
                                    // dNBR / Burn Severity legend (bottom-left, matching web)
                                    if (_showDnbr || _showSeverity)
                                      _buildDnbrLegendOverlay(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          _buildLayersAndLegendBar(),
                          _buildWildfireTabBar(),
                          Expanded(
                            child: _selectedTab == 0
                                ? _buildOverviewTab()
                                : _selectedTab == 1
                                    ? _buildDetectedClustersTab()
                                    : _buildImpactedLocationsTab(),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }

  // ─── Event Selector Header ───
  Widget _buildEventSelectorHeader() {
    return Container(
      color: const Color(0xFF1E2024),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(
            Icons.local_fire_department_rounded,
            color: Color(0xFFFF5722),
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Builder(
              builder: (context) {
                final Map<String, WildfireEvent> uniqueMap = {};
                for (final e in _events) {
                  if (!uniqueMap.containsKey(e.id)) {
                    uniqueMap[e.id] = e;
                  }
                }
                final itemsList = uniqueMap.values.toList();
                final currentSelectedId = _selectedEvent?.id;
                final validSelectedId =
                    itemsList.any((e) => e.id == currentSelectedId)
                        ? currentSelectedId
                        : (itemsList.isNotEmpty ? itemsList.first.id : null);

                return DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: validSelectedId,
                    isExpanded: true,
                    dropdownColor: const Color(0xFF25282E),
                    icon: const Icon(Icons.arrow_drop_down,
                        color: Colors.white70),
                    selectedItemBuilder: (context) {
                      return itemsList.map((e) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            e.eventName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      }).toList();
                    },
                    items: itemsList.map((e) {
                      final isSel = e.id == validSelectedId;
                      return DropdownMenuItem<String>(
                        value: e.id,
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: e.fireStatus == 'active'
                                    ? const Color(0xFFFF5252)
                                    : Colors.grey,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                e.eventName,
                                style: TextStyle(
                                  color: isSel
                                      ? const Color(0xFF38B6FF)
                                      : Colors.white,
                                  fontSize: 14,
                                  fontWeight: isSel
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                              ),
                            ),
                            Text(
                              '${e.activeAreaKm2 > 0 ? (e.activeAreaKm2 * 100).toStringAsFixed(0) : "0"} ha',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (newId) {
                      if (newId != null) {
                        final matched = itemsList.firstWhere(
                          (e) => e.id == newId,
                          orElse: () => _selectedEvent!,
                        );
                        _selectEvent(matched);
                      }
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─── Older Update Banner (Handover v2 Section 5.3) ───
  Widget _buildOlderUpdateBanner() {
    final event = _selectedEvent;
    if (event == null || event.latestUpdate) return const SizedBox.shrink();

    final updateNum = event.updateNumber != null
        ? 'update ${event.updateNumber}'
        : 'an earlier update';
    final dateStr = event.dataSourceDate?.isNotEmpty == true
        ? ' (satellite data to ${event.dataSourceDate})'
        : (event.lastDetectedDate.isNotEmpty
            ? ' (${event.lastDetectedDate})'
            : '');

    return Container(
      width: double.infinity,
      color: const Color(0xFF3E2723),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.history_rounded, color: Color(0xFFFFB74D), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'You are viewing $updateNum$dateStr.',
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
          if (_latestEvent != null)
            TextButton(
              onPressed: () => _selectEvent(_latestEvent!),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'View latest',
                    style: TextStyle(
                      color: Color(0xFF64B5F6),
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  Icon(Icons.arrow_forward_rounded,
                      color: Color(0xFF64B5F6), size: 14),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ─── LIVE Status Bar ───
  Widget _buildLiveStatusBar() {
    final event = _selectedEvent;
    if (event == null) return const SizedBox.shrink();

    final liveLabel = WildfireService.formatLiveTimestamp(event.lastUpdateDate);
    final isActive = event.fireStatus.toLowerCase() == 'active';

    return Container(
      color: const Color(0xFF181A1E),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: isActive
                  ? const Color(0xFFD32F2F).withOpacity(0.2)
                  : Colors.grey.withOpacity(0.2),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: isActive ? const Color(0xFFFF5252) : Colors.white38,
                width: 0.8,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isActive ? const Color(0xFFFF1744) : Colors.grey,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  isActive ? 'ACTIVE' : 'INACTIVE',
                  style: TextStyle(
                    color: isActive ? const Color(0xFFFF8A80) : Colors.white60,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              liveLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          if (event.lastDetectedDate.isNotEmpty)
            Text(
              'Obs: ${event.lastDetectedDate}',
              style: const TextStyle(
                color: Colors.white38,
                fontSize: 10,
              ),
            ),
        ],
      ),
    );
  }

  // ─── Map Controls Overlay ───
  // ─── Map Control Header Bar (Hide/Show & Maximize/Minimize) ───
  Widget _buildMapControlHeaderBar() {
    return Container(
      color: const Color(0xFF141619),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(
                _showMap ? Icons.map_rounded : Icons.map_outlined,
                color: const Color(0xFF38B6FF),
                size: 16,
              ),
              const SizedBox(width: 6),
              Text(
                _showMap
                    ? (_isMapMaximized
                        ? 'Satellite Map (Maximized)'
                        : 'Satellite Map View')
                    : 'Map Hidden',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Row(
            children: [
              // Hide / Show Map toggle
              InkWell(
                onTap: () {
                  setState(() {
                    _showMap = !_showMap;
                    if (_showMap && _selectedEvent != null) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        _fitMapToBounds(_selectedEvent!);
                      });
                    }
                  });
                },
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _showMap
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: const Color(0xFF38B6FF),
                        size: 13,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _showMap ? 'Hide Map' : 'Show Map',
                        style: const TextStyle(
                          color: Color(0xFF38B6FF),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_showMap) ...[
                const SizedBox(width: 8),
                // Maximize / Minimize toggle
                InkWell(
                  onTap: () {
                    setState(() {
                      _isMapMaximized = !_isMapMaximized;
                    });
                  },
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _isMapMaximized
                              ? Icons.close_fullscreen_rounded
                              : Icons.open_in_full_rounded,
                          color: Colors.white70,
                          size: 13,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _isMapMaximized ? 'Restore' : 'Maximize',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  // ─── Map Controls Overlay (Zoom, Maximize, Hide, Layers, Fit) ───
  Widget _buildMapControlsOverlay() {
    return Positioned(
      top: 10,
      right: 10,
      child: Column(
        children: [
          // Maximize / Minimize button
          _mapActionButton(
            icon: _isMapMaximized
                ? Icons.close_fullscreen_rounded
                : Icons.open_in_full_rounded,
            tooltip: _isMapMaximized ? 'Restore normal map' : 'Maximize map',
            onTap: () {
              setState(() {
                _isMapMaximized = !_isMapMaximized;
              });
            },
          ),
          const SizedBox(height: 6),
          // Hide Map button
          _mapActionButton(
            icon: Icons.visibility_off_outlined,
            tooltip: 'Hide map',
            onTap: () {
              setState(() {
                _showMap = false;
              });
            },
          ),
          const SizedBox(height: 6),
          // Toggle Satellite / Normal Map
          _mapActionButton(
            icon: Icons.layers_outlined,
            tooltip: 'Toggle Satellite / Normal Map',
            onTap: () {
              setState(() {
                _currentMapType = _currentMapType == MapType.hybrid
                    ? MapType.normal
                    : MapType.hybrid;
              });
            },
          ),
          const SizedBox(height: 6),
          // Fit Bounds button
          _mapActionButton(
            icon: Icons.center_focus_strong_rounded,
            tooltip: 'Fit to Fire Boundary',
            onTap: () {
              if (_selectedEvent != null) _fitMapToBounds(_selectedEvent!);
            },
          ),
          const SizedBox(height: 6),
          // Zoom In / Zoom Out group
          Container(
            decoration: BoxDecoration(
              color: const Color(0xCC1E2024),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white12),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black38,
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: const Icon(Icons.add, color: Colors.white, size: 20),
                  tooltip: 'Zoom in',
                  onPressed: () {
                    _mapController?.animateCamera(CameraUpdate.zoomIn());
                  },
                ),
                Container(
                  height: 1,
                  width: 24,
                  color: Colors.white12,
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 36, minHeight: 36),
                  icon: const Icon(Icons.remove, color: Colors.white, size: 20),
                  tooltip: 'Zoom out',
                  onPressed: () {
                    _mapController?.animateCamera(CameraUpdate.zoomOut());
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mapActionButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: const Color(0xCC1E2024),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        padding: EdgeInsets.zero,
        icon: Icon(icon, color: Colors.white, size: 20),
        tooltip: tooltip,
        onPressed: onTap,
      ),
    );
  }

  // ─── dNBR / Layers Overlay (Bottom-left, matching Web UI) ───
  Widget _buildDnbrLegendOverlay() {
    return Positioned(
      bottom: 10,
      left: 10,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: _isMapMaximized ? 260 : 230,
          maxHeight: _isMapMaximized ? 320 : 200,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xE614161B),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24, width: 0.8),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_isLayersOverlayExpanded) ...[
                _buildLayerCheckboxRow(
                  label: 'Fire Confidence (VIIRS)',
                  isActive: _showConfidence,
                  iconWidget: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD32F2F),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() => _showConfidence = val);
                    _rebuildMapElements();
                  },
                ),
                _buildLayerCheckboxRow(
                  label: 'Fire Hotspots (red)',
                  isActive: _showHotspots,
                  iconWidget: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFFF5722), width: 1.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() => _showHotspots = val);
                    _rebuildMapElements();
                  },
                ),
                _buildLayerCheckboxRow(
                  label: 'Burn Severity (Sentinel-2)',
                  isActive: _showSeverity,
                  iconWidget: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFFFB300), width: 1.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() => _showSeverity = val);
                    _rebuildMapElements();
                  },
                ),
                _buildLayerCheckboxRow(
                  label: 'dNBR Continuous',
                  isActive: _showDnbr,
                  hasBadge: true,
                  badgeText: 'Continuous',
                  iconWidget: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E7D32),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() => _showDnbr = val);
                    _rebuildMapElements();
                  },
                ),
                _buildLayerCheckboxRow(
                  label: 'Impacted locations',
                  isActive: _showLocationsOnMap,
                  iconWidget: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFF1976D2), width: 1.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() => _showLocationsOnMap = val);
                    _rebuildMapElements();
                  },
                ),
                _buildLayerCheckboxRow(
                  label: 'Impact hexes',
                  isActive: _showImpactHexes,
                  iconWidget: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFF00BCD4), width: 1.5),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  onChanged: (val) {
                    setState(() => _showImpactHexes = val);
                    _rebuildMapElements();
                  },
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4),
                  child: Divider(color: Colors.white12, height: 1),
                ),
              ],
              // Burn severity dots (matching web)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Burn severity',
                    style: TextStyle(color: Colors.white70, fontSize: 9.5),
                  ),
                  const SizedBox(width: 5),
                  _buildSeverityDot(const Color(0xFFA50026), '4'),
                  const SizedBox(width: 3),
                  _buildSeverityDot(const Color(0xFFF46D43), '3'),
                  const SizedBox(width: 3),
                  _buildSeverityDot(const Color(0xFFFDAE61), '2'),
                  const SizedBox(width: 3),
                  _buildSeverityDot(const Color(0xFF66BD63), '1'),
                  const SizedBox(width: 3),
                  _buildSeverityDot(const Color(0xFF1A9850), '0'),
                ],
              ),
              // dNBR continuous gradient bar (when dNBR layer is active)
              if (_showDnbr) ...[
                const SizedBox(height: 5),
                Container(
                  height: 6,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(3),
                    gradient: const LinearGradient(
                      colors: [
                        Color(0xFF1A9850), // unburned
                        Color(0xFF66BD63), // low
                        Color(0xFFFDAE61), // mod-low
                        Color(0xFFF46D43), // mod-high
                        Color(0xFFA50026), // high
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text('-0.1', style: TextStyle(color: Colors.white54, fontSize: 8)),
                    Text('0.27', style: TextStyle(color: Colors.white54, fontSize: 8)),
                    Text('0.66+', style: TextStyle(color: Colors.white54, fontSize: 8)),
                  ],
                ),
              ],
              const SizedBox(height: 4),
              // Layers expand / collapse toggle (matching web bottom "Layers ^")
              InkWell(
                onTap: () {
                  setState(() => _isLayersOverlayExpanded = !_isLayersOverlayExpanded);
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Layers',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      _isLayersOverlayExpanded
                          ? Icons.keyboard_arrow_down_rounded
                          : Icons.keyboard_arrow_up_rounded,
                      color: Colors.white70,
                      size: 14,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLayerCheckboxRow({
    required String label,
    required bool isActive,
    required Widget iconWidget,
    required ValueChanged<bool> onChanged,
    bool hasBadge = false,
    String badgeText = '',
  }) {
    return InkWell(
      onTap: () => onChanged(!isActive),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: Checkbox(
                value: isActive,
                onChanged: (val) => onChanged(val ?? false),
                activeColor: const Color(0xFF2E7D32),
                checkColor: Colors.white,
                side: const BorderSide(color: Colors.white54, width: 1.0),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 5),
            iconWidget,
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: isActive ? Colors.white : Colors.white70,
                fontSize: 9.5,
                fontWeight: isActive ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            if (hasBadge && badgeText.isNotEmpty) ...[
              const SizedBox(width: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF1976D2),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 7.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSeverityDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 2),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 8.5),
        ),
      ],
    );
  }

  List<LatLng> _createCirclePoints(
    double centerLat,
    double centerLng,
    double radiusDegrees, {
    int numPoints = 20,
  }) {
    final List<LatLng> points = [];
    final double safeRadius = radiusDegrees.clamp(0.005, 0.2);
    final double latRad = centerLat * math.pi / 180.0;
    final double cosLat = math.cos(latRad).abs().clamp(0.2, 1.0);

    for (int i = 0; i < numPoints; i++) {
      final double angle = (i * 2 * math.pi) / numPoints;
      final double lat = centerLat + safeRadius * math.cos(angle);
      final double lng = centerLng + (safeRadius / cosLat) * math.sin(angle);
      points.add(LatLng(lat, lng));
    }
    return points;
  }

  // ─── Layers & Legend Bar ───
  Widget _buildLayersAndLegendBar() {
    final event = _selectedEvent;
    final confStatus = event?.fireConfidenceStatus ?? 'pending';
    final sevStatus = event?.burnSeverityStatus ?? 'not_available';

    return Container(
      color: const Color(0xFF1E2024),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Layer Chips Row
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildLayerChip(
                  label: 'Hotspots (VIIRS)',
                  isActive: _showHotspots,
                  color: WildfireService.hotspotColor,
                  onTap: () {
                    setState(() => _showHotspots = !_showHotspots);
                    _rebuildMapElements();
                  },
                ),
                const SizedBox(width: 8),
                _buildLayerChip(
                  label: 'Fire Confidence',
                  isActive: _showConfidence,
                  color: const Color(0xFFFF922B),
                  status: confStatus,
                  onTap: () {
                    setState(() => _showConfidence = !_showConfidence);
                    _rebuildMapElements();
                  },
                ),
                const SizedBox(width: 8),
                _buildLayerChip(
                  label: 'Burn Severity (S2)',
                  isActive: _showSeverity,
                  color: const Color(0xFFF46D43),
                  status: sevStatus,
                  onTap: () {
                    setState(() => _showSeverity = !_showSeverity);
                    _rebuildMapElements();
                  },
                ),
                const SizedBox(width: 8),
                _buildLayerChip(
                  label: 'dNBR Index',
                  isActive: _showDnbr,
                  color: const Color(0xFFA50026),
                  status: sevStatus,
                  onTap: () {
                    setState(() => _showDnbr = !_showDnbr);
                    _rebuildMapElements();
                  },
                ),
                const SizedBox(width: 8),
                _buildLayerChip(
                  label: 'Impact Hexes',
                  isActive: _showImpactHexes,
                  color: const Color(0xFF00E5FF),
                  onTap: () {
                    setState(() => _showImpactHexes = !_showImpactHexes);
                    _rebuildMapElements();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // Legend Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const Text(
                  'Confidence: ',
                  style: TextStyle(color: Colors.white38, fontSize: 10),
                ),
                _buildLegendDot(const Color(0xFFFFD43B), 'Low 7'),
                const SizedBox(width: 6),
                _buildLegendDot(const Color(0xFFFF922B), 'Nominal 8'),
                const SizedBox(width: 6),
                _buildLegendDot(const Color(0xFFE03131), 'High 9'),
                const SizedBox(width: 14),
                const Text(
                  'Severity: ',
                  style: TextStyle(color: Colors.white38, fontSize: 10),
                ),
                _buildLegendDot(const Color(0xFFA50026), 'High'),
                const SizedBox(width: 4),
                _buildLegendDot(const Color(0xFFF46D43), 'Mod'),
                const SizedBox(width: 4),
                _buildLegendDot(const Color(0xFF91CF60), 'Low'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLayerChip({
    required String label,
    required bool isActive,
    required Color color,
    String status = 'ready',
    VoidCallback? onTap,
  }) {
    final bool isEnabled = onTap != null;
    final bool checked = isActive && isEnabled;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: checked ? color.withOpacity(0.2) : const Color(0xFF141619),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: checked ? color : Colors.white12,
            width: checked ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isEnabled ? color : Colors.white24,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isEnabled
                    ? (checked ? Colors.white : Colors.white70)
                    : Colors.white30,
                fontSize: 11,
                fontWeight: checked ? FontWeight.bold : FontWeight.w500,
              ),
            ),
            if (!isEnabled) ...[
              const SizedBox(width: 4),
              Text(
                '(${status == "pending" ? "pending" : "off"})',
                style: const TextStyle(
                  color: Colors.white30,
                  fontSize: 9,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
          ),
        ),
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(color: Colors.white60, fontSize: 10),
        ),
      ],
    );
  }

  // ─── Wildfire 3-Tabs Bar ───
  Widget _buildWildfireTabBar() {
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
          _buildTabItem(
            'Fire Clusters (${_clusters.length})',
            1,
          ),
          _buildTabItem(
            'Impacted (${_impactedLocations.length})',
            2,
          ),
        ],
      ),
    );
  }

  Widget _buildTabItem(String title, int index) {
    final isSelected = _selectedTab == index;
    return Expanded(
      child: InkWell(
        onTap: () {
          setState(() => _selectedTab = index);
          _rebuildMapElements();
        },
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isSelected ? const Color(0xFF38B6FF) : Colors.white60,
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ),
            Container(
              height: 2.5,
              width: 50,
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

  // ─── TAB 0: OVERVIEW ───
  Widget _buildOverviewTab() {
    final event = _selectedEvent;
    if (event == null) return const SizedBox.shrink();

    final cluster = _selectedCluster;
    final totalAreaHa = event.activeAreaKm2 * 100.0;
    final currentAreaHa = cluster != null ? cluster.areaHa : totalAreaHa;
    final maxConf =
        cluster != null ? cluster.maxConfidence : event.maxConfidence;
    final confInfo = WildfireService.confidenceLevels[maxConf];
    final centroidLat =
        cluster != null ? cluster.centroidLat : event.centroidLat;
    final centroidLng =
        cluster != null ? cluster.centroidLng : event.centroidLng;
    final maxFrp = cluster != null ? cluster.maxFrpMw : event.maxFrpMw;

    final breakdown = WildfireService.getSeverityBreakdown(
      currentAreaHa,
      isAvailable: event.burnSeverityStatus == 'ready',
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Inspector Card
          _buildSelectedClusterInspector(
            cluster: cluster,
            areaHa: currentAreaHa,
            confInfo: confInfo,
            centroidLat: centroidLat,
            centroidLng: centroidLng,
            maxFrp: maxFrp,
          ),
          const SizedBox(height: 16),

          // Impact Summary Card (Handover v2 Section 5.4)
          _buildImpactSummaryCard(event),
          const SizedBox(height: 16),

          // Top Impacted Locations Card (Handover v2 Section 5.4)
          if (event.topImpactedLocations != null &&
              event.topImpactedLocations!.isNotEmpty) ...[
            _buildTopImpactedLocationsCard(event),
            const SizedBox(height: 16),
          ],

          // Burn Severity Breakdown Card (Handover v2 Section 5.9)
          _buildBurnSeverityBreakdownCard(
            breakdown: breakdown,
            status: event.burnSeverityStatus,
            activeAreaKm2: event.activeAreaKm2,
          ),
          const SizedBox(height: 16),

          // Fire History Card (Handover v2 Section 5.2)
          if (_historyEvents.length > 1) ...[
            _buildFireHistoryCard(),
            const SizedBox(height: 16),
          ],

          // Fire Statistics & Timeline Card (Handover v2 Section 5.6)
          _buildFireDetailsCard(event),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSelectedClusterInspector({
    required FireCluster? cluster,
    required double areaHa,
    required ConfidenceInfo? confInfo,
    required double centroidLat,
    required double centroidLng,
    required double maxFrp,
  }) {
    // Web-style: show lat and lng separately with degree notation
    final String latStr = centroidLat == 0.0
        ? '—'
        : '${centroidLat.abs().toStringAsFixed(4)}° ${centroidLat >= 0 ? 'N' : 'S'}';
    final String lngStr = centroidLng == 0.0
        ? '—'
        : '${centroidLng.abs().toStringAsFixed(4)}° ${centroidLng >= 0 ? 'E' : 'W'}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: const Color(0xFFE03131),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Center(
                  child: Text(
                    cluster != null ? '${cluster.clusterRank}' : '★',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  cluster != null
                      ? 'Selected fire cluster'
                      : 'Selected fire cluster',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (cluster != null) ...[
                const SizedBox(width: 8),
                InkWell(
                  onTap: () {
                    setState(() => _selectedCluster = null);
                    if (_selectedEvent != null) {
                      _fitMapToBounds(_selectedEvent!);
                    }
                  },
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF38B6FF).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: const Color(0xFF38B6FF).withValues(alpha: 0.4),
                        width: 0.8,
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.refresh, color: Color(0xFF38B6FF), size: 12),
                        SizedBox(width: 3),
                        Text(
                          'Reset',
                          style: TextStyle(
                            color: Color(0xFF38B6FF),
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 16),
          // 2x2 Grid Metrics — matches web layout
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  title: 'Estimated cluster area',
                  value: WildfireService.formatHa(areaHa),
                  subtitle: '${(areaHa / 100.0).toStringAsFixed(2)} km²',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricTile(
                  title: 'Max VIIRS confidence',
                  value: confInfo?.label ?? 'High',
                  subtitle: 'VIIRS active fire pixel',
                  valueColor: confInfo?.color ?? const Color(0xFFE03131),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  title: 'Centroid latitude',
                  value: latStr,
                  subtitle: 'Fire cluster center',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricTile(
                  title: 'Centroid longitude',
                  value: lngStr,
                  subtitle: 'Fire cluster center',
                ),
              ),
            ],
          ),
          // Open standalone map link (matches web)
          if (_selectedEvent?.viewerUrl != null) ...[
            const SizedBox(height: 12),
            InkWell(
              onTap: () => _openHighResViewer(_selectedEvent?.viewerUrl),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.open_in_new_rounded,
                      color: Color(0xFF38B6FF), size: 14),
                  SizedBox(width: 5),
                  Text(
                    'Open standalone map',
                    style: TextStyle(
                      color: Color(0xFF38B6FF),
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      decoration: TextDecoration.underline,
                      decorationColor: Color(0xFF38B6FF),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMetricTile({
    required String title,
    required String value,
    required String subtitle,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF141619),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: valueColor ?? Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white38, fontSize: 10),
          ),
        ],
      ),
    );
  }

  // ─── Impact Summary Card (Handover v2 Section 5.4) ───
  Widget _buildImpactSummaryCard(WildfireEvent event) {
    final summary = event.impactSummary ?? {};
    final impactedCount = event.impactedLocCount;
    final monitoredCount = event.locCount;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Facility & Location Impacts',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                monitoredCount > 0
                    ? '$impactedCount of $monitoredCount impacted'
                    : (impactedCount > 0
                        ? '$impactedCount impacted'
                        : 'Monitored SOVs'),
                style: TextStyle(
                  color: impactedCount > 0
                      ? const Color(0xFFFF7043)
                      : Colors.white38,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (impactedCount == 0 && summary.isEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF141619),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(Icons.check_circle_outline,
                      color: Color(0xFF81C784), size: 16),
                  SizedBox(width: 8),
                  Text(
                    'No monitored locations within 50 km',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ] else ...[
            // 4 Impact Level Chips: Critical, High, Moderate, Low
            Row(
              children: WildfireService.impactLevels.map((lvl) {
                final count = (summary[lvl.key] as num?)?.toInt() ?? 0;
                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: lvl.color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: lvl.color.withOpacity(0.4)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '$count',
                          style: TextStyle(
                            color: lvl.color,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lvl.label,
                          style: TextStyle(
                            color: lvl.color,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  // ─── Top Impacted Locations Card (Handover v2 Section 5.4) ───
  Widget _buildTopImpactedLocationsCard(WildfireEvent event) {
    final topList = event.topImpactedLocations;
    if (topList == null || topList.isEmpty) return const SizedBox.shrink();

    final items = topList.take(25).toList();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Top Impacted Locations (${items.length})',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                'Worst first · edge dist',
                style: TextStyle(color: Colors.white38, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...items.map((raw) {
            final item = raw is Map ? raw : {};
            final locName =
                (item['location_name'] ?? 'Facility Location').toString();
            final impactLvl =
                (item['impact_level'] ?? 'low').toString().toLowerCase();
            final distKm = (item['distance_km'] as num?)?.toDouble() ?? 0.0;
            final hasFireInHex = item['has_fire_in_hex'] == true;
            final lat = (item['latitude'] as num?)?.toDouble();
            final lng = (item['longitude'] as num?)?.toDouble();

            final lvlConfig = WildfireService.impactLevels.firstWhere(
              (l) => l.key == impactLvl,
              orElse: () => WildfireService.impactLevels.last,
            );

            return InkWell(
              onTap: () {
                if (lat != null && lng != null && _mapController != null) {
                  _mapController!.animateCamera(
                    CameraUpdate.newLatLngZoom(LatLng(lat, lng), 12.0),
                  );
                }
              },
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: lvlConfig.color.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: lvlConfig.color, width: 0.8),
                      ),
                      child: Text(
                        lvlConfig.label,
                        style: TextStyle(
                          color: lvlConfig.color,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        locName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (hasFireInHex) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD32F2F).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Text(
                          'fire in hex',
                          style: TextStyle(
                            color: Color(0xFFFF5252),
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                    Text(
                      distKm <= 0.05
                          ? '0 km'
                          : '${distKm.toStringAsFixed(1)} km',
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  // ─── Fire History Card (Handover v2 Section 5.2) ───
  Widget _buildFireHistoryCard() {
    if (_historyEvents.length <= 1) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.history_rounded,
                      color: Color(0xFF64B5F6), size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Fire History (${_historyEvents.length} updates)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              if (_isLoadingHistory)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Color(0xFF64B5F6)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 82,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _historyEvents.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = _historyEvents[index];
                final isSelected = item.id == _selectedEvent?.id;
                final isLatest = item.latestUpdate;
                final updateLabel = item.updateNumber != null
                    ? 'Update ${item.updateNumber}'
                    : 'Update ${_historyEvents.length - index}';
                final dateLabel = item.dataSourceDate ??
                    (item.lastDetectedDate.isNotEmpty
                        ? item.lastDetectedDate
                        : '—');
                final haLabel =
                    '${(item.activeAreaKm2 * 100).toStringAsFixed(0)} ha';

                return InkWell(
                  onTap: () {
                    if (!isSelected) _selectEvent(item);
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 170,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF38B6FF).withOpacity(0.12)
                          : const Color(0xFF141619),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected
                            ? const Color(0xFF38B6FF)
                            : Colors.white.withOpacity(0.08),
                        width: isSelected ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              updateLabel,
                              style: TextStyle(
                                color: isSelected
                                    ? const Color(0xFF38B6FF)
                                    : Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (isLatest)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF1B5E20),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'LATEST',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          dateLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 11),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              haLabel,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (item.impactedLocCount > 0)
                              Text(
                                '${item.impactedLocCount} impacted',
                                style: const TextStyle(
                                  color: Color(0xFFFF8A65),
                                  fontSize: 10,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBurnSeverityBreakdownCard({
    required List<SeverityClassInfo> breakdown,
    required String status,
    required double activeAreaKm2,
  }) {
    final cov = WildfireService.severityCoverage(breakdown, activeAreaKm2);
    final note = WildfireService.coverageNote(cov);
    // dataSourceDate shown in header like web
    final dateLabel = _selectedEvent?.dataSourceDate ?? '';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Burn Severity Breakdown',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                dateLabel.isNotEmpty ? dateLabel : 'Sentinel-2 dNBR',
                style: const TextStyle(color: Colors.white38, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (breakdown.isEmpty) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF141619),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline,
                      color: Color(0xFF64B5F6), size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Burn severity not available',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          WildfireService.layerStatusText[status] ??
                              'Sentinel-2 product is being computed by backend.',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            // Horizontal stacked progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 12,
                child: Row(
                  children: breakdown.map((item) {
                    final flex = (item.share * 1000).toInt();
                    if (flex <= 0) return const SizedBox.shrink();
                    return Expanded(
                      flex: flex,
                      child: Container(color: item.color),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 14),
            // Breakdown rows
            Column(
              children: breakdown.map((item) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: item.color,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.label,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      Text(
                        WildfireService.formatHa(item.ha),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 44,
                        child: Text(
                          '${(item.share * 100).toStringAsFixed(1)}%',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: Colors.white38,
                            fontSize: 11,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
            // Coverage note (Section 5.9)
            if (note.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                note,
                style: TextStyle(
                  color: cov?.partial == true
                      ? const Color(0xFFFFB74D)
                      : Colors.white54,
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildFireDetailsCard(WildfireEvent event) {
    final statusLabel =
        event.fireStatus.toLowerCase() == 'active' ? 'Active' : 'Ended';
    final statusColor = event.fireStatus.toLowerCase() == 'active'
        ? const Color(0xFFFF5252)
        : Colors.grey;

    final locationText = event.placeFormatted.isNotEmpty
        ? event.placeFormatted
        : WildfireService.formatLatLng(event.centroidLat, event.centroidLng);

    final detectedRange = (event.firstDetectedDate.isNotEmpty &&
            event.lastDetectedDate.isNotEmpty)
        ? '${event.firstDetectedDate} — ${event.lastDetectedDate} (satellite)'
        : (event.lastDetectedDate.isNotEmpty ? event.lastDetectedDate : '—');

    final updateText = event.updateNumber != null
        ? 'Update ${event.updateNumber} of ${_historyEvents.isNotEmpty ? _historyEvents.length : event.updateNumber}'
        : (event.latestUpdate ? 'Latest Update' : 'Prior Update');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Fire Details & Data Integrity',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: statusColor, width: 0.8),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildDetailRow('Location', locationText),
          _buildDetailRow('Update', updateText),
          _buildDetailRow('Status', statusLabel),
          _buildDetailRow('Detected', detectedRange),
          _buildDetailRow('Intensity',
              '${event.maxFrpMw.toStringAsFixed(1)} MW (fire radiative power)'),
          _buildDetailRow('Patches', '${event.clusterCount} patches'),
          _buildDetailRow('Event ID', event.id),
          _buildDetailRow(
            'VIIRS GeoTIFF Layer',
            event.fireConfidenceStatus == 'ready'
                ? 'Ready (Published)'
                : WildfireService.layerStatusText[event.fireConfidenceStatus] ??
                    'Pending',
          ),
          _buildDetailRow(
            'Sentinel-2 Severity Layer',
            event.burnSeverityStatus == 'ready'
                ? 'Ready (Published)'
                : WildfireService.layerStatusText[event.burnSeverityStatus] ??
                    'Not Available',
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white38, fontSize: 12)),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  // ─── TAB 1: DETECTED FIRE CLUSTERS ───
  // Filter: 0=ALL, 1=ACTIVE, 2=ENDED
  int _clusterFilterIndex = 0;

  Widget _buildDetectedClustersTab() {
    if (_clusters.isEmpty) {
      return const Center(
        child: Text(
          'No fire clusters detected for this update.',
          style: TextStyle(color: Colors.white54, fontSize: 13),
        ),
      );
    }

    // Clusters don't have a status field (they are from GeoJSON fire perimeter)
    // We use ALL / ACTIVE (first seen == last seen) / ENDED (first seen != last seen)
    final filteredClusters = _clusterFilterIndex == 0
        ? _clusters
        : _clusterFilterIndex == 1
            ? _clusters
                .where((c) =>
                    c.firstSeenDate.isEmpty || c.firstSeenDate == c.lastSeenDate)
                .toList()
            : _clusters
                .where((c) =>
                    c.firstSeenDate.isNotEmpty &&
                    c.firstSeenDate != c.lastSeenDate)
                .toList();

    return Column(
      children: [
        // Header row: title + filter tabs matching web
        Container(
          color: const Color(0xFF1E2024),
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Detected fire clusters (${_clusters.length})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  Text(
                    'Ranked by area · tap a row to view',
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // ALL | ACTIVE | ENDED filter tabs (matching web)
              Row(
                children: [
                  _buildClusterFilterTab('ALL', 0),
                  const SizedBox(width: 8),
                  _buildClusterFilterTab('ACTIVE', 1),
                  const SizedBox(width: 8),
                  _buildClusterFilterTab('ENDED', 2),
                ],
              ),
              const SizedBox(height: 8),
              // Table header row matching web
              Row(
                children: const [
                  SizedBox(width: 26),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Cluster / Location',
                      style: TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  SizedBox(
                    width: 70,
                    child: Text(
                      'Area',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                  SizedBox(width: 10),
                  SizedBox(
                    width: 60,
                    child: Text(
                      'Conf.',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          color: Colors.white38,
                          fontSize: 11,
                          fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const Divider(color: Colors.white12, height: 8),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
            itemCount: filteredClusters.length,
            itemBuilder: (context, index) {
              final cluster = filteredClusters[index];
              final isSelected =
                  _selectedCluster?.clusterRank == cluster.clusterRank;
              final confInfo =
                  WildfireService.confidenceLevels[cluster.maxConfidence];
              final locationStr = _selectedEvent?.placeFormatted.isNotEmpty ==
                      true
                  ? _selectedEvent!.placeFormatted
                  : WildfireService.formatLatLng(
                      cluster.centroidLat, cluster.centroidLng);

              return InkWell(
                onTap: () => _zoomToCluster(cluster),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF38B6FF).withOpacity(0.08)
                        : Colors.transparent,
                    border: Border(
                      bottom: BorderSide(
                          color: Colors.white.withOpacity(0.06), width: 1),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Rank badge
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE03131),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: Center(
                          child: Text(
                            '${cluster.clusterRank}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Cluster / Location column
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_selectedEvent?.eventName ?? 'Fire Cluster'}, Cluster ${cluster.clusterRank}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isSelected
                                    ? const Color(0xFF38B6FF)
                                    : Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (locationStr.isNotEmpty)
                              Text(
                                locationStr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white38, fontSize: 10),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Area column
                      SizedBox(
                        width: 70,
                        child: Text(
                          WildfireService.formatHa(cluster.areaHa),
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Confidence badge column
                      SizedBox(
                        width: 60,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: (confInfo?.color ?? Colors.red)
                                  .withOpacity(0.15),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: confInfo?.color ?? Colors.red,
                                width: 0.8,
                              ),
                            ),
                            child: Text(
                              '${cluster.confidenceLabel} (${cluster.maxConfidence})',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: confInfo?.color ?? Colors.red,
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildClusterFilterTab(String label, int index) {
    final isSelected = _clusterFilterIndex == index;
    return InkWell(
      onTap: () => setState(() => _clusterFilterIndex = index),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF38B6FF).withOpacity(0.15)
              : const Color(0xFF141619),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isSelected ? const Color(0xFF38B6FF) : Colors.white12,
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? const Color(0xFF38B6FF) : Colors.white54,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  // ─── TAB 2: IMPACTED LOCATIONS ───
  Widget _buildImpactedLocationsTab() {
    final filteredLocations = _impactedLocations.where((loc) {
      if (_locationSearchQuery.isEmpty) return true;
      return loc.locationName
              .toLowerCase()
              .contains(_locationSearchQuery.toLowerCase()) ||
          loc.sovId.toLowerCase().contains(_locationSearchQuery.toLowerCase());
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E2024),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: TextField(
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(
                      hintText: 'Search impacted facilities / SOVs...',
                      hintStyle: TextStyle(color: Colors.white38, fontSize: 12),
                      prefixIcon:
                          Icon(Icons.search, color: Colors.white38, size: 18),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                    onChanged: (val) {
                      setState(() => _locationSearchQuery = val);
                    },
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2024),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.white12),
                ),
                child: Center(
                  child: Text(
                    '${filteredLocations.length} SOVs',
                    style: const TextStyle(
                      color: Color(0xFF38B6FF),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: filteredLocations.isEmpty
              ? const Center(
                  child: Text(
                    'No impacted customer locations found in vicinity.',
                    style: TextStyle(color: Colors.white54, fontSize: 13),
                  ),
                )
              : ListView.builder(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  itemCount: filteredLocations.length,
                  itemBuilder: (context, index) {
                    final loc = filteredLocations[index];
                    final Color badgeColor;
                    switch (loc.impactLevel.toLowerCase()) {
                      case 'high':
                        badgeColor = const Color(0xFFFF5252);
                        break;
                      case 'medium':
                        badgeColor = const Color(0xFFFFB74D);
                        break;
                      default:
                        badgeColor = const Color(0xFF81C784);
                    }

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      color: const Color(0xFF1E2024),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(color: Colors.white.withOpacity(0.08)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: const Color(0xFF0288D1).withOpacity(0.2),
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: const Color(0xFF0288D1), width: 1.5),
                              ),
                              child: const Icon(
                                Icons.business_rounded,
                                color: Color(0xFF29B6F6),
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          loc.locationName,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: badgeColor.withOpacity(0.15),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                          border: Border.all(
                                            color: badgeColor,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: Text(
                                          loc.impactLevel.toUpperCase(),
                                          style: TextStyle(
                                            color: badgeColor,
                                            fontSize: 9,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'SOV: ${loc.sovId} • Distance: ${loc.distanceKm.toStringAsFixed(1)} km',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 11,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        WildfireService.formatLatLng(
                                            loc.lat, loc.lng),
                                        style: const TextStyle(
                                          color: Colors.white38,
                                          fontSize: 10,
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () => _zoomToLocation(loc),
                                        child: const Row(
                                          children: [
                                            Text(
                                              'View on map',
                                              style: TextStyle(
                                                color: Color(0xFF38B6FF),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            SizedBox(width: 4),
                                            Icon(Icons.arrow_forward_ios,
                                                color: Color(0xFF38B6FF),
                                                size: 10),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
