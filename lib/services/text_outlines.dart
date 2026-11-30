library;

import 'dart:typed_data';
import 'dart:ui' as ui;

/// Text-to-outlines for Arabic (and Latin) text.
///
/// Two parts:
/// 1. [ArabicShaper] — a joining-based shaper: each Arabic letter is
///    replaced by its isolated / initial / medial / final presentation
///    form (Unicode Arabic Presentation Forms-B), with lam-alef ligatures.
///    This is the classic approach used when no HarfBuzz is available.
///    Limits: no contextual ligatures beyond lam-alef, no mark positioning
///    (diacritics are drawn at the base glyph's advance — close, not
///    perfect); fonts that lack presentation forms fall back to isolated.
/// 2. [TtfFont] — a minimal TrueType glyf parser: cmap (format 4 & 12),
///    loca/glyf (simple + composite), hmtx. Produces real vector [ui.Path]
///    outlines per glyph, scaled to the requested size.
///
/// Together they give true "convert text to outlines" for the bundled
/// OFL Arabic fonts.

/// Presentation forms: base codepoint -> [isolated, final, initial, medial].
/// A dash (-) means the form does not exist (letter never takes it).
const Map<int, List<int>> _forms = {
  0x0621: [0xFE80, -1, -1, -1], // hamza
  0x0622: [0xFE81, 0xFE82, -1, -1], // alef madda
  0x0623: [0xFE83, 0xFE84, -1, -1], // alef hamza above
  0x0624: [0xFE85, 0xFE86, -1, -1], // waw hamza
  0x0625: [0xFE87, 0xFE88, -1, -1], // alef hamza below
  0x0626: [0xFE89, 0xFE8A, 0xFE8B, 0xFE8C], // yeh hamza
  0x0627: [0xFE8D, 0xFE8E, -1, -1], // alef
  0x0628: [0xFE8F, 0xFE90, 0xFE91, 0xFE92], // beh
  0x0629: [0xFE93, 0xFE94, -1, -1], // teh marbuta
  0x062A: [0xFE95, 0xFE96, 0xFE97, 0xFE98], // teh
  0x062B: [0xFE99, 0xFE9A, 0xFE9B, 0xFE9C], // theh
  0x062C: [0xFE9D, 0xFE9E, 0xFE9F, 0xFEA0], // jeem
  0x062D: [0xFEA1, 0xFEA2, 0xFEA3, 0xFEA4], // hah
  0x062E: [0xFEA5, 0xFEA6, 0xFEA7, 0xFEA8], // khah
  0x062F: [0xFEA9, 0xFEAA, -1, -1], // dal
  0x0630: [0xFEAB, 0xFEAC, -1, -1], // thal
  0x0631: [0xFEAD, 0xFEAE, -1, -1], // reh
  0x0632: [0xFEAF, 0xFEB0, -1, -1], // zain
  0x0633: [0xFEB1, 0xFEB2, 0xFEB3, 0xFEB4], // seen
  0x0634: [0xFEB5, 0xFEB6, 0xFEB7, 0xFEB8], // sheen
  0x0635: [0xFEB9, 0xFEBA, 0xFEBB, 0xFEBC], // sad
  0x0636: [0xFEBD, 0xFEBE, 0xFEBF, 0xFEC0], // dad
  0x0637: [0xFEC1, 0xFEC2, 0xFEC3, 0xFEC4], // tah
  0x0638: [0xFEC5, 0xFEC6, 0xFEC7, 0xFEC8], // zah
  0x0639: [0xFEC9, 0xFECA, 0xFECB, 0xFECC], // ain
  0x063A: [0xFECD, 0xFECE, 0xFECF, 0xFED0], // ghain
  0x0641: [0xFED1, 0xFED2, 0xFED3, 0xFED4], // feh
  0x0642: [0xFED5, 0xFED6, 0xFED7, 0xFED8], // qaf
  0x0643: [0xFED9, 0xFEDA, 0xFEDB, 0xFEDC], // kaf
  0x0644: [0xFEDD, 0xFEDE, 0xFEDF, 0xFEE0], // lam
  0x0645: [0xFEE1, 0xFEE2, 0xFEE3, 0xFEE4], // meem
  0x0646: [0xFEE5, 0xFEE6, 0xFEE7, 0xFEE8], // noon
  0x0647: [0xFEE9, 0xFEEA, 0xFEEB, 0xFEEC], // heh
  0x0648: [0xFEED, 0xFEEE, -1, -1], // waw
  0x0649: [0xFEEF, 0xFEF0, -1, -1], // alef maksura
  0x064A: [0xFEF1, 0xFEF2, 0xFEF3, 0xFEF4], // yeh
  0x0671: [0xFB50, 0xFB51, -1, -1], // alef wasla
  0x067E: [0xFB56, 0xFB57, 0xFB58, 0xFB59], // peh
  0x0686: [0xFB7A, 0xFB7B, 0xFB7C, 0xFB7D], // tcheh
  0x06A9: [0xFB8E, 0xFB8F, 0xFB90, 0xFB91], // keheh
  0x06AF: [0xFB92, 0xFB93, 0xFB94, 0xFB95], // gaf
  0x06CC: [0xFBFC, 0xFBFD, 0xFBFE, 0xFBFF], // farsi yeh
};

