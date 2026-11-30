import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

/// ---------------------------------------------------------------------------
/// Vector document model (v0.1.0 foundation).
///
/// A document is a list of layers; each layer holds objects. Objects are
/// plain data so they can be saved as JSON, exported to SVG/PDF and drawn
/// with a Canvas. Coordinates are in document points (1pt = 1 logical px
/// at 100% zoom). The artboard is a rectangle the user can resize by hand.
/// ---------------------------------------------------------------------------

String _id() =>
    '${DateTime.now().microsecondsSinceEpoch}${math.Random().nextInt(99999)}';

/// Fill of an object: solid colour, or a linear/radial gradient.
class VecFill {
  final int color; // ARGB
  final int? color2;
  final bool gradient;
  final bool radial;
  final double angleDeg;

  const VecFill({
    this.color = 0xFF1C1E22,
    this.color2,
    this.gradient = false,
    this.radial = false,
    this.angleDeg = 0,
  });

  VecFill copyWith({
    int? color,
    int? color2,
    bool? gradient,
    bool? radial,
    double? angleDeg,
  }) =>
      VecFill(
        color: color ?? this.color,
        color2: color2 ?? this.color2,
        gradient: gradient ?? this.gradient,
        radial: radial ?? this.radial,
        angleDeg: angleDeg ?? this.angleDeg,
      );

  Map<String, dynamic> toJson() => {
        'color': color,
        'color2': color2,
        'gradient': gradient,
        'radial': radial,
        'angleDeg': angleDeg,
      };

  factory VecFill.fromJson(Map<String, dynamic> j) => VecFill(
        color: j['color'] as int? ?? 0xFF1C1E22,
        color2: j['color2'] as int?,
        gradient: j['gradient'] as bool? ?? false,
        radial: j['radial'] as bool? ?? false,
        angleDeg: (j['angleDeg'] as num?)?.toDouble() ?? 0,
      );

  ui.Color get uiColor => ui.Color(color);
}

/// Stroke of an object.
class VecStroke {
  final int color;
  final double width;
  final bool dashed;
  final bool dotted;

  const VecStroke({
    this.color = 0xFF000000,
    this.width = 0,
    this.dashed = false,
    this.dotted = false,
  });

  VecStroke copyWith({int? color, double? width, bool? dashed, bool? dotted}) =>
      VecStroke(
        color: color ?? this.color,
        width: width ?? this.width,
        dashed: dashed ?? this.dashed,
        dotted: dotted ?? this.dotted,
      );

  Map<String, dynamic> toJson() => {
        'color': color,
        'width': width,
        'dashed': dashed,
        'dotted': dotted,
      };

  factory VecStroke.fromJson(Map<String, dynamic> j) => VecStroke(
        color: j['color'] as int? ?? 0xFF000000,
        width: (j['width'] as num?)?.toDouble() ?? 0,
        dashed: j['dashed'] as bool? ?? false,
        dotted: j['dotted'] as bool? ?? false,
      );
}

enum VecKind { rect, ellipse, star, polygon, line, arrow, path, text, brush, image }

/// One vector object on the canvas.
class VecObject {
  final String id;
  String name;
  VecKind kind;

  /// Position (top-left of the unrotated bounding box) and size.
  double x, y, w, h;

  /// Transform.
  double rotationDeg;
  double shearDeg;
  bool flipH, flipV;
  double opacity; // 0..1
  int blendMode; // index into BlendModeNames (see brushes.dart)

  VecFill fill;
  VecStroke stroke;

  /// Shape parameters.
  int points; // star / polygon point count
  double innerRatio; // star inner radius ratio
  double cornerRadius; // rounded rect

  /// Path data for kind == path / brush (list of cubic segments).
  /// Each segment: [x1,y1, x2,y2, x3,y3] relative to (x,y), plus the
  /// starting point stored in pathStart.
  List<List<double>> segments;
  List<double> pathStart; // [x, y] relative to (x, y)

  /// Brush stroke meta (kind == brush): nib geometry used to build the path.
  String? brushName;
  double? brushAngleDeg;
  double? brushRoundness;
  double? brushDiameterPt;

  /// Text data (kind == text).
  String text;
  String fontFamily;
  double fontSize;
  double letterSpacing;
  double lineHeight;
  bool bold;
  bool italic;
  String textAlign; // start | center | end
  double kashidaLevel; // 0..1 manual madd amount (U+0640 insertions)
  List<String> openTypeFeatures; // e.g. ['liga','calt','ss01']
  bool textOnPath;
  double pathArcDeg;

  /// Image data (kind == image): base64 PNG/JPEG kept in the project file.
  String? imageBase64;

