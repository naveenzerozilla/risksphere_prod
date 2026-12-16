import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../geotiff_decoder.dart';
import '../wildfire_geometry.dart';
import '../wildfire_service.dart';

class ChartItem {
  final String label;
  final double ha;
  final Color color;

  const ChartItem({
    required this.label,
    required this.ha,
    required this.color,
  });
}

class WildfireChartCard extends StatefulWidget {
  final WildfireEvent event;
  final WildfireColorKey colorKey;
  final WildfirePeriod period;
  final String periodLine;
  final String latestPassPeriodLine;
  final bool isLoadingFiles;
  final ConfidenceGrid? confidenceGrid;
  final List<FireHotspot> hotspots;
  final String newestDayYmd;
  final GeoTiffRaster? burnRaster;
  final List<List<List<LatLng>>> perimeterPolygons;

  const WildfireChartCard({
    super.key,
    required this.event,
    required this.colorKey,
    required this.period,
    required this.periodLine,
    required this.latestPassPeriodLine,
    required this.isLoadingFiles,
    required this.confidenceGrid,
    required this.hotspots,
    required this.newestDayYmd,
    required this.burnRaster,
    required this.perimeterPolygons,
  });

  @override
  State<WildfireChartCard> createState() => _WildfireChartCardState();
}

class _WildfireChartCardState extends State<WildfireChartCard> {
  int? _tappedBarIndex;