/// Letters that join to the FOLLOWING letter (dual-joining).
bool _joinsForward(int cp) {
  final f = _forms[cp];
  return f != null && f[2] != -1;
}

/// Arabic diacritics / marks (they do not break joining).
bool _isMark(int cp) =>
    (cp >= 0x064B && cp <= 0x0652) || cp == 0x0670 || cp == 0x0640;

/// Lam-alef ligatures: (alef variant) -> [isolated, final].
const Map<int, List<int>> _lamAlef = {
  0x0627: [0xFEFB, 0xFEFC], // lam + alef
  0x0622: [0xFEF5, 0xFEF6], // lam + alef madda
  0x0623: [0xFEF7, 0xFEF8], // lam + alef hamza above
  0x0625: [0xFEF9, 0xFEFA], // lam + alef hamza below
};

class ArabicShaper {
  /// Shape [text] into presentation-form codepoints.
  /// Returns the shaped codepoints in logical order (RTL rendering is
  /// handled by the caller laying glyphs right-to-left).
  static List<int> shape(String text) {
    final runes = text.runes.toList();
    final out = <int>[];
    var i = 0;
    while (i < runes.length) {
      final cp = runes[i];
      // Lam-alef ligature.
      if (cp == 0x0644 && i + 1 < runes.length) {
        final next = runes[i + 1];
        final lig = _lamAlef[next];
        if (lig != null) {
          // Final form if the previous letter joins to lam.
          var prevJoins = false;
          for (var j = out.length - 1; j >= 0; j--) {
            final p = out[j];
            if (_isMark(p)) continue;
            prevJoins = _joinsForward(_baseOf(p));
            break;
          }
          out.add(prevJoins ? lig[1] : lig[0]);
          i += 2;
          continue;
        }
      }
      final forms = _forms[cp];
      if (forms == null) {
        out.add(cp);
        i++;
        continue;
      }
      // Does the previous (non-mark) letter join to this one?
      var prevJoins = false;
      for (var j = out.length - 1; j >= 0; j--) {
        final p = out[j];
        if (_isMark(p)) continue;
        prevJoins = _joinsForward(_baseOf(p));
        break;
      }
      // Does this letter join to the next (skipping marks)?
      var nextJoins = false;
      var nextCp = -1;
      for (var j = i + 1; j < runes.length; j++) {
        if (_isMark(runes[j])) continue;
        nextCp = runes[j];
        break;
      }
      nextJoins = _joinsForward(cp) &&
          nextCp != -1 &&
          _forms.containsKey(nextCp);
      var form = 0; // isolated
      if (prevJoins && nextJoins && forms[3] != -1) {
        form = 3; // medial
      } else if (prevJoins && forms[1] != -1) {
        form = 1; // final
      } else if (nextJoins && forms[2] != -1) {
        form = 2; // initial
      }
      out.add(forms[form]);
      i++;
    }
    return out;
  }

  /// Map a presentation-form codepoint back to its base letter.
  static int _baseOf(int cp) {
    for (final e in _forms.entries) {
      if (e.value.contains(cp)) return e.key;
    }
    return cp;
  }