  VecObject({
    String? id,
    required this.name,
    required this.kind,
    this.x = 0,
    this.y = 0,
    this.w = 100,
    this.h = 100,
    this.rotationDeg = 0,
    this.shearDeg = 0,
    this.flipH = false,
    this.flipV = false,
    this.opacity = 1,
    this.blendMode = 0,
    this.fill = const VecFill(),
    this.stroke = const VecStroke(),
    this.points = 5,
    this.innerRatio = 0.5,
    this.cornerRadius = 0,
    List<List<double>>? segments,
    List<double>? pathStart,
    this.brushName,
    this.brushAngleDeg,
    this.brushRoundness,
    this.brushDiameterPt,
    this.text = '',
    this.fontFamily = 'Amiri',
    this.fontSize = 48,
    this.letterSpacing = 0,
    this.lineHeight = 1.2,
    this.bold = false,
    this.italic = false,
    this.textAlign = 'start',
    this.kashidaLevel = 0,
    List<String>? openTypeFeatures,
    this.textOnPath = false,
    this.pathArcDeg = 180,
    this.imageBase64,
  })  : id = id ?? _id(),
        segments = segments ?? const [],
        pathStart = pathStart ?? const [0, 0],
        openTypeFeatures = openTypeFeatures ?? const [];

  VecObject copyWith({
    String? name,
    double? x,
    double? y,
    double? w,
    double? h,
    double? rotationDeg,
    double? shearDeg,
    bool? flipH,
    bool? flipV,
    double? opacity,
    int? blendMode,
    VecFill? fill,
    VecStroke? stroke,
    String? text,
    String? fontFamily,
    double? fontSize,
    double? kashidaLevel,
    List<String>? openTypeFeatures,
  }) =>
      VecObject(
        id: id,
        name: name ?? this.name,
        kind: kind,
        x: x ?? this.x,
        y: y ?? this.y,
        w: w ?? this.w,
        h: h ?? this.h,
        rotationDeg: rotationDeg ?? this.rotationDeg,
        shearDeg: shearDeg ?? this.shearDeg,
        flipH: flipH ?? this.flipH,
        flipV: flipV ?? this.flipV,
        opacity: opacity ?? this.opacity,
        blendMode: blendMode ?? this.blendMode,
        fill: fill ?? this.fill,
        stroke: stroke ?? this.stroke,
        points: points,
        innerRatio: innerRatio,
        cornerRadius: cornerRadius,
        segments: segments,
        pathStart: pathStart,
        brushName: brushName,
        brushAngleDeg: brushAngleDeg,
        brushRoundness: brushRoundness,
        brushDiameterPt: brushDiameterPt,
        text: text ?? this.text,
        fontFamily: fontFamily ?? this.fontFamily,
        fontSize: fontSize ?? this.fontSize,
        letterSpacing: letterSpacing,
        lineHeight: lineHeight,
        bold: bold,
        italic: italic,
        textAlign: textAlign,
        kashidaLevel: kashidaLevel ?? this.kashidaLevel,
        openTypeFeatures: openTypeFeatures ?? this.openTypeFeatures,
        textOnPath: textOnPath,
        pathArcDeg: pathArcDeg,
        imageBase64: imageBase64,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'kind': kind.name,
        'x': x,
        'y': y,
        'w': w,
        'h': h,
        'rotationDeg': rotationDeg,
        'shearDeg': shearDeg,
        'flipH': flipH,
        'flipV': flipV,
        'opacity': opacity,
        'blendMode': blendMode,
        'fill': fill.toJson(),
        'stroke': stroke.toJson(),
        'points': points,
        'innerRatio': innerRatio,
        'cornerRadius': cornerRadius,
        'segments': segments,
        'pathStart': pathStart,
        'brushName': brushName,
        'brushAngleDeg': brushAngleDeg,
        'brushRoundness': brushRoundness,
        'brushDiameterPt': brushDiameterPt,
        'text': text,
        'fontFamily': fontFamily,
        'fontSize': fontSize,
        'letterSpacing': letterSpacing,
        'lineHeight': lineHeight,
        'bold': bold,
        'italic': italic,
        'textAlign': textAlign,
        'kashidaLevel': kashidaLevel,
        'openTypeFeatures': openTypeFeatures,
        'textOnPath': textOnPath,
        'pathArcDeg': pathArcDeg,
        'imageBase64': imageBase64,
      };

