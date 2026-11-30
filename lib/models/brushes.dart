/// Brush models.
///
/// Sources (see workspace reports — data only, no copied assets):
/// - The 17 calligraphic brushes: exact values extracted from Mohamed's
///   Illustrator file `Arabic_Brushes_Calligraphy__1.ai`
///   (~/workspace/brush-extraction/report.md).
/// - The Infinite Painter editor model + 175 preset names/parameters:
///   ~/workspace/infinitepainter/report.md. Head PNGs / textures are
///   license-locked and are NOT bundled; heads here are drawn procedurally
///   (ellipse / flat / square / round).
library;

/// A calligraphic nib: an ellipse (diameter pt, roundness %, angle deg).
/// Illustrator angle is CCW from horizontal in y-up space.
class CalligraphyBrush {
  final String name;
  final double diameterPt;
  final double roundnessMin; // %
  final double roundnessMax; // %
  final double angleMin; // deg
  final double angleMax; // deg
  final bool roundnessRandom;
  final bool angleRandom;

  const CalligraphyBrush({
    required this.name,
    required this.diameterPt,
    required this.roundnessMin,
    required this.roundnessMax,
    required this.angleMin,
    required this.angleMax,
    this.roundnessRandom = false,
    this.angleRandom = false,
  });

  double get roundnessMid => (roundnessMin + roundnessMax) / 2;
  double get angleMid => (angleMin + angleMax) / 2;
}

/// The 17 real brushes from Mohamed's Illustrator brush library, panel order.
const List<CalligraphyBrush> illustratorBrushes = [
  CalligraphyBrush(name: '5 pt. Round', diameterPt: 5, roundnessMin: 100, roundnessMax: 100, angleMin: 0, angleMax: 0),
  CalligraphyBrush(name: '15 pt. Round', diameterPt: 15, roundnessMin: 100, roundnessMax: 100, angleMin: 0, angleMax: 0),
  CalligraphyBrush(name: '3 pt. Oval', diameterPt: 3, roundnessMin: 26, roundnessMax: 74, angleMin: 15, angleMax: 15, roundnessRandom: true),
  CalligraphyBrush(name: '5 pt. Oval', diameterPt: 5, roundnessMin: 10, roundnessMax: 90, angleMin: -65, angleMax: 35, roundnessRandom: true, angleRandom: true),
  CalligraphyBrush(name: '5 pt. Flat', diameterPt: 5, roundnessMin: 0, roundnessMax: 0, angleMin: 90, angleMax: 90),
  CalligraphyBrush(name: 'Diwani 2', diameterPt: 44, roundnessMin: 11, roundnessMax: 11, angleMin: 87, angleMax: 87),
  CalligraphyBrush(name: 'Diwani', diameterPt: 44, roundnessMin: 11, roundnessMax: 11, angleMin: 90, angleMax: 90),
  CalligraphyBrush(name: 'Nasikh', diameterPt: 44, roundnessMin: 12, roundnessMax: 12, angleMin: 78, angleMax: 78),
  CalligraphyBrush(name: 'Tarteesh', diameterPt: 5, roundnessMin: 100, roundnessMax: 100, angleMin: 0, angleMax: 0),
  CalligraphyBrush(name: 'Free 2', diameterPt: 44, roundnessMin: 12, roundnessMax: 12, angleMin: 58, angleMax: 58),
  CalligraphyBrush(name: 'Free', diameterPt: 44, roundnessMin: 12, roundnessMax: 12, angleMin: 44, angleMax: 44),
  CalligraphyBrush(name: 'Nasikh 2', diameterPt: 44, roundnessMin: 12, roundnessMax: 12, angleMin: 74, angleMax: 74),
  CalligraphyBrush(name: 'Sunbeli', diameterPt: 44, roundnessMin: 11, roundnessMax: 11, angleMin: 75, angleMax: 75),
  CalligraphyBrush(name: 'Farisi', diameterPt: 44, roundnessMin: 11, roundnessMax: 11, angleMin: 68, angleMax: 68),
  CalligraphyBrush(name: 'Thulth 2', diameterPt: 44, roundnessMin: 13, roundnessMax: 13, angleMin: 77, angleMax: 77),
  CalligraphyBrush(name: 'Thulth', diameterPt: 44, roundnessMin: 13, roundnessMax: 13, angleMin: 70, angleMax: 70),
  CalligraphyBrush(name: 'Ruqa', diameterPt: 44, roundnessMin: 13, roundnessMax: 13, angleMin: 71, angleMax: 71),
];