  /// Insert kashida (U+0640) for manual madd. [level] 0..1 controls how
  /// many of the best insertion points get a kashida (one per point per
  /// 0.25 of level, capped). Best points: after letters that join forward
  /// and before a letter that joins backward, preferring seen/sad/qaf
  /// family positions — simplified: after every joinable letter.
  static String applyMadd(String text, double level) {
    if (level <= 0) return text;
    final runes = text.runes.toList();
    final inserts = <int, int>{}; // index -> count of kashidas
    var budget = (level * runes.length * 0.5).round();
    for (var i = 0; i < runes.length - 1 && budget > 0; i++) {
      final cp = runes[i];
      final next = runes[i + 1];
      if (_joinsForward(cp) && _forms.containsKey(next)) {
        inserts[i] = (inserts[i] ?? 0) + 1;
        budget--;
      }
    }
    final sb = StringBuffer();
    for (var i = 0; i < runes.length; i++) {
      sb.writeCharCode(runes[i]);
      final n = inserts[i] ?? 0;
      for (var k = 0; k < n; k++) {
        sb.writeCharCode(0x0640);
      }
    }
    return sb.toString();
  }
}

// ---------------------------------------------------------------------------
// Minimal TrueType parser (glyf outlines)
// ---------------------------------------------------------------------------

class _Reader {
  final ByteData data;
  int pos;
  _Reader(this.data, [this.pos = 0]);

  int u8() => data.getUint8(pos++);
  int u16() {
    final v = data.getUint16(pos);
    pos += 2;
    return v;
  }

  int i16() {
    final v = data.getInt16(pos);
    pos += 2;
    return v;
  }

  int u32() {
    final v = data.getUint32(pos);
    pos += 4;
    return v;
  }

  void skip(int n) => pos += n;
}

class _GlyphPoint {
  final double x, y;
  final bool onCurve;
  _GlyphPoint(this.x, this.y, this.onCurve);
}

class TtfFont {
  final ByteData _data;
  final Map<String, int> _tables = {};
  final int unitsPerEm;
  final int numGlyphs;
  final int indexToLocFormat;
  final Map<int, int> _cmap12 = {};

  TtfFont._(
    this._data,
    this.unitsPerEm,
    this.numGlyphs,
    this.indexToLocFormat,
  );

  static TtfFont? load(ByteData bytes) {
    try {
      final r = _Reader(bytes);
      r.u32(); // sfnt version
      final numTables = r.u16();
      r.skip(6);
      final tables = <String, int>{};
      for (var i = 0; i < numTables; i++) {
        final tag = String.fromCharCodes([
          r.u8(),
          r.u8(),
          r.u8(),
          r.u8(),
        ]);
        r.u32(); // checksum
        final offset = r.u32();
        r.u32(); // length
        tables[tag] = offset;
      }
      if (!tables.containsKey('head') ||
          !tables.containsKey('maxp') ||
          !tables.containsKey('loca') ||
          !tables.containsKey('glyf') ||
          !tables.containsKey('cmap') ||
          !tables.containsKey('hmtx')) {
        return null;
      }
      final head = _Reader(bytes, tables['head']!);
      head.skip(18);
      final upem = head.u16();
      final locFormat = head.i16();
      final maxp = _Reader(bytes, tables['maxp']!);
      maxp.skip(4);
      final nGlyphs = maxp.u16();
      final font = TtfFont._(bytes, upem, nGlyphs, locFormat);
      font._tables.addAll(tables);
      font._parseCmap();
      return font;
    } catch (_) {
      return null;
    }
  }

  void _parseCmap() {
    final off = _tables['cmap']!;
    final r = _Reader(_data, off);
    r.u16(); // version
    final n = r.u16();
    int? subtableOff;
    for (var i = 0; i < n; i++) {
      r.u16(); // platform
      r.u16(); // encoding
      final o = r.u32();
      // Prefer format 12 (full Unicode), else format 4.
      final fmt = _Reader(_data, off + o).u16();
      if (fmt == 12) {
        subtableOff = o;
        break;
      }
      subtableOff ??= o;
    }
    if (subtableOff == null) return;
    final s = _Reader(_data, off + subtableOff);
    final fmt = s.u16();
    if (fmt == 4) {
      s.skip(2); // length
      s.skip(2); // language
      final segCount = s.u16() ~/ 2;
      s.skip(6);
      final endCodes = List.generate(segCount, (_) => s.u16());
      s.skip(2);
      final startCodes = List.generate(segCount, (_) => s.u16());
      final idDeltas = List.generate(segCount, (_) => s.i16());
      final idRangeOffsetsPos = s.pos;
      final idRangeOffsets =
          List.generate(segCount, (_) => s.u16());
      for (var i = 0; i < segCount; i++) {
        final start = startCodes[i];
        final end = endCodes[i];
        if (start == 0xFFFF) break;
        final delta = idDeltas[i];
        final rangeOff = idRangeOffsets[i];
        for (var cp = start; cp <= end; cp++) {
          int glyph;
          if (rangeOff == 0) {
            glyph = (cp + delta) & 0xFFFF;
          } else {
            final pos = idRangeOffsetsPos +
                i * 2 +
                rangeOff +
                (cp - start) * 2;
            glyph = _Reader(_data, pos).u16();
            if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
          }
          _cmap12[cp] = glyph;
        }
      }
    } else if (fmt == 12) {
      s.skip(2);
      s.u32(); // length
      s.u32(); // language
      final nGroups = s.u32();
      for (var i = 0; i < nGroups; i++) {
        final start = s.u32();
        final end = s.u32();
        final glyph = s.u32();
        for (var cp = start; cp <= end; cp++) {
          _cmap12[cp] = glyph + (cp - start);
        }
      }
    }
  }

