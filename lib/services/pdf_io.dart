import 'dart:convert';
import 'dart:io' as io;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../engine/nib.dart';
import '../models/document.dart';

/// PDF export + basic PDF import.
///
/// Export uses the `pdf` package and embeds a bundled OFL Arabic font
/// (Amiri) so Arabic text renders in the exported PDF.
/// Import is a v0.1.0 subset: it finds content streams, inflates
/// FlateDecode streams, and reads the `m / l / c / re / h` path operators
/// into VecPath objects. This is exactly how a PDF-compatible .ai file
/// (Illustrator's default save) carries its artwork — so the same code
/// opens PDF-compatible .ai files. Text and images inside PDFs are not
/// imported in v0.1.0 (noted in the README roadmap).
class PdfIo {
  /// Export the document to a PDF (one page = the artboard).
  static Future<Uint8List> exportDocument(VecDocument doc) async {
    final amiriBytes =
        await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final amiri = pw.Font.ttf(amiriBytes);
    final pdfDoc = pw.Document();
    pdfDoc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(doc.artboardW, doc.artboardH),
        build: (context) {
          return pw.Stack(
            children: [
              pw.Container(
                width: doc.artboardW,
                height: doc.artboardH,
                color: PdfColor.fromInt(doc.artboardColor),
              ),
              ...doc.allObjects.map((o) => _pdfWidget(o, amiri)),
            ],
          );
        },
      ),
    );
    return pdfDoc.save();
  }

  static pw.Widget _pdfWidget(VecObject o, pw.Font font) {
    // The pdf package lays widgets out from the top-left; we position
    // each object absolutely with its own transform.
    final fill = PdfColor.fromInt(o.fill.color);
    final stroke = o.stroke.width > 0
        ? PdfColor.fromInt(o.stroke.color)
        : null;
    pw.Widget inner;
    switch (o.kind) {
      case VecKind.rect:
        inner = pw.Container(
          width: o.w,
          height: o.h,
          decoration: pw.BoxDecoration(
            color: fill,
            border: stroke != null
                ? pw.Border.all(color: stroke, width: o.stroke.width)
                : null,
            borderRadius: o.cornerRadius > 0
                ? pw.BorderRadius.circular(o.cornerRadius)
                : null,
          ),
        );
        break;
      case VecKind.ellipse:
        inner = pw.Container(
          width: o.w,
          height: o.h,
          decoration: pw.BoxDecoration(
            color: fill,
            shape: pw.BoxShape.circle,
            border: stroke != null
                ? pw.Border.all(color: stroke, width: o.stroke.width)
                : null,
          ),
        );
        break;
      case VecKind.text:
        inner = pw.Text(
          o.text,
          style: pw.TextStyle(
            font: font,
            fontSize: o.fontSize,
            color: fill,
            fontWeight:
                o.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          ),
          textDirection: pw.TextDirection.rtl,
        );
        break;
      case VecKind.path:
      case VecKind.brush:
      case VecKind.star:
      case VecKind.polygon:
      case VecKind.line:
      case VecKind.arrow:
      case VecKind.image:
        // Paths/stars/arrows are drawn with PdfGraphics primitives.
        inner = pw.CustomPaint(
          size: PdfPoint(o.w, o.h),
          painter: (canvas, size) {
            final isLine = o.kind == VecKind.line || o.kind == VecKind.arrow;
            if (!isLine) {
              canvas.setFillColor(fill);
              _drawObjectOnPdf(canvas, o);
              canvas.fillPath();
            }
            if (stroke != null && o.stroke.width > 0) {
              canvas.setStrokeColor(stroke);
              canvas.setLineWidth(o.stroke.width);
              _drawObjectOnPdf(canvas, o);
              canvas.strokePath();
            }
          },
        );
        break;
    }
    return pw.Positioned(
      left: o.x,
      top: o.y,
      child: pw.Transform.rotate(
        angle: o.rotationDeg * math.pi / 180,
        child: pw.Opacity(opacity: o.opacity, child: inner),
      ),
    );
  }

  /// Trace an object's outline into the PdfGraphics current path
  /// (local coordinates, y-down like the widget layout).
  static void _drawObjectOnPdf(PdfGraphics canvas, VecObject o) {
    switch (o.kind) {
      case VecKind.rect:
        canvas
          ..moveTo(0, 0)
          ..lineTo(o.w, 0)
          ..lineTo(o.w, o.h)
          ..lineTo(0, o.h)
          ..closePath();
        break;
      case VecKind.ellipse:
        _ellipseOnPdf(canvas, 0, 0, o.w, o.h);
        break;
      case VecKind.star:
      case VecKind.polygon:
        final pts = _shapePoints(o);
        if (pts.isNotEmpty) {
          canvas.moveTo(pts.first.dx, pts.first.dy);
          for (final p in pts.skip(1)) {
            canvas.lineTo(p.dx, p.dy);
          }
          canvas.closePath();
        }
        break;
      case VecKind.line:
        canvas
          ..moveTo(0, o.h / 2)
          ..lineTo(o.w, o.h / 2);
        break;
      case VecKind.arrow:
        canvas
          ..moveTo(0, o.h / 2)
          ..lineTo(o.w - o.h * 0.5, o.h / 2)
          ..moveTo(o.w - o.h, 0)
          ..lineTo(o.w, o.h / 2)
          ..lineTo(o.w - o.h, o.h);
        break;
      case VecKind.path:
      case VecKind.brush:
        final uiPath = segmentsToPath(o.segments, o.pathStart);
        for (final metric in uiPath.computeMetrics()) {
          const step = 4.0;
          final len = metric.length;
          final first = metric.getTangentForOffset(0);
          if (first == null) continue;
          canvas.moveTo(first.position.dx, first.position.dy);
          var d = step;
          while (d < len) {
            final t = metric.getTangentForOffset(d);
            if (t != null) canvas.lineTo(t.position.dx, t.position.dy);
            d += step;
          }
          canvas.closePath();
        }
        break;
      case VecKind.text:
      case VecKind.image:
        canvas
          ..moveTo(0, 0)
          ..lineTo(o.w, 0)
          ..lineTo(o.w, o.h)
          ..lineTo(0, o.h)
          ..closePath();
        break;
    }
  }

  /// Ellipse as 4 cubic beziers (kappa approximation).
  static void _ellipseOnPdf(
      PdfGraphics canvas, double x, double y, double w, double h) {
    canvas.drawEllipse(x + w / 2, y + h / 2, w / 2, h / 2);
  }

  static List<ui.Offset> _shapePoints(VecObject o) {
    final cx = o.w / 2, cy = o.h / 2;
    final outer = math.min(o.w, o.h) / 2;
    final pts = <ui.Offset>[];
    final n = o.kind == VecKind.star ? o.points * 2 : o.points;
    for (var i = 0; i < n; i++) {
      final isOuter = o.kind != VecKind.star || i.isEven;
      final r = isOuter ? outer : outer * o.innerRatio;
      final a = -math.pi / 2 + i * math.pi * 2 / n;
      pts.add(ui.Offset(cx + r * math.cos(a), cy + r * math.sin(a)));
    }
    return pts;
  }

  // ---------------------------------------------------------------- import

  /// Import a PDF (or PDF-compatible .ai) file. Returns a document whose
  /// objects are the vector paths found in the content streams.
  static VecDocument importPdf(Uint8List bytes, {String name = 'Imported PDF'}) {
    final doc = VecDocument(name: name, artboardW: 800, artboardH: 600);
    final layer = doc.layers.first;
    final streams = _extractStreams(bytes);
    var count = 0;
    for (final stream in streams) {
      final paths = _parseContentStream(stream);
      for (final p in paths) {
        layer.objects.add(p);
        count++;
        if (count > 2000) break;
      }
      if (count > 2000) break;
    }
    // Fit the artboard to the imported content bounds if anything came in.
    if (layer.objects.isNotEmpty) {
      var maxX = 0.0, maxY = 0.0;
      for (final o in layer.objects) {
        maxX = math.max(maxX, o.x + o.w);
        maxY = math.max(maxY, o.y + o.h);
      }
      doc.artboardW = maxX.clamp(100, 4000);
      doc.artboardH = maxY.clamp(100, 4000);
    }
    return doc;
  }

  /// Find all `stream ... endstream` blocks; inflate FlateDecode ones.
  static List<String> _extractStreams(Uint8List bytes) {
    final out = <String>[];
    final text = latin1.decode(bytes, allowInvalid: true);
    var idx = 0;
    while (true) {
      final s = text.indexOf('stream', idx);
      if (s < 0) break;
      var start = s + 6;
      // Skip \r\n or \n after 'stream'.
      if (start < text.length && text[start] == '\r') start++;
      if (start < text.length && text[start] == '\n') start++;
      final e = text.indexOf('endstream', start);
      if (e < 0) break;
      final raw = bytes.sublist(start, e);
      // Try zlib inflate; fall back to raw text.
      try {
        final inflated = io.ZLibDecoder().convert(raw);
        out.add(latin1.decode(inflated, allowInvalid: true));
      } catch (_) {
        out.add(latin1.decode(raw, allowInvalid: true));
      }
      idx = e + 9;
    }
    return out;
  }

  /// Parse a PDF content stream for path operators m/l/c/re/h.
  static List<VecObject> _parseContentStream(String stream) {
    final objects = <VecObject>[];
    final tokenRe = RegExp(r"-?\d*\.?\d+|[a-zA-Z]+");
    final tokens = tokenRe
        .allMatches(stream)
        .map((m) => m.group(0)!)
        .toList();
    final stack = <double>[];
    var segments = <List<double>>[];
    List<double>? start;
    var cx = 0.0, cy = 0.0;
    var minX = double.infinity, minY = double.infinity;
    var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    void track(double x, double y) {
      minX = math.min(minX, x);
      minY = math.min(minY, y);
      maxX = math.max(maxX, x);
      maxY = math.max(maxY, y);
    }

    void flush() {
      final s = start;
      if (segments.isNotEmpty && s != null) {
        final rebased = segments
            .map((s) => [
                  s[0] - minX, s[1] - minY, s[2] - minX, s[3] - minY,
                  s[4] - minX, s[5] - minY,
                ])
            .toList();
        objects.add(VecObject(
          name: 'PDF Path',
          kind: VecKind.path,
          x: minX,
          y: minY,
          w: (maxX - minX).clamp(1, double.infinity),
          h: (maxY - minY).clamp(1, double.infinity),
          segments: rebased,
          pathStart: [s[0] - minX, s[1] - minY],
        ));
      }
      segments = <List<double>>[];
      start = null;
      minX = double.infinity;
      minY = double.infinity;
      maxX = double.negativeInfinity;
      maxY = double.negativeInfinity;
    }

    for (final tok in tokens) {
      final num = double.tryParse(tok);
      if (num != null) {
        stack.add(num);
        continue;
      }
      switch (tok) {
        case 'm':
          if (stack.length >= 2) {
            cx = stack[stack.length - 2];
            cy = stack[stack.length - 1];
            // PDF y is up; flip into document space around 0 for now.
            cy = -cy;
            start = [cx, cy];
            track(cx, cy);
          }
          stack.clear();
          break;
        case 'l':
          if (stack.length >= 2 && start != null) {
            final x = stack[stack.length - 2];
            final y = -stack[stack.length - 1];
            segments.add([x, y, x, y, x, y]);
            cx = x;
            cy = y;
            track(x, y);
          }
          stack.clear();
          break;
        case 'c':
          if (stack.length >= 6 && start != null) {
            final x1 = stack[stack.length - 6];
            final y1 = -stack[stack.length - 5];
            final x2 = stack[stack.length - 4];
            final y2 = -stack[stack.length - 3];
            final x = stack[stack.length - 2];
            final y = -stack[stack.length - 1];
            segments.add([x1, y1, x2, y2, x, y]);
            cx = x;
            cy = y;
            track(x, y);
          }
          stack.clear();
          break;
        case 're':
          if (stack.length >= 4) {
            final x = stack[stack.length - 4];
            final y = -stack[stack.length - 3];
            final w = stack[stack.length - 2];
            final h = stack[stack.length - 1];
            objects.add(VecObject(
              name: 'PDF Rect',
              kind: VecKind.rect,
              x: x,
              y: y - h,
              w: w,
              h: h,
            ));
          }
          stack.clear();
          break;
        case 'h':
          stack.clear();
          break;
        case 'f':
        case 'F':
        case 'S':
        case 'B':
        case 'f*':
          flush();
          stack.clear();
          break;
        default:
          // Other operators (text, images, colour): clear the operand stack.
          stack.clear();
          break;
      }
    }
    flush();
    // Shift negative-y objects into positive space (PDF y-up flip).
    var minObjY = double.infinity;
    for (final o in objects) {
      minObjY = math.min(minObjY, o.y);
    }
    if (minObjY.isFinite && minObjY < 0) {
      for (final o in objects) {
        o.y -= minObjY;
      }
    }
    return objects;
  }
}
