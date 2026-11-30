import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../engine/nib.dart';
import '../models/document.dart';
import 'editor_state.dart';

/// The drawing canvas: pan/zoom, object selection + handles, Pen Tool,
/// brush strokes, shape drawing, and artboard resizing by hand.
class CanvasView extends StatefulWidget {
  final EditorState state;
  final void Function(ui.Offset docPoint) onTextTap;
  final void Function(VecObject obj) onEyedropper;

  const CanvasView({
    super.key,
    required this.state,
    required this.onTextTap,
    required this.onEyedropper,
  });

  @override
  State<CanvasView> createState() => _CanvasViewState();
}

enum _DragMode { none, move, scale, rotate, pan, pinch, drawShape, artboard }

class _CanvasViewState extends State<CanvasView> {
  final Map<int, ui.Offset> _pointers = {};
  _DragMode _mode = _DragMode.none;
  ui.Offset? _downDoc;
  ui.Offset? _lastScreen;
  String? _handle; // handle id for scale/rotate/artboard
  VecObject? _dragObj;
  ui.Offset _dragObjStart = ui.Offset.zero;
  double _pinchStartDist = 1;
  double _pinchStartScale = 1;
  ui.Offset _pinchStartFocal = ui.Offset.zero;
  ui.Offset _pinchStartPan = ui.Offset.zero;

  // Pen tool state.
  final List<ui.Offset> _penAnchors = [];
  final List<ui.Offset> _penControls = []; // control point per anchor
  bool _penDraggingControl = false;

  // Brush stroke state.
  final List<ui.Offset> _brushPoints = [];
  final List<double> _brushPressures = [];

  // Shape drag state.
  ui.Offset? _shapeStart;
  VecObject? _shapePreview;