  int glyphIndex(int cp) => _cmap12[cp] ?? 0;

  int _glyphOffset(int glyph) {
    final locaOff = _tables['loca']!;
    if (indexToLocFormat == 1) {
      final r = _Reader(_data, locaOff + glyph * 4);
      final o0 = r.u32();
      final o1 = r.u32();
      if (o0 == o1) return -1;
      return _tables['glyf']! + o0;
    } else {
      final r = _Reader(_data, locaOff + glyph * 2);
      final o0 = r.u16() * 2;
      final o1 = r.u16() * 2;
      if (o0 == o1) return -1;
      return _tables['glyf']! + o0;
    }
  }

  double advanceWidth(int cp, double fontSize) {
    final glyph = glyphIndex(cp);
    final hmtxOff = _tables['hmtx']!;
    final r = _Reader(_data, hmtxOff + glyph * 4);
    final adv = r.u16();
    return adv / unitsPerEm * fontSize;
  }

  /// Outline of one glyph as a Path in font units scaled to [fontSize].
  /// Origin at the glyph origin; y is UP in font space, so the returned
  /// path is already flipped to Flutter's y-down (baseline at y = 0,
  /// glyphs extend to negative y).
  ui.Path glyphPath(int cp, double fontSize) {
    final scale = fontSize / unitsPerEm;
    final path = ui.Path();
    final glyph = glyphIndex(cp);
    if (glyph == 0) return path;
    _addGlyph(path, glyph, scale, 0, 0, 0);
    return path;
  }

  void _addGlyph(
    ui.Path path,
    int glyph,
    double scale,
    double dx,
    double dy,
    int depth,
  ) {
    if (depth > 4) return;
    final off = _glyphOffset(glyph);
    if (off < 0) return;
    final r = _Reader(_data, off);
    final nContours = r.i16();
    r.skip(8); // xMin yMin xMax yMax
    if (nContours >= 0) {
      final endPts =
          List.generate(nContours, (_) => r.u16());
      final instrLen = r.u16();
      r.skip(instrLen);
      final total = endPts.isEmpty ? 0 : endPts.last + 1;
      final flags = <int>[];
      while (flags.length < total) {
        final f = r.u8();
        flags.add(f);
        if (f & 0x08 != 0) {
          final rep = r.u8();
          for (var i = 0; i < rep; i++) {
            flags.add(f);
          }
        }
      }
      final xs = <int>[];
      var x = 0;
      for (var i = 0; i < total; i++) {
        final f = flags[i];
        if (f & 0x02 != 0) {
          final d = r.u8();
          x += (f & 0x10 != 0) ? d : -d;
        } else if (f & 0x10 == 0) {
          x += r.i16();
        }
        xs.add(x);
      }
      final ys = <int>[];
      var y = 0;
      for (var i = 0; i < total; i++) {
        final f = flags[i];
        if (f & 0x04 != 0) {
          final d = r.u8();
          y += (f & 0x20 != 0) ? d : -d;
        } else if (f & 0x20 == 0) {
          y += r.i16();
        }
        ys.add(y);
      }
      var start = 0;
      for (var c = 0; c < nContours; c++) {
        final end = endPts[c];
        final pts = <_GlyphPoint>[];
        for (var i = start; i <= end; i++) {
          pts.add(_GlyphPoint(
            (xs[i] * scale) + dx,
            -(ys[i] * scale) + dy,
            flags[i] & 0x01 != 0,
          ));
        }
        _addContour(path, pts);
        start = end + 1;
      }
    } else {
      // Composite glyph.
      while (true) {
        final flags = r.u16();
        final compGlyph = r.u16();
        double arg1, arg2;
        if (flags & 0x0001 != 0) {
          arg1 = r.i16().toDouble();
          arg2 = r.i16().toDouble();
        } else {
          arg1 = r.u8().toDouble();
          arg2 = r.u8().toDouble();
        }
        double a = 1, b = 0, c = 0, d = 1;
        if (flags & 0x0008 != 0) {
          a = r.i16() / 16384;
          d = a;
        } else if (flags & 0x0040 != 0) {
          a = r.i16() / 16384;
          d = r.i16() / 16384;
        } else if (flags & 0x0080 != 0) {
          a = r.i16() / 16384;
          b = r.i16() / 16384;
          c = r.i16() / 16384;
          d = r.i16() / 16384;
        }
        // Transform: scale the component by (a,b,c,d) around origin,
        // then translate by (arg1, arg2) in font units.
        // We approximate by baking the transform into a sub-path:
        // collect the component path, transform it, and add.
        final sub = ui.Path();
        _addGlyph(sub, compGlyph, scale, 0, 0, depth + 1);
        final m = _Matrix(a, b, c, d, arg1 * scale + dx, -arg2 * scale + dy);
        path.addPath(sub, ui.Offset.zero, matrix4: m.toFloat64List());
        if (flags & 0x0020 == 0) break;
      }
    }
  }

