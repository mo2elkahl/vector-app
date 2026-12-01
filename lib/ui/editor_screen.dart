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
import 'khattat_theme.dart';
import 'panels.dart';

/// «خطاط» — the main editor screen, rebuilt to mirror the polished
/// Arabic web prototype (layout, colors, labels).
///
/// Header (dark graphite): ملف / تحرير / عرض tabs + تراجع / إعادة /
/// حفظ / استيراد — nothing else. Tools on a floating side rail.
/// A context bar under the canvas, and a dark bottom bar that opens
/// the panels (طبقات، محاذاة، تحويل، مظهر، فرش، نص، تتبّع، تصدير)
/// as bottom sheets. All labels Arabic, RTL.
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
    st = EditorState(VecDocument(name: 'بدون عنوان'));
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
        backgroundColor: KColors.canvasBg,
        appBar: _buildHeader(),
        body: AnimatedBuilder(
          animation: st,
          builder: (context, _) => Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  key: _canvasKey,
                  child: CanvasView(
                    state: st,
                    onTextTap: _onTextTap,
                    onEyedropper: _onEyedropper,
                  ),
                ),
              ),
              Positioned(
                top: 12,
                right: 10,
                child: _buildRail(),
              ),
              Positioned(
                left: 10,
                bottom: 12,
                child: _buildZoomCtl(),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _buildBottomArea(),
      ),
    );
  }

  // ---------------------------------------------------------------- header

  /// Header: ملف / تحرير / عرض tabs + تراجع / إعادة / حفظ / استيراد —
  /// nothing else (as the prototype). Horizontally scrollable so it
  /// can never overflow on a narrow phone.
  PreferredSizeWidget _buildHeader() {
    return PreferredSize(
      preferredSize: const Size.fromHeight(56),
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 56,
          decoration: const BoxDecoration(
            color: KColors.header,
            border: Border(bottom: BorderSide(color: KColors.line)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                const SizedBox(width: 4),
                _headerTab('ملف', _openFileSheet),
                _headerTab('تحرير', _openEditSheet),
                _headerTab('عرض', _openViewSheet),
                const SizedBox(width: 6),
                AnimatedBuilder(
                  animation: st,
                  builder: (context, _) => ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: Text(
                      st.doc.name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: KColors.ink,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.undo),
                  color: KColors.ink,
                  tooltip: 'تراجع',
                  onPressed: st.canUndo ? st.undo : null,
                ),
                IconButton(
                  icon: const Icon(Icons.redo),
                  color: KColors.ink,
                  tooltip: 'إعادة',
                  onPressed: st.canRedo ? st.redo : null,
                ),
                IconButton(
                  icon: const Icon(Icons.save),
                  color: KColors.ink,
                  tooltip: 'حفظ المشروع',
                  onPressed: _saveProject,
                ),
                IconButton(
                  icon: const Icon(Icons.file_upload, color: KColors.gold),
                  tooltip: 'استيراد',
                  onPressed: _importFile,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _headerTab(String label, VoidCallback onTap) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: KColors.ink,
        padding: const EdgeInsets.symmetric(horizontal: 10),
      ),
      child: Text(label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
    );
  }

  // ---------------------------------------------------------------- rail

  /// Floating tool rail like the prototype: dark pill, icon + tiny
  /// Arabic label, gold active state.
  Widget _buildRail() {
    return Container(
      width: 56,
      decoration: BoxDecoration(
        color: KColors.railBg,
        border: Border.all(color: KColors.line),
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _railTool(Icons.near_me, 'تحديد', Tool.select),
          _railTool(Icons.timeline, 'بن تول', Tool.pen),
          _railTool(Icons.brush, 'فرشة', Tool.brush),
          _railSheet(Icons.crop_square, 'أشكال',
              () => _openPanel('إضافة شكل', ShapesPanel(st))),
          _railSheet(Icons.text_fields, 'نص', () => _openTextPanel()),
          _railSheet(Icons.align_horizontal_center, 'محاذاة',
              () => _openPanel('المحاذاة والتوزيع', AlignPanel(st))),
          const _RailSep(),
          _railSheet(Icons.draw, 'خط عربي',
              () => _openPanel('الفرش — محرر بنظام Infinite Painter', BrushPanel(st))),
          _railSheet(Icons.image, 'تتبّع صورة',
              () => _openPanel('تتبّع الصورة (Image Trace)', TracePanel(st, _traceImage, _pickImageBytes))),
          _railTool(Icons.auto_fix_normal, 'ممحاة', Tool.eraser),
          const _RailSep(),
          _railSheet(Icons.grid_view, 'أدوات PL', () => _openPlPanel()),
        ],
      ),
    );
  }

  Widget _railTool(IconData icon, String label, Tool tool) {
    final active = st.tool == tool;
    return _railItem(
      icon,
      label,
      active,
      () {
        st.tool = tool;
        st.touch();
      },
    );
  }

  Widget _railSheet(IconData icon, String label, VoidCallback open) {
    return _railItem(icon, label, false, open);
  }

  Widget _railItem(
      IconData icon, String label, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: active ? KColors.gold : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 46,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon,
                    size: 20,
                    color: active ? KColors.onGold : KColors.ink),
                const SizedBox(height: 1),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 8.5,
                    height: 1,
                    color: active ? KColors.onGold : KColors.inkSoft,
                    fontWeight:
                        active ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- zoom

  /// Floating zoom pill like the prototype's zoomctl.
  Widget _buildZoomCtl() {
    return Container(
      decoration: BoxDecoration(
        color: KColors.railBg,
        border: Border.all(color: KColors.line),
        borderRadius: BorderRadius.circular(99),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _zoomBtn(Icons.remove, 'تصغير', _zoomOut),
          GestureDetector(
            onTap: () {
              st.scale = 1;
              st.touch();
            },
            child: SizedBox(
              width: 52,
              child: Text(
                '${(st.scale * 100).round()}%',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: KColors.inkSoft),
              ),
            ),
          ),
          _zoomBtn(Icons.add, 'تكبير', _zoomIn),
          const SizedBox(width: 2),
          TextButton(
            onPressed: () {
              final size = MediaQuery.of(context).size;
              st.zoomToFit(Size(size.width, size.height - 200));
            },
            style: TextButton.styleFrom(
              foregroundColor: KColors.ink,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('ملاءمة', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _zoomBtn(IconData icon, String tip, VoidCallback onTap) {
    return SizedBox(
      width: 34,
      height: 34,
      child: IconButton(
        icon: Icon(icon, size: 18),
        color: KColors.ink,
        tooltip: tip,
        padding: EdgeInsets.zero,
        onPressed: onTap,
      ),
    );
  }

  void _zoomIn() {
    st.scale = (st.scale * 1.25).clamp(0.05, 30);
    st.touch();
  }

  void _zoomOut() {
    st.scale = (st.scale / 1.25).clamp(0.05, 30);
    st.touch();
  }

  // ---------------------------------------------------------------- bottom area

  /// Context bar (like the prototype's contextbar) + the dark panel bar.
  Widget _buildBottomArea() {
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) => Container(
        color: KColors.header,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildContextBar(),
              Container(height: 1, color: KColors.line),
              SizedBox(
                height: 64,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _barBtn(Icons.layers, 'طبقات',
                        () => _openPanel('الطبقات', LayersPanel(st))),
                    _barBtn(Icons.align_horizontal_center, 'محاذاة',
                        () => _openPanel('المحاذاة والتوزيع', AlignPanel(st))),
                    _barBtn(Icons.transform, 'تحويل',
                        () => _openPanel('التحويل (Transform)', TransformPanel(st))),
                    _barBtn(Icons.palette, 'مظهر',
                        () => _openPanel('المظهر — تعبئة وحدود وتدرج', AppearancePanel(st))),
                    _barBtn(Icons.brush, 'فرش',
                        () => _openPanel('الفرش — محرر بنظام Infinite Painter', BrushPanel(st))),
                    _barBtn(Icons.text_fields, 'نص', _openTextPanel),
                    _barBtn(Icons.auto_fix_high, 'تتبّع', () => _openPanel(
                        'تتبّع الصورة (Image Trace)',
                        TracePanel(st, _traceImage, _pickImageBytes))),
                    _barBtn(Icons.share, 'تصدير', () => _showExportSheet(context)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barBtn(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: KColors.ink),
            const SizedBox(height: 2),
            Text(label,
                style:
                    const TextStyle(fontSize: 10, color: KColors.inkSoft)),
          ],
        ),
      ),
    );
  }

  /// Context bar: quick actions for the selection, like the prototype.
  Widget _buildContextBar() {
    final o = st.singleSelection;
    final sel = st.selectedObjects;
    if (o != null) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            _ctxChip('تعبئة', o.fill.color,
                () => _openPanel('المظهر — تعبئة وحدود وتدرج', AppearancePanel(st))),
            const SizedBox(width: 6),
            _ctxChip('حدود', o.stroke.color,
                () => _openPanel('المظهر — تعبئة وحدود وتدرج', AppearancePanel(st))),
            const SizedBox(width: 8),
            _ctxIcon(Icons.vertical_align_top, 'إحضار للأمام', _bringFront),
            _ctxIcon(Icons.vertical_align_bottom, 'إرسال للخلف', _sendBack),
            _ctxIcon(Icons.copy, 'تكرار', () => st.duplicateSelected()),
            _ctxIcon(Icons.delete_outline, 'حذف', () => st.deleteSelected(),
                danger: true),
            const SizedBox(width: 8),
            _ctxWide('المظهر',
                () => _openPanel('المظهر — تعبئة وحدود وتدرج', AppearancePanel(st))),
            const SizedBox(width: 6),
            _ctxWide('التحويل',
                () => _openPanel('التحويل (Transform)', TransformPanel(st))),
            const SizedBox(width: 6),
            _ctxWide('باثفايندر',
                () => _openPanel('باثفايندر (Pathfinder)', PathfinderPanel(st, onRun: _pathfinder))),
          ],
        ),
      );
    }
    if (sel.length > 1) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Text('محدد: ${sel.length} عنصر',
                style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 8),
            _ctxWide('المحاذاة',
                () => _openPanel('المحاذاة والتوزيع', AlignPanel(st))),
            const SizedBox(width: 6),
            _ctxWide('إلغاء التحديد', () => st.clearSelection()),
          ],
        ),
      );
    }
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        'اضغط على أي عنصر في اللوحة لتحديده، أو أضف شكلاً أو نصاً من الشريط الجانبي',
        style: TextStyle(fontSize: 12, color: KColors.inkSoft),
      ),
    );
  }

  Widget _ctxChip(String label, int color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: KColors.card2,
          border: Border.all(color: KColors.line),
          borderRadius: BorderRadius.circular(99),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: Color(color),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: KColors.line),
              ),
            ),
            const SizedBox(width: 6),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _ctxIcon(IconData icon, String tip, VoidCallback onTap,
      {bool danger = false}) {
    return IconButton(
      icon: Icon(icon,
          size: 20, color: danger ? KColors.danger : KColors.ink),
      tooltip: tip,
      onPressed: onTap,
    );
  }

  Widget _ctxWide(String label, VoidCallback onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 34),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  void _bringFront() {
    final o = st.singleSelection;
    if (o == null) return;
    st.pushHistory();
    final layer = st.activeLayer;
    layer.objects.remove(o);
    layer.objects.add(o);
    st.touch();
  }

  void _sendBack() {
    final o = st.singleSelection;
    if (o == null) return;
    st.pushHistory();
    final layer = st.activeLayer;
    layer.objects.remove(o);
    layer.objects.insert(0, o);
    st.touch();
  }

  // ---------------------------------------------------------------- panels

  void _openPanel(String title, Widget panel) {
    showKhattatSheet(context, title, panel);
  }

  void _openTextPanel() {
    _openPanel(
      'النصوص والخطوط',
      TextPanel(st, _fonts, () => setState(() {}),
          onConvertToOutlines: _convertToOutlines),
    );
  }

  void _openPlPanel() {
    _openPanel(
      'أدوات PixelLab — الكل في مكان واحد',
      PlPanel(
        st: st,
        registry: _fonts,
        onFontsChanged: () => setState(() {}),
        onTrace: _traceImage,
        onPickImage: _pickImageBytes,
        onExport: () => _showExportSheet(context),
        onOpen: _openPanel,
        onConvertToOutlines: _convertToOutlines,
      ),
    );
  }

  /// Close the current sheet, then run the action (so dialogs opened
  /// by the action don't fight the closing sheet).
  void _closeSheetThen(VoidCallback action) {
    Navigator.of(context).pop();
    Future<void>.delayed(const Duration(milliseconds: 120), action);
  }

  // ---------------------------------------------------------------- File / Edit / View sheets

  void _openFileSheet() {
    showKhattatSheet(
      context,
      'ملف',
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KMenuRow(
              icon: Icons.note_add,
              label: 'مشروع جديد',
              onTap: () => _closeSheetThen(_newDocument)),
          KMenuRow(
              icon: Icons.folder_open,
              label: 'فتح مشروع…',
              onTap: () => _closeSheetThen(_openProject)),
          KMenuRow(
              icon: Icons.save,
              label: 'حفظ',
              onTap: () => _closeSheetThen(_saveProject)),
          KMenuRow(
              icon: Icons.file_upload,
              label: 'استيراد ملف…',
              hint: 'SVG وPDF و.ai المتوافق مع PDF وJSON والخطوط والصور',
              onTap: () => _closeSheetThen(_importFile)),
          KMenuRow(
              icon: Icons.share,
              label: 'تصدير…',
              hint: 'SVG وPDF وPNG وملف المشروع',
              onTap: () => _closeSheetThen(() => _showExportSheet(context))),
          KMenuRow(
              icon: Icons.info_outline,
              label: 'حول خطاط',
              onTap: () => _closeSheetThen(_showAbout)),
        ],
      ),
    );
  }

  void _openEditSheet() {
    showKhattatSheet(
      context,
      'تحرير',
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          KMenuRow(
              icon: Icons.undo,
              label: 'تراجع (Undo)',
              onTap: () => _closeSheetThen(st.undo)),
          KMenuRow(
              icon: Icons.redo,
              label: 'إعادة (Redo)',
              onTap: () => _closeSheetThen(st.redo)),
          KMenuRow(
              icon: Icons.copy,
              label: 'تكرار العنصر',
              onTap: () => _closeSheetThen(st.duplicateSelected)),
          KMenuRow(
              icon: Icons.delete_outline,
              label: 'حذف العنصر',
              danger: true,
              onTap: () => _closeSheetThen(st.deleteSelected)),
          KMenuRow(
              icon: Icons.select_all,
              label: 'تحديد الكل',
              onTap: () => _closeSheetThen(st.selectAll)),
          KMenuRow(
              icon: Icons.shape_line,
              label: 'تحويل النص المحدد لخطوط',
              onTap: () => _closeSheetThen(() {
                    final o = st.singleSelection;
                    if (o != null && o.kind == VecKind.text) {
                      _convertToOutlines(o);
                    }
                  })),
          const Divider(color: KColors.line),
          const Align(
            alignment: Alignment.centerRight,
            child: Text('باثفايندر',
                style: TextStyle(
                    fontSize: 13,
                    color: KColors.inkSoft,
                    fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pfChip('اتحاد', ui.PathOperation.union),
              _pfChip('طرح', ui.PathOperation.difference),
              _pfChip('تقاطع', ui.PathOperation.intersect),
              _pfChip('استثناء', ui.PathOperation.xor),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pfChip(String label, ui.PathOperation op) {
    return ElevatedButton(
      onPressed: () => _closeSheetThen(() => _pathfinder(op, label)),
      child: Text(label),
    );
  }

  void _openViewSheet() {
    final wCtrl = TextEditingController(
        text: st.doc.artboardW.toStringAsFixed(0));
    final hCtrl = TextEditingController(
        text: st.doc.artboardH.toStringAsFixed(0));
    showKhattatSheet(
      context,
      'عرض',
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('الزوم',
              style: TextStyle(fontSize: 13, color: KColors.inkSoft)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                  onPressed: () => _closeSheetThen(() {
                        final size = MediaQuery.of(context).size;
                        st.zoomToFit(Size(size.width, size.height - 200));
                      }),
                  child: const Text('ملاءمة')),
              OutlinedButton(
                  onPressed: () => _closeSheetThen(() {
                        st.scale = 1;
                        st.touch();
                      }),
                  child: const Text('100%')),
              OutlinedButton(
                  onPressed: () => _closeSheetThen(_zoomIn),
                  child: const Text('تكبير')),
              OutlinedButton(
                  onPressed: () => _closeSheetThen(_zoomOut),
                  child: const Text('تصغير')),
            ],
          ),
          const SizedBox(height: 14),
          const Text('مقاس لوحة الرسم',
              style: TextStyle(fontSize: 13, color: KColors.inkSoft)),
          const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                width: 82,
                child: TextField(
                  controller: wCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'العرض',
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 82,
                child: TextField(
                  controller: hCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الارتفاع',
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: () {
                  final w = double.tryParse(wCtrl.text);
                  final h = double.tryParse(hCtrl.text);
                  if (w != null && h != null && w > 0 && h > 0) {
                    st.pushHistory();
                    st.doc.artboardW = w.clamp(10, 8000);
                    st.doc.artboardH = h.clamp(10, 8000);
                    st.touch();
                    Navigator.of(context).pop();
                    _snack('تم تغيير مقاس لوحة الرسم.');
                  }
                },
                child: const Text('تطبيق المقاس'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'أو اضغط على مساحة فارغة في اللوحة لتحديدها، ثم اسحب المقابض البرتقالية لتغيير مقاسها بيدك.',
            style: TextStyle(fontSize: 12, color: KColors.inkSoft),
          ),
        ],
      ),
    );
  }

  void _showAbout() {
    showDialog<void>(
      context: context,
      builder: (context) => const AlertDialog(
        title: Text('خطاط 0.2.0'),
        content: Text(
          'تطبيق رسم فيكتور على طريقة إليستريتور، لأندرويد.\n\n'
          'أشكال، بن تول، فرش خط عربي، خطوط OpenType مع المدّ، '
          'تتبّع صورة، استيراد وتصدير SVG/PDF.\n\n'
          'الخطوط المضمّنة مرخّصة SIL OFL (Google Fonts).',
        ),
      ),
    );
  }

  void _pathfinder(ui.PathOperation op, String name) {
    final ok = st.pathfinder(op, name);
    if (!ok) {
      _snack('الباثفايندر يحتاج شكلين أو مسارين محددين بالضبط.');
    }
  }

  // ---------------------------------------------------------------- text

  Future<void> _onTextTap(ui.Offset docPoint) async {
    final ctrl = TextEditingController(text: 'خطّاط');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('نص جديد'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textDirection: ui.TextDirection.rtl,
          decoration: const InputDecoration(hintText: 'اكتب النص هنا'),
          style: TextStyle(fontFamily: st.textFontFamily, fontSize: 28),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('إضافة')),
        ],
      ),
    );
    if (ok != true || ctrl.text.isEmpty) return;
    final obj = VecObject(
      name: 'نص',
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
      _snack('تم أخذ لون التعبئة من «${obj.name}».');
    } else {
      _snack('حدد عنصراً أولاً، ثم اضغط على عنصر آخر لأخذ لونه.');
    }
  }

  /// True convert-to-outlines: shape the Arabic text, parse the font's
  /// glyph outlines, and replace the text object with a vector path.
  Future<void> _convertToOutlines(VecObject o) async {
    final bytes = await loadFontBytes(o.fontFamily);
    if (bytes == null) {
      _snack(
          'هذا الخط ليس له ملف TTF متاح للخطوط (الخطوط المستوردة تُحوَّل في إصدار قادم).');
      return;
    }
    final font = TtfFont.load(bytes);
    if (font == null) {
      _snack('تعذّر قراءة ملف الخط.');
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
      _snack('لم تُنتَج خطوط لهذا النص.');
      return;
    }
    final segs = NibEngine.pathToSegments(path);
    final outlined = VecObject(
      name: '${o.name} خطوط',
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
    _snack('تم تحويل النص لخطوط فيكتور.');
  }

  // ---------------------------------------------------------------- files

  Future<void> _newDocument() async {
    final name = await _askText('مستند جديد', 'بدون عنوان');
    if (name == null) return;
    setState(() {
      st = EditorState(VecDocument(name: name.isEmpty ? 'بدون عنوان' : name));
    });
    _snack('تم إنشاء مستند جديد.');
  }

  Future<void> _saveProject() async {
    var name = st.doc.name;
    if (name == 'بدون عنوان') {
      final n = await _askText('حفظ المشروع باسم', 'بدون عنوان');
      if (n == null || n.isEmpty) return;
      name = n;
      st.doc.name = name;
    }
    await ProjectIo.save(st.doc);
    _snack('تم الحفظ: «$name».');
    setState(() {});
  }

  Future<void> _openProject() async {
    final names = await ProjectIo.listProjects();
    if (names.isEmpty) {
      _snack('لا توجد مشاريع محفوظة بعد.');
      return;
    }
    if (!mounted) return;
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('فتح مشروع'),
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
      _snack('تعذّر فتح «$picked».');
      return;
    }
    setState(() {
      st = EditorState(doc);
    });
    _snack('تم فتح «$picked».');
  }

  Future<void> _importFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'svg', 'pdf', 'ai', 'json', 'ttf', 'otf', 'png', 'jpg', 'jpeg'
      ],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) {
      _snack('تعذّر قراءة الملف.');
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
          _snack('تم استيراد SVG: ${doc.allObjects.length} عنصر.');
          break;
        case 'pdf':
        case 'ai':
          final doc = PdfIo.importPdf(
            bytes,
            name: file.name,
          );
          setState(() => st = EditorState(doc));
          _snack(
              'تم استيراد PDF${ext == 'ai' ? ' (.ai المتوافق مع PDF)' : ''}: ${doc.allObjects.length} مسار.');
          break;
        case 'json':
          final doc = VecDocument.fromJsonString(String.fromCharCodes(bytes));
          setState(() => st = EditorState(doc));
          _snack('تم استيراد المشروع.');
          break;
        case 'ttf':
        case 'otf':
          final font = await _fonts.importFont(file.name, bytes);
          setState(() {});
          _snack(
              'تم استيراد الخط «${font.displayName}». غيّر اسمه من لوحة النص.');
          break;
        case 'png':
        case 'jpg':
        case 'jpeg':
          await _addImageObject(bytes, file.name);
          break;
        default:
          _snack('نوع ملف غير مدعوم: .$ext');
      }
    } catch (e) {
      _snack('فشل الاستيراد: $e');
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
    _snack('تمت إضافة الصورة للوحة.');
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
        title: const Text('تصدير'),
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
            child: const Text('PNG (لوحة الرسم)'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'json'),
            child: const Text('ملف المشروع JSON'),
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
          _snack('تم حفظ SVG: ${f.path}');
          break;
        case 'pdf':
          final pdfBytes = await PdfIo.exportDocument(st.doc);
          final f = io.File('${dir.path}/$safe.pdf');
          await f.writeAsBytes(pdfBytes);
          _snack('تم حفظ PDF: ${f.path}');
          break;
        case 'png':
          final png = await _capturePng();
          if (png == null) {
            _snack('فشل التقاط PNG.');
            break;
          }
          final f = io.File('${dir.path}/$safe.png');
          await f.writeAsBytes(png);
          _snack('تم حفظ PNG: ${f.path}');
          break;
        case 'json':
          final f = io.File('${dir.path}/$safe.vector.json');
          await f.writeAsString(st.doc.toJsonString());
          _snack('تم حفظ ملف المشروع: ${f.path}');
          break;
      }
    } catch (e) {
      _snack('فشل التصدير: $e');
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
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(context, ctrl.text.trim()),
              child: const Text('تم')),
        ],
      ),
    );
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _RailSep extends StatelessWidget {
  const _RailSep();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      color: KColors.line,
      margin: const EdgeInsets.symmetric(vertical: 3, horizontal: 6),
    );
  }
}
