import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../engine/nib.dart';
import '../models/brushes.dart';
import '../models/document.dart';

enum Tool {
  select,
  pen,
  brush,
  text,
  shapeRect,
  shapeEllipse,
  shapeStar,
  shapePolygon,
  shapeLine,
  shapeArrow,
  eyedropper,
  eraser,
}

/// Editor state: document + selection + tool + view transform + history.
/// Plain ChangeNotifier — no external state-management dependency.
class EditorState extends ChangeNotifier {
  VecDocument doc;
  String? selectedLayerId;
  final Set<String> selectedIds = {};
  Tool tool = Tool.select;
  BrushSettings brushSettings = BrushSettings.fromCalligraphy(
    illustratorBrushes[15], // Thulth by default
  );
  String activeBrushName = 'Thulth';

  // View transform (canvas -> screen).
  double scale = 1.0;
  ui.Offset pan = ui.Offset.zero;

  // Artboard selection (tap empty canvas with the Select tool).
  bool artboardSelected = false;

  // Text defaults.
  String textFontFamily = 'Amiri';
  double textFontSize = 48;
  List<String> openTypeFeatures = ['liga', 'calt'];
  double kashidaLevel = 0;

  final List<String> _undo = [];
  final List<String> _redo = [];

  EditorState(this.doc) {
    selectedLayerId = doc.layers.first.id;
  }

  VecLayer get activeLayer {
    final l = doc.layers.where((e) => e.id == selectedLayerId);
    return l.isEmpty ? doc.layers.first : l.first;
  }

  List<VecObject> get selectedObjects {
    final all = doc.allObjects;
    return all.where((o) => selectedIds.contains(o.id)).toList();
  }

  VecObject? get singleSelection =>
      selectedObjects.length == 1 ? selectedObjects.first : null;

  // ---------------------------------------------------------------- history

  void _pushHistory() {
    _undo.add(doc.toJsonString());
    if (_undo.length > 60) _undo.removeAt(0);
    _redo.clear();
  }

  void commit() {
    _pushHistory();
    notifyListeners();
  }

  /// Push the current document onto the undo stack without notifying.
  /// Use before making a batch of mutations by hand.
  void pushHistory() => _pushHistory();