  void _addContour(ui.Path path, List<_GlyphPoint> pts) {
    if (pts.isEmpty) return;
    // Find a starting on-curve point.
    var startIdx = pts.indexWhere((p) => p.onCurve);
    if (startIdx == -1) {
      // All off-curve: implied on-curve midpoints.
      final mid = _GlyphPoint(
        (pts[0].x + pts[pts.length - 1].x) / 2,
        (pts[0].y + pts[pts.length - 1].y) / 2,
        true,
      );
      path.moveTo(mid.x, mid.y);
      _traceContour(path, pts, 0, mid);
      path.close();
      return;
    }
    final start = pts[startIdx];
    path.moveTo(start.x, start.y);
    _traceContour(path, pts, startIdx, start);
    path.close();
  }

  void _traceContour(
    ui.Path path,
    List<_GlyphPoint> pts,
    int startIdx,
    _GlyphPoint start,
  ) {
    final n = pts.length;
    var i = (startIdx + 1) % n;
    while (i != startIdx) {
      final p = pts[i];
      final next = pts[(i + 1) % n];
      if (p.onCurve) {
        path.lineTo(p.x, p.y);
      } else if (next.onCurve) {
        path.quadraticBezierTo(p.x, p.y, next.x, next.y);
        i = (i + 1) % n;
      } else {
        final mid = _GlyphPoint(
          (p.x + next.x) / 2,
          (p.y + next.y) / 2,
          true,
        );
        path.quadraticBezierTo(p.x, p.y, mid.x, mid.y);
      }
      i = (i + 1) % n;
      if (i == startIdx) break;
    }
    // Close back to start (path.close() handles it).
  }
}

class _Matrix {
  final double a, b, c, d, e, f;
  _Matrix(this.a, this.b, this.c, this.d, this.e, this.f);

  Float64List toFloat64List() {
    // Flutter Matrix4 is column-major: [a c 0 e; b d 0 f; 0 0 1 0; 0 0 0 1]
    // as storage [a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, e, f, 0, 1].
    return Float64List.fromList([
      a, b, 0, 0,
      c, d, 0, 0,
      0, 0, 1, 0,
      e, f, 0, 1,
    ]);
  }
}

/// Build the outline path for a whole (shaped) string.
/// [codepoints] are presentation-form codepoints from [ArabicShaper].
/// Text is laid out left-to-right in codepoint order; for RTL display the
/// caller should mirror or lay glyphs right-to-left. This function lays
/// glyphs in logical order from x = 0 advancing right — the canvas
/// transform flips for RTL text objects.
ui.Path outlineText(
  TtfFont font,
  List<int> codepoints,
  double fontSize,
) {
  final path = ui.Path();
  var x = 0.0;
  for (final cp in codepoints) {
    if (cp == 0x20) {
      x += font.advanceWidth(cp, fontSize);
      continue;
    }
    final g = font.glyphPath(cp, fontSize);
    path.addPath(g, ui.Offset(x, 0));
    x += font.advanceWidth(cp, fontSize);
  }
  return path;
}
