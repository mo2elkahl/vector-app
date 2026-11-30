import 'dart:convert';
import 'dart:io' as io;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';

import '../engine/nib.dart';
import '../models/document.dart';
import '../services/image_trace.dart';
import '../services/pdf_io.dart';
import '../services/project_io.dart';
import '../services/svg_io.dart';
import '../services/text_outlines.dart';
import 'canvas_view.dart';
import 'editor_state.dart';
import 'panels.dart';

/// Main editor screen.
///
/// Header (like the web prototype): File / Edit / View tabs + Undo /
/// Redo / Save / Import — nothing else. Tools on the side rail. Panels
/// (layers, align, transform, appearance, brushes, text, trace, export)
/// open as bottom sheets.
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late EditorState st;
  final FontRegistry _fonts = FontRegistry();
  final GlobalKey _canvasKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    st = EditorState(VecDocument(name: 'Untitled'));
    _fonts.loadAllIntoEngine();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final size = MediaQuery.of(context).size;
      st.zoomToFit(Size(size.width, size.height - 200));
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        appBar: _buildHeader(),
        body: AnimatedBuilder(
          animation: st,
          builder: (context, _) => Row(
            children: [
              _buildToolRail(),
              Expanded(
                child: RepaintBoundary(
                  key: _canvasKey,
                  child: CanvasView(
                    state: st,
                    onTextTap: _onTextTap,
                    onEyedropper: _onEyedropper,
                  ),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _buildBottomBar(),
      ),
    );
  }

  // ---------------------------------------------------------------- header

  /// Header: File / Edit / View tabs + Undo / Redo / Save / Import —
  /// nothing else (as Mohamed asked). Horizontally scrollable so it can
  /// never overflow on a narrow phone.
  PreferredSizeWidget _buildHeader() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(56),
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 56,
          color: Theme.of(context).appBarTheme.backgroundColor ??
              Theme.of(context).colorScheme.surface,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const SizedBox(width: 8),
                AnimatedBuilder(
                  animation: st,
                  builder: (context, _) => Text(
                    st.doc.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.folder),
                  tooltip: 'File',
                  onSelected: _onFileMenu,
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'new', child: Text('New')),
                    PopupMenuItem(value: 'open', child: Text('Open project…')),
                    PopupMenuItem(value: 'save', child: Text('Save')),
                    PopupMenuItem(value: 'import', child: Text('Import…')),
                    PopupMenuItem(value: 'export', child: Text('Export…')),
                    PopupMenuItem(value: 'about', child: Text('About Vector')),
                  ],
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.edit),
                  tooltip: 'Edit',
                  onSelected: _onEditMenu,
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'undo', child: Text('Undo')),
                    PopupMenuItem(value: 'redo', child: Text('Redo')),
                    PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                    PopupMenuItem(value: 'selectAll', child: Text('Select all')),
                    PopupMenuItem(
                        value: 'outlines',
                        child: Text('Convert text to outlines')),
                    PopupMenuItem(value: 'union', child: Text('Pathfinder: Union')),
                    PopupMenuItem(
                        value: 'subtract', child: Text('Pathfinder: Subtract')),
                    PopupMenuItem(
                        value: 'intersect', child: Text('Pathfinder: Intersect')),
                    PopupMenuItem(
                        value: 'exclude', child: Text('Pathfinder: Exclude')),
                  ],
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.visibility),
                  tooltip: 'View',
                  onSelected: _onViewMenu,
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'fit', child: Text('Zoom to fit')),
                    PopupMenuItem(value: 'in', child: Text('Zoom in')),
                    PopupMenuItem(value: 'out', child: Text('Zoom out')),
                    PopupMenuItem(value: '100', child: Text('Zoom 100%')),
                  ],
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.undo),
                  tooltip: 'Undo',
                  onPressed: st.canUndo ? st.undo : null,
                ),
                IconButton(
                  icon: const Icon(Icons.redo),
                  tooltip: 'Redo',
                  onPressed: st.canRedo ? st.redo : null,
                ),
                IconButton(
                  icon: const Icon(Icons.save),
                  tooltip: 'Save',
                  onPressed: _saveProject,
                ),
                IconButton(
                  icon: const Icon(Icons.file_upload),
                  tooltip: 'Import',
                  onPressed: _importFile,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- rail

  Widget _buildToolRail() {
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) => Container(
        width: 56,
        color: Colors.grey.shade100,
        child: ListView(
          children: [
            _railBtn(Icons.near_me, 'Select', Tool.select),
            _railBtn(Icons.timeline, 'Pen', Tool.pen),
            _railBtn(Icons.brush, 'Brush', Tool.brush),
            _railBtn(Icons.text_fields, 'Text', Tool.text),
            _railBtn(Icons.crop_square, 'Rect', Tool.shapeRect),
            _railBtn(Icons.circle_outlined, 'Ellipse', Tool.shapeEllipse),
            _railBtn(Icons.star_border, 'Star', Tool.shapeStar),
            _railBtn(Icons.hexagon_outlined, 'Polygon', Tool.shapePolygon),
            _railBtn(Icons.horizontal_rule, 'Line', Tool.shapeLine),
            _railBtn(Icons.arrow_right_alt, 'Arrow', Tool.shapeArrow),
            _railBtn(Icons.colorize, 'Eyedropper', Tool.eyedropper),
            _railBtn(Icons.auto_fix_normal, 'Eraser', Tool.eraser),
          ],
        ),
      ),
    );
  }

  Widget _railBtn(IconData icon, String label, Tool tool) {
    final active = st.tool == tool;
    return IconButton(
      icon: Icon(icon, color: active ? Colors.blue : Colors.black87),
      tooltip: label,
      onPressed: () {
        st.tool = tool;
        st.touch();
      },
    );
  }

  // ---------------------------------------------------------------- bottom bar

  Widget _buildBottomBar() {
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) => BottomAppBar(
        height: 64,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _barBtn(Icons.layers, 'Layers', () => showPanel(context, 'Layers', LayersPanel(st))),
            _barBtn(Icons.align_horizontal_center, 'Align', () => showPanel(context, 'Align & Distribute', AlignPanel(st))),
            _barBtn(Icons.transform, 'Transform', () => showPanel(context, 'Transform', TransformPanel(st))),
            _barBtn(Icons.palette, 'Appearance', () => showPanel(context, 'Appearance', AppearancePanel(st))),
            _barBtn(Icons.brush, 'Brushes', () => showPanel(context, 'Brushes', BrushPanel(st))),
            _barBtn(Icons.text_fields, 'Text', () => showPanel(
                  context,
                  'Text & Fonts',
                  TextPanel(st, _fonts, () => setState(() {}), onConvertToOutlines: _convertToOutlines),
                )),
            _barBtn(Icons.auto_fix_high, 'Trace', () => showPanel(
                  context,
                  'Image Trace',
                  TracePanel(st, _traceImage, _pickImageBytes),
                )),
            _barBtn(Icons.share, 'Export', () => _showExportSheet(context)),
          ],
        ),
      ),
    );
  }

  Widget _barBtn(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 22),
          Text(label, style: const TextStyle(fontSize: 10)),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- menus

  void _onFileMenu(String v) {
    switch (v) {
      case 'new':
        _newDocument();
        break;
      case 'open':
        _openProject();
        break;
      case 'save':
        _saveProject();
        break;
      case 'import':
        _importFile();
        break;
      case 'export':
        _showExportSheet(context);
        break;
      case 'about':
        showDialog<void>(
          context: context,
          builder: (context) => const AlertDialog(
            title: Text('Vector — فيكتور 0.1.0'),
            content: Text(
              'Illustrator-like vector drawing for Android.\n\n'
              'Shapes, Pen Tool, Arabic calligraphy brushes, fonts with '
              'OpenType + madd, Image Trace, SVG/PDF import & export.\n\n'
              'Fonts bundled here are SIL OFL (Google Fonts).',
            ),
          ),
        );
        break;
    }
  }

  void _onEditMenu(String v) {
    switch (v) {
      case 'undo':
        st.undo();
        break;
      case 'redo':
        st.redo();
        break;
      case 'duplicate':
        st.duplicateSelected();
        break;
      case 'delete':
        st.deleteSelected();
        break;
      case 'selectAll':
        st.selectAll();
        break;
      case 'outlines':
        final o = st.singleSelection;
        if (o != null && o.kind == VecKind.text) _convertToOutlines(o);
        break;
      case 'union':
        _pathfinder(ui.PathOperation.union, 'Union');
        break;
      case 'subtract':
        _pathfinder(ui.PathOperation.difference, 'Subtract');
        break;
      case 'intersect':
        _pathfinder(ui.PathOperation.intersect, 'Intersect');
        break;
      case 'exclude':
        _pathfinder(ui.PathOperation.xor, 'Exclude');
        break;
    }
  }

  void _onViewMenu(String v) {
    final size = MediaQuery.of(context).size;
    switch (v) {
      case 'fit':
        st.zoomToFit(Size(size.width, size.height - 200));
        break;
      case 'in':
        st.scale = (st.scale * 1.25).clamp(0.05, 30);
        st.touch();
        break;
      case 'out':
        st.scale = (st.scale / 1.25).clamp(0.05, 30);
        st.touch();
        break;
      case '100':
        st.scale = 1;
        st.touch();
        break;
    }
  }

  void _pathfinder(ui.PathOperation op, String name) {
    final ok = st.pathfinder(op, name);
    if (!ok) {
      _snack('Pathfinder needs exactly 2 selected shapes/paths.');
    }
  }

  // ---------------------------------------------------------------- text

  Future<void> _onTextTap(ui.Offset docPoint) async {
    final ctrl = TextEditingController(text: 'خطّاط');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New text'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textDirection: ui.TextDirection.rtl,
          style: TextStyle(fontFamily: st.textFontFamily, fontSize: 28),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || ctrl.text.isEmpty) return;
    final obj = VecObject(
      name: 'Text',
      kind: VecKind.text,
      x: docPoint.dx,
      y: docPoint.dy,
      w: 400,
      h: st.textFontSize * 1.4,
      text: ctrl.text,
      fontFamily: st.textFontFamily,
      fontSize: st.textFontSize,
      kashidaLevel: st.kashidaLevel,
      openTypeFeatures: List.of(st.openTypeFeatures),
    );
    st.addObject(obj);
    st.tool = Tool.select;
  }

  void _onEyedropper(VecObject obj) {
    final o = st.singleSelection;
    if (o != null) {
      o.fill = o.fill.copyWith(color: obj.fill.color);
      st.touch();
      _snack('Picked fill colour from ${obj.name}.');
    } else {
      _snack('Select an object first, then tap another to pick its colour.');
    }
  }

  /// True convert-to-outlines: shape the Arabic text, parse the font's
  /// glyph outlines, and replace the text object with a vector path.
  Future<void> _convertToOutlines(VecObject o) async {
    final bytes = await loadFontBytes(o.fontFamily);
    if (bytes == null) {
      _snack('This font has no TTF file available for outlines (imported fonts are outlined in the next version).');
      return;
    }
    final font = TtfFont.load(bytes);
    if (font == null) {
      _snack('Could not parse this font file.');
      return;
    }
    final shaped = ArabicShaper.shape(o.text);
    final isArabic = RegExp(r'[\u0600-\u06FF]').hasMatch(o.text);
    ui.Path path;
    if (isArabic) {
      // RTL: lay glyphs right-to-left.
      final advances =
          shaped.map((cp) => font.advanceWidth(cp, o.fontSize)).toList();
      final total = advances.fold(0.0, (a, b) => a + b);
      path = ui.Path();
      var x = total;
      for (var i = 0; i < shaped.length; i++) {
        x -= advances[i];
        final g = font.glyphPath(shaped[i], o.fontSize);
        path.addPath(g, ui.Offset(x, 0));
      }
    } else {
      path = outlineText(font, shaped, o.fontSize);
    }
    final bounds = path.getBounds();
    if (bounds.width <= 0 || bounds.height <= 0) {
      _snack('No outlines produced for this text.');
      return;
    }
    final segs = NibEngine.pathToSegments(path);
    final outlined = VecObject(
      name: '${o.name} outlines',
      kind: VecKind.path,
      x: o.x + bounds.left,
      y: o.y + bounds.top,
      w: bounds.width,
      h: bounds.height,
      fill: o.fill,
      stroke: o.stroke,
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
    st.pushHistory();
    final layer = st.activeLayer;
    layer.objects.remove(o);
    layer.objects.add(outlined);
    st.selectedIds
      ..clear()
      ..add(outlined.id);
    st.touch();
    _snack('Text converted to vector outlines.');
  }

  // ---------------------------------------------------------------- files

  Future<void> _newDocument() async {
    final name = await _askText('New document', 'Untitled');
    if (name == null) return;
    setState(() {
      st = EditorState(VecDocument(name: name.isEmpty ? 'Untitled' : name));
    });
    _snack('New document created.');
  }

  Future<void> _saveProject() async {
    var name = st.doc.name;
    if (name == 'Untitled') {
      final n = await _askText('Save project as', 'Untitled');
      if (n == null || n.isEmpty) return;
      name = n;
      st.doc.name = name;
    }
    await ProjectIo.save(st.doc);
    _snack('Saved “$name”.');
    setState(() {});
  }

  Future<void> _openProject() async {
    final names = await ProjectIo.listProjects();
    if (names.isEmpty) {
      _snack('No saved projects yet.');
      return;
    }
    if (!mounted) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Open project'),
        children: names
            .map((n) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, n),
                  child: Text(n),
                ))
            .toList(),
      ),
    );
    if (picked == null) return;
    final doc = await ProjectIo.load(picked);
    if (doc == null) {
      _snack('Could not open “$picked”.');
      return;
    }
    setState(() {
      st = EditorState(doc);
    });
    _snack('Opened “$picked”.');
  }

  Future<void> _importFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['svg', 'pdf', 'ai', 'json', 'ttf', 'otf', 'png', 'jpg', 'jpeg'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) {
      _snack('Could not read the file.');
      return;
    }
    final ext = (file.extension ?? '').toLowerCase();
    try {
      switch (ext) {
        case 'svg':
          final doc = SvgIo.importSvg(
            String.fromCharCodes(bytes),
            name: file.name,
          );
          setState(() => st = EditorState(doc));
          _snack('SVG imported: ${doc.allObjects.length} object(s).');
          break;
        case 'pdf':
        case 'ai':
          final doc = PdfIo.importPdf(
            bytes,
            name: file.name,
          );
          setState(() => st = EditorState(doc));
          _snack('PDF${ext == 'ai' ? ' (.ai PDF-compatible)' : ''} imported: ${doc.allObjects.length} path(s).');
          break;
        case 'json':
          final doc = VecDocument.fromJsonString(String.fromCharCodes(bytes));
          setState(() => st = EditorState(doc));
          _snack('Project imported.');
          break;
        case 'ttf':
        case 'otf':
          final font = await _fonts.importFont(file.name, bytes);
          setState(() {});
          _snack('Font imported as “${font.displayName}”. Rename it in the Text panel.');
          break;
        case 'png':
        case 'jpg':
        case 'jpeg':
          await _addImageObject(bytes, file.name);
          break;
        default:
          _snack('Unsupported file type: .$ext');
      }
    } catch (e) {
      _snack('Import failed: $e');
    }
  }

  Future<void> _addImageObject(Uint8List bytes, String name) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final img = frame.image;
    final obj = VecObject(
      name: name,
      kind: VecKind.image,
      x: 50,
      y: 50,
      w: img.width.toDouble().clamp(10, 800),
      h: img.height.toDouble().clamp(10, 800),
      imageBase64: base64Encode(bytes),
    );
    // Cache the decoded image for the canvas painter.
    VectorImageCache.put(obj.id, img);
    st.addObject(obj);
    _snack('Image added to the canvas.');
  }

  Future<List<int>?> _pickImageBytes() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    return result?.files.first.bytes;
  }

  Future<List<VecObject>> _traceImage(
    List<int> bytes, {
    double threshold = 0.5,
    int colorCount = 1,
    double fidelity = 0.8,
  }) {
    return ImageTracer.trace(
      Uint8List.fromList(bytes),
      threshold: threshold,
      colorCount: colorCount,
      pathFidelity: fidelity,
    );
  }

  // ---------------------------------------------------------------- export

  Future<void> _showExportSheet(BuildContext context) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Export'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'svg'),
            child: const Text('SVG'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'pdf'),
            child: const Text('PDF'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'png'),
            child: const Text('PNG (artboard)'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'json'),
            child: const Text('Project JSON'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final safe = st.doc.name.replaceAll(RegExp(r'[^\w\- ]'), '_');
      switch (choice) {
        case 'svg':
          final svg = SvgIo.exportDocument(st.doc);
          final f = io.File('${dir.path}/$safe.svg');
          await f.writeAsString(svg);
          _snack('SVG saved: ${f.path}');
          break;
        case 'pdf':
          final pdfBytes = await PdfIo.exportDocument(st.doc);
          final f = io.File('${dir.path}/$safe.pdf');
          await f.writeAsBytes(pdfBytes);
          _snack('PDF saved: ${f.path}');
          break;
        case 'png':
          final png = await _capturePng();
          if (png == null) {
            _snack('PNG capture failed.');
            break;
          }
          final f = io.File('${dir.path}/$safe.png');
          await f.writeAsBytes(png);
          _snack('PNG saved: ${f.path}');
          break;
        case 'json':
          final f = io.File('${dir.path}/$safe.vector.json');
          await f.writeAsString(st.doc.toJsonString());
          _snack('Project JSON saved: ${f.path}');
          break;
      }
    } catch (e) {
      _snack('Export failed: $e');
    }
  }

  Future<Uint8List?> _capturePng() async {
    try {
      final boundary = _canvasKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 2);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------- misc

  Future<String?> _askText(String title, String initial) {
    final ctrl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: const Text('OK')),
        ],
      ),
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}
