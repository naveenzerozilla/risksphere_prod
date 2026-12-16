import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../wildfire_service.dart';

class BurnRingPainter extends CustomPainter {
  final BurnState state;
  final double burnedShare;
  final Color worstLevelColor;
  final bool isDark;

  BurnRingPainter({
    required this.state,
    required this.burnedShare,
    required this.worstLevelColor,
    this.isDark = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (state == BurnState.far || state == BurnState.unavailable) return;

    final center = Offset(size.width / 2, size.height / 2);
    // 24x24 viewbox shown at 22pt -> r=9, stroke=4 scaled to size/24
    final scale = size.width / 24.0;
    final radius = 9.0 * scale;
    final strokeWidth = 4.0 * scale;

    final trackColor = isDark
        ? const Color(0x38FFFFFF) // rgba(255,255,255,0.22)
        : const Color(0x24000000); // rgba(0,0,0,0.14)

    final trackPaint = Paint()
      ..color = (state == BurnState.noImage || state == BurnState.pending)
          ? const Color(0xFF9E9E9E)
          : trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    if (state == BurnState.noImage) {
      _drawDashedCircle(canvas, center, radius, trackPaint,
          dashLength: 3 * scale, gapLength: 2 * scale);
      return;
    }

    if (state == BurnState.pending) {
      _drawDashedCircle(canvas, center, radius, trackPaint,
          dashLength: 1 * scale, gapLength: 2.5 * scale);
      return;
    }

    canvas.drawCircle(center, radius, trackPaint);

    if (state == BurnState.burned && burnedShare > 0) {
      final arcPaint = Paint()
        ..color = worstLevelColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      const startAngle = -math.pi / 2; // 12 o'clock clockwise
      final sweepAngle = (burnedShare * 2 * math.pi).clamp(0.08, 2 * math.pi);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        arcPaint,
      );
    }
  }

  void _drawDashedCircle(
    Canvas canvas,
    Offset center,
    double radius,
    Paint paint, {
    required double dashLength,
    required double gapLength,
  }) {
    final circumference = 2 * math.pi * radius;
    final count = (circumference / (dashLength + gapLength)).floor();
    if (count <= 0) return;
    final angleStep = (2 * math.pi) / count;
    final dashAngle = (dashLength / circumference) * 2 * math.pi;

    for (int i = 0; i < count; i++) {
      final startAngle = -math.pi / 2 + i * angleStep;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        dashAngle,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant BurnRingPainter oldDelegate) =>
      oldDelegate.state != state ||
      oldDelegate.burnedShare != burnedShare ||
      oldDelegate.worstLevelColor != worstLevelColor ||
      oldDelegate.isDark != isDark;
}

class BurnCellWidget extends StatelessWidget {
  final BurnSampleResult result;
  final bool isLoading;

