import 'dart:math' as math;
import 'dart:ui' as ui;

import '../models/brushes.dart';

/// True flat-nib (qalam) stroke engine.
///
/// A calligraphy brush is a rotated ellipse (the nib): major axis =
/// diameter, minor axis = diameter × roundness, rotated by -angle (the
/// Illustrator angle is CCW in y-up space; in Flutter's y-down canvas the
/// rotation sign flips). As the pen moves, the nib sweeps out a filled
/// outline: at each sample point the nib's left/right edge points are
/// computed from the ellipse projection, and the outline is built from
/// those edge points with smooth Bezier fitting. This is the same model
/// the web prototype's repaired engine uses — a single filled path with a
/// flat qalam edge, not round line segments.
///
/// Width of the nib perpendicular to a stroke direction `dir` (radians,
/// y-down):
///   w = sqrt((D·sin(Δ))² + (d·cos(Δ))²)
/// where D = major diameter, d = minor diameter, Δ = angle between the
/// stroke direction and the nib's major axis.
class NibEngine {
  /// Width of the nib across a stroke heading in [directionRad].
  static double widthAt({
    required double diameter,
    required double roundness, // 0..1
    required double angleDeg, // Illustrator angle, CCW in y-up
    required double directionRad,
    double pressure = 1,
  }) {
    final d = diameter * roundness.clamp(0.0, 1.0);
    // Nib major axis in y-down radians: Illustrator angle θ (CCW, y-up)
    // renders as rotate(-θ) in SVG / y-down space.
    final nibRad = -angleDeg * math.pi / 180;
    final delta = directionRad - nibRad;
    final w = math.sqrt(
      math.pow(diameter * math.sin(delta), 2) +
          math.pow(d * math.cos(delta), 2),
    );
    return w * pressure;
  }

  /// Edge points of the nib at a centre point, for a stroke heading
  /// in [directionRad]. Returns [left, right] (perpendicular offsets).
  static (ui.Offset, ui.Offset) nibEdges({
    required ui.Offset centre,
    required double diameter,
    required double roundness,
    required double angleDeg,
    required double directionRad,
    double pressure = 1,
  }) {
    final w = widthAt(
      diameter: diameter,
      roundness: roundness,
      angleDeg: angleDeg,
      directionRad: directionRad,
      pressure: pressure,
    );
    // Perpendicular to the stroke direction.
    final px = -math.sin(directionRad);
    final py = math.cos(directionRad);
    final half = w / 2;
    return (
      ui.Offset(centre.dx + px * half, centre.dy + py * half),
      ui.Offset(centre.dx - px * half, centre.dy - py * half),
    );
  }

  /// Build a filled outline Path from a centreline.
  ///
  /// [points] are the (smoothed) centreline points in document space.
  /// [settings] carries nib geometry + size profile / dynamics.
  /// [pressures] (optional, same length as points) scales the nib width
  /// per point (stylus pressure 0..1); defaults to 1.
  static ui.Path buildStrokePath({
    required List<ui.Offset> points,
    required BrushSettings settings,
    required double diameterPt,
    required double roundness, // 0..1
    required double angleDeg,
    List<double>? pressures,
  }) {
    final path = ui.Path();
    if (points.isEmpty) return path;
    if (points.length == 1) {
      // A single tap: draw the nib itself.
      final p = points.first;
      final (l, r) = nibEdges(
        centre: p,
        diameter: diameterPt,
        roundness: roundness,
        angleDeg: angleDeg,
        directionRad: 0,
      );
      path.addOval(ui.Rect.fromPoints(l, r).inflate(diameterPt * 0.25));
      return path;
    }

    // Smooth the centreline with Catmull-Rom -> sample densely.
    final smooth = _catmullRom(points, samplesPerSegment: 6);
    final left = <ui.Offset>[];
    final right = <ui.Offset>[];
    final n = smooth.length;
    for (var i = 0; i < n; i++) {
      final p = smooth[i];
      final prev = smooth[math.max(0, i - 1)];
      final next = smooth[math.min(n - 1, i + 1)];
      final dir = math.atan2(next.dy - prev.dy, next.dx - prev.dx);
      final t = n == 1 ? 0.0 : i / (n - 1);
      final profileW = BrushSettings.evalProfile(settings.sizeProfile, t);
      var pressure = pressures != null && i < pressures.length
          ? pressures[i].clamp(0.05, 1.0)
          : 1.0;
      if (settings.pressureSize) {
        // Pressure already in `pressures`; if none, keep 1.
      }
      final dia = diameterPt * settings.sizeMaximum * profileW;
      final (l, r) = nibEdges(
        centre: p,
        diameter: dia,
        roundness: roundness,
        angleDeg: settings.useTrajectory ? _deg(dir) : angleDeg,
        directionRad: dir,
        pressure: pressure,
      );
      left.add(l);
      right.add(r);
    }

    // Outline: left edge forward, rounded cap, right edge back.
    path.moveTo(left.first.dx, left.first.dy);
    _addSmoothPolyline(path, left);
    // End cap: ellipse arc through the nib tip.
    final endMid = smooth.last;
    path.quadraticBezierTo(
      endMid.dx, endMid.dy,
      right.last.dx, right.last.dy,
    );
    _addSmoothPolyline(path, right.reversed.toList());
    path.quadraticBezierTo(
      smooth.first.dx, smooth.first.dy,
      left.first.dx, left.first.dy,
    );
    path.close();
    return path;
  }

