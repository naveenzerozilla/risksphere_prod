import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../design_system/components/custom_drawer.dart';
import '../../providers/custom_tile_providers.dart';
import 'earthquake_service.dart';

class EarthquakeScreen extends StatefulWidget {
  final EarthquakeEvent? initialEvent;
  final String? initialEventId;
  final String? initialEventName;

  const EarthquakeScreen({
    super.key,
    this.initialEvent,
    this.initialEventId,
    this.initialEventName,
  });

  @override
  State<EarthquakeScreen> createState() => _EarthquakeScreenState();
}

class _EarthquakeScreenState extends State<EarthquakeScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  // Events & selection
  List<EarthquakeEvent> _events = [];
  EarthquakeEvent? _selectedEvent;
  bool _isLoadingEvents = true;
  bool _isRefreshingMap = false;

  // Tabs: 0: Overview / Inspector, 1: Impacted Facilities
  int _selectedTab = 0;

  // Map state
  GoogleMapController? _mapController;
  MapType _currentMapType = MapType.normal;
  Set<TileOverlay> _tileOverlays = {};
  Set<Marker> _markers = {};
  LatLng _mapCenter = const LatLng(7.5868, -80.7690);
  double _zoomLevel = 6.0;
  bool _showMap = true;
  bool _isMapMaximized = false;

  // Impacted locations data
  List<EarthquakeLocationImpact> _impactedLocations = [];
  String _locationSearchQuery = '';

  // Timer for auto-refreshing Earth Engine tile URL (30 minutes as specified in Section 5)
  Timer? _refreshTimer;
  static const Duration _refreshInterval = Duration(minutes: 30);

  @override
  void initState() {
    super.initState();
    _loadEvents();
    _startRefreshTimer();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  void _startRefreshTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(_refreshInterval, (_) {
      if (mounted && _selectedEvent != null) {
        _refreshMapUrl();
      }
    });
  }

  Future<void> _loadEvents() async {
    setState(() => _isLoadingEvents = true);
    try {
      final targetId = widget.initialEventId ?? widget.initialEvent?.eventId;
      final targetName =
          widget.initialEventName ?? widget.initialEvent?.eventName;

      List<EarthquakeEvent> loadedEvents = [];
      EarthquakeEvent? match;

      // 1. If targetId is provided, fetch single event API first (/vendor_management/single_event/:eventId)
      if (targetId != null && targetId.isNotEmpty) {
        final fetched = await EarthquakeService.fetchEarthquakeEventById(
          targetId,
          eventName: targetName,
        );
        if (fetched != null) {
          match = fetched;
          loadedEvents.add(fetched);
        }
      }

      // 2. Fetch all earthquake events
      final events = await EarthquakeService.fetchEarthquakeEvents();
      if (!mounted) return;

      for (final e in events) {
        if (!loadedEvents.any((existing) => existing.eventId == e.eventId)) {
          loadedEvents.add(e);
        }
      }

      // 3. Match targetName or targetId if not yet matched
      if (match == null && targetId != null && targetId.isNotEmpty) {
        for (final e in loadedEvents) {
          if (e.eventId.toLowerCase() == targetId.toLowerCase()) {
            match = e;
            break;
          }
        }
      }

      if (match == null && targetName != null && targetName.isNotEmpty) {
        for (final e in loadedEvents) {
          final eName = e.eventName.toLowerCase();
          final tName = targetName.toLowerCase();
          if (eName == tName ||
              eName.contains(tName) ||
              tName.contains(eName)) {
            match = e;
            break;
          }
        }
      }

      // 4. Use initialEvent if provided
      match ??= widget.initialEvent;

      if (match != null &&
          !loadedEvents.any((e) => e.eventId == match!.eventId)) {
        loadedEvents.insert(0, match);
      }

      // 5. Only default to loadedEvents.first if NO targetId/targetName was requested
      if (match == null &&
          loadedEvents.isNotEmpty &&
          targetId == null &&
          targetName == null) {
        match = loadedEvents.first;
      }

      setState(() {
        _events = loadedEvents;
        _isLoadingEvents = false;
      });

      if (match != null) {
        _selectEvent(match);
      }
    } catch (e) {
      debugPrint('Error loading earthquake events: $e');
      if (mounted) setState(() => _isLoadingEvents = false);
    }
  }

  Future<void> _selectEvent(EarthquakeEvent event) async {
    setState(() {
      _selectedEvent = event;
      if (event.latitude != null &&
          event.longitude != null &&
          event.latitude != 0.0 &&
          event.longitude != 0.0) {
        _mapCenter = LatLng(event.latitude!, event.longitude!);
      }
      _zoomLevel = event.magnitude >= 7.0 ? 6.0 : 7.0;
      _impactedLocations = [];
      _markers = {};
      _tileOverlays = {};
    });

    // 1. Fetch fresh Earth Engine map URL on demand
    await _refreshMapUrl();

    // 2. Fetch impacted facilities (if any)
    _loadImpactedLocations(event.eventId);
  }

  Future<void> _refreshMapUrl() async {
    final event = _selectedEvent;
    if (event == null) return;

    setState(() => _isRefreshingMap = true);

    try {
      final fresh = await EarthquakeService.fetchFreshMapUrl(event.eventId);
      final tileUrl = fresh['tile_url'] as String?;
      final status = fresh['status'] as String? ?? event.status;

      List<MmiLegendItem> newLegend = event.legend;
      if (fresh['legend'] is List) {
        newLegend = (fresh['legend'] as List)
            .whereType<Map<String, dynamic>>()
            .map((item) => MmiLegendItem.fromJson(item))
            .toList();
      }

      if (mounted) {
        final updatedEvent = event.copyWith(
          tileUrl: tileUrl,
          status: status,
          legend: newLegend.isNotEmpty ? newLegend : event.legend,
        );

        final idx = _events.indexWhere((e) => e.eventId == event.eventId);
        if (idx != -1) {
          _events[idx] = updatedEvent;
        }

        setState(() {
          _selectedEvent = updatedEvent;
          _isRefreshingMap = false;
        });

        _buildMapVisuals();
      }
    } catch (e) {
      debugPrint('Error refreshing earthquake map URL: $e');
      if (mounted) {
        setState(() => _isRefreshingMap = false);
        _buildMapVisuals();
      }
    }
  }

  Future<void> _loadImpactedLocations(String eventId) async {
    final event = _selectedEvent;
    if (event == null) return;

    // Use embedded impact_wise_data if present
    if (event.impactWiseData.isNotEmpty) {
      final List<EarthquakeLocationImpact> allLocs = [];
      event.impactWiseData.forEach((_, list) => allLocs.addAll(list));
      if (mounted) {
        setState(() => _impactedLocations = allLocs);
        _buildMapVisuals();
      }
      return;
    }

    final locs = await EarthquakeService.fetchImpactedLocations(eventId);
    if (mounted && locs.isNotEmpty) {
      setState(() {
        _impactedLocations = locs;
        if ((event.latitude == null || event.latitude == 0.0) &&
            locs.first.latitude != 0.0) {
          _mapCenter = LatLng(locs.first.latitude, locs.first.longitude);
        }
      });
      _buildMapVisuals();
    }
  }

  void _buildMapVisuals() {
    final event = _selectedEvent;
    if (event == null) return;

    final Set<Marker> markers = {};
    final Set<TileOverlay> overlays = {};

    // 1. Epicentre Marker (Circle symbol scaled by magnitude: 6 + magnitude)
    if (event.latitude != null && event.longitude != null) {
      final epicentrePos = LatLng(event.latitude!, event.longitude!);
      markers.add(
        Marker(
          markerId: MarkerId('epicentre_${event.eventId}'),
          position: epicentrePos,
          infoWindow: InfoWindow(
            title: 'M ${event.magnitude.toStringAsFixed(1)} Epicentre',
            snippet: '${event.depthKm} depth · ${event.eventName}',
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        ),
      );
    }

    // 2. Impacted Locations Markers
    for (final loc in _impactedLocations) {
      if (loc.latitude != 0.0 && loc.longitude != 0.0) {
        double hue = BitmapDescriptor.hueYellow;
        if (loc.impact.toLowerCase() == 'high') {
          hue = BitmapDescriptor.hueRose;
        } else if (loc.impact.toLowerCase() == 'moderate') {
          hue = BitmapDescriptor.hueOrange;
        } else if (loc.impact.toLowerCase() == 'low') {
          hue = BitmapDescriptor.hueYellow;
        } else {
          hue = BitmapDescriptor.hueGreen;
        }

        markers.add(
          Marker(
            markerId: MarkerId('loc_${loc.locationId}'),
            position: LatLng(loc.latitude, loc.longitude),
            infoWindow: InfoWindow(
              title: loc.locationName,
              snippet:
                  'PGA: ${loc.impactScore.toStringAsFixed(3)}g · ${loc.impact}',
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(hue),
          ),
        );
      }
    }

    // 3. ShakeMap TileOverlay (Earth Engine tiles)
    final tileUrl = event.tileUrl;
    if (tileUrl != null &&
        tileUrl.isNotEmpty &&
        event.status != 'ASSET_NOT_READY') {
      overlays.add(
        TileOverlay(
          tileOverlayId: TileOverlayId('shakemap_${event.eventId}'),
          tileProvider: CustomTileProvider1(baseUrl: tileUrl),
          transparency: 0.15,
        ),
      );
    }

    setState(() {
      _markers = markers;
      _tileOverlays = overlays;
    });

    if (event.latitude != null &&
        event.longitude != null &&
        _mapController != null) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(event.latitude!, event.longitude!),
          _zoomLevel,
        ),
      );
    }
  }

  Future<void> _openUsgsPage(String url) async {
    final uri = Uri.parse(url);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open USGS event page')),
        );
      }
    } catch (e) {
      debugPrint('Error launching USGS url: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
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
        title: const Text(
          'Earthquake ShakeMap',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          IconButton(
            icon: _isRefreshingMap
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Color(0xFF64B5F6),
                    ),
                  )
                : const Icon(Icons.refresh, color: Colors.white),
            tooltip: 'Refresh Fresh ShakeMap URL',
            onPressed: _refreshMapUrl,
          ),
        ],
      ),
      body: _isLoadingEvents
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFF64B5F6)),
            )
          : Column(
              children: [
                if (_selectedEvent?.status == 'ASSET_NOT_READY')
                  _buildAssetNotReadyBanner(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (_isMapMaximized && _showMap) {
                        return Stack(
                          children: [
                            SizedBox(
                              width: constraints.maxWidth,
                              height: constraints.maxHeight,
                              child: _buildGoogleMap(),
                            ),
                            _buildMapControlsOverlay(),
                          ],
                        );
                      }

                      return Column(
                        children: [
                          if (_showMap)
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeInOut,
                              height: 280,
                              width: constraints.maxWidth,
                              child: Stack(
                                children: [
                                  _buildGoogleMap(),
                                  _buildMapControlsOverlay(),
                                  _buildMmiLegendBar(),
                                ],
                              ),
                            ),
                          _buildTabBar(),
                          Expanded(
                            child: _selectedTab == 0
                                ? _buildOverviewTab()
                                : _buildImpactedFacilitiesTab(),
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
    final Map<String, EarthquakeEvent> uniqueMap = {};
    for (final e in _events) {
      if (!uniqueMap.containsKey(e.eventId)) {
        uniqueMap[e.eventId] = e;
      }
    }
    final itemsList = uniqueMap.values.toList();

    final currentSelectedId = _selectedEvent?.eventId;
    final validSelectedId = itemsList.any((e) => e.eventId == currentSelectedId)
        ? currentSelectedId
        : (itemsList.isNotEmpty ? itemsList.first.eventId : null);

    return Container(
      color: const Color(0xFF1E2024),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const Icon(
            Icons.vibration_rounded,
            color: Color(0xFFFFB74D),
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: validSelectedId,
                isExpanded: true,
                dropdownColor: const Color(0xFF25282E),
                icon: const Icon(Icons.arrow_drop_down, color: Colors.white70),
                selectedItemBuilder: (context) {
                  return itemsList.map((e) {
                    return Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        e.formattedTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }).toList();
                },
                items: itemsList.map((e) {
                  final isSel = e.eventId == validSelectedId;
                  return DropdownMenuItem<String>(
                    value: e.eventId,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: e.magnitude >= 7.0
                                ? const Color(0xFFD32F2F)
                                : const Color(0xFFF57C00),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            'M ${e.magnitude.toStringAsFixed(1)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            e.eventName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isSel
                                  ? const Color(0xFF64B5F6)
                                  : Colors.white,
                              fontSize: 13,
                              fontWeight:
                                  isSel ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (newId) {
                  if (newId != null) {
                    final matched = itemsList.firstWhere(
                      (e) => e.eventId == newId,
                      orElse: () => _selectedEvent!,
                    );
                    _selectEvent(matched);
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── 409 ASSET_NOT_READY Banner ───
  Widget _buildAssetNotReadyBanner() {
    return Container(
      width: double.infinity,
      color: const Color(0xFF4A2C00),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: const Row(
        children: [
          Icon(Icons.info_outline, color: Color(0xFFFFB74D), size: 18),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Shaking map is still processing in Earth Engine. Epicentre shown.',
              style: TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Map Control Bar ───
  Widget _buildMapControlHeaderBar() {
    return Container(
      color: const Color(0xFF191B1F),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFE53935),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'USGS ShakeMap (MMI)',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          Row(
            children: [
              InkWell(
                onTap: () => setState(() => _showMap = !_showMap),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    children: [
                      Icon(
                        _showMap
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                        color: Colors.white60,
                        size: 15,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _showMap ? 'Hide Map' : 'Show Map',
                        style: const TextStyle(
                            color: Colors.white60, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              InkWell(
                onTap: () => setState(() => _isMapMaximized = !_isMapMaximized),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Row(
                    children: [
                      Icon(
                        _isMapMaximized
                            ? Icons.fullscreen_exit
                            : Icons.fullscreen,
                        color: const Color(0xFF64B5F6),
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _isMapMaximized ? 'Restore' : 'Maximize',
                        style: const TextStyle(
                          color: Color(0xFF64B5F6),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildGoogleMap() {
    return GoogleMap(
      mapType: _currentMapType,
      initialCameraPosition: CameraPosition(
        target: _mapCenter,
        zoom: _zoomLevel,
      ),
      markers: _markers,
      tileOverlays: _tileOverlays,
      onMapCreated: (ctrl) {
        _mapController = ctrl;
      },
    );
  }

  Widget _buildMapControlsOverlay() {
    return Positioned(
      top: 10,
      right: 10,
      child: Column(
        children: [
          FloatingActionButton.small(
            heroTag: 'eq_map_type',
            backgroundColor: const Color(0xFF1E2024),
            child:
                const Icon(Icons.layers_rounded, color: Colors.white, size: 20),
            onPressed: () {
              setState(() {
                _currentMapType = _currentMapType == MapType.normal
                    ? MapType.hybrid
                    : MapType.normal;
              });
            },
          ),
          const SizedBox(height: 8),
          FloatingActionButton.small(
            heroTag: 'eq_center',
            backgroundColor: const Color(0xFF1E2024),
            child: const Icon(Icons.my_location_rounded,
                color: Color(0xFF64B5F6), size: 18),
            onPressed: () {
              final ev = _selectedEvent;
              if (ev?.latitude != null &&
                  ev?.longitude != null &&
                  _mapController != null) {
                _mapController!.animateCamera(
                  CameraUpdate.newLatLngZoom(
                    LatLng(ev!.latitude!, ev.longitude!),
                    _zoomLevel,
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  // ─── On-Map MMI Legend Bar ───
  Widget _buildMmiLegendBar() {
    final legend = _selectedEvent?.legend ?? EarthquakeService.defaultLegend;
    final items = legend.where((l) => l.mmi != 'I').toList();

    return Positioned(
      bottom: 8,
      left: 8,
      right: 70,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xCC1E2024),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: items.map((l) {
              return Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF141619),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: l.color.withValues(alpha: 0.5)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: l.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      l.mmi,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  // ─── Tabs Bar ───
  Widget _buildTabBar() {
    final count = _impactedLocations.where((l) => l.impact.toLowerCase() != 'no').length;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF1E2024),
        border: Border(bottom: BorderSide(color: Colors.white12, width: 1)),
      ),
      child: Row(
        children: [
          _buildTabItem('Overview', 0),
          _buildTabItem('Impacted Locations ($count)', 1),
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
                style: TextStyle(
                  color: isSelected ? const Color(0xFF64B5F6) : Colors.white60,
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
                    isSelected ? const Color(0xFF64B5F6) : Colors.transparent,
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

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Key Metrics Inspector
          _buildMetricsCard(event),
          const SizedBox(height: 16),

          // 2. PGA Classification Impact Card
          _buildPgaImpactCard(event),
          const SizedBox(height: 16),

          // 3. MMI Intensity Legend Card
          _buildMmiLegendCard(event.legend),
          const SizedBox(height: 16),

          // 4. Detection & USGS Reference Card
          _buildDetailsCard(event),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildMetricsCard(EarthquakeEvent event) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: event.magnitude >= 7.0
                      ? const Color(0xFFD32F2F)
                      : const Color(0xFFF57C00),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'M ${event.magnitude.toStringAsFixed(1)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.eventName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      EarthquakeService.formatTimestamp(event.dataSourceDate),
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _buildMetricTile(
                  'Depth', event.depthKm, Icons.vertical_align_bottom_rounded),
              const SizedBox(width: 12),
              _buildMetricTile(
                'Magnitude',
                '${event.magnitude.toStringAsFixed(1)} Mw',
                Icons.waves_rounded,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildMetricTile(
                'Coordinates',
                EarthquakeService.formatLatLng(event.latitude, event.longitude),
                Icons.location_on_outlined,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricTile(String label, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFF141619),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF64B5F6), size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(color: Colors.white38, fontSize: 11),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─── MMI Intensity Legend Card ───
  Widget _buildMmiLegendCard(List<MmiLegendItem> legend) {
    final items = legend.where((l) => l.mmi != 'I').toList();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'MMI Shaking Intensity (ShakeMap)',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'USGS PGA',
                style: TextStyle(color: Colors.white38, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Color strip
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 10,
              child: Row(
                children: items.map((l) {
                  return Expanded(child: Container(color: l.color));
                }).toList(),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Legend grid items
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: items.map((l) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF141619),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: l.color.withValues(alpha: 0.4)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: l.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${l.mmi} (${l.label})',
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  // ─── PGA Impact Card ───
  Widget _buildPgaImpactCard(EarthquakeEvent event) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Facility PGA Impacts',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                '${event.impactedLocationsCount} facilities impacted',
                style: const TextStyle(
                  color: Color(0xFFFFB74D),
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _buildImpactLevelChip(
                  'High', '≥ 0.215g', const Color(0xFFE53935)),
              const SizedBox(width: 6),
              _buildImpactLevelChip(
                  'Moderate', '0.115–0.215g', const Color(0xFFFB8C00)),
              const SizedBox(width: 6),
              _buildImpactLevelChip(
                  'Low', '0.02–0.115g', const Color(0xFFFDD835)),
              const SizedBox(width: 6),
              _buildImpactLevelChip('No', '< 0.02g', const Color(0xFF43A047)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildImpactLevelChip(String level, String range, Color color) {
    int count = 0;
    if (_selectedEvent?.impactWiseData.containsKey(level) == true &&
        _selectedEvent!.impactWiseData[level]!.isNotEmpty) {
      count = _selectedEvent!.impactWiseData[level]?.length ?? 0;
    } else {
      count = _impactedLocations.where((loc) {
        final l = loc.impact.toLowerCase();
        final req = level.toLowerCase();
        if (req == 'high') return l == 'high';
        if (req == 'moderate') return l == 'moderate' || l == 'mod';
        if (req == 'low') return l == 'low';
        if (req == 'no') return l == 'no';
        return false;
      }).length;
    }

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              level,
              style: TextStyle(
                color: color,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              range,
              style: const TextStyle(color: Colors.white38, fontSize: 8),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Details Card ───
  Widget _buildDetailsCard(EarthquakeEvent event) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2024),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'USGS Event Reference',
            style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          _buildDetailRow('Event ID', event.eventId),
          _buildDetailRow('Vendor', event.vendorName),
          _buildDetailRow('Pipeline Status', event.status),
          _buildDetailRow(
            'Origin Time (UTC)',
            event.dataSourceDateRaw ??
                event.dataSourceDate?.toIso8601String() ??
                '—',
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
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─── TAB 1: IMPACTED FACILITIES ───
  String _impactFilter = 'all';

  Widget _buildImpactedFacilitiesTab() {
    final filteredLocations = _impactedLocations.where((loc) {
      if (loc.impact.toLowerCase() == 'no') return false; // Skip "No" class per spec!
      if (_impactFilter != 'all') {
        final lvl = loc.impact.toLowerCase();
        if (_impactFilter == 'high' && lvl != 'high') return false;
        if (_impactFilter == 'moderate' && lvl != 'moderate' && lvl != 'mod') return false;
        if (_impactFilter == 'low' && lvl != 'low') return false;
      }
      return true;
    }).toList();

    final impactedCountText = '${_impactedLocations.where((l) => l.impact.toLowerCase() != 'no').length}';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1E2024),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Impacted locations',
                  style: TextStyle(
                    color: Color(0xFF64B5F6),
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                Text(
                  '$impactedCountText locations · click a row to view',
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Filter Toggle Chips: All | High | Mod | Low in a single horizontal row
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildEqImpactFilterChip('all', 'All'),
                  const SizedBox(width: 6),
                  _buildEqImpactFilterChip('high', 'High'),
                  const SizedBox(width: 6),
                  _buildEqImpactFilterChip('moderate', 'Mod'),
                  const SizedBox(width: 6),
                  _buildEqImpactFilterChip('low', 'Low'),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (filteredLocations.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'No impacted customer facilities found',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ),
              )
            else
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filteredLocations.length,
                itemBuilder: (context, index) {
                  final loc = filteredLocations[index];
                  final Color color = EarthquakeService.pgaColors[loc.impact] ?? Colors.green;

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    color: const Color(0xFF141619),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                    ),
                    child: InkWell(
                      onTap: () {
                        if (loc.latitude != 0.0 && loc.longitude != 0.0 && _mapController != null) {
                          _mapController!.animateCamera(
                            CameraUpdate.newLatLngZoom(
                              LatLng(loc.latitude, loc.longitude),
                              12.0,
                            ),
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        child: Row(
                          children: [
                            Text(
                              '${index + 1}',
                              style: const TextStyle(
                                color: Colors.white38,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    loc.locationName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  if (loc.address.isNotEmpty)
                                    Text(
                                      loc.address,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white38,
                                        fontSize: 10,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              loc.impactScore > 0
                                  ? '${loc.impactScore.toStringAsFixed(3)} g'
                                  : '—',
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: color, width: 0.8),
                              ),
                              child: Text(
                                loc.impact,
                                style: TextStyle(
                                  color: color,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEqImpactFilterChip(String key, String label) {
    final isSelected = _impactFilter == key;
    return InkWell(
      onTap: () => setState(() => _impactFilter = key),
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF64B5F6).withValues(alpha: 0.2)
              : const Color(0xFF141619),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isSelected ? const Color(0xFF64B5F6) : Colors.white12,
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? const Color(0xFF64B5F6) : Colors.white54,
            fontSize: 10,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