  const BurnCellWidget({
    super.key,
    required this.result,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const Text(
        '…',
        style: TextStyle(color: Colors.white54, fontSize: 13),
      );
    }

    final showRing =
        result.state != BurnState.far && result.state != BurnState.unavailable;

    return Semantics(
      label: 'Burn: ${result.detailSentence}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showRing) ...[
            SizedBox(
              width: 22,
              height: 22,
              child: CustomPaint(
                painter: BurnRingPainter(
                  state: result.state,
                  burnedShare: result.burnedShare,
                  worstLevelColor: result.worstLevelColor,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Text(
            result.cellText,
            maxLines: 1,
            style: TextStyle(
              color: result.state == BurnState.burned
                  ? Colors.white
                  : Colors.white54,
              fontSize: 13,
              fontWeight: result.state == BurnState.burned
                  ? FontWeight.w500
                  : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}

class SplitDonutPainter extends CustomPainter {
  final BurnSampleResult result;
  final bool isDark;

  SplitDonutPainter({required this.result, this.isDark = true});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const radius = 26.0;
    const strokeWidth = 9.0;

    final trackPaint = Paint()
      ..color = isDark ? const Color(0x38FFFFFF) : const Color(0x24000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, trackPaint);

    double currentAngle = -math.pi / 2; // 12 o'clock clockwise
    // Order: High, Medium-High, Medium-Low, Low
    const levelsInOrder = [4, 3, 2, 1];

    for (final lvl in levelsInOrder) {
      final share = result.levelShares[lvl] ?? 0.0;
      if (share <= 0) continue;

      final sweepAngle = share * 2 * math.pi;
      final config = WildfireService.severityClasses.firstWhere(
        (c) => c.value == lvl,
        orElse: () => WildfireService.severityClasses.last,
      );

      final arcPaint = Paint()
        ..color = config.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        currentAngle,
        sweepAngle,
        false,
        arcPaint,
      );
      currentAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant SplitDonutPainter oldDelegate) => true;
}

class MicroMapPainter extends CustomPainter {
  final PatchData patch;
  final bool isDark;

  MicroMapPainter({required this.patch, this.isDark = true});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final double mapRadiusPx = size.width / 2.0;
    final double scaleMToPx = mapRadiusPx / 103.0; // -103 to +103 m

    final clipPath = Path()
      ..addOval(Rect.fromCircle(center: center, radius: 100.0 * scaleMToPx));

    canvas.save();
    canvas.clipPath(clipPath);

    // 100 m circle background in unburned colour (#E9E9E9 light / #3A3A3A dark)
    canvas.drawCircle(
      center,
      100.0 * scaleMToPx,
      Paint()..color = isDark ? const Color(0xFF3A3A3A) : const Color(0xFFE9E9E9),
    );

    final hatchPaint = Paint()
      ..color = const Color(0xFF9E9E9E)
      ..strokeWidth = 3.0 * scaleMToPx
      ..style = PaintingStyle.stroke;

    for (int i = 0; i < patch.values.length; i++) {
      final v = patch.values[i];
      if (v == -2) continue;

      final col = i % patch.columns;
      final row = i ~/ patch.columns;

      final xM = patch.leftM + col * patch.pixelWidthM;
      final yM = patch.topM + row * patch.pixelHeightM;

      final rectLeft = center.dx + xM * scaleMToPx;
      final rectTop = center.dy + yM * scaleMToPx;
      final rectWidth = (patch.pixelWidthM + 1.0) * scaleMToPx;
      final rectHeight = (patch.pixelHeightM + 1.0) * scaleMToPx;

      final rect = Rect.fromLTWH(rectLeft, rectTop, rectWidth, rectHeight);

      if (v == -1) {
        // Hatched (#9E9E9E stripes 3 m wide every 8 m, 45°)
        canvas.save();
        canvas.clipRect(rect);
        final stepPx = 8.0 * scaleMToPx;
        for (double d = -rect.height; d < rect.width + rect.height; d += stepPx) {
          canvas.drawLine(
            Offset(rect.left + d, rect.top),
            Offset(rect.left + d - rect.height, rect.bottom),
            hatchPaint,
          );
        }
        canvas.restore();
      } else if (v >= 1 && v <= 4) {
        final config = WildfireService.severityClasses.firstWhere(
          (c) => c.value == v,
          orElse: () => WildfireService.severityClasses.last,
        );
        canvas.drawRect(rect, Paint()..color = config.color);
      }
    }

    canvas.restore();

    // 100 m circle outline in divider colour, 2 m
    final borderPaint = Paint()
      ..color = Colors.white24
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * scaleMToPx;
    canvas.drawCircle(center, 100.0 * scaleMToPx, borderPaint);

    // Site dot: 6 m dot in primary text colour, 3 m stroke in card colour
    final dotStroke = Paint()
      ..color = const Color(0xFF1E2024)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0 * scaleMToPx;
    final dotFill = Paint()..color = Colors.white;

    canvas.drawCircle(center, 6.0 * scaleMToPx, dotStroke);
    canvas.drawCircle(center, 6.0 * scaleMToPx, dotFill);
  }

  @override
  bool shouldRepaint(covariant MicroMapPainter oldDelegate) => true;
}

class BurnDetailBottomSheet extends StatelessWidget {
  final WildfireLocation loc;
  final WildfireEvent event;
  final BurnSampleResult? precomputedResult;

  const BurnDetailBottomSheet({
    super.key,
    required this.loc,
    required this.event,
    this.precomputedResult,
  });

  @override
  Widget build(BuildContext context) {
    final result = precomputedResult ??
        loc.burnResult ??
        WildfireService.sampleSite(
          distanceKm: loc.distanceKm,
          burnSeverityStatus: event.burnSeverityStatus,
          postDates: event.burnSeverityPostDates,
          lat: loc.lat,
          lng: loc.lng,
        );

    final bool hasPatch = result.patch != null &&
        (result.state == BurnState.burned ||
            result.state == BurnState.notBurned ||
            result.state == BurnState.noImage);

    final bool hasReading = result.state != BurnState.far &&
        result.state != BurnState.pending &&
        result.state != BurnState.unavailable;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        color: Color(0xFF1E2024),
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // 1. Caption
              Text(
                hasReading
                    ? '${loc.locationName} · land within 100 m'
                    : loc.locationName,
                style: const TextStyle(color: Colors.white54, fontSize: 11),
              ),
              const SizedBox(height: 4),

              // 2. Title & Subtitle
              Text(
                result.titleText,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (result.subtitleText.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  result.subtitleText,
                  style: const TextStyle(color: Colors.white54, fontSize: 12),
                ),
              ],
              const SizedBox(height: 14),

              // 3. Visuals & Level List (when there's a patch)
              if (hasPatch) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (result.state == BurnState.burned ||
                        result.state == BurnState.notBurned) ...[
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: CustomPaint(
                          painter: SplitDonutPainter(result: result),
                          child: Center(
                            child: Text(
                              '${(result.burnedShare * 100).round()}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    SizedBox(
                      width: 80,
                      height: 80,
                      child: CustomPaint(
                        painter: MicroMapPainter(patch: result.patch!),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // 4. Level List (Burned & Not burned: High, Med-High, Med-Low, Low, Unburned)
                if (result.state == BurnState.burned ||
                    result.state == BurnState.notBurned) ...[
                  ...WildfireService.severityClasses.map((sev) {
                    final pct =
                        ((result.levelShares[sev.value] ?? 0.0) * 100).round();
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: sev.value == 0
                                  ? Colors.transparent
                                  : sev.color,
                              shape: BoxShape.circle,
                              border: sev.value == 0
                                  ? Border.all(
                                      color: Colors.white54, width: 1.2)
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              sev.label,
                              style: const TextStyle(
                                color: Colors.white60,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          Text(
                            '$pct%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [ui.FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  const SizedBox(height: 12),
                ],

                const Divider(color: Colors.white12, height: 1),
                const SizedBox(height: 10),

                // 5. Footer
                Text(
                  'Clear view ${(result.clearShare * 100).round()}% · Sentinel-2, 20 m pixels, images ${result.formattedPostDates.isNotEmpty ? result.formattedPostDates : "recent"}. The dot is the site${result.patch!.values.contains(-1) ? "; hatched means no clear image" : ""}. Shows the land around the site, not the building.',
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ] else ...[
                // 6. No patch: detail sentence instead of 3-5
                Text(
                  result.detailSentence,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