  @override
  void didUpdateWidget(covariant WildfireChartCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.colorKey != widget.colorKey ||
        oldWidget.period != widget.period ||
        oldWidget.event.id != widget.event.id) {
      _tappedBarIndex = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final _ChartSpec spec = _buildChartSpec();
    final String semanticsDesc = spec.items.isNotEmpty
        ? '${spec.title}: ${spec.items.map((e) => '${e.label} ${WildfireService.shortHa(e.ha)} ha').join(', ')}'
        : '${spec.title}: ${spec.noDataText ?? ''}';

    return Semantics(
      label: semanticsDesc,
      child: Container(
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
            _buildHeader(context, spec.title, spec.infoText),
            const SizedBox(height: 8),
            if (widget.isLoadingFiles && spec.items.isEmpty)
              const SizedBox(
                height: 150,
                child: Center(
                  child: Text(
                    'Loading…',
                    style: TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                ),
              )
            else if (spec.noDataText != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  spec.noDataText!,
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              )
            else ...[
              LogScaleColumnChart(
                items: spec.items,
                selectedIndex: _tappedBarIndex,
                onTapBar: (idx) {
                  setState(() {
                    _tappedBarIndex = _tappedBarIndex == idx ? null : idx;
                  });
                },
              ),
              if (_tappedBarIndex != null &&
                  _tappedBarIndex! >= 0 &&
                  _tappedBarIndex! < spec.items.length) ...[
                const SizedBox(height: 6),
                _buildTappedTooltip(
                  spec.items[_tappedBarIndex!],
                  spec.totalForPercent,
                  spec.percentNoun,
                ),
              ],
              if (spec.noteLines.isNotEmpty) ...[
                const SizedBox(height: 6),
                for (final line in spec.noteLines)
                  Text(
                    line,
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTappedTooltip(
    ChartItem item,
    double totalHa,
    String noun,
  ) {
    final pct = totalHa > 0 ? ((item.ha / totalHa) * 100.0).round() : 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '${item.label}: ${WildfireService.formatHa(item.ha)} · $pct% of $noun',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, String title, String infoText) {
    return Row(
      children: [
        Flexible(
          child: Text(
            title,
            style: const TextStyle(
              color: Color(0xFF38B6FF),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 6),
        InkWell(
          onTap: () => _showInfoDialog(context, title, infoText),
          borderRadius: BorderRadius.circular(12),
          child: const Padding(
            padding: EdgeInsets.all(2),
            child: Icon(
              Icons.info_outline_rounded,
              color: Colors.white54,
              size: 14,
            ),
          ),
        ),
      ],
    );
  }

  void _showInfoDialog(BuildContext context, String title, String infoText) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2024),
        title: Text(
          title,
          style: const TextStyle(color: Colors.white, fontSize: 15),
        ),
        content: Text(
          infoText,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 13,
            height: 1.4,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text(
              'OK',
              style: TextStyle(color: Color(0xFF38B6FF)),
            ),
          ),
        ],
      ),
    );
  }

  _ChartSpec _buildChartSpec() {
    switch (widget.colorKey) {
      case WildfireColorKey.confidence:
        const title = 'Fire area by confidence';
        const info =
            'Area of the fire squares at each confidence level: how sure the satellite is that it saw fire there. A square counts in full even if only part of it burned. Log scale: each gridline is 10 times the one below.';
        final grid = widget.confidenceGrid;
        if (grid == null) {
          final status = widget.event.fireConfidenceStatus;
          final note = (status == 'pending' ||
                  status == 'failed' ||
                  status == 'timeout' ||
                  status == 'no_imagery')
              ? WildfireService.statusNoteFor(status)
              : 'Not available for this update.';
          return const _ChartSpec(
            title: title,
            infoText: info,
            noDataText: 'Not available for this update.',
          ).copyWithNoData(note);
        }

        final areas = computeConfidenceAreasHa(grid);
        if (!areas.hasAny) {
          return const _ChartSpec(
            title: title,
            infoText: info,
            noDataText: 'Not available for this update.',
          );
        }

        final items = [
          ChartItem(
            label: 'Low',
            ha: areas.haByLevel[7] ?? 0.0,
            color: const Color(0xFFFFD43B),
          ),
          ChartItem(
            label: 'Normal',
            ha: areas.haByLevel[8] ?? 0.0,
            color: const Color(0xFFFF922B),
          ),
          ChartItem(
            label: 'High',
            ha: areas.haByLevel[9] ?? 0.0,
            color: const Color(0xFFE03131),
          ),
        ];
        final total = items.fold<double>(0.0, (s, e) => s + e.ha);
        final effectivePeriodLine = (widget.period == WildfirePeriod.allDays &&
                widget.hotspots.isEmpty)
            ? widget.latestPassPeriodLine
            : widget.periodLine;
        return _ChartSpec(
          title: title,
          infoText: info,
          items: items,
          totalForPercent: total,
          percentNoun: 'the fire squares',
          noteLines: [
            '$effectivePeriodLine · VIIRS ${areas.squareSizeLabel} squares · log scale'
          ],
        );

      case WildfireColorKey.heat:
        const title = 'Fire area by heat';
        const info =
            'Area of the fire squares at each heat level, by each square\'s latest reading (FRP, MW). A square counts in full. Log scale: each gridline is 10 times the one below.';
        if (widget.hotspots.isEmpty) {
          final hasUrl = (widget.event.fireHotspotsUrl ?? '').isNotEmpty;
          return _ChartSpec(
            title: title,
            infoText: info,
            noDataText: hasUrl
                ? 'Not available for this update.'
                : WildfireService.statusNoteFor('no_hotspots'),
          );
        }

        final periodHotspots = widget.period == WildfirePeriod.latestPass
            ? widget.hotspots.where((h) => h.newestDay).toList()
            : widget.hotspots;

        final Map<HotspotHeatLevel, double> haMap = {
          for (final lvl in kHotspotLevels) lvl.level: 0.0,
        };
        final cutoffs = widget.event.hotspotSummary?.levelsMw;
        for (final h in periodHotspots) {
          final lvl = h.levelSpec(cutoffs: cutoffs).level;
          haMap[lvl] = (haMap[lvl] ?? 0.0) + hotspotAreaHa(h.lat);
        }
        final items = kHotspotLevels
            .map((spec) => ChartItem(
                  label: spec.label,
                  ha: haMap[spec.level] ?? 0.0,
                  color: spec.color,
                ))
            .toList();
        final total = items.fold<double>(0.0, (s, e) => s + e.ha);
        return _ChartSpec(
          title: title,
          infoText: info,
          items: items,
          totalForPercent: total,
          percentNoun: 'the fire squares',
          noteLines: ['${widget.periodLine} · log scale'],
        );

      case WildfireColorKey.spread:
        const title = 'Fire area by day first seen';
        const info =
            'Area of the fire squares by how many days before the newest day they first burned: how the fire grew. Log scale: each gridline is 10 times the one below.';
        if (widget.hotspots.isEmpty) {
          final hasUrl = (widget.event.fireHotspotsUrl ?? '').isNotEmpty;
          return _ChartSpec(
            title: title,
            infoText: info,
            noDataText: hasUrl
                ? 'Not available for this update.'
                : WildfireService.statusNoteFor('no_hotspots'),
          );
        }

        final periodHotspots = widget.period == WildfirePeriod.latestPass
            ? widget.hotspots.where((h) => h.newestDay).toList()
            : widget.hotspots;

        final Map<String, double> haByBand = {
          for (final b in kAgeBands) b.key: 0.0,
        };
        for (final h in periodHotspots) {
          final ageDays = computeAgeDays(h.firstBurnedDay, widget.newestDayYmd);
          final band = ageBandForDays(ageDays);
          haByBand[band.key] = (haByBand[band.key] ?? 0.0) + hotspotAreaHa(h.lat);
        }
        final items = kAgeBands
            .map((b) => ChartItem(
                  label: b.label,
                  ha: haByBand[b.key] ?? 0.0,
                  color: b.color,
                ))
            .toList();
        final total = items.fold<double>(0.0, (s, e) => s + e.ha);
        final dayLabel = WildfireService.dayText(widget.newestDayYmd);
        final noteLine = dayLabel.isNotEmpty
            ? '${widget.periodLine} · days before $dayLabel · log scale'
            : '${widget.periodLine} · days before the newest day · log scale';
        return _ChartSpec(
          title: title,
          infoText: info,
          items: items,
          totalForPercent: total,
          percentNoun: 'the fire squares',
          noteLines: [noteLine],
        );

      case WildfireColorKey.burn:
        const title = 'Burned area by severity';
        const info =
            'How much land inside the fire outline burned at each level, from Sentinel-2 images before and after the fire (20 m pixels). Levels by burn strength (dNBR): Low 0.10–0.27, Medium-Low 0.27–0.44, Medium-High 0.44–0.66, High above 0.66. Unburned land and land with no clear image (cloud, smoke, or no picture yet) are listed under the chart. Log scale: each gridline is 10 times the one below.';

        if (widget.event.burnSeverityStatus.toLowerCase() != 'ready' ||
            widget.burnRaster == null) {
          final status = widget.event.burnSeverityStatus.toLowerCase();
          final note = status == 'ready'
              ? 'Not available for this update.'
              : WildfireService.statusNoteFor(status);
          return _ChartSpec(
            title: title,
            infoText: info,
            noDataText: note,
          );
        }

        final burnAreas = computeBurnSeverityAreasHa(
          widget.burnRaster!,
          widget.perimeterPolygons,
        );
        final items = [
          ChartItem(
            label: 'Low',
            ha: burnAreas.lowHa,
            color: const Color(0xFF91CF60),
          ),
          ChartItem(
            label: 'Medium-Low',
            ha: burnAreas.modLowHa,
            color: const Color(0xFFFEE08B),
          ),
          ChartItem(
            label: 'Medium-High',
            ha: burnAreas.modHighHa,
            color: const Color(0xFFF46D43),
          ),
          ChartItem(
            label: 'High',
            ha: burnAreas.highHa,
            color: const Color(0xFFA50026),
          ),
        ];

        final line1 = burnAreas.hasPerimeter
            ? 'Unburned ${WildfireService.formatHa(burnAreas.unburnedHa)} · No clear image ${WildfireService.formatHa(burnAreas.noClearImageHa)} · log scale'
            : 'Unburned ${WildfireService.formatHa(burnAreas.unburnedHa)} · log scale';

        final preText =
            WildfireService.windowText(widget.event.burnSeverityPreDates);
        final postText =
            WildfireService.windowText(widget.event.burnSeverityPostDates);
        final notes = <String>[line1];
        if (preText.isNotEmpty && postText.isNotEmpty) {
          notes.add('Sentinel-2 images: before $preText · after $postText');
        }

        return _ChartSpec(
          title: title,
          infoText: info,
          items: items,
          totalForPercent: burnAreas.totalHa,
          percentNoun: 'the land inside the fire outline',
          noteLines: notes,
        );
    }
  }
}

class _ChartSpec {
  final String title;
  final String infoText;
  final List<ChartItem> items;
  final double totalForPercent;
  final String percentNoun;
  final List<String> noteLines;
  final String? noDataText;

  const _ChartSpec({
    required this.title,
    required this.infoText,
    this.items = const [],
    this.totalForPercent = 0.0,
    this.percentNoun = '',
    this.noteLines = const [],
    this.noDataText,
  });

  _ChartSpec copyWithNoData(String text) => _ChartSpec(
        title: title,
        infoText: infoText,
        noDataText: text,
      );
}

class LogScaleColumnChart extends StatelessWidget {
  final List<ChartItem> items;
  final int? selectedIndex;
  final ValueChanged<int>? onTapBar;

  const LogScaleColumnChart({
    super.key,
    required this.items,
    this.selectedIndex,
    this.onTapBar,
  });

  @override
  Widget build(BuildContext context) {
    final nonZeroVals = items.map((e) => e.ha).where((v) => v > 0).toList();

    double minY = 0.1;
    double maxY = 10.0;

    if (nonZeroVals.isNotEmpty) {
      final minVal = nonZeroVals.reduce(math.min);
      final maxVal = nonZeroVals.reduce(math.max);

      final minExp = (math.log(minVal) / math.ln10).floor();
      final maxExp = (math.log(maxVal) / math.ln10).ceil();

      minY = math.pow(10, minExp).toDouble();
      maxY = math.max(math.pow(10, maxExp).toDouble(), minY * 10.0);
    }

    final minLog = math.log(minY) / math.ln10;
    final maxLog = math.log(maxY) / math.ln10;

    final List<double> ticks = [];
    for (int i = minLog.round(); i <= maxLog.round(); i++) {
      ticks.add(math.pow(10, i).toDouble());
    }

    return SizedBox(
      height: 150,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const double leftPadding = 38.0;
          const double topPadding = 16.0;
          const double bottomPadding = 28.0;

          final plotWidth = math.max(40.0, constraints.maxWidth - leftPadding);
          final plotHeight =
              math.max(20.0, constraints.maxHeight - topPadding - bottomPadding);

          return Stack(
            clipBehavior: Clip.none,
            children: [
              const Positioned(
                left: 0,
                top: 0,
                child: Text(
                  'ha',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ),

              for (final tick in ticks)
                Builder(
                  builder: (context) {
                    final tLog = math.log(tick) / math.ln10;
                    final ratio = (tLog - minLog) / (maxLog - minLog);
                    final y = topPadding + plotHeight * (1.0 - ratio);

                    return Stack(
                      children: [
                        Positioned(
                          left: 0,
                          top: y - 6,
                          child: SizedBox(
                            width: 32,
                            child: Text(
                              WildfireService.shortHa(tick),
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: leftPadding,
                          top: y,
                          width: plotWidth,
                          child: Container(
                            height: 1,
                            color: Colors.white12,
                          ),
                        ),
                      ],
                    );
                  },
                ),

              // Bars
              Positioned(
                left: leftPadding,
                top: 0,
                width: plotWidth,
                height: topPadding + plotHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: items.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final item = entry.value;
                    final double barVal = item.ha;
                    double barHeight = 0.0;

                    if (barVal > 0) {
                      final valLog = math.log(barVal) / math.ln10;
                      final ratio = ((valLog - minLog) / (maxLog - minLog))
                          .clamp(0.04, 1.0);
                      barHeight = plotHeight * ratio;
                    }

                    final isSelected = selectedIndex == idx;

                    return Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTapBar?.call(idx),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              barVal > 0
                                  ? WildfireService.shortHa(barVal)
                                  : '0',
                              style: TextStyle(
                                color: barVal > 0
                                    ? Colors.white
                                    : Colors.white38,
                                fontSize: 11,
                                fontWeight: barVal > 0
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              width: math.min(
                                  44.0, (plotWidth / items.length) * 0.68),
                              height: barHeight,
                              decoration: BoxDecoration(
                                color: barVal > 0
                                    ? item.color
                                    : Colors.transparent,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3),
                                ),
                                border: isSelected && barVal > 0
                                    ? Border.all(
                                        color: Colors.white,
                                        width: 1.5,
                                      )
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

              // X-Axis Labels
              Positioned(
                left: leftPadding,
                bottom: 0,
                width: plotWidth,
                height: bottomPadding - 2,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: items.map((item) {
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          item.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                            height: 1.15,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
