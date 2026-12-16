import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import '../../design_system/primitives/app_colors.dart';
import '../../providers/theme_provider.dart';
import '../listings/monitoring_sov.dart';
import 'climate_models.dart';
import 'climate_service.dart';

class _TappedSquareSnapshot {
  final RegionTapReading reading;
  final String what;
  final String units;
  final bool isSoil;

  const _TappedSquareSnapshot({
    required this.reading,
    required this.what,
    required this.units,
    required this.isSoil,
  });
}

class ClimateScreen extends StatefulWidget {
  final String? initialEventId;
  final String? initialEventName;

  const ClimateScreen({
    super.key,
    this.initialEventId,
    this.initialEventName,
  });

  @override
  State<ClimateScreen> createState() => _ClimateScreenState();
}

class _ClimateScreenState extends State<ClimateScreen> {
  GoogleMapController? _mapController;

  bool _isLoadingEvents = true;
  bool _isLoadingEventData = false;
  bool _isLoadingImpacts = false;
  String? _eventsErrorMessage;
  String? _weatherLayerError;

  List<ClimateEvent> _eventsList = [];
  ClimateEvent? _regionLatestEvent; // preserves other_events when viewing an older run
  ClimateEvent? _selectedEvent;

  ClimateMeta? _meta;
  RegionGrid? _regionGrid;
  ClimateImpacts? _impacts;

  // Selected options
  String _selectedMeasure = 'how_unusual'; // 'how_unusual' or 'forecast'
  String _selectedVariable = 'precip';
  int _selectedDays = 1;
  String _selectedSoilSide = 'wet'; // 'wet' or 'dry'
  String _selectedLevelFilter = 'All'; // 'All', '50+', '25–50', '10–25'

  // UI state
  _TappedSquareSnapshot? _tappedSquare;
  bool _showKeyPanel = false;
  bool _isFullScreen = false;
  ClimateLocationFeature? _selectedLocation;

  // Map primitives
  Set<Polygon> _polygons = {};
  Set<Marker> _markers = {};
  Set<GroundOverlay> _groundOverlays = {};
  final Map<String, BitmapDescriptor> _pinCache = {};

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
    setState(() {
      _isLoadingEvents = true;
      _eventsErrorMessage = null;
    });