/// Head shapes (procedural — our own drawing, no copied PNGs).
enum HeadShape { oval, flatOval, square, round, splitNib }

/// Full brush settings, modelled on the Infinite Painter brush editor:
/// Stroke / Head / Texture / Paint / Special + Dynamics + Jitter.
class BrushSettings {
  // Stroke
  double size; // 15..100
  double sizeMaximum; // 0.036..1.5
  List<double> sizeProfile; // [x,y,...] pairs, x = progress 0..1
  List<double> flowProfile;
  double opacity; // 0..1
  double lazyStroke; // 0..0.61 smoothing
  int blendMode; // index into blendModes
  double blendIntensity; // 0..1

  // Head
  HeadShape headShape;
  double roundness; // 0..1 — nib minor/major axis ratio
  double angleDeg; // 0..180 in UI (radians in IP JSON)
  double spacing; // 0.01..0.2 of head diameter
  double softness; // 0..1
  double depth; // 0..1
  bool useTrajectory; // head follows stroke direction
  double headFlow; // 0..1

  // Texture
  double textureScale;
  double textureStretch;
  double textureAngleDeg;
  double textureSoftness;
  bool textureInvert;

  // Paint
  double mixIn; // 0..1
  double mixDilution;
  double mixWet;
  double smudge; // 0..1

  // Special -> Watercolor (vector approximation: edge falloff)
  bool watercolor;
  double bleedRate; // 0..1
  double bleedGlaze;
  double bleedMix;
  double bleedDryout;

  // Dynamics: pressure / tilt / velocity affect size & flow
  bool pressureSize;
  bool pressureFlow;
  bool tiltSize;
  bool velocitySize;

  // Jitter
  double jitterAngle;
  double jitterScatter;
  double jitterSize;

  BrushSettings({
    this.size = 44,
    this.sizeMaximum = 1.0,
    this.sizeProfile = const [0, 1, 0.5, 0, 1, 1],
    this.flowProfile = const [0, 0, 0.3, 0, 1, 1],
    this.opacity = 1,
    this.lazyStroke = 0.3,
    this.blendMode = 0,
    this.blendIntensity = 1,
    this.headShape = HeadShape.oval,
    this.roundness = 0.13,
    this.angleDeg = 70,
    this.spacing = 0.05,
    this.softness = 0,
    this.depth = 0,
    this.useTrajectory = false,
    this.headFlow = 1,
    this.textureScale = 1,
    this.textureStretch = 1,
    this.textureAngleDeg = 0,
    this.textureSoftness = 0,
    this.textureInvert = false,
    this.mixIn = 0,
    this.mixDilution = 0,
    this.mixWet = 0,
    this.smudge = 0,
    this.watercolor = false,
    this.bleedRate = 0,
    this.bleedGlaze = 0,
    this.bleedMix = 0,
    this.bleedDryout = 0,
    this.pressureSize = true,
    this.pressureFlow = true,
    this.tiltSize = false,
    this.velocitySize = false,
    this.jitterAngle = 0,
    this.jitterScatter = 0,
    this.jitterSize = 0,
  });

  /// Build settings from an Illustrator calligraphy brush.
  factory BrushSettings.fromCalligraphy(CalligraphyBrush b) => BrushSettings(
        size: b.diameterPt,
        sizeMaximum: 1.0,
        headShape: b.roundnessMid >= 99
            ? HeadShape.round
            : (b.roundnessMid <= 1 ? HeadShape.flatOval : HeadShape.oval),
        roundness: b.roundnessMid / 100,
        angleDeg: b.angleMid,
        lazyStroke: 0.3,
      );

  BrushSettings copy() => BrushSettings(
        size: size,
        sizeMaximum: sizeMaximum,
        sizeProfile: List.of(sizeProfile),
        flowProfile: List.of(flowProfile),
        opacity: opacity,
        lazyStroke: lazyStroke,
        blendMode: blendMode,
        blendIntensity: blendIntensity,
        headShape: headShape,
        roundness: roundness,
        angleDeg: angleDeg,
        spacing: spacing,
        softness: softness,
        depth: depth,
        useTrajectory: useTrajectory,
        headFlow: headFlow,
        textureScale: textureScale,
        textureStretch: textureStretch,
        textureAngleDeg: textureAngleDeg,
        textureSoftness: textureSoftness,
        textureInvert: textureInvert,
        mixIn: mixIn,
        mixDilution: mixDilution,
        mixWet: mixWet,
        smudge: smudge,
        watercolor: watercolor,
        bleedRate: bleedRate,
        bleedGlaze: bleedGlaze,
        bleedMix: bleedMix,
        bleedDryout: bleedDryout,
        pressureSize: pressureSize,
        pressureFlow: pressureFlow,
        tiltSize: tiltSize,
        velocitySize: velocitySize,
        jitterAngle: jitterAngle,
        jitterScatter: jitterScatter,
        jitterSize: jitterSize,
      );