  EditorState get st => widget.state;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            Listener(
              onPointerDown: _onDown,
              onPointerMove: _onMove,
              onPointerUp: _onUp,
              onPointerCancel: _onCancel,
              child: Container(
                color: const Color(0xFF2A2D34),
                child: CustomPaint(
                  size: Size(constraints.maxWidth, constraints.maxHeight),
                  painter: _CanvasPainter(
                    state: st,
                    penAnchors: _penAnchors,
                    penControls: _penControls,
                    brushPoints: _brushPoints,
                    brushPressures: _brushPressures,
                    shapePreview: _shapePreview,
                  ),
                ),
              ),
            ),
            if (st.tool == Tool.pen && _penAnchors.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                bottom: 12,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton.icon(
                      onPressed: finishPen,
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Done'),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: undoPenPoint,
                      icon: const Icon(Icons.undo, size: 18),
                      label: const Text('Undo point'),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  // ------------------------------------------------------------------ input

  void _onDown(PointerDownEvent e) {
    _pointers[e.pointer] = e.position;
    if (_pointers.length == 2) {
      _mode = _DragMode.pinch;
      final pts = _pointers.values.toList();
      _pinchStartDist = (pts[0] - pts[1]).distance;
      _pinchStartScale = st.scale;
      _pinchStartFocal = (pts[0] + pts[1]) / 2;
      _pinchStartPan = st.pan;
      return;
    }
    if (_pointers.length > 2) return;
    _lastScreen = e.position;
    _downDoc = st.toDoc(e.position);

    switch (st.tool) {
      case Tool.select:
        _selectDown(e);
        break;
      case Tool.pen:
        _penDown(e);
        break;
      case Tool.brush:
        _brushPoints
          ..clear()
          ..add(_downDoc!);
        _brushPressures
          ..clear()
          ..add(_pressure(e));
        _mode = _DragMode.drawShape;
        break;
      case Tool.text:
        widget.onTextTap(_downDoc!);
        break;
      case Tool.shapeRect:
      case Tool.shapeEllipse:
      case Tool.shapeStar:
      case Tool.shapePolygon:
      case Tool.shapeLine:
      case Tool.shapeArrow:
        _shapeStart = _downDoc;
        _mode = _DragMode.drawShape;
        break;
      case Tool.eyedropper:
        final hit = _hitTest(_downDoc!);
        if (hit != null) widget.onEyedropper(hit);
        break;
      case Tool.eraser:
        final hit = _hitTest(_downDoc!);
        if (hit != null) {
          st.selectedIds
            ..clear()
            ..add(hit.id);
          st.deleteSelected();
        }
        break;
    }
    setState(() {});
  }

  void _onMove(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.position;
    if (_mode == _DragMode.pinch && _pointers.length == 2) {
      final pts = _pointers.values.toList();
      final dist = (pts[0] - pts[1]).distance;
      final focal = (pts[0] + pts[1]) / 2;
      final newScale =
          (_pinchStartScale * dist / _pinchStartDist).clamp(0.05, 30.0);
      // Keep the focal point stable in document space.
      final docFocal = (_pinchStartFocal - _pinchStartPan) / _pinchStartScale;
      st.scale = newScale;
      st.pan = focal - docFocal * newScale;
      st.touch();
      return;
    }
    if (_pointers.length != 1) return;
    final doc = st.toDoc(e.position);
    final deltaScreen = e.position - (_lastScreen ?? e.position);
    _lastScreen = e.position;

    switch (_mode) {
      case _DragMode.move:
        if (_dragObj != null && _downDoc != null) {
          final delta = doc - _downDoc!;
          _dragObj!.x = _dragObjStart.dx + delta.dx;
          _dragObj!.y = _dragObjStart.dy + delta.dy;
          st.touch();
        }
        break;
      case _DragMode.scale:
        _scaleSelected(e.position);
        break;
      case _DragMode.rotate:
        _rotateSelected(e.position);
        break;
      case _DragMode.pan:
        st.pan += deltaScreen;
        st.touch();
        break;
      case _DragMode.drawShape:
        if (st.tool == Tool.brush) {
          if (_brushPoints.isEmpty ||
              (doc - _brushPoints.last).distance > 2 / st.scale) {
            _brushPoints.add(doc);
            _brushPressures.add(_pressure(e));
            setState(() {});
          }
        } else if (_shapeStart != null) {
          _updateShapePreview(doc);
        }
        break;
      case _DragMode.none:
        if (st.tool == Tool.pen && _penDraggingControl) {
          if (_penControls.isNotEmpty) {
            _penControls[_penControls.length - 1] = doc;
            setState(() {});
          }
        }
        break;
      case _DragMode.artboard:
        _resizeArtboard(e.position);
        break;
      case _DragMode.pinch:
        break;
    }
  }

  void _onUp(PointerUpEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.length == 1) {
      // Back to single pointer: re-anchor pinch state.
      _mode = _DragMode.none;
      _lastScreen = _pointers.values.first;
      return;
    }
    if (_pointers.isNotEmpty) return;
    switch (_mode) {
      case _DragMode.move:
      case _DragMode.scale:
      case _DragMode.rotate:
      case _DragMode.artboard:
        st.commit();
        break;
      case _DragMode.drawShape:
        if (st.tool == Tool.brush) {
          _commitBrush();
        } else if (_shapePreview != null) {
          st.addObject(_shapePreview!);
          _shapePreview = null;
          _shapeStart = null;
        }
        break;
      default:
        break;
    }
    _mode = _DragMode.none;
    _dragObj = null;
    setState(() {});
  }

  void _onCancel(PointerCancelEvent e) {
    _pointers.remove(e.pointer);
    _mode = _DragMode.none;
    setState(() {});
  }

  double _pressure(PointerEvent e) =>
      e.pressure > 0 ? e.pressure.clamp(0.05, 1.0) : 0.7;

  // ------------------------------------------------------------------ select

  void _selectDown(PointerDownEvent e) {
    final doc = _downDoc!;
    // 1. Selection handles?
    final handle = _hitHandle(e.position);
    if (handle != null) {
      _handle = handle;
      if (handle == 'rotate') {
        _mode = _DragMode.rotate;
      } else if (handle.startsWith('artboard')) {
        _mode = _DragMode.artboard;
      } else {
        _mode = _DragMode.scale;
      }
      return;
    }
    // 2. An object?
    final hit = _hitTest(doc);
    if (hit != null) {
      if (!st.selectedIds.contains(hit.id)) {
        st.selectedIds
          ..clear()
          ..add(hit.id);
        st.artboardSelected = false;
      }
      _dragObj = hit;
      _dragObjStart = ui.Offset(hit.x, hit.y);
      _mode = _DragMode.move;
      st.touch();
      return;
    }
    // 3. Empty space: select the artboard (for hand resizing) or pan.
    st.selectedIds.clear();
    st.artboardSelected = true;
    _mode = _DragMode.pan;
    st.touch();
  }

  /// Hit-test a selection / artboard handle in screen space.
  String? _hitHandle(ui.Offset screen) {
    const r = 14.0;
    if (st.artboardSelected && st.selectedIds.isEmpty) {
      final ab = _artboardRectScreen();
      final handles = {
        'artboard-br': ab.bottomRight,
        'artboard-r': ui.Offset(ab.right, ab.center.dy),
        'artboard-b': ui.Offset(ab.center.dx, ab.bottom),
        'artboard-bl': ab.bottomLeft,
      };
      for (final e in handles.entries) {
        if ((screen - e.value).distance < r) return e.key;
      }
      return null;
    }
    final obj = st.singleSelection;
    if (obj == null) return null;
    final rect = _objRectScreen(obj);
    final handles = {
      'nw': rect.topLeft,
      'n': ui.Offset(rect.center.dx, rect.top),
      'ne': rect.topRight,
      'e': ui.Offset(rect.right, rect.center.dy),
      'se': rect.bottomRight,
      's': ui.Offset(rect.center.dx, rect.bottom),
      'sw': rect.bottomLeft,
      'w': ui.Offset(rect.left, rect.center.dy),
      'rotate': ui.Offset(rect.center.dx, rect.top - 28),
    };
    for (final e in handles.entries) {
      if ((screen - e.value).distance < r) return e.key;
    }
    return null;
  }

  ui.Rect _artboardRectScreen() {
    final tl = st.toScreen(ui.Offset.zero);
    return ui.Rect.fromLTWH(
      tl.dx, tl.dy, st.doc.artboardW * st.scale, st.doc.artboardH * st.scale);
  }

  ui.Rect _objRectScreen(VecObject o) {
    final tl = st.toScreen(ui.Offset(o.x, o.y));
    return ui.Rect.fromLTWH(tl.dx, tl.dy, o.w * st.scale, o.h * st.scale);
  }

  void _scaleSelected(ui.Offset screen) {
    final obj = st.singleSelection;
    if (obj == null || _handle == null) return;
    final doc = st.toDoc(screen);
    final cx = obj.x + obj.w / 2;
    final cy = obj.y + obj.h / 2;
    // Anchor at the opposite corner.
    var ax = cx, ay = cy;
    switch (_handle) {
      case 'nw':
        ax = obj.x + obj.w;
        ay = obj.y + obj.h;
        break;
      case 'ne':
        ax = obj.x;
        ay = obj.y + obj.h;
        break;
      case 'sw':
        ax = obj.x + obj.w;
        ay = obj.y;
        break;
      case 'se':
        ax = obj.x;
        ay = obj.y;
        break;
      case 'n':
        ay = obj.y + obj.h;
        break;
      case 's':
        ay = obj.y;
        break;
      case 'e':
        ax = obj.x;
        break;
      case 'w':
        ax = obj.x + obj.w;
        break;
    }
    final newW = (doc.dx - ax).abs();
    final newH = (doc.dy - ay).abs();
    if (_handle!.contains('e') || _handle!.contains('w')) {
      obj.w = math.max(4, newW);
      obj.x = math.min(ax, doc.dx);
    }
    if (_handle!.contains('n') || _handle!.contains('s')) {
      obj.h = math.max(4, newH);
      obj.y = math.min(ay, doc.dy);
    }
    if (_handle == 'se' || _handle == 'nw' || _handle == 'ne' || _handle == 'sw') {
      // Corner: keep aspect for shapes that were square-ish is left to user.
    }
    if (obj.kind == VecKind.text) {
      // Scale font size with height for text.
      final baseH = obj.h;
      if (baseH > 0) obj.fontSize = (obj.fontSize * newH / baseH).clamp(8, 400);
    }
    st.touch();
  }

  void _rotateSelected(ui.Offset screen) {
    final obj = st.singleSelection;
    if (obj == null) return;
    final center = st.toScreen(
        ui.Offset(obj.x + obj.w / 2, obj.y + obj.h / 2));
    final angle = math.atan2(
          screen.dy - center.dy,
          screen.dx - center.dx,
        ) *
        180 /
        math.pi +
        90;
    obj.rotationDeg = angle;
    st.touch();
  }

  void _resizeArtboard(ui.Offset screen) {
    final doc = st.toDoc(screen);
    switch (_handle) {
      case 'artboard-br':
        st.doc.artboardW = doc.dx.clamp(100, 4000);
        st.doc.artboardH = doc.dy.clamp(100, 4000);
        break;
      case 'artboard-r':
        st.doc.artboardW = doc.dx.clamp(100, 4000);
        break;
      case 'artboard-b':
        st.doc.artboardH = doc.dy.clamp(100, 4000);
        break;
      case 'artboard-bl':
        st.doc.artboardW = (st.doc.artboardW - doc.dx).clamp(100, 4000);
        break;
    }
    st.touch();
  }

  VecObject? _hitTest(ui.Offset doc) {
    final all = st.doc.allObjects;
    for (var i = all.length - 1; i >= 0; i--) {
      final o = all[i];
      if (_objectContains(o, doc)) return o;
    }
    return null;
  }

  bool _objectContains(VecObject o, ui.Offset p) {
    final tol = 8 / st.scale;
    switch (o.kind) {
      case VecKind.line:
      case VecKind.arrow:
        return _distToSegment(p, ui.Offset(o.x, o.y + o.h / 2),
                ui.Offset(o.x + o.w, o.y + o.h / 2)) <
            tol + (o.stroke.width / 2);
      case VecKind.path:
      case VecKind.brush:
        final path = segmentsToPath(o.segments, o.pathStart)
            .shift(ui.Offset(o.x, o.y));
        if (path.contains(p)) return true;
        return ui.Rect.fromLTWH(o.x, o.y, o.w, o.h)
            .inflate(tol)
            .contains(p);
      default:
        return ui.Rect.fromLTWH(o.x, o.y, o.w, o.h).inflate(tol).contains(p);
    }
  }

  double _distToSegment(ui.Offset p, ui.Offset a, ui.Offset b) {
    final dx = b.dx - a.dx, dy = b.dy - a.dy;
    final len2 = dx * dx + dy * dy;
    if (len2 == 0) return (p - a).distance;
    var t = ((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / len2;
    t = t.clamp(0, 1);
    return (p - ui.Offset(a.dx + t * dx, a.dy + t * dy)).distance;
  }

  // ------------------------------------------------------------------ pen

  void _penDown(PointerDownEvent e) {
    final doc = _downDoc!;
    // Close the path if tapping near the first anchor.
    if (_penAnchors.length >= 3 &&
        (doc - _penAnchors.first).distance < 12 / st.scale) {
      _commitPen(closed: true);
      return;
    }
    _penAnchors.add(doc);
    _penControls.add(doc);
    _penDraggingControl = true;
    _mode = _DragMode.none;
    setState(() {});
  }

  void _commitPen({bool closed = false}) {
    if (_penAnchors.length < 2) {
      _penAnchors.clear();
      _penControls.clear();
      setState(() {});
      return;
    }
    // Build cubic segments from anchors + controls (Catmull-Rom style:
    // control points are the dragged handles; fall back to midpoints).
    final segments = <List<double>>[];
    for (var i = 1; i < _penAnchors.length; i++) {
      final b = _penAnchors[i];
      final c1 = _penControls[i - 1];
      final c2 = _penControls[i];
      segments.add([c1.dx, c1.dy, c2.dx, c2.dy, b.dx, b.dy]);
    }
    var minX = double.infinity, minY = double.infinity;
    var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    for (final p in [..._penAnchors, ..._penControls]) {
      minX = math.min(minX, p.dx);
      minY = math.min(minY, p.dy);
      maxX = math.max(maxX, p.dx);
      maxY = math.max(maxY, p.dy);
    }
    final rebased = segments
        .map((s) => [
              s[0] - minX, s[1] - minY, s[2] - minX, s[3] - minY,
              s[4] - minX, s[5] - minY,
            ])
        .toList();
    final obj = VecObject(
      name: closed ? 'Closed Path' : 'Pen Path',
      kind: VecKind.path,
      x: minX,
      y: minY,
      w: (maxX - minX).clamp(1, double.infinity),
      h: (maxY - minY).clamp(1, double.infinity),
      fill: VecFill(color: 0x00000000),
      stroke: const VecStroke(color: 0xFF1C1E22, width: 2),
      segments: rebased,
      pathStart: [
        _penAnchors.first.dx - minX,
        _penAnchors.first.dy - minY,
      ],
    );
    st.addObject(obj);
    _penAnchors.clear();
    _penControls.clear();
    _penDraggingControl = false;
    setState(() {});
  }

  /// Called by the editor screen's "Done" button while the Pen tool is on.
  void finishPen() => _commitPen();

  /// Called by the editor screen's "Undo point" button.
  void undoPenPoint() {
    if (_penAnchors.isNotEmpty) {
      _penAnchors.removeLast();
      _penControls.removeLast();
      setState(() {});
    }
  }

  // ------------------------------------------------------------------ brush

  void _commitBrush() {
    if (_brushPoints.length < 2) {
      _brushPoints.clear();
      _brushPressures.clear();
      return;
    }
    final s = st.brushSettings;
    final path = NibEngine.buildStrokePath(
      points: _brushPoints,
      settings: s,
      diameterPt: s.size,
      roundness: s.roundness,
      angleDeg: s.angleDeg,
      pressures: _brushPressures,
    );
    final bounds = path.getBounds();
    final segs = NibEngine.pathToSegments(path);
    final obj = VecObject(
      name: 'Brush: ${st.activeBrushName}',
      kind: VecKind.brush,
      x: bounds.left,
      y: bounds.top,
      w: bounds.width.clamp(1, double.infinity),
      h: bounds.height.clamp(1, double.infinity),
      fill: const VecFill(color: 0xFF1C1E22),
      brushName: st.activeBrushName,
      brushAngleDeg: s.angleDeg,
      brushRoundness: s.roundness,
      brushDiameterPt: s.size,
      segments: segs.segments
          .map((sg) => [
                sg[0] - bounds.left, sg[1] - bounds.top,
                sg[2] - bounds.left, sg[3] - bounds.top,
                sg[4] - bounds.left, sg[5] - bounds.top,
              ])
          .toList(),
      pathStart: [
        segs.start[0] - bounds.left,
        segs.start[1] - bounds.top,
      ],
    );
    st.addObject(obj);
    _brushPoints.clear();
    _brushPressures.clear();
  }

  // ------------------------------------------------------------------ shapes

  void _updateShapePreview(ui.Offset doc) {
    final start = _shapeStart!;
    final x = math.min(start.dx, doc.dx);
    final y = math.min(start.dy, doc.dy);
    final w = (doc.dx - start.dx).abs().clamp(4, double.infinity);
    final h = (doc.dy - start.dy).abs().clamp(4, double.infinity);
    VecKind kind;
    switch (st.tool) {
      case Tool.shapeRect:
        kind = VecKind.rect;
        break;
      case Tool.shapeEllipse:
        kind = VecKind.ellipse;
        break;
      case Tool.shapeStar:
        kind = VecKind.star;
        break;
      case Tool.shapePolygon:
        kind = VecKind.polygon;
        break;
      case Tool.shapeLine:
        kind = VecKind.line;
        break;
      case Tool.shapeArrow:
        kind = VecKind.arrow;
        break;
      default:
        return;
    }
    _shapePreview = VecObject(
      name: kind.name,
      kind: kind,
      x: x,
      y: y,
      w: w.toDouble(),
      h: h.toDouble(),
      fill: const VecFill(color: 0xFFD4AF37),
      stroke: const VecStroke(color: 0xFF1C1E22, width: 2),
    );
    setState(() {});
  }
}

// ------------------------------------------------------------------ painter

class _CanvasPainter extends CustomPainter {
  final EditorState state;
  final List<ui.Offset> penAnchors;
  final List<ui.Offset> penControls;
  final List<ui.Offset> brushPoints;
  final List<double> brushPressures;
  final VecObject? shapePreview;

  _CanvasPainter({
    required this.state,
    required this.penAnchors,
    required this.penControls,
    required this.brushPoints,
    required this.brushPressures,
    required this.shapePreview,
  }) : super(repaint: state);

  ui.Offset _s(ui.Offset doc) => doc * state.scale + state.pan;

  @override
  void paint(Canvas canvas, Size size) {
    // Artboard shadow + background.
    final abTl = _s(ui.Offset.zero);
    final abRect = ui.Rect.fromLTWH(
      abTl.dx, abTl.dy,
      state.doc.artboardW * state.scale,
      state.doc.artboardH * state.scale,
    );
    canvas.drawRect(
      abRect.shift(const ui.Offset(4, 6)),
      ui.Paint()..color = Colors.black.withValues(alpha: 0.35),
    );
    canvas.drawRect(
      abRect,
      ui.Paint()..color = ui.Color(state.doc.artboardColor),
    );
    // Grid dots.
    if (state.scale > 0.4) {
      final dot = ui.Paint()..color = const Color(0xFFE0E0E0);
      for (var gx = 0.0; gx <= state.doc.artboardW; gx += 40) {
        for (var gy = 0.0; gy <= state.doc.artboardH; gy += 40) {
          canvas.drawCircle(_s(ui.Offset(gx, gy)), 1, dot);
        }
      }
    }
    canvas.save();
    canvas.translate(state.pan.dx, state.pan.dy);
    canvas.scale(state.scale);
    // Objects.
    for (final layer in state.doc.layers) {
      if (!layer.visible) continue;
      for (final obj in layer.objects) {
        _drawObject(canvas, obj, layer.opacity);
      }
    }
    if (shapePreview != null) {
      _drawObject(canvas, shapePreview!, 0.6);
    }
    // Live brush preview.
    if (brushPoints.length >= 2) {
      final s = state.brushSettings;
      final path = NibEngine.buildStrokePath(
        points: brushPoints,
        settings: s,
        diameterPt: s.size,
        roundness: s.roundness,
        angleDeg: s.angleDeg,
        pressures: brushPressures,
      );
      canvas.drawPath(path, ui.Paint()..color = const ui.Color(0xFF1C1E22));
    }
    // Pen preview.
    if (penAnchors.isNotEmpty) {
      _drawPenPreview(canvas);
    }
    canvas.restore();

    // Selection overlay (screen space).
    _drawSelection(canvas);
    if (state.artboardSelected && state.selectedIds.isEmpty) {
      _drawArtboardHandles(canvas, abRect);
    }
  }

  void _drawPenPreview(Canvas canvas) {
    final anchorPaint = ui.Paint()
      ..color = Colors.blue
      ..style = ui.PaintingStyle.fill;
    final handlePaint = ui.Paint()
      ..color = Colors.blue
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1;
    final pathPaint = ui.Paint()
      ..color = Colors.blue
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = ui.Path();
    path.moveTo(penAnchors.first.dx, penAnchors.first.dy);
    for (var i = 1; i < penAnchors.length; i++) {
      final c1 = penControls[i - 1];
      final c2 = penControls[i];
      final b = penAnchors[i];
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, b.dx, b.dy);
    }
    canvas.drawPath(path, pathPaint);
    for (var i = 0; i < penAnchors.length; i++) {
      final a = penAnchors[i];
      final c = penControls[i];
      canvas.drawLine(a, c, handlePaint);
      canvas.drawCircle(a, 4 / state.scale, anchorPaint);
      canvas.drawCircle(c, 3 / state.scale, handlePaint);
    }
  }

  void _drawObject(Canvas canvas, VecObject o, double layerOpacity) {
    canvas.save();
    final cx = o.x + o.w / 2;
    final cy = o.y + o.h / 2;
    canvas.translate(cx, cy);
    if (o.rotationDeg != 0) {
      canvas.rotate(o.rotationDeg * math.pi / 180);
    }
    if (o.shearDeg != 0) {
      canvas.skew(o.shearDeg * math.pi / 180, 0);
    }
    canvas.scale(o.flipH ? -1 : 1, o.flipV ? -1 : 1);
    canvas.translate(-o.w / 2, -o.h / 2);
    final opacity = o.opacity * layerOpacity;
    final fillPaint = _fillPaint(o, opacity);
    final strokePaint = o.stroke.width > 0
        ? (ui.Paint()
          ..color = ui.Color(o.stroke.color).withValues(alpha: opacity)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = o.stroke.width
          ..strokeCap = ui.StrokeCap.round)
        : null;
    if (o.stroke.dashed && strokePaint != null) {
      strokePaint.strokeCap = ui.StrokeCap.butt;
    }
    switch (o.kind) {
      case VecKind.rect:
        final rect = ui.Rect.fromLTWH(0, 0, o.w, o.h);
        if (o.cornerRadius > 0) {
          final rr = ui.RRect.fromRectAndRadius(
              rect, ui.Radius.circular(o.cornerRadius));
          canvas.drawRRect(rr, fillPaint);
          if (strokePaint != null) canvas.drawRRect(rr, strokePaint);
        } else {
          canvas.drawRect(rect, fillPaint);
          if (strokePaint != null) canvas.drawRect(rect, strokePaint);
        }
        break;
      case VecKind.ellipse:
        final rect = ui.Rect.fromLTWH(0, 0, o.w, o.h);
        canvas.drawOval(rect, fillPaint);
        if (strokePaint != null) canvas.drawOval(rect, strokePaint);
        break;
      case VecKind.star:
      case VecKind.polygon:
        final path = ui.Path();
        final pts = _shapePoints(o);
        path.moveTo(pts.first.dx, pts.first.dy);
        for (final p in pts.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        path.close();
        canvas.drawPath(path, fillPaint);
        if (strokePaint != null) canvas.drawPath(path, strokePaint);
        break;
      case VecKind.line:
        final p = ui.Paint()
          ..color = ui.Color(
                  o.stroke.width > 0 ? o.stroke.color : o.fill.color)
              .withValues(alpha: opacity)
          ..strokeWidth = o.stroke.width > 0 ? o.stroke.width : 2
          ..strokeCap = ui.StrokeCap.round;
        canvas.drawLine(
            ui.Offset(0, o.h / 2), ui.Offset(o.w, o.h / 2), p);
        break;
      case VecKind.arrow:
        final p = ui.Paint()
          ..color = ui.Color(
                  o.stroke.width > 0 ? o.stroke.color : o.fill.color)
              .withValues(alpha: opacity)
          ..strokeWidth = o.stroke.width > 0 ? o.stroke.width : 2
          ..strokeCap = ui.StrokeCap.round
          ..style = ui.PaintingStyle.stroke;
        final path = ui.Path()
          ..moveTo(0, o.h / 2)
          ..lineTo(o.w - o.h * 0.5, o.h / 2)
          ..moveTo(o.w - o.h, 0)
          ..lineTo(o.w, o.h / 2)
          ..lineTo(o.w - o.h, o.h);
        canvas.drawPath(path, p);
        break;
      case VecKind.path:
      case VecKind.brush:
        final path = segmentsToPath(o.segments, o.pathStart);
        canvas.drawPath(path, fillPaint);
        if (strokePaint != null) canvas.drawPath(path, strokePaint);
        break;
      case VecKind.text:
        _drawText(canvas, o, opacity);
        break;
      case VecKind.image:
        // Raster images are drawn from a cached ui.Image if available.
        final img = VectorImageCache.get(o.id);
        if (img != null) {
          canvas.drawImageRect(
            img,
            ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
            ui.Rect.fromLTWH(0, 0, o.w, o.h),
            ui.Paint()..color = ui.Color(0xFFFFFFFF).withValues(alpha: opacity),
          );
        } else {
          canvas.drawRect(
            ui.Rect.fromLTWH(0, 0, o.w, o.h),
            ui.Paint()..color = const ui.Color(0xFFE0E0E0),
          );
        }
        break;
    }
    canvas.restore();
  }

  ui.Paint _fillPaint(VecObject o, double opacity) {
    if (o.fill.gradient && o.fill.color2 != null) {
      final c1 = ui.Color(o.fill.color).withValues(alpha: opacity);
      final c2 = ui.Color(o.fill.color2!).withValues(alpha: opacity);
      final angle = o.fill.angleDeg * math.pi / 180;
      final dx = math.cos(angle), dy = math.sin(angle);
      final cx = o.w / 2, cy = o.h / 2;
      final len = math.sqrt(o.w * o.w + o.h * o.h) / 2;
      if (o.fill.radial) {
        return ui.Paint()
          ..shader = ui.Gradient.radial(
            ui.Offset(cx, cy), len, [c1, c2],
          );
      }
      return ui.Paint()
        ..shader = ui.Gradient.linear(
          ui.Offset(cx - dx * len, cy - dy * len),
          ui.Offset(cx + dx * len, cy + dy * len),
          [c1, c2],
        );
    }
    return ui.Paint()..color = ui.Color(o.fill.color).withValues(alpha: opacity);
  }

  void _drawText(Canvas canvas, VecObject o, double opacity) {
    final isArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(o.text);
    final features = o.openTypeFeatures
        .map((f) => ui.FontFeature(f))
        .toList();
    final style = TextStyle(
      color: ui.Color(o.fill.color).withValues(alpha: opacity),
      fontFamily: o.fontFamily,
      fontSize: o.fontSize,
      fontWeight: o.bold ? ui.FontWeight.w700 : ui.FontWeight.normal,
      fontStyle: o.italic ? ui.FontStyle.italic : ui.FontStyle.normal,
      letterSpacing: o.letterSpacing,
      height: o.lineHeight,
      fontFeatures: features,
    );
    if (o.textOnPath) {
      _drawTextOnArc(canvas, o, style);
      return;
    }
    final tp = TextPainter(
      text: TextSpan(text: o.text.isEmpty ? 'نص' : o.text, style: style),
      textDirection: isArabic ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      textAlign: o.textAlign == 'center'
          ? ui.TextAlign.center
          : (o.textAlign == 'end' ? ui.TextAlign.end : ui.TextAlign.start),
    );
    tp.layout(maxWidth: o.w);
    tp.paint(canvas, ui.Offset.zero);
  }

  void _drawTextOnArc(Canvas canvas, VecObject o, TextStyle style) {
    final radius = o.w / 2;
    final cx = o.w / 2;
    final cy = o.h / 2 + radius * 0.4;
    final chars = o.text.runes.map((r) => String.fromCharCode(r)).toList();
    if (chars.isEmpty) return;
    final totalAngle = o.pathArcDeg * math.pi / 180;
    final startAngle = -math.pi / 2 - totalAngle / 2;
    for (var i = 0; i < chars.length; i++) {
      final a = startAngle +
          totalAngle * (chars.length == 1 ? 0.5 : i / (chars.length - 1));
      final x = cx + radius * math.cos(a);
      final y = cy + radius * math.sin(a);
      final tp = TextPainter(
        text: TextSpan(text: chars[i], style: style),
        textDirection: ui.TextDirection.rtl,
      );
      tp.layout();
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(a + math.pi / 2);
      tp.paint(canvas, ui.Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  List<ui.Offset> _shapePoints(VecObject o) {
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

  void _drawSelection(Canvas canvas) {
    final obj = state.singleSelection;
    if (obj == null) return;
    final rect = ui.Rect.fromLTWH(
      obj.x * state.scale + state.pan.dx,
      obj.y * state.scale + state.pan.dy,
      obj.w * state.scale,
      obj.h * state.scale,
    );
    final line = ui.Paint()
      ..color = Colors.blue
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(rect, line);
    final handlePaint = ui.Paint()..color = Colors.white;
    final handleBorder = ui.Paint()
      ..color = Colors.blue
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final points = [
      rect.topLeft, rect.topCenter, rect.topRight,
      rect.centerRight, rect.bottomRight, rect.bottomCenter,
      rect.bottomLeft, rect.centerLeft,
      ui.Offset(rect.center.dx, rect.top - 28),
    ];
    for (final p in points) {
      canvas.drawCircle(p, 6, handlePaint);
      canvas.drawCircle(p, 6, handleBorder);
    }
    // Rotate handle stem.
    canvas.drawLine(
      ui.Offset(rect.center.dx, rect.top),
      ui.Offset(rect.center.dx, rect.top - 28),
      line,
    );
  }

  void _drawArtboardHandles(Canvas canvas, ui.Rect abRect) {
    final line = ui.Paint()
      ..color = Colors.orange
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(abRect, line);
    final handlePaint = ui.Paint()..color = Colors.orange;
    for (final p in [
      abRect.bottomRight,
      ui.Offset(abRect.right, abRect.center.dy),
      ui.Offset(abRect.center.dx, abRect.bottom),
      abRect.bottomLeft,
    ]) {
      canvas.drawCircle(p, 7, handlePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CanvasPainter old) => true;
}

/// In-memory cache for raster images placed on the canvas.
/// Shared with the editor screen, which decodes images on import.
class VectorImageCache {
  static final Map<String, ui.Image> _cache = {};
  static ui.Image? get(String id) => _cache[id];
  static void put(String id, ui.Image img) => _cache[id] = img;
  static void clear() => _cache.clear();
}