    try {
      final events = await ClimateService.fetchClimateEvents();
      if (!mounted) return;
      _eventsList = events;

      if (_eventsList.isEmpty && widget.initialEventId != null) {
        final single =
            await ClimateService.fetchSingleEvent(widget.initialEventId!);
        if (!mounted) return;
        if (single != null) {
          _eventsList = [single];
        }
      }

      if (_eventsList.isEmpty) {
        setState(() => _isLoadingEvents = false);
        return;
      }

      ClimateEvent target = _eventsList.first;
      ClimateEvent? regionParent;

      final targetId = widget.initialEventId;
      if (targetId != null && targetId.isNotEmpty) {
        final direct = _eventsList.where(
          (e) => e.id == targetId || e.eventId == targetId,
        );
        if (direct.isNotEmpty) {
          target = direct.first;
        } else {
          // Check other_events of each listed event (Section 6.1)
          for (final listed in _eventsList) {
            if (listed.otherEvents.any((o) => o.eventId == targetId)) {
              final older = await ClimateService.fetchSingleEvent(targetId);
              if (older != null) {
                regionParent = listed;
                target = older;
              }
              break;
            }
          }
        }
      } else if (widget.initialEventName != null &&
          widget.initialEventName!.isNotEmpty) {
        final tLower = widget.initialEventName!.toLowerCase();
        final matched = _eventsList.where(
          (e) =>
              e.eventName.toLowerCase() == tLower ||
              e.eventName.toLowerCase().contains(tLower),
        );
        if (matched.isNotEmpty) target = matched.first;
      }

      await _selectEvent(target, regionLatestOverride: regionParent ?? target);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingEvents = false;
          _eventsErrorMessage = 'Could not load climate events: $e';
        });
      }
    }
  }

  Future<void> _selectEvent(
    ClimateEvent event, {
    ClimateEvent? regionLatestOverride,
  }) async {
    setState(() {
      if (regionLatestOverride != null) {
        _regionLatestEvent = regionLatestOverride;
      } else if (_eventsList.any((e) => e.id == event.id)) {
        _regionLatestEvent = event;
      }
      _selectedEvent = event;
      _isLoadingEvents = false;
      _isLoadingEventData = true;
      _isLoadingImpacts = true;
      _weatherLayerError = null;
      _tappedSquare = null;
      _selectedLocation = null;
      _selectedLevelFilter = 'All';
      _meta = null;
      _regionGrid = null;
      _impacts = null;
      _groundOverlays = {};
      _markers = {};
    });

    // Draw initial bounds outline & fit before region.json finishes loading (Section 3.1, 7.2)
    _updateOutlineOnly(event.region?.bounds);
    _fitToBounds(event.region?.bounds);

    final metaUrl = event.frontendUrls?['meta.json']?.toString();
    final regionUrl = event.frontendUrls?['region.json']?.toString();

    if (metaUrl == null || metaUrl.isEmpty) {
      _weatherLayerError = 'This event has no weather layers yet.';
    }

    final metaFuture = (metaUrl != null && metaUrl.isNotEmpty)
        ? ClimateService.fetchMetaJson(metaUrl)
        : Future.value(const ClimateFetchResult<ClimateMeta>());

    final regionFuture = (regionUrl != null && regionUrl.isNotEmpty)
        ? ClimateService.fetchRegionJson(regionUrl)
        : Future.value(const ClimateFetchResult<RegionGrid>());

    final impactsFuture = ClimateService.fetchClimateImpacts(event.id);

    final results = await Future.wait([metaFuture, regionFuture, impactsFuture]);
    if (!mounted || _selectedEvent?.id != event.id) return;

    final metaRes = results[0] as ClimateFetchResult<ClimateMeta>;
    final regionRes = results[1] as ClimateFetchResult<RegionGrid>;
    final impactsRes = results[2] as ClimateImpacts;

    String? layerErr;
    if (metaUrl == null || metaUrl.isEmpty) {
      layerErr = 'This event has no weather layers yet.';
    } else if (metaRes.data == null) {
      layerErr =
          'Could not load the weather layers (${metaRes.errorReason ?? 'unknown error'}).';
    } else if (regionUrl != null &&
        regionUrl.isNotEmpty &&
        regionRes.data == null) {
      layerErr =
          'Could not load the weather layers (${regionRes.errorReason ?? 'unknown error'}).';
    }

    setState(() {
      _meta = metaRes.data;
      _regionGrid = regionRes.data;
      _impacts = impactsRes;
      _weatherLayerError = layerErr;
      _isLoadingEventData = false;
      _isLoadingImpacts = false;
    });

    _applyDefaultView();
    await _updateMap();
  }

  void _applyDefaultView() {
    TopSignal? defaultSignal;

    if (_impacts != null && _impacts!.locations.isNotEmpty) {
      for (final loc in _impacts!.locations) {
        if (loc.worst != null) {
          defaultSignal = loc.worst;
          break;
        }
      }
    }

    if (defaultSignal == null &&
        _selectedEvent != null &&
        _selectedEvent!.topSignals.isNotEmpty) {
      defaultSignal = _selectedEvent!.topSignals.first;
    }

    if (defaultSignal != null) {
      _selectedVariable = defaultSignal.variable;
      _selectedDays =
          [1, 3, 5, 7].contains(defaultSignal.days) ? defaultSignal.days : 1;
      _selectedSoilSide = defaultSignal.tail == 'dry' ? 'dry' : 'wet';
      _selectedMeasure = 'how_unusual';
    } else {
      _selectedVariable = 'precip';
      _selectedDays = 1;
      _selectedSoilSide = 'wet';
      _selectedMeasure = 'how_unusual';
    }
  }

  void _updateOutlineOnly(ClimateBounds? bounds) {
    if (bounds == null) {
      setState(() => _polygons = {});
      return;
    }
    setState(() {
      _polygons = {
        Polygon(
          polygonId: const PolygonId('region_outline'),
          points: [
            LatLng(bounds.north, bounds.west),
            LatLng(bounds.north, bounds.east),
            LatLng(bounds.south, bounds.east),
            LatLng(bounds.south, bounds.west),
          ],
          fillColor: Colors.transparent,
          strokeColor: Colors.white.withValues(alpha: 0.45),
          strokeWidth: 1,
          consumeTapEvents: false,
          zIndex: 5,
        ),
      };
    });
  }

  void _fitToBounds(ClimateBounds? bounds) {
    if (_mapController == null || bounds == null) return;
    try {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(bounds.south, bounds.west),
            northeast: LatLng(bounds.north, bounds.east),
          ),
          24,
        ),
      );
    } catch (_) {}
  }

  Future<void> _updateMap() async {
    final bounds = _regionGrid?.bounds ?? _selectedEvent?.region?.bounds;
    _updateOutlineOnly(bounds);
    await _updateOverlayBitmap();
    await _updateLocationMarkers();
    _fitToBounds(bounds);
  }

  Future<void> _updateOverlayBitmap() async {
    final grid = _regionGrid;
    if (grid == null) {
      if (mounted) setState(() => _groundOverlays = {});
      return;
    }

    final layerKey = ClimateService.layerName(
      variable: _selectedVariable,
      days: _selectedDays,
      measure: _selectedMeasure,
      soilSide: _selectedSoilSide,
      meta: _meta,
    );

    final pngBytes = ClimateService.buildRegionOverlayPng(
      grid: grid,
      variable: _selectedVariable,
      days: _selectedDays,
      measure: _selectedMeasure,
      soilSide: _selectedSoilSide,
      metaVar: _meta?.variables[_selectedVariable],
      metaLayer: _meta?.layers[layerKey],
      levelFilter: _selectedLevelFilter,
    );

    if (pngBytes == null || !mounted) {
      if (mounted) setState(() => _groundOverlays = {});
      return;
    }

    final bitmap = BitmapDescriptor.bytes(
      pngBytes,
      bitmapScaling: MapBitmapScaling.none,
    );

    final overlay = GroundOverlay.fromBounds(
      groundOverlayId: const GroundOverlayId('climate_ground_overlay'),
      image: bitmap,
      bounds: LatLngBounds(
        southwest: LatLng(grid.bounds.south, grid.bounds.west),
        northeast: LatLng(grid.bounds.north, grid.bounds.east),
      ),
      transparency: 0.28, // 72% opacity (Section 7.3)
      zIndex: 2,
      clickable: false,
    );

    if (mounted) {
      setState(() {
        _groundOverlays = {overlay};
      });
    }
  }

  Future<BitmapDescriptor> _getPinIcon({
    required Color fillColor,
    required bool selected,
  }) async {
    final radiusPt = selected ? 10.0 : 7.0;
    final borderPt = selected ? 3.0 : 2.0;
    final key = '${fillColor.toARGB32()}_$selected';
    if (_pinCache.containsKey(key)) return _pinCache[key]!;

    const double scale = 2.0;
    final double r = radiusPt * scale;
    final double b = borderPt * scale;
    final int size = ((r + b) * 2 + 4).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final center = Offset(size / 2.0, size / 2.0);

    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = b,
    );

    final img = await recorder.endRecording().toImage(size, size);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    final desc = BitmapDescriptor.bytes(
      bytes!.buffer.asUint8List(),
      imagePixelRatio: scale,
    );
    _pinCache[key] = desc;
    return desc;
  }

  Future<void> _updateLocationMarkers() async {
    final locs = _impacts?.locations;
    if (locs == null || locs.isEmpty) {
      if (mounted) setState(() => _markers = {});
      return;
    }

    final newMarkers = <Marker>{};
    for (final loc in locs) {
      final isSelected = _selectedLocation?.locationId == loc.locationId;
      final pinColor = ClimateService.levelColor(loc.impactLevel);
      final icon = await _getPinIcon(fillColor: pinColor, selected: isSelected);

      newMarkers.add(
        Marker(
          markerId: MarkerId(loc.locationId),
          position: LatLng(loc.lat, loc.lng),
          icon: icon,
          anchor: const Offset(0.5, 0.5),
          zIndexInt: isSelected ? 50 : 10,
          infoWindow: InfoWindow(title: loc.locationName),
          onTap: () {
            setState(() => _selectedLocation = loc);
            _updateLocationMarkers();
          },
        ),
      );
    }

    if (mounted) {
      setState(() => _markers = newMarkers);
    }
  }

  void _handleMapTap(LatLng point) {
    final grid = _regionGrid;
    if (grid == null) return;

    final isSoil = ClimateService.isSoilVariable(_selectedVariable, _meta);
    final reading = ClimateService.regionValueAt(
      grid: grid,
      tapLat: point.latitude,
      tapLng: point.longitude,
      variable: _selectedVariable,
      days: _selectedDays,
      soilSide: _selectedSoilSide,
      isSoil: isSoil,
    );

    if (reading == null) {
      setState(() => _tappedSquare = null);
      return;
    }

    final mv = _meta?.variables[_selectedVariable];
    final what = isSoil
        ? ClimateService.variablePickerLabel(_selectedVariable, _meta)
        : (mv?.what ??
            ClimateService.fallbackWhats[_selectedVariable] ??
            _selectedVariable);
    final units = mv?.units ?? '';

    setState(() {
      _tappedSquare = _TappedSquareSnapshot(
        reading: reading,
        what: what,
        units: units,
        isSoil: isSoil,
      );
    });
  }

  MetaLayer? _currentMetaLayer() {
    final name = ClimateService.layerName(
      variable: _selectedVariable,
      days: _selectedDays,
      measure: _selectedMeasure,
      soilSide: _selectedSoilSide,
      meta: _meta,
    );
    return _meta?.layers[name];
  }

  List<Color> _currentBandColours() {
    final mv = _meta?.variables[_selectedVariable];
    return ClimateService.bandColoursFor(
      metaLayer: _currentMetaLayer(),
      tail: mv?.tail ?? 'wet',
      soilSide: _selectedSoilSide,
      isSoil: ClimateService.isSoilVariable(_selectedVariable, _meta),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);

    return PopScope(
      canPop: !_isFullScreen && !_showKeyPanel,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_showKeyPanel) {
          setState(() => _showKeyPanel = false);
        } else if (_isFullScreen) {
          setState(() => _isFullScreen = false);
        }
      },
      child: Scaffold(
        backgroundColor:
            themeProvider.getTheme.colorScheme.surfaceContainerLowest,
        appBar: AppBar(
          backgroundColor: const Color(0xFF1E1E1E),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back, color: Colors.white),
            onPressed: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const MontoringSovList()),
                );
              }
            },
          ),
          title: _buildHeaderTitle(),
          actions: [
            if (_selectedEvent?.eventStatus == 'inactive')
              Padding(
                padding: const EdgeInsets.only(right: 12.0),
                child: Chip(
                  label: const Text(
                    'Nothing unusual now',
                    style: TextStyle(fontSize: 10.5, color: Colors.white70),
                  ),
                  backgroundColor: Colors.transparent,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.30)),
                ),
              ),
          ],
        ),
        body: _isLoadingEvents
            ? const Center(child: CircularProgressIndicator())
            : _eventsErrorMessage != null
                ? Center(
                    child: Text(
                      _eventsErrorMessage!,
                      style: const TextStyle(color: Colors.white),
                    ),
                  )
                : _isFullScreen
                    ? _buildFullScreenMap()
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildRunHeaderLine(),
                            _buildStatCards(),
                            _buildMapSection(),
                            const SizedBox(height: 8),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: _buildCompactBandRow(),
                            ),
                            _buildControlsSection(),
                            _buildLocationsSection(),
                            _buildCaveatCard(),
                            const SizedBox(height: 36),
                          ],
                        ),
                      ),
      ),
    );
  }

  Widget _buildFullScreenMap() {
    return Stack(
      children: [
        _buildGoogleMap(),
        if (_isLoadingEventData)
          Container(
            color: Colors.black45,
            child: const Center(
              child: CircularProgressIndicator(color: AppColors.primaryMain),
            ),
          ),
        if (_tappedSquare != null) _buildTapCard(),
        Positioned(
          top: 10,
          right: 10,
          child: _buildFullScreenButton(),
        ),
        Positioned(
          bottom: 36,
          left: 12,
          child: _showKeyPanel ? _buildKeyPanelOverlay() : _buildMapKeyChip(),
        ),
        Positioned(
          bottom: 24,
          right: 10,
          child: _buildZoomControls(),
        ),
      ],
    );
  }

  Widget _buildHeaderTitle() {
    if (_eventsList.isEmpty) {
      return const Text(
        'No climate events',
        style: TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    if (_eventsList.length == 1) {
      return Text(
        _selectedEvent?.eventName ?? 'Weather outlook',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    final activeRegionId = _regionLatestEvent?.id ?? _selectedEvent?.id;
    final dropdownValue = _eventsList.any((e) => e.id == activeRegionId)
        ? activeRegionId
        : _eventsList.first.id;

    return Semantics(
      label: 'Region',
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: dropdownValue,
          isExpanded: true,
          dropdownColor: const Color(0xFF2B2B2B),
          icon: const Icon(Icons.arrow_drop_down, color: Colors.white),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          items: _eventsList
              .map(
                (evt) => DropdownMenuItem<String>(
                  value: evt.id,
                  child: Text(
                    evt.eventName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (val) {
            if (val != null) {
              final target = _eventsList.firstWhere((e) => e.id == val);
              _selectEvent(target, regionLatestOverride: target);
            }
          },
        ),
      ),
    );
  }

  Widget _buildRunHeaderLine() {
    final event = _selectedEvent;
    if (event == null) return const SizedBox.shrink();

    final latest = _regionLatestEvent ?? event;
    final otherEvents = latest.otherEvents;
    final runText = ClimateService.runLabel(event.runDtg);
    final windowStart = _meta?.windowStart ?? event.dataSourceDate ?? '';
    final fullLine = windowStart.isNotEmpty
        ? '$runText · outlook from $windowStart'
        : runText;

    if (otherEvents.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        color: const Color(0xFF141414),
        child: Text(
          fullLine,
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
      );
    }

    // Run picker when older runs exist (Section 6.3)
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: const Color(0xFF141414),
      child: Semantics(
        label: 'Model run',
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: event.id,
            isDense: true,
            isExpanded: true,
            dropdownColor: const Color(0xFF2B2B2B),
            icon: const Icon(Icons.arrow_drop_down,
                color: Colors.white60, size: 18),
            style: const TextStyle(color: Colors.white70, fontSize: 12),
            items: [
              DropdownMenuItem<String>(
                value: latest.id,
                child: Text(
                  'Latest: ${ClimateService.runLabel(latest.runDtg)}${windowStart.isNotEmpty ? " · outlook from $windowStart" : ""}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ...otherEvents.map(
                (o) => DropdownMenuItem<String>(
                  value: o.eventId,
                  child: Text(
                    'Run of ${o.date ?? o.eventId}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
            onChanged: (chosenId) async {
              if (chosenId == null || chosenId == event.id) return;
              if (chosenId == latest.id) {
                await _selectEvent(latest, regionLatestOverride: latest);
              } else {
                final older = await ClimateService.fetchSingleEvent(chosenId);
                if (older != null && mounted) {
                  await _selectEvent(older, regionLatestOverride: latest);
                }
              }
            },
          ),
        ),
      ),
    );
  }

  Widget _buildStatCards() {
    String locStatVal;
    if (_isLoadingImpacts) {
      locStatVal = '…';
    } else if (_impacts == null || _impacts!.failed) {
      locStatVal = '—';
    } else {
      locStatVal = '${_impacts!.impactedLocCount} of ${_impacts!.locCount}';
    }

    String highestRp = '—';
    String highestLocName = '';
    if (_impacts != null && _impacts!.locations.isNotEmpty) {
      final matches =
          _impacts!.locations.where((l) => l.impactLevel != null);
      if (matches.isNotEmpty) {
        final first = matches.first;
        highestRp = ClimateService.formatYears(first.returnPeriod);
        highestLocName = first.locationName;
      }
    }

    String strongestVal = '—';
    String strongestSub = '';
    if (_selectedEvent != null && _selectedEvent!.topSignals.isNotEmpty) {
      final top = _selectedEvent!.topSignals.first;
      strongestVal = ClimateService.formatYears(top.effectiveReturnPeriod);
      strongestSub = ClimateService.signalFirstTwoParts(top, _meta);
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          // Expanded(
          //   child: _StatCard(
          //     title: 'Your locations unusual',
          //     value: locStatVal,
          //     subText: '',
          //   ),
          // ),
          // const SizedBox(width: 8),
          Expanded(
            child: _StatCard(
              title: 'Highest return period',
              value: highestRp,
              subText: highestLocName,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _StatCard(
              title: 'Strongest in region',
              value: strongestVal,
              subText: strongestSub,
            ),
          ),
        ],
        ),
      ),
    );
  }

  Widget _buildGoogleMap() {
    return GoogleMap(
      mapType: MapType.hybrid,
      initialCameraPosition:
          const CameraPosition(target: LatLng(20, 0), zoom: 2),
      polygons: _polygons,
      markers: _markers,
      groundOverlays: _groundOverlays,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: false,
      tiltGesturesEnabled: false,
      myLocationButtonEnabled: false,
      onMapCreated: (controller) {
        _mapController = controller;
        final bounds = _regionGrid?.bounds ?? _selectedEvent?.region?.bounds;
        _fitToBounds(bounds);
      },
      onTap: _handleMapTap,
    );
  }

  Widget _buildMapSection() {
    return Container(
      height: 340,
      margin: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          _buildGoogleMap(),
          if (_isLoadingEventData)
            Container(
              color: Colors.black45,
              child: const Center(
                child: CircularProgressIndicator(color: AppColors.primaryMain),
              ),
            ),

          // Tap Card Top Left (Section 8)
          if (_tappedSquare != null) _buildTapCard(),

          // Full-screen button Top Right (Section 7.6)
          Positioned(
            top: 10,
            right: 10,
            child: _buildFullScreenButton(),
          ),

          // Map Key chip or Key Panel Bottom Left (Section 9)
          Positioned(
            bottom: 36,
            left: 12,
            child: _showKeyPanel ? _buildKeyPanelOverlay() : _buildMapKeyChip(),
          ),

          // Zoom + / - Bottom Right (Section 7.6)
          Positioned(
            bottom: 24,
            right: 10,
            child: _buildZoomControls(),
          ),
        ],
      ),
    );
  }

  Widget _buildFullScreenButton() {
    return Semantics(
      button: true,
      label: _isFullScreen ? 'Exit full screen' : 'Full screen',
      child: InkWell(
        onTap: () => setState(() => _isFullScreen = !_isFullScreen),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x4D000000),
                offset: Offset(0, 1),
                blurRadius: 4,
              ),
            ],
          ),
          child: Icon(
            _isFullScreen ? Icons.fullscreen_exit : Icons.fullscreen,
            size: 20,
            color: const Color(0xFF666666),
          ),
        ),
      ),
    );
  }

  Widget _buildZoomControls() {
    return Container(
      width: 36,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            offset: Offset(0, 1),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: 'Zoom in',
            child: InkWell(
              onTap: () => _mapController?.animateCamera(CameraUpdate.zoomIn()),
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Icon(Icons.add, size: 20, color: Color(0xFF666666)),
              ),
            ),
          ),
          Container(height: 1, width: 24, color: const Color(0xFFE0E0E0)),
          Semantics(
            button: true,
            label: 'Zoom out',
            child: InkWell(
              onTap: () =>
                  _mapController?.animateCamera(CameraUpdate.zoomOut()),
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Icon(Icons.remove, size: 20, color: Color(0xFF666666)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapKeyChip() {
    return Semantics(
      button: true,
      label: 'Map key',
      child: InkWell(
        onTap: () => setState(() => _showKeyPanel = true),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color.fromRGBO(18, 18, 18, 0.84),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white24),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.palette_outlined, size: 14, color: Colors.white),
              SizedBox(width: 5),
              Text('Map Key',
                  style: TextStyle(color: Colors.white, fontSize: 11.5)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTapCard() {
    final snap = _tappedSquare!;
    final r = snap.reading;
    final latStr = r.cellLat.toStringAsFixed(2);
    final lonStr = r.cellLon.toStringAsFixed(2);
    final dayWord = r.days == 1 ? 'day' : 'days';

    final fStr = ClimateService.formatValue(r.forecast, snap.units);
    final String unusualStr;
    if (!r.isLand) {
      unusualStr = 'sea square, no estimate';
    } else {
      final yr = ClimateService.formatYears(r.returnPeriod);
      final sideSuffix = snap.isSoil
          ? (r.isSoilDry ? ' (dry side)' : ' (wet side)')
          : '';
      unusualStr = '$yr$sideSuffix';
    }

    return Positioned(
      top: 10,
      left: 10,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color.fromRGBO(18, 18, 18, 0.86),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'Square at $latStr, $lonStr · ${r.days} $dayWord',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.65),
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: 'Close square details',
                  child: InkWell(
                    onTap: () => setState(() => _tappedSquare = null),
                    child: const Icon(Icons.close,
                        size: 16, color: Colors.white70),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${snap.what}: $fStr',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'How unusual: $unusualStr',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildKeyPanelOverlay() {
    final mv = _meta?.variables[_selectedVariable];
    final ml = _currentMetaLayer();
    final what = ClimateService.variablePickerLabel(_selectedVariable, _meta);
    final units = mv?.units ?? '';
    final bandCols = _currentBandColours();
    final bands = _meta?.returnPeriodBands ?? [];
    final shares = ml?.bandLandShare ?? [];

    const fallbackBandLabels = ['10–25 yr', '25–50 yr', '50–100 yr'];

    final double lo = ml?.colourRange?.lo ?? mv?.lo ?? 0.0;
    final double hi =
        ml?.colourRange?.hi ?? mv?.getHiForDays(_selectedDays) ?? 100.0;

    return Semantics(
      container: true,
      label: 'Map key',
      child: Container(
        width: 260,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color.fromRGBO(18, 18, 18, 0.84),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _selectedMeasure == 'forecast'
                        ? (units.isNotEmpty ? '$what ($units)' : what)
                        : 'Return period (how unusual)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Close map key',
                  child: InkWell(
                    onTap: () => setState(() => _showKeyPanel = false),
                    child: const Icon(Icons.close,
                        size: 16, color: Colors.white70),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_selectedMeasure == 'how_unusual') ...[
              for (int i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.5),
                  child: Row(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: i < bandCols.length
                              ? bandCols[i]
                              : Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          i < bands.length && bands[i].label.isNotEmpty
                              ? bands[i].label
                              : fallbackBandLabels[i],
                          style: const TextStyle(
                              color: Colors.white, fontSize: 11.5),
                        ),
                      ),
                      if (i < shares.length)
                        Text(
                          '${(shares[i] * 100).toStringAsFixed(2)}% of land',
                          style: const TextStyle(
                              color: Colors.white60, fontSize: 11),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              const Text(
                'Blank: under 10 yr, over 100 yr, or no estimate',
                style: TextStyle(color: Colors.white54, fontSize: 10),
              ),
            ] else ...[
              Container(
                height: 10,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: LinearGradient(
                    colors: mv?.ramp ??
                        const [Colors.yellow, Colors.orange, Colors.red],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    ClimateService.formatValue(lo, units),
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                  Text(
                    '${ClimateService.formatValue(hi, units)}+',
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCompactBandRow() {
    if (_selectedMeasure == 'forecast') {
      final mv = _meta?.variables[_selectedVariable];
      final ml = _currentMetaLayer();
      final units = mv?.units ?? '';
      final double lo = ml?.colourRange?.lo ?? mv?.lo ?? 0.0;
      final double hi =
          ml?.colourRange?.hi ?? mv?.getHiForDays(_selectedDays) ?? 100.0;

      return GestureDetector(
        onTap: () => setState(() => _showKeyPanel = true),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF1E1E1E),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            children: [
              Text(
                ClimateService.formatValue(lo, units),
                style: const TextStyle(color: Colors.white70, fontSize: 10.5),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  height: 8,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    gradient: LinearGradient(
                      colors: mv?.ramp ??
                          const [Colors.yellow, Colors.orange, Colors.red],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${ClimateService.formatValue(hi, units)}+',
                style: const TextStyle(color: Colors.white70, fontSize: 10.5),
              ),
            ],
          ),
        ),
      );
    }

    final bandCols = _currentBandColours();
    final bands = _meta?.returnPeriodBands ?? [];
    const fallback = ['10–25 yr', '25–50 yr', '50–100 yr'];
    const filterKeys = ['10–25', '25–50', '50+'];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (int i = 0; i < 3; i++)
            GestureDetector(
              onTap: () {
                final key = filterKeys[i];
                setState(() {
                  _selectedLevelFilter =
                      _selectedLevelFilter == key ? 'All' : key;
                });
                _updateOverlayBitmap();
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: _selectedLevelFilter == filterKeys[i]
                      ? AppColors.primaryMain.withValues(alpha: 0.2)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: bandCols[i],
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      i < bands.length && bands[i].label.isNotEmpty
                          ? bands[i].label
                          : fallback[i],
                      style: TextStyle(
                        color: _selectedLevelFilter == filterKeys[i]
                            ? AppColors.primaryMain
                            : Colors.white70,
                        fontSize: 11,
                        fontWeight: _selectedLevelFilter == filterKeys[i]
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildControlsSection() {
    final isSoil = ClimateService.isSoilVariable(_selectedVariable, _meta);

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: 'What to show',
            child: Row(
              children: [
                Expanded(
                  child: _buildToggleButton(
                    'How unusual',
                    'how_unusual',
                    _selectedMeasure,
                    (val) {
                      setState(() => _selectedMeasure = val);
                      _updateOverlayBitmap();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildToggleButton(
                    'Forecast',
                    'forecast',
                    _selectedMeasure,
                    (val) {
                      setState(() => _selectedMeasure = val);
                      _updateOverlayBitmap();
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          const Text('Weather',
              style: TextStyle(color: Colors.white60, fontSize: 11)),
          const SizedBox(height: 4),
          _buildGroupedWeatherPicker(),
          const SizedBox(height: 12),

          const Text('Window',
              style: TextStyle(color: Colors.white60, fontSize: 11)),
          const SizedBox(height: 4),
          Semantics(
            label: 'Window',
            child: Row(
              children: [1, 3, 5, 7].map((d) {
                final isSel = _selectedDays == d;
                return Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() => _selectedDays = d);
                      _updateOverlayBitmap();
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isSel
                            ? AppColors.primaryMain
                            : const Color(0xFF2B2B2B),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '$d day${d > 1 ? "s" : ""}',
                        style: TextStyle(
                          color: isSel ? Colors.black : Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          if (isSoil && _selectedMeasure == 'how_unusual') ...[
            const SizedBox(height: 12),
            const Text('Soil side',
                style: TextStyle(color: Colors.white60, fontSize: 11)),
            const SizedBox(height: 4),
            Semantics(
              label: 'Soil side',
              child: Row(
                children: [
                  Expanded(
                    child: _buildToggleButton(
                      'Unusually wet',
                      'wet',
                      _selectedSoilSide,
                      (val) {
                        setState(() => _selectedSoilSide = val);
                        _updateOverlayBitmap();
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildToggleButton(
                      'Unusually dry',
                      'dry',
                      _selectedSoilSide,
                      (val) {
                        setState(() => _selectedSoilSide = val);
                        _updateOverlayBitmap();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (_weatherLayerError != null) ...[
            const SizedBox(height: 10),
            Text(
              _weatherLayerError!,
              style: const TextStyle(color: Color(0xFFEF5350), fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildToggleButton(
    String label,
    String value,
    String currentValue,
    ValueChanged<String> onTap,
  ) {
    final isSel = currentValue == value;
    return Semantics(
      button: true,
      toggled: isSel,
      label: label,
      child: GestureDetector(
        onTap: () => onTap(value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSel ? AppColors.primaryMain : const Color(0xFF2B2B2B),
            borderRadius: BorderRadius.circular(6),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: isSel ? Colors.black : Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGroupedWeatherPicker() {
    final currentLabel =
        ClimateService.variablePickerLabel(_selectedVariable, _meta);

    return InkWell(
      onTap: () => _openGroupedWeatherSheet(),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: const Color(0xFF2B2B2B),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                currentLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
            const Icon(Icons.arrow_drop_down, color: Colors.white70),
          ],
        ),
      ),
    );
  }

  void _openGroupedWeatherSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.72,
        ),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
        decoration: const BoxDecoration(
          color: Color(0xFF1E2024),
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Weather',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: ClimateService.variableGroups.entries.map((group) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 4),
                          child: Text(
                            group.key,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        ...group.value.map((varKey) {
                          final isSel = _selectedVariable == varKey;
                          final label = ClimateService.variablePickerLabel(
                              varKey, _meta);
                          return ListTile(
                            dense: true,
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            tileColor: isSel
                                ? AppColors.primaryMain.withValues(alpha: 0.15)
                                : null,
                            title: Text(
                              label,
                              style: TextStyle(
                                color: isSel
                                    ? AppColors.primaryMain
                                    : Colors.white,
                                fontSize: 13.5,
                                fontWeight: isSel
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            trailing: isSel
                                ? const Icon(Icons.check,
                                    color: AppColors.primaryMain, size: 18)
                                : null,
                            onTap: () {
                              Navigator.pop(ctx);
                              setState(() => _selectedVariable = varKey);
                              _updateOverlayBitmap();
                            },
                          );
                        }),
                      ],
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationsSection() {
    return const SizedBox.shrink();
  }

  Widget _buildLocationsSectionDisabled() {
    final locations = _impacts?.locations ?? [];
    final filteredLocs = locations.where((loc) {
      if (_selectedLevelFilter == '50+') return loc.impactLevel == 'high';
      if (_selectedLevelFilter == '25–50') {
        return loc.impactLevel == 'moderate';
      }
      if (_selectedLevelFilter == '10–25') return loc.impactLevel == 'low';
      return true;
    }).toList();

    const filterHints = {
      'All': 'All return periods',
      '50+': 'Return period 50–100 yr',
      '25–50': 'Return period 25–50 yr',
      '10–25': 'Return period 10–25 yr',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Your locations',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Semantics(
                label: 'Filter by return period',
                child: Row(
                  children: ['All', '50+', '25–50', '10–25'].map((filter) {
                    final isSel = _selectedLevelFilter == filter;
                    return Tooltip(
                      message: filterHints[filter]!,
                      child: Semantics(
                        button: true,
                        toggled: isSel,
                        hint: filterHints[filter],
                        child: GestureDetector(
                          onTap: () {
                            setState(() => _selectedLevelFilter = filter);
                            _updateOverlayBitmap();
                          },
                          child: Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: isSel
                                  ? AppColors.primaryMain
                                  : const Color(0xFF2B2B2B),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              filter,
                              style: TextStyle(
                                color: isSel ? Colors.black : Colors.white70,
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isLoadingImpacts)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else if (_impacts == null || _impacts!.failed)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'Could not load your locations.',
                  style: TextStyle(color: Colors.white54, fontSize: 12.5),
                ),
              ),
            )
          else if (_impacts!.locCount == 0 && locations.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'None of your locations are in this region.',
                  style: TextStyle(color: Colors.white54, fontSize: 12.5),
                ),
              ),
            )
          else if (filteredLocs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  'No locations in this band.',
                  style: TextStyle(color: Colors.white54, fontSize: 12.5),
                ),
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredLocs.length,
              itemBuilder: (context, index) =>
                  _buildLocationRow(filteredLocs[index]),
            ),
        ],
      ),
    );
  }

  Widget _buildLocationRow(ClimateLocationFeature loc) {
    final isSelected = _selectedLocation?.locationId == loc.locationId;
    final dotColor = ClimateService.levelColor(loc.impactLevel);

    final placeStr = [loc.city, loc.state]
        .where((s) => s != null && s.trim().isNotEmpty)
        .join(', ');

    final metaVar = _meta?.variables[_selectedVariable];
    final units = metaVar?.units ?? '';
    final isSoil = ClimateService.isSoilVariable(_selectedVariable, _meta);

    double? fVal;
    double? rVal;
    double? rdVal;
    if (loc.grid != null) {
      final varMap = loc.grid![_selectedVariable];
      if (varMap is Map) {
        final daysMap =
            varMap[_selectedDays.toString()] ?? varMap[_selectedDays];
        if (daysMap is Map) {
          if (daysMap['f'] is num) fVal = (daysMap['f'] as num).toDouble();
          if (daysMap['r'] is num) rVal = (daysMap['r'] as num).toDouble();
          if (daysMap['rd'] is num) rdVal = (daysMap['rd'] as num).toDouble();
        }
      }
    }

    final cellSource = loc.cell?['source']?.toString();
    final String line1;
    if (loc.impactLevel != null) {
      line1 =
          'Most unusual: ${ClimateService.signalText(loc.worst, _meta)}';
    } else if (cellSource == 'none') {
      line1 = 'No estimate here';
    } else {
      line1 = 'Nothing unusual for the season';
    }

    final drySuffix = (isSoil && rdVal != null)
        ? ' · dry ${ClimateService.formatYears(rdVal)}'
        : '';
    final line2 =
        'This view: ${ClimateService.formatValue(fVal, units)} · ${ClimateService.formatYears(rVal)}$drySuffix';

    // Pill colour & text colour per worst signal's side (Section 11.2)
    final worstSide = loc.worst?.tail ?? 'wet';
    final pillBandIdx = ClimateService.bandIndex(loc.returnPeriod);
    final sideCols = ClimateService.bandColoursFor(
      tail: worstSide,
      soilSide: worstSide,
      isSoil: worstSide == 'dry',
    );
    final Color pillBg = (loc.impactLevel != null && pillBandIdx != null)
        ? sideCols[pillBandIdx]
        : const Color(0xFF333333);
    final Color pillFg = (loc.impactLevel != null && pillBandIdx != null)
        ? ClimateService.pillTextColor(side: worstSide, bandIdx: pillBandIdx)
        : Colors.white60;

    final distNum = loc.cell?['distance_km'] as num?;
    final distHint = distNum != null
        ? ' (${distNum.toStringAsFixed(distNum < 10 ? 1 : 0)} km from the square centre)'
        : '';

    return GestureDetector(
      onTap: () {
        setState(() => _selectedLocation = loc);
        _updateLocationMarkers();
        _mapController
            ?.animateCamera(CameraUpdate.newLatLng(LatLng(loc.lat, loc.lng)));
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFF1E1E1E),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppColors.primaryMain : Colors.white10,
            width: isSelected ? 1.4 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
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
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (placeStr.isNotEmpty)
                        Text(
                          placeStr,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: pillBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    loc.impactLevel != null
                        ? ClimateService.formatYears(loc.returnPeriod)
                        : '—',
                    style: TextStyle(
                      color: pillFg,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(line1,
                style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
            const SizedBox(height: 2),
            Text(line2,
                style: const TextStyle(color: Colors.white54, fontSize: 11)),
            if (cellSource == 'nearest_land')
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Uses the nearest land square$distHint',
                  style: const TextStyle(color: Colors.white38, fontSize: 10),
                ),
              )
            else if (cellSource == 'none')
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'No land square nearby$distHint',
                  style: const TextStyle(color: Colors.white38, fontSize: 10),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCaveatCard() {
    final rawWarning =
        _meta?.caveats?['threshold_warnings']?.toString().trim() ?? '';
    final warningText = rawWarning.isEmpty
        ? ''
        : (rawWarning.endsWith('.') ? ' $rawWarning' : ' $rawWarning.');

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, color: Colors.white60, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Return periods are seasonal estimates',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'A 1-in-25-year value means a 4% chance in this season, from CFSv2 thresholds. They are not validated annual return levels, and values over 100 years show as blank, like ordinary weather.$warningText',
                  style: const TextStyle(color: Colors.white54, fontSize: 10.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final String subText;

  const _StatCard({
    required this.title,
    required this.value,
    required this.subText,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1E1E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 10),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
          if (subText.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              subText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white38, fontSize: 9.5),
            ),
          ],
        ],
      ),
    );
  }
}