  static double _deg(double rad) => rad * 180 / math.pi;

  /// Catmull-Rom spline through [points], resampled.
  static List<ui.Offset> _catmullRom(
    List<ui.Offset> points, {
    int samplesPerSegment = 6,
  }) {
    if (points.length < 3) return List.of(points);
    final out = <ui.Offset>[];
    for (var i = 0; i < points.length - 1; i++) {
      final p0 = points[math.max(0, i - 1)];
      final p1 = points[i];
      final p2 = points[i + 1];
      final p3 = points[math.min(points.length - 1, i + 2)];
      for (var j = 0; j < samplesPerSegment; j++) {
        final t = j / samplesPerSegment;
        final t2 = t * t;
        final t3 = t2 * t;
        out.add(ui.Offset(
          0.5 *
              ((2 * p1.dx) +
                  (-p0.dx + p2.dx) * t +
                  (2 * p0.dx - 5 * p1.dx + 4 * p2.dx - p3.dx) * t2 +
                  (-p0.dx + 3 * p1.dx - 3 * p2.dx + p3.dx) * t3),
          0.5 *
              ((2 * p1.dy) +
                  (-p0.dy + p2.dy) * t +
                  (2 * p0.dy - 5 * p1.dy + 4 * p2.dy - p3.dy) * t2 +
                  (-p0.dy + 3 * p1.dy - 3 * p2.dy + p3.dy) * t3),
        ));
      }
    }
    out.add(points.last);
    return out;
  }

  /// Add a polyline through [pts] as smooth quadratic segments.
  static void _addSmoothPolyline(ui.Path path, List<ui.Offset> pts) {
    if (pts.length < 2) return;
    for (var i = 1; i < pts.length - 1; i++) {
      final mid = ui.Offset(
        (pts[i].dx + pts[i + 1].dx) / 2,
        (pts[i].dy + pts[i + 1].dy) / 2,
      );
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(pts.last.dx, pts.last.dy);
  }

  /// Convert a built stroke Path into serialisable cubic segments
  /// (for VecObject storage). Approximates the path with its cubic
  /// segments by walking the path metrics and sampling.
  static ({List<List<double>> segments, List<double> start}) pathToSegments(
    ui.Path path,
  ) {
    final segments = <List<double>>[];
    List<double> start = [0, 0];
    var first = true;
    for (final metric in path.computeMetrics()) {
      // Sample the contour densely and rebuild as cubics through
      // every 3rd point (good enough for storage; rendering uses
      // the same samples).
      const step = 6.0;
      final len = metric.length;
      var prev = metric.getTangentForOffset(0);
      if (prev == null) continue;
      if (first) {
        start = [prev.position.dx, prev.position.dy];
        first = false;
      }
      var d = step;
      var p0 = prev.position;
      while (d < len) {
        final t = metric.getTangentForOffset(d);
        if (t == null) break;
        final p1 = t.position;
        segments.add([p0.dx, p0.dy, p1.dx, p1.dy, p1.dx, p1.dy]);
        p0 = p1;
        d += step;
      }
    }
    return (segments: segments, start: start);
  }
}

/// Draw a filled path from stored segments (used when re-rendering a
/// saved brush object). Segments are [x1,y1,x2,y2,x3,y3] with the start
/// point in [start]; consecutive segments share endpoints.
ui.Path segmentsToPath(List<List<double>> segments, List<double> start) {
  final path = ui.Path();
  if (segments.isEmpty) return path;
  path.moveTo(start[0], start[1]);
  for (final s in segments) {
    if (s.length >= 6) {
      path.cubicTo(s[0], s[1], s[2], s[3], s[4], s[5]);
    }
  }
  path.close();
  return path;
}