  factory VecObject.fromJson(Map<String, dynamic> j) => VecObject(
        id: j['id'] as String?,
        name: j['name'] as String? ?? 'Object',
        kind: VecKind.values.firstWhere(
          (k) => k.name == j['kind'],
          orElse: () => VecKind.rect,
        ),
        x: (j['x'] as num?)?.toDouble() ?? 0,
        y: (j['y'] as num?)?.toDouble() ?? 0,
        w: (j['w'] as num?)?.toDouble() ?? 100,
        h: (j['h'] as num?)?.toDouble() ?? 100,
        rotationDeg: (j['rotationDeg'] as num?)?.toDouble() ?? 0,
        shearDeg: (j['shearDeg'] as num?)?.toDouble() ?? 0,
        flipH: j['flipH'] as bool? ?? false,
        flipV: j['flipV'] as bool? ?? false,
        opacity: (j['opacity'] as num?)?.toDouble() ?? 1,
        blendMode: j['blendMode'] as int? ?? 0,
        fill: j['fill'] != null
            ? VecFill.fromJson(j['fill'] as Map<String, dynamic>)
            : const VecFill(),
        stroke: j['stroke'] != null
            ? VecStroke.fromJson(j['stroke'] as Map<String, dynamic>)
            : const VecStroke(),
        points: j['points'] as int? ?? 5,
        innerRatio: (j['innerRatio'] as num?)?.toDouble() ?? 0.5,
        cornerRadius: (j['cornerRadius'] as num?)?.toDouble() ?? 0,
        segments: (j['segments'] as List?)
                ?.map((s) => (s as List).map((v) => (v as num).toDouble()).toList())
                .toList() ??
            const [],
        pathStart: (j['pathStart'] as List?)
                ?.map((v) => (v as num).toDouble())
                .toList() ??
            const [0, 0],
        brushName: j['brushName'] as String?,
        brushAngleDeg: (j['brushAngleDeg'] as num?)?.toDouble(),
        brushRoundness: (j['brushRoundness'] as num?)?.toDouble(),
        brushDiameterPt: (j['brushDiameterPt'] as num?)?.toDouble(),
        text: j['text'] as String? ?? '',
        fontFamily: j['fontFamily'] as String? ?? 'Amiri',
        fontSize: (j['fontSize'] as num?)?.toDouble() ?? 48,
        letterSpacing: (j['letterSpacing'] as num?)?.toDouble() ?? 0,
        lineHeight: (j['lineHeight'] as num?)?.toDouble() ?? 1.2,
        bold: j['bold'] as bool? ?? false,
        italic: j['italic'] as bool? ?? false,
        textAlign: j['textAlign'] as String? ?? 'start',
        kashidaLevel: (j['kashidaLevel'] as num?)?.toDouble() ?? 0,
        openTypeFeatures: (j['openTypeFeatures'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        textOnPath: j['textOnPath'] as bool? ?? false,
        pathArcDeg: (j['pathArcDeg'] as num?)?.toDouble() ?? 180,
        imageBase64: j['imageBase64'] as String?,
      );
}

/// One layer.
class VecLayer {
  final String id;
  String name;
  bool visible;
  bool locked;
  double opacity;
  List<VecObject> objects;

  VecLayer({
    String? id,
    required this.name,
    this.visible = true,
    this.locked = false,
    this.opacity = 1,
    List<VecObject>? objects,
  })  : id = id ?? _id(),
        objects = objects ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'visible': visible,
        'locked': locked,
        'opacity': opacity,
        'objects': objects.map((o) => o.toJson()).toList(),
      };

  factory VecLayer.fromJson(Map<String, dynamic> j) => VecLayer(
        id: j['id'] as String?,
        name: j['name'] as String? ?? 'Layer',
        visible: j['visible'] as bool? ?? true,
        locked: j['locked'] as bool? ?? false,
        opacity: (j['opacity'] as num?)?.toDouble() ?? 1,
        objects: (j['objects'] as List?)
                ?.map((o) => VecObject.fromJson(o as Map<String, dynamic>))
                .toList() ??
            [],
      );
}

/// The whole document.
class VecDocument {
  String name;
  double artboardW;
  double artboardH;
  int artboardColor;
  List<VecLayer> layers;

  VecDocument({
    this.name = 'Untitled',
    this.artboardW = 800,
    this.artboardH = 600,
    this.artboardColor = 0xFFFFFFFF,
    List<VecLayer>? layers,
  }) : layers = layers ??
            [
              VecLayer(name: 'Layer 1'),
            ];

  List<VecObject> get allObjects =>
      layers.expand((l) => l.objects).toList();

  Map<String, dynamic> toJson() => {
        'format': 'vector-app-project',
        'version': 1,
        'name': name,
        'artboardW': artboardW,
        'artboardH': artboardH,
        'artboardColor': artboardColor,
        'layers': layers.map((l) => l.toJson()).toList(),
      };

  factory VecDocument.fromJson(Map<String, dynamic> j) => VecDocument(
        name: j['name'] as String? ?? 'Untitled',
        artboardW: (j['artboardW'] as num?)?.toDouble() ?? 800,
        artboardH: (j['artboardH'] as num?)?.toDouble() ?? 600,
        artboardColor: j['artboardColor'] as int? ?? 0xFFFFFFFF,
        layers: (j['layers'] as List?)
                ?.map((l) => VecLayer.fromJson(l as Map<String, dynamic>))
                .toList() ??
            [VecLayer(name: 'Layer 1')],
      );

  String toJsonString() => jsonEncode(toJson());

  factory VecDocument.fromJsonString(String s) =>
      VecDocument.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
