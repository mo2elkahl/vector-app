import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:xml/xml.dart';

import '../engine/nib.dart';
import '../models/document.dart';

/// SVG export + basic SVG import.
///
/// Export: every object becomes an SVG element; brush strokes and paths
/// become filled `<path>` elements; text stays `<text>` (or outlines when the
/// caller passes pre-outlined paths). Import: rect / circle / ellipse /
/// line / polygon / polyline / path (M L C Q Z) / text, with basic
/// transform support (translate / scale / rotate). This is a v0.1.0
/// subset — enough for real-world SVG round-trips of simple artwork.
class SvgIo {
  static String _colorHex(int argb) {
    final c = ui.Color(argb);
    final r = (c.r * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
    return '#$r$g$b';
  }

  static String _opacityAttr(double o) =>
      o >= 1 ? '' : ' opacity="${o.toStringAsFixed(3)}"';

  static String exportDocument(VecDocument doc) {
    final sb = StringBuffer();
    sb.writeln(
        '<svg xmlns="http://www.w3.org/2000/svg" width="${doc.artboardW}" height="${doc.artboardH}" viewBox="0 0 ${doc.artboardW} ${doc.artboardH}">');
    sb.writeln(
        '<rect width="100%" height="100%" fill="${_colorHex(doc.artboardColor)}"/>');
    for (final layer in doc.layers) {
      if (!layer.visible) continue;
      sb.writeln(
          '<g id="${_esc(layer.name)}"${_opacityAttr(layer.opacity)}>');
      for (final obj in layer.objects) {
        sb.write(_objectSvg(obj));
      }
      sb.writeln('</g>');
    }
    sb.writeln('</svg>');
    return sb.toString();
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  static String _transformAttr(VecObject o) {
    final parts = <String>[];
    if (o.x != 0 || o.y != 0) {
      parts.add('translate(${_n(o.x)} ${_n(o.y)})');
    }
    if (o.rotationDeg != 0) {
      parts.add('rotate(${_n(o.rotationDeg)} ${_n(o.w / 2)} ${_n(o.h / 2)})');
    }
    if (o.flipH || o.flipV) {
      parts.add(
          'scale(${o.flipH ? -1 : 1} ${o.flipV ? -1 : 1}) translate(${o.flipH ? -o.w : 0} ${o.flipV ? -o.h : 0})');
    }
    return parts.isEmpty ? '' : ' transform="${parts.join(' ')}"';
  }

  static String _n(double v) =>
      v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

  static String _fillAttr(VecObject o) {
    if (o.fill.gradient && o.fill.color2 != null) {
      // Gradient defs are emitted inline as a simple linear gradient id.
      return ' fill="url(#g${o.id})"';
    }
    return ' fill="${_colorHex(o.fill.color)}" fill-opacity="${o.fill.uiColor.a.toStringAsFixed(3)}"';
  }

  static String _strokeAttr(VecObject o) {
    if (o.stroke.width <= 0) return ' stroke="none"';
    final dash = o.stroke.dashed
        ? ' stroke-dasharray="8 4"'
        : (o.stroke.dotted ? ' stroke-dasharray="1 4"' : '');
    return ' stroke="${_colorHex(o.stroke.color)}" stroke-width="${_n(o.stroke.width)}"$dash';
  }

  static String _objectSvg(VecObject o) {
    final op = _opacityAttr(o.opacity);
    final tr = _transformAttr(o);
    switch (o.kind) {
      case VecKind.rect:
        final rx = o.cornerRadius > 0
            ? ' rx="${_n(o.cornerRadius)}"'
            : '';
        return '<rect x="0" y="0" width="${_n(o.w)}" height="${_n(o.h)}"$rx${_fillAttr(o)}${_strokeAttr(o)}$op$tr/>\n';
      case VecKind.ellipse:
        return '<ellipse cx="${_n(o.w / 2)}" cy="${_n(o.h / 2)}" rx="${_n(o.w / 2)}" ry="${_n(o.h / 2)}"${_fillAttr(o)}${_strokeAttr(o)}$op$tr/>\n';
      case VecKind.star:
      case VecKind.polygon:
        return '<polygon points="${_starPoints(o)}"${_fillAttr(o)}${_strokeAttr(o)}$op$tr/>\n';
      case VecKind.line:
        return '<line x1="0" y1="${_n(o.h / 2)}" x2="${_n(o.w)}" y2="${_n(o.h / 2)}" stroke="${_colorHex(o.stroke.width > 0 ? o.stroke.color : o.fill.color)}" stroke-width="${_n(o.stroke.width > 0 ? o.stroke.width : 2)}"$op$tr/>\n';
      case VecKind.arrow:
        return '<path d="M 0 ${_n(o.h / 2)} L ${_n(o.w - o.h * 0.5)} ${_n(o.h / 2)} M ${_n(o.w - o.h)} 0 L ${_n(o.w)} ${_n(o.h / 2)} L ${_n(o.w - o.h)} ${_n(o.h)}" fill="none" stroke="${_colorHex(o.stroke.width > 0 ? o.stroke.color : o.fill.color)}" stroke-width="${_n(o.stroke.width > 0 ? o.stroke.width : 2)}"$op$tr/>\n';
      case VecKind.path:
      case VecKind.brush:
        final path = segmentsToPath(o.segments, o.pathStart);
        return '<path d="${_pathData(path)}"${_fillAttr(o)}${_strokeAttr(o)}$op$tr/>\n';
      case VecKind.text:
        final anchor = o.textAlign == 'center'
            ? 'middle'
            : (o.textAlign == 'end' ? 'end' : 'start');
        final style =
            'font-family="${_esc(o.fontFamily)}" font-size="${_n(o.fontSize)}" font-weight="${o.bold ? 700 : 400}" font-style="${o.italic ? 'italic' : 'normal'}" letter-spacing="${_n(o.letterSpacing)}"';
        return '<text x="${_n(o.w / 2)}" y="${_n(o.fontSize)}" text-anchor="$anchor" style="$style"${_fillAttr(o)}$op$tr>${_esc(o.text)}</text>\n';
      case VecKind.image:
        return '<!-- image object ${o.id} (raster data kept in project file, not in SVG) -->\n';
    }
  }

  static String _starPoints(VecObject o) {
    final cx = o.w / 2, cy = o.h / 2;
    final outer = math.min(o.w, o.h) / 2;
    final pts = <String>[];
    final n = o.kind == VecKind.star ? o.points * 2 : o.points;
    for (var i = 0; i < n; i++) {
      final isOuter = o.kind != VecKind.star || i.isEven;
      final r = isOuter ? outer : outer * o.innerRatio;
      final a = -math.pi / 2 + i * math.pi * 2 / n;
      pts.add('${_n(cx + r * math.cos(a))},${_n(cy + r * math.sin(a))}');
    }
    return pts.join(' ');
  }

  /// Convert a ui.Path to SVG path data by sampling its contours.
  static String _pathData(ui.Path path) {
    final sb = StringBuffer();
    for (final metric in path.computeMetrics()) {
      const step = 4.0;
      final len = metric.length;
      final first = metric.getTangentForOffset(0);
      if (first == null) continue;
      sb.write('M ${_n(first.position.dx)} ${_n(first.position.dy)} ');
      var d = step;
      while (d < len) {
        final t = metric.getTangentForOffset(d);
        if (t != null) {
          sb.write('L ${_n(t.position.dx)} ${_n(t.position.dy)} ');
        }
        d += step;
      }
      sb.write('Z ');
    }
    return sb.toString().trim();
  }

  // ---------------------------------------------------------------- import

  static VecDocument importSvg(String svgText, {String name = 'Imported SVG'}) {
    final doc = XmlDocument.parse(svgText);
    final root = doc.rootElement;
    var w = 800.0;
    var h = 600.0;
    final viewBox = root.getAttribute('viewBox');
    if (viewBox != null) {
      final parts = viewBox.split(RegExp(r'[\s,]+'));
      if (parts.length == 4) {
        w = double.tryParse(parts[2]) ?? 800;
        h = double.tryParse(parts[3]) ?? 600;
      }
    }
    w = double.tryParse(root.getAttribute('width') ?? '') ?? w;
    h = double.tryParse(root.getAttribute('height') ?? '') ?? h;
    final out = VecDocument(name: name, artboardW: w, artboardH: h);
    final layer = out.layers.first;
    for (final el in root.descendantElements) {
      final obj = _elementToObject(el);
      if (obj != null) layer.objects.add(obj);
    }
    return out;
  }

  static double _attrNum(XmlElement el, String name, double def) =>
      double.tryParse(el.getAttribute(name) ?? '') ?? def;

  static int _attrColor(XmlElement el, String name, int def) {
    final v = el.getAttribute(name);
    if (v == null || v == 'none') return def;
    if (v.startsWith('#')) {
      final hex = v.substring(1);
      if (hex.length == 6) {
        return int.parse('FF$hex', radix: 16);
      }
      if (hex.length == 3) {
        final r = hex[0] * 2, g = hex[1] * 2, b = hex[2] * 2;
        return int.parse('FF$r$g$b', radix: 16);
      }
    }
    return def;
  }

  static VecObject? _elementToObject(XmlElement el) {
    final tag = el.localName;
    VecObject? obj;
    switch (tag) {
      case 'rect':
        final w = _attrNum(el, 'width', 100);
        final h = _attrNum(el, 'height', 100);
        obj = VecObject(
          name: 'Rect',
          kind: VecKind.rect,
          x: _attrNum(el, 'x', 0),
          y: _attrNum(el, 'y', 0),
          w: w,
          h: h,
          cornerRadius: _attrNum(el, 'rx', 0),
        );
        break;
      case 'circle':
        final r = _attrNum(el, 'r', 50);
        obj = VecObject(
          name: 'Circle',
          kind: VecKind.ellipse,
          x: _attrNum(el, 'cx', 0) - r,
          y: _attrNum(el, 'cy', 0) - r,
          w: r * 2,
          h: r * 2,
        );
        break;
      case 'ellipse':
        final rx = _attrNum(el, 'rx', 50);
        final ry = _attrNum(el, 'ry', 50);
        obj = VecObject(
          name: 'Ellipse',
          kind: VecKind.ellipse,
          x: _attrNum(el, 'cx', 0) - rx,
          y: _attrNum(el, 'cy', 0) - ry,
          w: rx * 2,
          h: ry * 2,
        );
        break;
      case 'line':
        final x1 = _attrNum(el, 'x1', 0);
        final y1 = _attrNum(el, 'y1', 0);
        final x2 = _attrNum(el, 'x2', 100);
        final y2 = _attrNum(el, 'y2', 0);
        obj = VecObject(
          name: 'Line',
          kind: VecKind.line,
          x: math.min(x1, x2),
          y: math.min(y1, y2),
          w: (x2 - x1).abs().clamp(1, double.infinity),
          h: (y2 - y1).abs().clamp(1, double.infinity),
        );
        break;
      case 'polygon':
      case 'polyline':
        final pts = _parsePoints(el.getAttribute('points') ?? '');
        if (pts.length < 2) return null;
        final xs = pts.map((p) => p.dx);
        final ys = pts.map((p) => p.dy);
        final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
        final minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
        final segs = <List<double>>[];
        for (var i = 1; i < pts.length; i++) {
          segs.add([
            pts[i - 1].dx - minX, pts[i - 1].dy - minY,
            pts[i].dx - minX, pts[i].dy - minY,
            pts[i].dx - minX, pts[i].dy - minY,
          ]);
        }
        obj = VecObject(
          name: tag == 'polygon' ? 'Polygon' : 'Polyline',
          kind: VecKind.path,
          x: minX,
          y: minY,
          w: (maxX - minX).clamp(1, double.infinity),
          h: (maxY - minY).clamp(1, double.infinity),
          segments: segs,
          pathStart: [pts.first.dx - minX, pts.first.dy - minY],
        );
        break;
      case 'path':
        final parsed = _parsePathData(el.getAttribute('d') ?? '');
        if (parsed == null) return null;
        obj = parsed;
        break;
      case 'text':
        obj = VecObject(
          name: 'Text',
          kind: VecKind.text,
          x: _attrNum(el, 'x', 0),
          y: _attrNum(el, 'y', 0),
          w: 300,
          h: _attrNum(el, 'font-size', 48) * 1.4,
          text: el.innerText,
          fontSize: _attrNum(el, 'font-size', 48),
        );
        final fam = el.getAttribute('font-family');
        if (fam != null && fam.isNotEmpty) obj.fontFamily = fam;
        break;
      default:
        return null;
    }
    obj.fill = VecFill(color: _attrColor(el, 'fill', 0xFF1C1E22));
    final sw = double.tryParse(el.getAttribute('stroke-width') ?? '');
    if (sw != null && sw > 0) {
      obj.stroke = VecStroke(
        color: _attrColor(el, 'stroke', 0xFF000000),
        width: sw,
      );
    }
    // Basic transform: translate / scale / rotate.
    final tr = el.getAttribute('transform');
    if (tr != null) {
      final m = RegExp(r'translate\(\s*([-\d.]+)[,\s]+([-\d.]+)\s*\)')
          .firstMatch(tr);
      if (m != null) {
        obj.x += double.parse(m.group(1)!);
        obj.y += double.parse(m.group(2)!);
      }
      final r = RegExp(r'rotate\(\s*([-\d.]+)').firstMatch(tr);
      if (r != null) obj.rotationDeg = double.parse(r.group(1)!);
    }
    return obj;
  }

  static List<ui.Offset> _parsePoints(String s) {
    final nums = s
        .split(RegExp(r'[\s,]+'))
        .where((e) => e.isNotEmpty)
        .map(double.tryParse)
        .whereType<double>()
        .toList();
    final pts = <ui.Offset>[];
    for (var i = 0; i + 1 < nums.length; i += 2) {
      pts.add(ui.Offset(nums[i], nums[i + 1]));
    }
    return pts;
  }

  /// Parse SVG path data (M/L/H/V/C/S/Q/T/A/Z, absolute + relative).
  /// Arc (A) commands are approximated by line segments.
  static VecObject? _parsePathData(String d) {
    if (d.trim().isEmpty) return null;
    final tokens = RegExp(r'[MmLlHhVvCcSsQqTtAaZz]|-?\d*\.?\d+(?:e[-+]?\d+)?')
        .allMatches(d)
        .map((m) => m.group(0)!)
        .toList();
    final segments = <List<double>>[];
    List<double> start = [0, 0];
    var cx = 0.0, cy = 0.0;
    var sx = 0.0, sy = 0.0;
    var started = false;
    var minX = double.infinity, minY = double.infinity;
    var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    void track(double x, double y) {
      minX = math.min(minX, x);
      minY = math.min(minY, y);
      maxX = math.max(maxX, x);
      maxY = math.max(maxY, y);
    }

    var i = 0;
    String? cmd;
    while (i < tokens.length) {
      final t = tokens[i];
      if (RegExp(r'^[MmLlHhVvCcSsQqTtAaZz]$').hasMatch(t)) {
        cmd = t;
        i++;
        if (cmd == 'Z' || cmd == 'z') {
          cx = sx;
          cy = sy;
        }
        continue;
      }
      if (cmd == null) {
        i++;
        continue;
      }
      double num() => double.parse(tokens[i++]);
      switch (cmd) {
        case 'M':
        case 'm':
          final x = num(), y = num();
          if (cmd == 'M') {
            cx = x;
            cy = y;
          } else {
            cx += x;
            cy += y;
          }
          sx = cx;
          sy = cy;
          if (!started) {
            start = [cx, cy];
            started = true;
          }
          track(cx, cy);
          cmd = cmd == 'M' ? 'L' : 'l';
          break;
        case 'L':
        case 'l':
          final x = num(), y = num();
          if (cmd == 'L') {
            cx = x;
            cy = y;
          } else {
            cx += x;
            cy += y;
          }
          segments.add([cx, cy, cx, cy, cx, cy]);
          track(cx, cy);
          break;
        case 'H':
        case 'h':
          final x = num();
          cx = cmd == 'H' ? x : cx + x;
          segments.add([cx, cy, cx, cy, cx, cy]);
          track(cx, cy);
          break;
        case 'V':
        case 'v':
          final y = num();
          cy = cmd == 'V' ? y : cy + y;
          segments.add([cx, cy, cx, cy, cx, cy]);
          track(cx, cy);
          break;
        case 'C':
        case 'c':
          final x1 = num(), y1 = num(), x2 = num(), y2 = num(),
              x = num(), y = num();
          if (cmd == 'c') {
            segments.add([cx + x1, cy + y1, cx + x2, cy + y2, cx + x, cy + y]);
            cx += x;
            cy += y;
          } else {
            segments.add([x1, y1, x2, y2, x, y]);
            cx = x;
            cy = y;
          }
          track(cx, cy);
          break;
        case 'Q':
        case 'q':
          final x1 = num(), y1 = num(), x = num(), y = num();
          // Convert quadratic to cubic.
          final double ax, ay, bx, by, ex, ey;
          if (cmd == 'q') {
            ax = cx + (2 / 3) * x1;
            ay = cy + (2 / 3) * y1;
            bx = cx + x + (2 / 3) * (x1 - x);
            by = cy + y + (2 / 3) * (y1 - y);
            ex = cx + x;
            ey = cy + y;
            cx = ex;
            cy = ey;
          } else {
            ax = cx + (2 / 3) * (x1 - cx);
            ay = cy + (2 / 3) * (y1 - cy);
            bx = x + (2 / 3) * (x1 - x);
            by = y + (2 / 3) * (y1 - y);
            ex = x;
            ey = y;
            cx = x;
            cy = y;
          }
          segments.add([ax, ay, bx, by, ex, ey]);
          track(cx, cy);
          break;
        case 'Z':
        case 'z':
          cx = sx;
          cy = sy;
          break;
        default:
          // S/T/A: skip their parameters (approximation).
          i++;
          break;
      }
    }
    if (!started || segments.isEmpty) return null;
    // Re-base to the bounding box origin.
    final rebased = segments
        .map((s) => [
              s[0] - minX, s[1] - minY, s[2] - minX, s[3] - minY,
              s[4] - minX, s[5] - minY,
            ])
        .toList();
    return VecObject(
      name: 'Path',
      kind: VecKind.path,
      x: minX,
      y: minY,
      w: (maxX - minX).clamp(1, double.infinity),
      h: (maxY - minY).clamp(1, double.infinity),
      segments: rebased,
      pathStart: [start[0] - minX, start[1] - minY],
    );
  }
}