  /// Evaluate a profile curve (list of x,y pairs) at progress t (0..1).
  static double evalProfile(List<double> profile, double t) {
    if (profile.length < 4) return 1;
    if (t <= profile[0]) return profile[1];
    for (var i = 0; i + 3 < profile.length; i += 2) {
      final x0 = profile[i], y0 = profile[i + 1];
      final x1 = profile[i + 2], y1 = profile[i + 3];
      if (t >= x0 && t <= x1) {
        if (x1 == x0) return y1;
        final f = (t - x0) / (x1 - x0);
        return y0 + (y1 - y0) * f;
      }
    }
    return profile[profile.length - 1];
  }
}

/// The 33 blend modes from Infinite Painter (standard Porter-Duff /
/// Photoshop modes). Mapped to Flutter BlendMode where one exists.
const List<String> blendModes = [
  'Normal', 'Normal Light', 'Multiply', 'Screen', 'Overlay', 'Soft Light',
  'Hard Light', 'Vivid Light', 'Linear Light', 'Pin Light', 'Hard Mix',
  'Color Dodge', 'Color Burn', 'Linear Dodge', 'Linear Burn', 'Darken',
  'Lighten', 'Darker Color', 'Lighter Color', 'Difference', 'Exclusion',
  'Subtract', 'Divide', 'Hue', 'Saturation', 'Color', 'Luminosity', 'Glow',
  'Erase', 'Mask', 'Outline', 'Passthrough', 'Negation',
];

/// Infinite Painter built-in brush presets (names + category + the
/// calligraphy-relevant parameters recovered in the analysis report).
/// Values are metadata only — no asset files are copied.
class IpBrushPreset {
  final String name;
  final String category;
  final double size;
  final double angleDeg;
  final double lazyStroke;
  final bool useTrajectory;
  final HeadShape headShape;

  const IpBrushPreset({
    required this.name,
    required this.category,
    required this.size,
    this.angleDeg = 0,
    this.lazyStroke = 0.3,
    this.useTrajectory = false,
    this.headShape = HeadShape.round,
  });
}

const List<IpBrushPreset> ipCalligraphyPresets = [
  IpBrushPreset(name: 'Oval Lettering', category: 'Calligraphy', size: 100, angleDeg: 84.5, lazyStroke: 0.607, headShape: HeadShape.oval),
  IpBrushPreset(name: 'Right Slant', category: 'Calligraphy', size: 17.86, angleDeg: 90, headShape: HeadShape.square),
  IpBrushPreset(name: 'Signature Pen', category: 'Calligraphy', size: 15.19, angleDeg: 90, headShape: HeadShape.square),
  IpBrushPreset(name: 'Raised Edge', category: 'Calligraphy', size: 18.41, angleDeg: 90, headShape: HeadShape.square),
  IpBrushPreset(name: 'Split Nib', category: 'Calligraphy', size: 14.99, angleDeg: -87.7, headShape: HeadShape.splitNib),
  IpBrushPreset(name: 'Shadow Script', category: 'Calligraphy', size: 55.13, angleDeg: -90.7, useTrajectory: true, headShape: HeadShape.oval),
  IpBrushPreset(name: 'Slanted Inker', category: 'Ink', size: 41.37, angleDeg: 125.9, headShape: HeadShape.flatOval),
  IpBrushPreset(name: 'Flow Arrow', category: 'Calligraphy', size: 38.45, angleDeg: 90.9, headShape: HeadShape.flatOval),
  IpBrushPreset(name: 'Chisel Tip Marker', category: 'Markers', size: 68, angleDeg: 0, useTrajectory: true, headShape: HeadShape.flatOval),
  IpBrushPreset(name: 'Broad Marker', category: 'Markers', size: 57.12, angleDeg: 0, useTrajectory: true, headShape: HeadShape.flatOval),
  IpBrushPreset(name: 'Fountain Pen', category: 'Pens', size: 33.61, headShape: HeadShape.round),
  IpBrushPreset(name: 'Brush Marker', category: 'Markers', size: 43, headShape: HeadShape.round),
];

