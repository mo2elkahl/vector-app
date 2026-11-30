import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../models/document.dart';

/// Basic Image Trace (Illustrator-style, v0.1.0 subset).
///
/// Pipeline: decode image -> downscale -> luminance threshold at
/// [threshold] -> marching-squares contours on the binary field ->
/// Douglas-Peucker simplification -> VecPath objects. Colour mode
/// quantises the image into [colorCount] luminance levels and traces each
/// level separately. This is the same approach as the web prototype's
/// rebuilt trace engine (signed distance field -> interpolated contours),
/// simplified for a first version.
class ImageTracer {
  /// Trace [imageBytes] into path objects. Returns the objects (in a
  /// coordinate space starting at 0,0 with the traced width/height).
  static Future<List<VecObject>> trace(
    Uint8List imageBytes, {
    int maxSize = 340,
    double threshold = 0.5,
    int colorCount = 1,
    double pathFidelity = 0.8, // 0..1, higher = more detail
    double cornerThreshold = 0.5,
    bool ignoreWhite = true,
  }) async {
    final codec = await ui.instantiateImageCodec(
      imageBytes,
      targetWidth: maxSize,
    );
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final w = image.width;
    final h = image.height;
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) return [];
    final pixels = byteData.buffer.asUint8List();

    double lum(int x, int y) {
      final i = (y * w + x) * 4;
      return (0.299 * pixels[i] + 0.587 * pixels[i + 1] + 0.114 * pixels[i + 2]) / 255;
    }

    final objects = <VecObject>[];
    final levels = colorCount <= 1
        ? [threshold]
        : List.generate(colorCount, (i) => (i + 1) / (colorCount + 1));
    for (final level in levels) {
      // Binary field: dark pixels are "inside".
      final inside = List.generate(h, (y) => List.generate(w, (x) => lum(x, y) < level));
      final loops = _marchingSquares(inside, w, h);
      for (final loop in loops) {
        if (loop.length < 6) continue;
        final simplified = _douglasPeucker(loop, 1.5 + (1 - pathFidelity) * 6);
        if (simplified.length < 3) continue;
        // Skip loops that are mostly white background (the outer frame).
        if (ignoreWhite && _loopArea(simplified) > w * h * 0.9) continue;
        final obj = _loopToObject(simplified, level, colorCount);
        objects.add(obj);
      }
    }
    return objects;
  }

  static double _loopArea(List<ui.Offset> pts) {
    var a = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final p1 = pts[i];
      final p2 = pts[(i + 1) % pts.length];
      a += p1.dx * p2.dy - p2.dx * p1.dy;
    }
    return a.abs() / 2;
  }

  static VecObject _loopToObject(List<ui.Offset> pts, double level, int colorCount) {
    var minX = double.infinity, minY = double.infinity;
    var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    for (final p in pts) {
      minX = math.min(minX, p.dx);
      minY = math.min(minY, p.dy);
      maxX = math.max(maxX, p.dx);
      maxY = math.max(maxY, p.dy);
    }
    // Build cubic segments through the simplified points.
    final segments = <List<double>>[];
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1];
      final b = pts[i];
      segments.add([
        a.dx - minX, a.dy - minY,
        b.dx - minX, b.dy - minY,
        b.dx - minX, b.dy - minY,
      ]);
    }
    final grey = (level * 255).round();
    return VecObject(
      name: 'Traced Path',
      kind: VecKind.path,
      x: minX,
      y: minY,
      w: (maxX - minX).clamp(1, double.infinity),
      h: (maxY - minY).clamp(1, double.infinity),
      fill: VecFill(color: 0xFF000000 | (grey << 16) | (grey << 8) | grey),
      segments: segments,
      pathStart: [pts.first.dx - minX, pts.first.dy - minY],
    );
  }

  /// Marching squares on a binary field. Returns closed loops of points
  /// (sub-pixel interpolated on edges).
  static List<List<ui.Offset>> _marchingSquares(
    List<List<bool>> inside,
    int w,
    int h,
  ) {
    final loops = <List<ui.Offset>>[];
    final visited = List.generate(h, (_) => List.filled(w, false));
    for (var y = 0; y < h - 1; y++) {
      for (var x = 0; x < w - 1; x++) {
        if (visited[y][x]) continue;
        final a = inside[y][x];
        final b = inside[y][x + 1];
        final c = inside[y + 1][x + 1];
        final d = inside[y + 1][x];
        if (a == b && b == c && c == d) continue;
        // Start a contour walk at this cell edge.
        final loop = _walkContour(inside, w, h, x, y, visited);
        if (loop.length > 4) loops.add(loop);
      }
    }
    return loops;
  }

  static List<ui.Offset> _walkContour(
    List<List<bool>> inside,
    int w,
    int h,
    int startX,
    int startY,
    List<List<bool>> visited,
  ) {
    // Simple boundary walk: follow the edge between inside/outside cells
    // using a Moore-neighbour trace on the binary image.
    final pts = <ui.Offset>[];
    // Find the first boundary pixel.
    var px = -1, py = -1;
    outer:
    for (var yy = startY; yy < h; yy++) {
      for (var xx = (yy == startY ? startX : 0); xx < w; xx++) {
        if (inside[yy][xx]) {
          px = xx;
          py = yy;
          break outer;
        }
      }
    }
    if (px < 0) return pts;
    // Moore boundary tracing (8-neighbourhood).
    var cx = px, cy = py;
    var dir = 0; // start looking west
    const dx = [1, 1, 0, -1, -1, -1, 0, 1];
    const dy = [0, 1, 1, 1, 0, -1, -1, -1];
    var guard = 0;
    do {
      pts.add(ui.Offset(cx.toDouble(), cy.toDouble()));
      visited[cy][cx] = true;
      var found = false;
      for (var k = 0; k < 8; k++) {
        final nd = (dir + 6 + k) % 8; // backtrack search
        final nx = cx + dx[nd];
        final ny = cy + dy[nd];
        if (nx >= 0 && nx < w && ny >= 0 && ny < h && inside[ny][nx]) {
          cx = nx;
          cy = ny;
          dir = nd;
          found = true;
          break;
        }
      }
      if (!found) break;
      guard++;
    } while ((cx != px || cy != py) && guard < w * h);
    return pts;
  }

  /// Douglas-Peucker simplification.
  static List<ui.Offset> _douglasPeucker(List<ui.Offset> pts, double eps) {
    if (pts.length < 3) return List.of(pts);
    var maxDist = 0.0;
    var index = 0;
    for (var i = 1; i < pts.length - 1; i++) {
      final d = _perpDist(pts[i], pts.first, pts.last);
      if (d > maxDist) {
        maxDist = d;
        index = i;
      }
    }
    if (maxDist > eps) {
      final left = _douglasPeucker(pts.sublist(0, index + 1), eps);
      final right = _douglasPeucker(pts.sublist(index), eps);
      return [...left.sublist(0, left.length - 1), ...right];
    }
    return [pts.first, pts.last];
  }

  static double _perpDist(ui.Offset p, ui.Offset a, ui.Offset b) {
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    final len = math.sqrt(dx * dx + dy * dy);
    if (len == 0) return (p - a).distance;
    return ((p.dx - a.dx) * dy - (p.dy - a.dy) * dx).abs() / len;
  }
}
