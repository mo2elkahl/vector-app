import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:path_provider/path_provider.dart';

import '../models/document.dart';

/// Project save / load (JSON) in the app's documents directory.
class ProjectIo {
  static Future<io.Directory> get _dir async {
    final d = await getApplicationDocumentsDirectory();
    final projects = io.Directory('${d.path}/projects');
    if (!await projects.exists()) {
      await projects.create(recursive: true);
    }
    return projects;
  }

  static Future<List<String>> listProjects() async {
    final dir = await _dir;
    final files = await dir
        .list()
        .where((e) => e.path.endsWith('.vector.json'))
        .toList();
    return files
        .map((f) => f.path.split('/').last.replaceAll('.vector.json', ''))
        .toList()
      ..sort();
  }

  static Future<void> save(VecDocument doc) async {
    final dir = await _dir;
    final safe = doc.name.replaceAll(RegExp(r'[^\w\- ]'), '_');
    final file = io.File('${dir.path}/$safe.vector.json');
    await file.writeAsString(doc.toJsonString());
  }

  static Future<VecDocument?> load(String name) async {
    final dir = await _dir;
    final file = io.File('${dir.path}/$name.vector.json');
    if (!await file.exists()) return null;
    final s = await file.readAsString();
    return VecDocument.fromJsonString(s);
  }

  static Future<void> delete(String name) async {
    final dir = await _dir;
    final file = io.File('${dir.path}/$name.vector.json');
    if (await file.exists()) await file.delete();
  }

  /// Rename a project file.
  static Future<void> rename(String oldName, String newName) async {
    final dir = await _dir;
    final oldFile = io.File('${dir.path}/$oldName.vector.json');
    final newFile = io.File('${dir.path}/$newName.vector.json');
    if (await oldFile.exists()) await oldFile.rename(newFile.path);
  }
}

/// Bundled OFL font families shipped with the app.
const List<String> bundledFontFamilies = [
  'Amiri',
  'Aref Ruqaa',
  'Cairo',
  'Tajawal',
  'Almarai',
  'Noto Naskh Arabic',
  'Scheherazade New',
  'Reem Kufi',
  'Rakkas',
  'Lalezar',
  'Markazi Text',
  'El Messiri',
  'Changa',
  'Mada',
  'Harmattan',
  'Lateef',
];

/// Asset path for a bundled family's regular TTF (used by the
/// text-to-outlines engine).
const Map<String, String> bundledFontAssets = {
  'Amiri': 'assets/fonts/Amiri-Regular.ttf',
  'Aref Ruqaa': 'assets/fonts/ArefRuqaa-Regular.ttf',
  'Cairo': 'assets/fonts/Cairo[slnt,wght].ttf',
  'Tajawal': 'assets/fonts/Tajawal-Regular.ttf',
  'Almarai': 'assets/fonts/Almarai-Regular.ttf',
  'Noto Naskh Arabic': 'assets/fonts/NotoNaskhArabic[wght].ttf',
  'Scheherazade New': 'assets/fonts/ScheherazadeNew-Regular.ttf',
  'Reem Kufi': 'assets/fonts/ReemKufi[wght].ttf',
  'Rakkas': 'assets/fonts/Rakkas-Regular.ttf',
  'Lalezar': 'assets/fonts/Lalezar-Regular.ttf',
  'Markazi Text': 'assets/fonts/MarkaziText[wght].ttf',
  'El Messiri': 'assets/fonts/ElMessiri[wght].ttf',
  'Changa': 'assets/fonts/Changa[wght].ttf',
  'Mada': 'assets/fonts/Mada[wght].ttf',
  'Harmattan': 'assets/fonts/Harmattan-Regular.ttf',
  'Lateef': 'assets/fonts/Lateef-Regular.ttf',
};

/// Imported-font registry with renaming — the PixelLab feature Mohamed
/// called "the most important thing" (دي اهم حاجه).
/// An imported font is stored by its original file name; the user may set
/// a display name that is shown everywhere instead of the file name.
/// Persisted as JSON in the app documents directory.
class ImportedFont {
  final String fileName; // original file name, e.g. "MyFont.ttf"
  String displayName; // user-chosen name
  String assetPath; // where the file is stored locally

  ImportedFont({
    required this.fileName,
    required this.displayName,
    required this.assetPath,
  });

  Map<String, dynamic> toJson() => {
        'fileName': fileName,
        'displayName': displayName,
        'assetPath': assetPath,
      };

  factory ImportedFont.fromJson(Map<String, dynamic> j) => ImportedFont(
        fileName: j['fileName'] as String,
        displayName: j['displayName'] as String,
        assetPath: j['assetPath'] as String,
      );
}

class FontRegistry {
  static const _fileName = 'imported_fonts.json';
  final List<ImportedFont> imported = [];

  Future<io.File> get _file async {
    final d = await getApplicationDocumentsDirectory();
    return io.File('${d.path}/$_fileName');
  }

  Future<void> load() async {
    try {
      final f = await _file;
      if (!await f.exists()) return;
      final list = jsonDecode(await f.readAsString()) as List;
      imported
        ..clear()
        ..addAll(list.map(
            (e) => ImportedFont.fromJson(e as Map<String, dynamic>)));
    } catch (_) {
      // Corrupt registry: start fresh.
    }
  }

  Future<void> _save() async {
    final f = await _file;
    await f.writeAsString(
        jsonEncode(imported.map((e) => e.toJson()).toList()));
  }

  /// Import a TTF/OTF from raw bytes (from WhatsApp / Telegram / Files
  /// via the system share sheet or file picker). Registers it under its
  /// display name and loads it into Flutter's font system.
  Future<ImportedFont> importFont(
    String fileName,
    Uint8List bytes, {
    String? displayName,
  }) async {
    final d = await getApplicationDocumentsDirectory();
    final fontsDir = io.Directory('${d.path}/fonts');
    if (!await fontsDir.exists()) {
      await fontsDir.create(recursive: true);
    }
    final safe = fileName.replaceAll(RegExp(r'[^\w.\-]'), '_');
    final path = '${fontsDir.path}/$safe';
    await io.File(path).writeAsBytes(bytes);
    final name = displayName ?? fileName.replaceAll(RegExp(r'\.(ttf|otf)$', caseSensitive: false), '');
    // Register with Flutter: FontLoader with the display name as family.
    final loader = FontLoader(name);
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    await loader.load();
    final font = ImportedFont(
      fileName: fileName,
      displayName: name,
      assetPath: path,
    );
    imported.removeWhere((f) => f.fileName == fileName);
    imported.add(font);
    await _save();
    return font;
  }

  Future<void> rename(ImportedFont font, String newName) async {
    font.displayName = newName;
    await _save();
  }

  Future<void> remove(ImportedFont font) async {
    imported.remove(font);
    await _save();
    final f = io.File(font.assetPath);
    if (await f.exists()) await f.delete();
  }

  /// Load all previously imported fonts into Flutter's font system
  /// (called at startup).
  Future<void> loadAllIntoEngine() async {
    await load();
    for (final f in imported) {
      try {
        final bytes = await io.File(f.assetPath).readAsBytes();
        final loader = FontLoader(f.displayName);
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
        await loader.load();
      } catch (_) {
        // Skip fonts that fail to load.
      }
    }
  }
}

/// All font families available in the UI: bundled + imported (by display
/// name). Imported fonts are also loadable as TTF bytes for outlines.
Future<ByteData?> loadFontBytes(String family) async {
  final asset = bundledFontAssets[family];
  if (asset != null) {
    try {
      return await rootBundle.load(asset);
    } catch (_) {
      return null;
    }
  }
  return null;
}