/// All 175 Infinite Painter preset names (alphabetical) for the library UI.
const List<String> ipAllBrushNames = [
  '2B Pencil', '6B Pencil', 'Arrow Chain', 'Arrows', 'Backsplash',
  'Blood Splatter', 'Bokeh', 'Bricks', 'Broad Marker', 'Brush Marker',
  'Chalk', 'Chalk Shader', 'Chalk Signage', 'Charcoal Pencil',
  'Charcoal Stick', 'Checker Fill', 'Chemical Burn', 'Chisel Tip Marker',
  'Circle Drip', 'Circle Stains', 'Circles', 'Clay Roller', 'Cloth Shader',
  'Cloudy', 'Coarse Charcoal', 'Coarse Inker', 'Coarse Pencil',
  'Colorless Blender', 'Combustion', 'Concept Pencil', 'Cordaroy',
  'Cracked Chalk', 'Cross Shader', 'Curvy', 'Cut Out', 'Dash 45',
  'Debris Fill', 'Denimite', 'Doodle Dots', 'Dot 45', 'Dry Brush',
  'Dry Ink', 'Dry Ink Marker', 'Dry Inker', 'Dry Sponge', 'Fiber Shader',
  'Filbert', 'Fine Blender', 'Fine Tip Pen', 'Fineliner', 'Flame Ribbon',
  'Flat Oil', 'Flecks', 'Floral Pistil', 'Floral Stencil', 'Flow Arrow',
  'Fountain Pen', 'Gel Pen', 'Gesture Vine', 'Glazed Acrylic',
  'Glazed Compound', 'Glazed Marker', 'Gouache', 'Grid', 'Grunge Fill',
  'H Lines', 'HB Pencil', 'Halftone', 'Hard Airbrush', 'Hard Charcoal',
  'Hard Round', 'Hatching', 'Heavy Bleed', 'Heavy Wash', 'Highlighter',
  'Indian Ink', 'Ink Wash', 'Isometric Grid', 'Kitchen Sponge', 'Leaky Pen',
  'Light Hairs', 'Light Pen', 'Light Wash', 'Loaded Knife', 'Long Dashes',
  'LongFur', 'Manga Inker', 'Medium Airbrush', 'Monoline', 'Mostly Water',
  'Natural Sponge', 'Neon Pen', 'Newspaper Transfer', 'Oil Pastel',
  'Old Glazed', 'Old Gouache', 'Old Inker', 'Old Oil', 'Old Pencil',
  'Old Varnish', 'Outliner', 'Oval Lettering', 'Paint Roller',
  'Paint Stroke', 'Palette Knife', 'Pebbles', 'Pilot Pen', 'Pixel Pen',
  'Proko Pencil', 'Raised Edge', 'Ribbon 3D', 'Ribbons', 'Right Slant',
  'Roses', 'Round Marker', 'Round Pastel', 'Salt Blossom', 'Sand Blaster',
  'Savory', 'Scene Glow', 'Schoolhouse Chalk', 'Scratch Fill',
  'Scratch Shader', 'Screentone Fill', 'Scribble Scrabble', 'Shaded',
  'Shadow Script', 'ShortFur', 'Signature Pen', 'Sketch Marker', 'Sketchy',
  'Slanted Inker', 'Smoke', 'Soft Airbrush', 'Soft Charcoal', 'Soft Glow',
  'Soft Pen', 'Soft Taper', 'Solid Fill', 'Solid Pen', 'Sparkler',
  'Splatter', 'Split Nib', 'Spray Paint', 'Square Pastel', 'Squares',
  'Standard Grid', 'Stardust', 'Stars', 'Streaky Oil', 'Stucco Roller',
  'Tapered Inker', 'Technical Pencil', 'Thick Angular', 'Thick Filbert',
  'Thick Oil', 'Thick Rake', 'Thin Hairs', 'Tone Shader', 'Torn Ink',
  'Tube 3D', 'Twisty 3D', 'V Lines', 'Velocity Inker', 'Velocity Pen',
  'Velocity Splatter', 'Water Splatter', 'Waxy Pencil', 'Wet Gouache',
  'Wet Marker', 'Wet Paper', 'Wet Pastel', 'Wet Stucco Roller', 'Willow',
  'Wood',
];