  void touch() => notifyListeners();

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(doc.toJsonString());
    doc = VecDocument.fromJsonString(_undo.removeLast());
    selectedIds.clear();
    artboardSelected = false;
    notifyListeners();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(doc.toJsonString());
    doc = VecDocument.fromJsonString(_redo.removeLast());
    selectedIds.clear();
    artboardSelected = false;
    notifyListeners();
  }

  // ---------------------------------------------------------------- objects

  void addObject(VecObject obj, {bool select = true}) {
    _pushHistory();
    activeLayer.objects.add(obj);
    if (select) {
      selectedIds
        ..clear()
        ..add(obj.id);
      artboardSelected = false;
    }
    notifyListeners();
  }

  void deleteSelected() {
    if (selectedIds.isEmpty) return;
    _pushHistory();
    for (final layer in doc.layers) {
      layer.objects.removeWhere((o) => selectedIds.contains(o.id));
    }
    selectedIds.clear();
    notifyListeners();
  }

  void duplicateSelected() {
    final sel = selectedObjects;
    if (sel.isEmpty) return;
    _pushHistory();
    for (final o in sel) {
      final copy = VecObject.fromJson(o.toJson());
      copy.x += 20;
      copy.y += 20;
      copy.name = '${o.name} copy';
      activeLayer.objects.add(copy);
      selectedIds.add(copy.id);
    }
    notifyListeners();
  }

  void selectAll() {
    selectedIds
      ..clear()
      ..addAll(doc.allObjects.map((o) => o.id));
    notifyListeners();
  }

  void clearSelection() {
    selectedIds.clear();
    artboardSelected = false;
    notifyListeners();
  }

  // ---------------------------------------------------------------- align

  void align(String mode) {
    final sel = selectedObjects;
    if (sel.length < 2) return;
    _pushHistory();
    final minX = sel.map((o) => o.x).reduce(math.min);
    final maxX = sel.map((o) => o.x + o.w).reduce(math.max);
    final minY = sel.map((o) => o.y).reduce(math.min);
    final maxY = sel.map((o) => o.y + o.h).reduce(math.max);
    final cx = (minX + maxX) / 2;
    final cy = (minY + maxY) / 2;
    for (final o in sel) {
      switch (mode) {
        case 'left':
          o.x = minX;
          break;
        case 'centerH':
          o.x = cx - o.w / 2;
          break;
        case 'right':
          o.x = maxX - o.w;
          break;
        case 'top':
          o.y = minY;
          break;
        case 'centerV':
          o.y = cy - o.h / 2;
          break;
        case 'bottom':
          o.y = maxY - o.h;
          break;
        case 'centerArtboardH':
          o.x = (doc.artboardW - o.w) / 2;
          break;
        case 'centerArtboardV':
          o.y = (doc.artboardH - o.h) / 2;
          break;
      }
    }
    notifyListeners();
  }

  void distribute(String axis, {double gap = 20}) {
    final sel = selectedObjects;
    if (sel.length < 3) return;
    _pushHistory();
    if (axis == 'h') {
      sel.sort((a, b) => a.x.compareTo(b.x));
      final minX = sel.first.x;
      final maxX = sel.last.x + sel.last.w;
      final totalW = sel.fold(0.0, (s, o) => s + o.w);
      final space = (maxX - minX - totalW) / (sel.length - 1);
      var x = minX;
      for (final o in sel) {
        o.x = x;
        x += o.w + space;
      }
    } else {
      sel.sort((a, b) => a.y.compareTo(b.y));
      final minY = sel.first.y;
      final maxY = sel.last.y + sel.last.h;
      final totalH = sel.fold(0.0, (s, o) => s + o.h);
      final space = (maxY - minY - totalH) / (sel.length - 1);
      var y = minY;
      for (final o in sel) {
        o.y = y;
        y += o.h + space;
      }
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- pathfinder

  /// Boolean operation on the two selected path/shape objects.
  /// Returns true on success.
  bool pathfinder(ui.PathOperation op, String name) {
    final sel = selectedObjects;
    if (sel.length != 2) return false;
    final p1 = _objectPath(sel[0]);
    final p2 = _objectPath(sel[1]);
    if (p1 == null || p2 == null) return false;
    final combined = ui.Path.combine(op, p1, p2);
    final segs = NibEngine.pathToSegments(combined);
    final bounds = combined.getBounds();
    _pushHistory();
    for (final layer in doc.layers) {
      layer.objects.removeWhere((o) => o.id == sel[0].id || o.id == sel[1].id);
    }
    final result = VecObject(
      name: name,
      kind: VecKind.path,
      x: bounds.left,
      y: bounds.top,
      w: bounds.width.clamp(1, double.infinity),
      h: bounds.height.clamp(1, double.infinity),
      fill: sel[0].fill,
      stroke: sel[0].stroke,
      segments: segs.segments
          .map((s) => [
                s[0] - bounds.left, s[1] - bounds.top,
                s[2] - bounds.left, s[3] - bounds.top,
                s[4] - bounds.left, s[5] - bounds.top,
              ])
          .toList(),
      pathStart: [
        segs.start[0] - bounds.left,
        segs.start[1] - bounds.top,
      ],
    );
    activeLayer.objects.add(result);
    selectedIds
      ..clear()
      ..add(result.id);
    notifyListeners();
    return true;
  }

  ui.Path? _objectPath(VecObject o) {
    switch (o.kind) {
      case VecKind.rect:
        final p = ui.Path();
        if (o.cornerRadius > 0) {
          p.addRRect(ui.RRect.fromRectAndRadius(
            ui.Rect.fromLTWH(o.x, o.y, o.w, o.h),
            ui.Radius.circular(o.cornerRadius),
          ));
        } else {
          p.addRect(ui.Rect.fromLTWH(o.x, o.y, o.w, o.h));
        }
        return p;
      case VecKind.ellipse:
        final p = ui.Path();
        p.addOval(ui.Rect.fromLTWH(o.x, o.y, o.w, o.h));
        return p;
      case VecKind.path:
      case VecKind.brush:
        final p = segmentsToPath(o.segments, o.pathStart);
        return p.shift(ui.Offset(o.x, o.y));
      case VecKind.star:
      case VecKind.polygon:
        final p = ui.Path();
        final pts = _shapePoints(o);
        if (pts.isEmpty) return null;
        p.moveTo(pts.first.dx, pts.first.dy);
        for (final pt in pts.skip(1)) {
          p.lineTo(pt.dx, pt.dy);
        }
        p.close();
        return p;
      default:
        return null;
    }
  }

  List<ui.Offset> _shapePoints(VecObject o) {
    final cx = o.x + o.w / 2, cy = o.y + o.h / 2;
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

  // ---------------------------------------------------------------- layers

  void addLayer(String name) {
    _pushHistory();
    final layer = VecLayer(name: name);
    doc.layers.add(layer);
    selectedLayerId = layer.id;
    notifyListeners();
  }

  void reorderLayer(int oldIndex, int newIndex) {
    _pushHistory();
    if (newIndex > oldIndex) newIndex -= 1;
    final layer = doc.layers.removeAt(oldIndex);
    doc.layers.insert(newIndex, layer);
    notifyListeners();
  }

  // ---------------------------------------------------------------- view

  void zoomToFit(ui.Size viewport) {
    final sx = (viewport.width - 80) / doc.artboardW;
    final sy = (viewport.height - 80) / doc.artboardH;
    scale = math.min(sx, sy).clamp(0.1, 4.0);
    pan = ui.Offset(
      (viewport.width - doc.artboardW * scale) / 2,
      (viewport.height - doc.artboardH * scale) / 2,
    );
    notifyListeners();
  }

  ui.Offset toDoc(ui.Offset screen) => (screen - pan) / scale;
  ui.Offset toScreen(ui.Offset docPoint) => docPoint * scale + pan;
}
