import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/brushes.dart';
import '../models/document.dart';
import '../services/project_io.dart';
import 'editor_state.dart';
import 'khattat_theme.dart';

/// Opens another panel from inside a panel (used by «أدوات PL»).
typedef OpenPanel = void Function(String title, Widget panel);

// ------------------------------------------------------------------ layers

class LayersPanel extends StatelessWidget {
  final EditorState st;
  const LayersPanel(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ElevatedButton.icon(
                onPressed: () =>
                    st.addLayer('طبقة ${st.doc.layers.length + 1}'),
                icon: const Icon(Icons.add),
                label: const Text('طبقة جديدة'),
              ),
            ],
          ),
          ...st.doc.layers.reversed.map((layer) {
            final isActive = layer.id == st.selectedLayerId;
            return Card(
              color: isActive
                  ? const Color(0x33D4AF37)
                  : KColors.card,
              child: ExpansionTile(
                key: ValueKey(layer.id),
                iconColor: KColors.inkSoft,
                title: Row(
                  children: [
                    IconButton(
                      icon: Icon(
                          layer.visible
                              ? Icons.visibility
                              : Icons.visibility_off,
                          size: 20),
                      onPressed: () {
                        layer.visible = !layer.visible;
                        st.touch();
                      },
                    ),
                    IconButton(
                      icon: Icon(
                          layer.locked ? Icons.lock : Icons.lock_open,
                          size: 20),
                      onPressed: () {
                        layer.locked = !layer.locked;
                        st.touch();
                      },
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          st.selectedLayerId = layer.id;
                          st.touch();
                        },
                        child: Text(layer.name,
                            style: TextStyle(
                                fontWeight: isActive
                                    ? FontWeight.bold
                                    : FontWeight.normal)),
                      ),
                    ),
                    Text('${layer.objects.length}'),
                  ],
                ),
                children: layer.objects.reversed.map((o) {
                  final selected = st.selectedIds.contains(o.id);
                  return ListTile(
                    dense: true,
                    selected: selected,
                    selectedColor: KColors.gold,
                    leading: Icon(_kindIcon(o.kind), size: 18),
                    title: Text(o.name, style: const TextStyle(fontSize: 13)),
                    onTap: () {
                      st.selectedIds
                        ..clear()
                        ..add(o.id);
                      st.touch();
                      Navigator.of(context).pop();
                    },
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () {
                        st.selectedIds
                          ..clear()
                          ..add(o.id);
                        st.deleteSelected();
                      },
                    ),
                  );
                }).toList(),
              ),
            );
          }),
        ],
      ),
    );
  }

  IconData _kindIcon(VecKind k) {
    switch (k) {
      case VecKind.rect:
        return Icons.crop_square;
      case VecKind.ellipse:
        return Icons.circle_outlined;
      case VecKind.star:
        return Icons.star_border;
      case VecKind.polygon:
        return Icons.hexagon_outlined;
      case VecKind.line:
        return Icons.horizontal_rule;
      case VecKind.arrow:
        return Icons.arrow_right_alt;
      case VecKind.path:
        return Icons.timeline;
      case VecKind.text:
        return Icons.text_fields;
      case VecKind.brush:
        return Icons.brush;
      case VecKind.image:
        return Icons.image;
    }
  }
}

// ------------------------------------------------------------------ align

class AlignPanel extends StatelessWidget {
  final EditorState st;
  const AlignPanel(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) {
        final sel = st.selectedObjects;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('المحدد: ${sel.length} عنصر',
                style: const TextStyle(fontSize: 13)),
            if (sel.length < 2)
              const Text(
                'المحاذاة تحتاج عنصرين على الأقل.',
                style: TextStyle(fontSize: 12, color: KColors.inkSoft),
              ),
            KSection('محاذاة (المحدد)', [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _alignBtn('يسار', Icons.align_horizontal_left,
                      () => st.align('left')),
                  _alignBtn('وسط أفقي', Icons.align_horizontal_center,
                      () => st.align('centerH')),
                  _alignBtn('يمين', Icons.align_horizontal_right,
                      () => st.align('right')),
                  _alignBtn('أعلى', Icons.align_vertical_top,
                      () => st.align('top')),
                  _alignBtn('وسط عمودي', Icons.align_vertical_center,
                      () => st.align('centerV')),
                  _alignBtn('أسفل', Icons.align_vertical_bottom,
                      () => st.align('bottom')),
                ],
              ),
            ]),
            KSection('محاذاة للوحة الرسم', [
              Wrap(
                spacing: 6,
                children: [
                  _alignBtn('توسيط أفقي', Icons.center_focus_strong,
                      () => st.align('centerArtboardH')),
                  _alignBtn('توسيط عمودي', Icons.center_focus_weak,
                      () => st.align('centerArtboardV')),
                ],
              ),
            ]),
            KSection('توزيع', [
              Wrap(
                spacing: 6,
                children: [
                  _alignBtn('أفقي', Icons.horizontal_distribute,
                      () => st.distribute('h')),
                  _alignBtn('عمودي', Icons.vertical_distribute,
                      () => st.distribute('v')),
                ],
              ),
              if (sel.length < 3)
                const Text(
                  'التوزيع يحتاج 3 عناصر على الأقل.',
                  style: TextStyle(fontSize: 12, color: KColors.inkSoft),
                ),
            ]),
            KSection('قلب', [
              Wrap(
                spacing: 6,
                children: [
                  _alignBtn('قلب أفقي', Icons.flip, () {
                    for (final o in sel) {
                      o.flipH = !o.flipH;
                    }
                    st.commit();
                  }),
                  _alignBtn('قلب عمودي', Icons.flip, () {
                    for (final o in sel) {
                      o.flipV = !o.flipV;
                    }
                    st.commit();
                  }),
                ],
              ),
            ]),
          ],
        );
      },
    );
  }

  Widget _alignBtn(String label, IconData icon, VoidCallback onPressed) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 18),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
}

// ------------------------------------------------------------------ transform

class TransformPanel extends StatelessWidget {
  final EditorState st;
  const TransformPanel(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) {
        final o = st.singleSelection;
        if (o == null) {
          return const Text('حدد عنصراً واحداً لتحويله.');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(o.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                KNumField(
                    label: 'X',
                    value: o.x,
                    onChanged: (v) {
                      o.x = v;
                      st.commit();
                    }),
                const SizedBox(width: 8),
                KNumField(
                    label: 'Y',
                    value: o.y,
                    onChanged: (v) {
                      o.y = v;
                      st.commit();
                    }),
                const SizedBox(width: 8),
                KNumField(
                    label: 'عرض',
                    value: o.w,
                    onChanged: (v) {
                      o.w = v.clamp(1, 4000);
                      st.commit();
                    }),
                const SizedBox(width: 8),
                KNumField(
                    label: 'ارتفاع',
                    value: o.h,
                    onChanged: (v) {
                      o.h = v.clamp(1, 4000);
                      st.commit();
                    }),
              ],
            ),
            KSliderRow(
              label: 'تدوير °',
              value: o.rotationDeg,
              min: -180,
              max: 180,
              onChanged: (v) {
                o.rotationDeg = v;
                st.touch();
              },
              format: (v) => v.toStringAsFixed(0),
            ),
            KSliderRow(
              label: 'إمالة °',
              value: o.shearDeg,
              min: -45,
              max: 45,
              onChanged: (v) {
                o.shearDeg = v;
                st.touch();
              },
              format: (v) => v.toStringAsFixed(0),
            ),
            const SizedBox(height: 8),
            Text(
              'لوحة الرسم: ${st.doc.artboardW.toStringAsFixed(0)} × ${st.doc.artboardH.toStringAsFixed(0)} — اضغط على مساحة فارغة لتحديد اللوحة، ثم اسحب مقابضها البرتقالية لتغيير مقاسها بيدك.',
              style: const TextStyle(fontSize: 12, color: KColors.inkSoft),
            ),
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------------ appearance

class AppearancePanel extends StatelessWidget {
  final EditorState st;
  const AppearancePanel(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) {
        final o = st.singleSelection;
        if (o == null) {
          return const Text('حدد عنصراً لتغيير مظهره.');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            KColorRow(
              label: 'تعبئة',
              color: o.fill.color,
              onChanged: (c) {
                o.fill = o.fill.copyWith(color: c, gradient: false);
                st.touch();
              },
            ),
            Row(
              children: [
                const Text('تدرج', style: TextStyle(fontSize: 13)),
                Switch(
                  value: o.fill.gradient,
                  onChanged: (v) {
                    o.fill = o.fill.copyWith(
                        gradient: v, color2: o.fill.color2 ?? 0xFFD4AF37);
                    st.touch();
                  },
                ),
                if (o.fill.gradient) ...[
                  const Text('اللون الثاني', style: TextStyle(fontSize: 13)),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () async {
                      final c = await _pickColor(
                          context, o.fill.color2 ?? 0xFFD4AF37);
                      if (c != null) {
                        o.fill = o.fill.copyWith(color2: c);
                        st.touch();
                      }
                    },
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(o.fill.color2 ?? 0xFFD4AF37),
                        shape: BoxShape.circle,
                        border: Border.all(color: KColors.line),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text('شعاعي'),
                  Switch(
                    value: o.fill.radial,
                    onChanged: (v) {
                      o.fill = o.fill.copyWith(radial: v);
                      st.touch();
                    },
                  ),
                ],
              ],
            ),
            if (o.fill.gradient)
              KSliderRow(
                label: 'زاوية °',
                value: o.fill.angleDeg,
                min: 0,
                max: 360,
                onChanged: (v) {
                  o.fill = o.fill.copyWith(angleDeg: v);
                  st.touch();
                },
                format: (v) => v.toStringAsFixed(0),
              ),
            KColorRow(
              label: 'حدود',
              color: o.stroke.color,
              onChanged: (c) {
                o.stroke = o.stroke.copyWith(color: c);
                st.touch();
              },
            ),
            KSliderRow(
              label: 'سمك الحدود',
              value: o.stroke.width,
              min: 0,
              max: 40,
              onChanged: (v) {
                o.stroke = o.stroke.copyWith(width: v);
                st.touch();
              },
            ),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('مصمت'),
                  selected: !o.stroke.dashed && !o.stroke.dotted,
                  onSelected: (_) {
                    o.stroke = o.stroke.copyWith(dashed: false, dotted: false);
                    st.touch();
                  },
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('متقطع'),
                  selected: o.stroke.dashed,
                  onSelected: (_) {
                    o.stroke = o.stroke.copyWith(dashed: true, dotted: false);
                    st.touch();
                  },
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('منقّط'),
                  selected: o.stroke.dotted,
                  onSelected: (_) {
                    o.stroke = o.stroke.copyWith(dashed: false, dotted: true);
                    st.touch();
                  },
                ),
              ],
            ),
            KSliderRow(
              label: 'شفافية',
              value: o.opacity,
              min: 0,
              max: 1,
              onChanged: (v) {
                o.opacity = v;
                st.touch();
              },
              format: (v) => '${(v * 100).round()}%',
            ),
            const SizedBox(height: 6),
            const Text('وضع المزج',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            DropdownButton<int>(
              value: o.blendMode,
              isExpanded: true,
              dropdownColor: KColors.card,
              items: blendModes
                  .asMap()
                  .entries
                  .map((e) =>
                      DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) {
                if (v != null) {
                  o.blendMode = v;
                  st.touch();
                }
              },
            ),
          ],
        );
      },
    );
  }

  Future<int?> _pickColor(BuildContext context, int initial) async {
    int r = (initial >> 16) & 0xFF;
    int g = (initial >> 8) & 0xFF;
    int b = initial & 0xFF;
    return showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اختر لوناً'),
        content: StatefulBuilder(
          builder: (context, setS) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                  width: 120,
                  height: 60,
                  color: Color.fromARGB(255, r, g, b)),
              KSliderRow(
                  label: 'أحمر',
                  value: r.toDouble(),
                  min: 0,
                  max: 255,
                  onChanged: (v) => setS(() => r = v.round()),
                  format: (v) => v.toStringAsFixed(0)),
              KSliderRow(
                  label: 'أخضر',
                  value: g.toDouble(),
                  min: 0,
                  max: 255,
                  onChanged: (v) => setS(() => g = v.round()),
                  format: (v) => v.toStringAsFixed(0)),
              KSliderRow(
                  label: 'أزرق',
                  value: b.toDouble(),
                  min: 0,
                  max: 255,
                  onChanged: (v) => setS(() => b = v.round()),
                  format: (v) => v.toStringAsFixed(0)),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(
                context, 0xFF000000 | (r << 16) | (g << 8) | b),
            child: const Text('تم'),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ brushes

class BrushPanel extends StatefulWidget {
  final EditorState st;
  const BrushPanel(this.st, {super.key});

  @override
  State<BrushPanel> createState() => _BrushPanelState();
}

class _BrushPanelState extends State<BrushPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String _category = 'Illustrator';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 7, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  EditorState get st => widget.st;

  @override
  Widget build(BuildContext context) {
    final s = st.brushSettings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('النشطة: ${st.activeBrushName}',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Row(
          children: [
            ChoiceChip(
              label: const Text('إليستريتور (17)'),
              selected: _category == 'Illustrator',
              onSelected: (_) => setState(() => _category = 'Illustrator'),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label: const Text('خط عربي (IP)'),
              selected: _category == 'Calligraphy',
              onSelected: (_) => setState(() => _category = 'Calligraphy'),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label: const Text('الكل 175 (IP)'),
              selected: _category == 'All',
              onSelected: (_) => setState(() => _category = 'All'),
            ),
          ],
        ),
        TextField(
          decoration: const InputDecoration(
            hintText: 'ابحث في الفرش…',
            prefixIcon: Icon(Icons.search),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v.toLowerCase()),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 150,
          child: ListView(
            children: _brushRows(),
          ),
        ),
        const Divider(color: KColors.line),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: KColors.gold,
          unselectedLabelColor: KColors.inkSoft,
          indicatorColor: KColors.gold,
          tabs: const [
            Tab(text: 'الضربة'),
            Tab(text: 'الرأس'),
            Tab(text: 'الخامة'),
            Tab(text: 'الدهان'),
            Tab(text: 'خاص'),
            Tab(text: 'ديناميكية'),
            Tab(text: 'اهتزاز'),
          ],
        ),
        SizedBox(
          height: 260,
          child: TabBarView(
            controller: _tabs,
            children: [
              // الضربة
              ListView(children: [
                KSliderRow(
                    label: 'الحجم',
                    value: s.size,
                    min: 1,
                    max: 100,
                    onChanged: (v) {
                      s.size = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'أقصى حجم',
                    value: s.sizeMaximum,
                    min: 0.03,
                    max: 1.5,
                    onChanged: (v) {
                      s.sizeMaximum = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'شفافية',
                    value: s.opacity,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.opacity = v;
                      st.touch();
                    },
                    format: (v) => '${(v * 100).round()}%'),
                KSliderRow(
                    label: 'تثبيت الضربة',
                    value: s.lazyStroke,
                    min: 0,
                    max: 0.61,
                    onChanged: (v) {
                      s.lazyStroke = v;
                      st.touch();
                    }),
                const Text('وضع المزج'),
                DropdownButton<int>(
                  value: s.blendMode,
                  isExpanded: true,
                  dropdownColor: KColors.card,
                  items: blendModes
                      .asMap()
                      .entries
                      .map((e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      s.blendMode = v;
                      st.touch();
                    }
                  },
                ),
                const Text(
                    'شكل الضربة افتراضياً مسطّح — اختر فرشة من الأعلى لتطبيق منحنى جاهز (مثلاً Oval Lettering يرفّع الضربة في المنتصف).',
                    style: TextStyle(fontSize: 12, color: KColors.inkSoft)),
              ]),
              // الرأس
              ListView(children: [
                const Text('شكل الرأس (مرسوم برمجياً — تصميمنا الخاص)'),
                Wrap(
                  spacing: 6,
                  children: HeadShape.values
                      .map((h) => ChoiceChip(
                            label: Text(h.name),
                            selected: s.headShape == h,
                            onSelected: (_) {
                              s.headShape = h;
                              st.touch();
                            },
                          ))
                      .toList(),
                ),
                KSliderRow(
                    label: 'الزاوية °',
                    value: s.angleDeg,
                    min: -90,
                    max: 180,
                    onChanged: (v) {
                      s.angleDeg = v;
                      st.touch();
                    },
                    format: (v) => v.toStringAsFixed(0)),
                KSliderRow(
                    label: 'الاستدارة',
                    value: s.roundness,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.roundness = v;
                      st.touch();
                    },
                    format: (v) => '${(v * 100).round()}%'),
                KSliderRow(
                    label: 'التباعد',
                    value: s.spacing,
                    min: 0.01,
                    max: 0.2,
                    onChanged: (v) {
                      s.spacing = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'النعومة',
                    value: s.softness,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.softness = v;
                      st.touch();
                    }),
                Row(children: [
                  const Text('يتبع اتجاه الضربة'),
                  Switch(
                      value: s.useTrajectory,
                      onChanged: (v) {
                        s.useTrajectory = v;
                        st.touch();
                      }),
                ]),
              ]),
              // الخامة
              ListView(children: [
                KSliderRow(
                    label: 'المقياس',
                    value: s.textureScale,
                    min: 0.1,
                    max: 5,
                    onChanged: (v) {
                      s.textureScale = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'التمدد',
                    value: s.textureStretch,
                    min: 1,
                    max: 20,
                    onChanged: (v) {
                      s.textureStretch = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'الزاوية °',
                    value: s.textureAngleDeg,
                    min: 0,
                    max: 180,
                    onChanged: (v) {
                      s.textureAngleDeg = v;
                      st.touch();
                    },
                    format: (v) => v.toStringAsFixed(0)),
                KSliderRow(
                    label: 'النعومة',
                    value: s.textureSoftness,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.textureSoftness = v;
                      st.touch();
                    }),
                Row(children: [
                  const Text('عكس'),
                  Switch(
                      value: s.textureInvert,
                      onChanged: (v) {
                        s.textureInvert = v;
                        st.touch();
                      }),
                ]),
              ]),
              // الدهان
              ListView(children: [
                KSliderRow(
                    label: 'المزج',
                    value: s.mixIn,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.mixIn = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'التخفيف',
                    value: s.mixDilution,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.mixDilution = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'البلل',
                    value: s.mixWet,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.mixWet = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'التلطيخ',
                    value: s.smudge,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.smudge = v;
                      st.touch();
                    }),
              ]),
              // خاص
              ListView(children: [
                Row(children: [
                  const Text('ألوان مائية'),
                  Switch(
                      value: s.watercolor,
                      onChanged: (v) {
                        s.watercolor = v;
                        st.touch();
                      }),
                ]),
                KSliderRow(
                    label: 'النزف',
                    value: s.bleedRate,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.bleedRate = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'التزجيج',
                    value: s.bleedGlaze,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.bleedGlaze = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'المزج',
                    value: s.bleedMix,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.bleedMix = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'الجفاف',
                    value: s.bleedDryout,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.bleedDryout = v;
                      st.touch();
                    }),
                const Text(
                    'تقريب فيكتور: النزف يليّن حافة الضربة (بدون محاكاة نقطية).',
                    style: TextStyle(fontSize: 12, color: KColors.inkSoft)),
              ]),
              // ديناميكية
              ListView(children: [
                _dynRow('الضغط ← الحجم', s.pressureSize, (v) {
                  s.pressureSize = v;
                  st.touch();
                }),
                _dynRow('الضغط ← التدفق', s.pressureFlow, (v) {
                  s.pressureFlow = v;
                  st.touch();
                }),
                _dynRow('الميل ← الحجم', s.tiltSize, (v) {
                  s.tiltSize = v;
                  st.touch();
                }),
                _dynRow('السرعة ← الحجم', s.velocitySize, (v) {
                  s.velocitySize = v;
                  st.touch();
                }),
                const Text(
                    'ضغط القلم يُقرأ من المؤشر عندما يبلّغ عنه الجهاز.',
                    style: TextStyle(fontSize: 12, color: KColors.inkSoft)),
              ]),
              // اهتزاز
              ListView(children: [
                KSliderRow(
                    label: 'اهتزاز الزاوية',
                    value: s.jitterAngle,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.jitterAngle = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'التشتت',
                    value: s.jitterScatter,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.jitterScatter = v;
                      st.touch();
                    }),
                KSliderRow(
                    label: 'اهتزاز الحجم',
                    value: s.jitterSize,
                    min: 0,
                    max: 1,
                    onChanged: (v) {
                      s.jitterSize = v;
                      st.touch();
                    }),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dynRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Row(children: [
      Expanded(child: Text(label)),
      Switch(value: value, onChanged: onChanged)
    ]);
  }

  List<Widget> _brushRows() {
    final rows = <Widget>[];
    void addRow(String name, String sub, VoidCallback onTap) {
      if (_query.isNotEmpty && !name.toLowerCase().contains(_query)) return;
      final active = st.activeBrushName == name;
      rows.add(ListTile(
        dense: true,
        selected: active,
        selectedColor: KColors.gold,
        title: Text(name, style: const TextStyle(fontSize: 13)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 11)),
        onTap: () {
          onTap();
          setState(() {});
        },
      ));
    }

    if (_category == 'Illustrator') {
      for (final b in illustratorBrushes) {
        addRow(
            b.name,
            '${b.diameterPt}pt · ${b.roundnessMid.toStringAsFixed(0)}% · ${b.angleMid.toStringAsFixed(0)}°',
            () {
          st.brushSettings = BrushSettings.fromCalligraphy(b);
          st.activeBrushName = b.name;
          st.tool = Tool.brush;
          st.touch();
        });
      }
    } else if (_category == 'Calligraphy') {
      for (final p in ipCalligraphyPresets) {
        addRow(p.name, '${p.category} · ${p.size} · ${p.angleDeg}°', () {
          st.brushSettings = BrushSettings(
            size: p.size,
            angleDeg: p.angleDeg,
            headShape: p.headShape,
            roundness: p.headShape == HeadShape.round
                ? 1
                : (p.headShape == HeadShape.flatOval ? 0.05 : 0.2),
            lazyStroke: p.lazyStroke,
            useTrajectory: p.useTrajectory,
          );
          st.activeBrushName = p.name;
          st.tool = Tool.brush;
          st.touch();
        });
      }
    } else {
      for (final name in ipAllBrushNames) {
        addRow(name, 'فرشة Infinite Painter', () {
          st.activeBrushName = name;
          st.tool = Tool.brush;
          st.touch();
        });
      }
    }
    if (rows.isEmpty) {
      rows.add(const ListTile(title: Text('لا توجد فرش مطابقة.')));
    }
    return rows;
  }
}

// ------------------------------------------------------------------ text

class TextPanel extends StatefulWidget {
  final EditorState st;
  final FontRegistry registry;
  final VoidCallback onFontsChanged;
  final Future<void> Function(VecObject obj)? onConvertToOutlines;

  const TextPanel(
    this.st,
    this.registry,
    this.onFontsChanged, {
    this.onConvertToOutlines,
    super.key,
  });

  @override
  State<TextPanel> createState() => _TextPanelState();
}

class _TextPanelState extends State<TextPanel> {
  EditorState get st => widget.st;

  List<String> get _families => [
        ...bundledFontFamilies,
        ...widget.registry.imported.map((f) => f.displayName),
      ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: st,
      builder: (context, _) {
        final o = st.singleSelection;
        final isText = o != null && o.kind == VecKind.text;
        final family = isText ? o.fontFamily : st.textFontFamily;
        final size = isText ? o.fontSize : st.textFontSize;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('الخط', style: TextStyle(fontWeight: FontWeight.bold)),
            DropdownButton<String>(
              value: _families.contains(family) ? family : _families.first,
              isExpanded: true,
              dropdownColor: KColors.card,
              items: _families
                  .map((f) => DropdownMenuItem(
                      value: f,
                      child: Text(f, style: TextStyle(fontFamily: f))))
                  .toList(),
              onChanged: (v) {
                if (v == null) return;
                if (isText) {
                  o.fontFamily = v;
                } else {
                  st.textFontFamily = v;
                }
                st.touch();
              },
            ),
            KSliderRow(
              label: 'الحجم',
              value: size,
              min: 8,
              max: 200,
              onChanged: (v) {
                if (isText) {
                  o.fontSize = v;
                } else {
                  st.textFontSize = v;
                }
                st.touch();
              },
              format: (v) => v.toStringAsFixed(0),
            ),
            Row(
              children: [
                ChoiceChip(
                  label: const Text('عريض'),
                  selected: isText && o.bold,
                  onSelected: (_) {
                    if (isText) {
                      o.bold = !o.bold;
                      st.touch();
                    }
                  },
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('مائل'),
                  selected: isText && o.italic,
                  onSelected: (_) {
                    if (isText) {
                      o.italic = !o.italic;
                      st.touch();
                    }
                  },
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('على مسار'),
                  selected: isText && o.textOnPath,
                  onSelected: (_) {
                    if (isText) {
                      o.textOnPath = !o.textOnPath;
                      st.touch();
                    }
                  },
                ),
              ],
            ),
            if (isText && o.textOnPath)
              KSliderRow(
                label: 'قوس °',
                value: o.pathArcDeg,
                min: 30,
                max: 360,
                onChanged: (v) {
                  o.pathArcDeg = v;
                  st.touch();
                },
                format: (v) => v.toStringAsFixed(0),
              ),
            KSection('OpenType', [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: ['liga', 'calt', 'salt', 'ss01', 'kern', 'smcp', 'frac']
                    .map((f) => FilterChip(
                          label: Text(f),
                          selected: (isText
                                  ? o.openTypeFeatures
                                  : st.openTypeFeatures)
                              .contains(f),
                          onSelected: (sel) {
                            final list = isText
                                ? o.openTypeFeatures
                                : st.openTypeFeatures;
                            if (sel) {
                              list.add(f);
                            } else {
                              list.remove(f);
                            }
                            st.touch();
                          },
                        ))
                    .toList(),
              ),
            ]),
            KSection('المَدّ (كشيدة) — أداة المد', [
              KSliderRow(
                label: 'مستوى المد',
                value: isText ? o.kashidaLevel : st.kashidaLevel,
                min: 0,
                max: 1,
                onChanged: (v) {
                  if (isText) {
                    o.kashidaLevel = v;
                  } else {
                    st.kashidaLevel = v;
                  }
                  st.touch();
                },
                format: (v) => '${(v * 100).round()}%',
              ),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: isText
                        ? () {
                            final shaped = _applyMaddToText(o);
                            o.text = shaped;
                            st.commit();
                          }
                        : null,
                    icon: const Icon(Icons.auto_fix_high, size: 18),
                    label: const Text('مد تلقائي'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: isText
                        ? () {
                            o.text = o.text.replaceAll('ـ', '');
                            o.kashidaLevel = 0;
                            st.commit();
                          }
                        : null,
                    icon: const Icon(Icons.clear, size: 18),
                    label: const Text('مسح'),
                  ),
                ],
              ),
              const Text(
                'المد اليدوي لكلمة معينة قريباً؛ المد التلقائي يختار أفضل مواضع الكشيدة الآن.',
                style: TextStyle(fontSize: 12, color: KColors.inkSoft),
              ),
            ]),
            KSection('تحويل', [
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed:
                        isText ? () => _convertToOutlines(context, o) : null,
                    icon: const Icon(Icons.shape_line, size: 18),
                    label: const Text('نص ← خطوط'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: isText ? () => _separateLetters(o) : null,
                    icon: const Icon(Icons.spellcheck, size: 18),
                    label: const Text('فصل الحروف'),
                  ),
                ],
              ),
              const Text(
                'الخطوط مسارات فيكتور حقيقية من ملف الخط (العربي يُشكَّل أولاً). فصل الحروف يحوّل النص لعنصر مستقل لكل حرف.',
                style: TextStyle(fontSize: 12, color: KColors.inkSoft),
              ),
            ]),
            KSection('الخطوط المستوردة (إعادة التسمية — أهم حاجة)', [
              ...widget.registry.imported.map((f) => ListTile(
                    dense: true,
                    title: Text(f.displayName),
                    subtitle: Text(f.fileName,
                        style: const TextStyle(fontSize: 11)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit, size: 18),
                          onPressed: () async {
                            final name = await _askText(
                                context, 'إعادة تسمية الخط', f.displayName);
                            if (name != null && name.isNotEmpty) {
                              await widget.registry.rename(f, name);
                              widget.onFontsChanged();
                              setState(() {});
                            }
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          onPressed: () async {
                            await widget.registry.remove(f);
                            widget.onFontsChanged();
                            setState(() {});
                          },
                        ),
                      ],
                    ),
                  )),
              if (widget.registry.imported.isEmpty)
                const Text(
                  'لا توجد خطوط مستوردة بعد — استخدم «استيراد» في الهيدر (TTF/OTF من واتساب / تيليجرام / الملفات).',
                  style: TextStyle(fontSize: 12, color: KColors.inkSoft),
                ),
            ]),
          ],
        );
      },
    );
  }

  String _applyMaddToText(VecObject o) {
    // Reuse the shaper's madd logic via a small local implementation:
    // insert U+0640 after joinable letters, count by level.
    final level = o.kashidaLevel;
    if (level <= 0) return o.text;
    final runes = o.text.runes.toList();
    final sb = StringBuffer();
    var budget = (level * runes.length * 0.5).round();
    bool joinsForward(int cp) {
      const dual = {
        0x0628, 0x062A, 0x062B, 0x062C, 0x062D, 0x062E, 0x0633, 0x0634,
        0x0635, 0x0636, 0x0637, 0x0638, 0x0639, 0x063A, 0x0641, 0x0642,
        0x0643, 0x0644, 0x0645, 0x0646, 0x0647, 0x064A, 0x0626,
      };
      return dual.contains(cp);
    }

    for (var i = 0; i < runes.length; i++) {
      sb.writeCharCode(runes[i]);
      if (budget > 0 && i < runes.length - 1 && joinsForward(runes[i])) {
        sb.writeCharCode(0x0640);
        budget--;
      }
    }
    return sb.toString();
  }

  Future<void> _convertToOutlines(BuildContext context, VecObject o) async {
    final handler = widget.onConvertToOutlines;
    if (handler != null) {
      await handler(o);
    }
  }

  void _separateLetters(VecObject o) {
    final letters = o.text.runes.map((r) => String.fromCharCode(r)).toList();
    if (letters.length < 2) return;
    st.pushHistory();
    final layer = st.activeLayer;
    layer.objects.remove(o);
    var x = o.x;
    for (final ch in letters) {
      final letter = VecObject(
        name: 'حرف $ch',
        kind: VecKind.text,
        x: x,
        y: o.y,
        w: o.fontSize * 0.7,
        h: o.fontSize * 1.4,
        text: ch,
        fontFamily: o.fontFamily,
        fontSize: o.fontSize,
        fill: o.fill,
        openTypeFeatures: o.openTypeFeatures,
      );
      layer.objects.add(letter);
      x += o.fontSize * 0.7;
      st.selectedIds.add(letter.id);
    }
    st.selectedIds.remove(o.id);
    st.touch();
  }

  Future<String?> _askText(
      BuildContext context, String title, String initial) {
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
}

// ------------------------------------------------------------------ trace

class TracePanel extends StatefulWidget {
  final EditorState st;
  final Future<List<VecObject>> Function(
    List<int> bytes, {
    double threshold,
    int colorCount,
    double fidelity,
  }) onTrace;
  final Future<List<int>?> Function() onPickImage;

  const TracePanel(this.st, this.onTrace, this.onPickImage, {super.key});

  @override
  State<TracePanel> createState() => _TracePanelState();
}

class _TracePanelState extends State<TracePanel> {
  double _threshold = 0.5;
  int _colors = 1;
  double _fidelity = 0.8;
  List<int>? _imageBytes;
  bool _busy = false;
  String _status = 'اختر صورة أولاً.';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ElevatedButton.icon(
          onPressed: _pickImage,
          icon: const Icon(Icons.image),
          label: const Text('اختر صورة…'),
        ),
        const SizedBox(height: 8),
        KSliderRow(
            label: 'العتبة',
            value: _threshold,
            min: 0.05,
            max: 0.95,
            onChanged: (v) => setState(() => _threshold = v),
            format: (v) => v.toStringAsFixed(2)),
        KSliderRow(
            label: 'الألوان',
            value: _colors.toDouble(),
            min: 1,
            max: 16,
            onChanged: (v) => setState(() => _colors = v.round()),
            format: (v) => v.toStringAsFixed(0)),
        KSliderRow(
            label: 'التفاصيل',
            value: _fidelity,
            min: 0.1,
            max: 1,
            onChanged: (v) => setState(() => _fidelity = v),
            format: (v) => '${(v * 100).round()}%'),
        const SizedBox(height: 8),
        ElevatedButton.icon(
          onPressed: (_imageBytes == null || _busy) ? null : _runTrace,
          icon: const Icon(Icons.auto_fix_high),
          label: Text(_busy ? 'جارٍ التتبع…' : 'تتبّع الصورة'),
        ),
        const SizedBox(height: 8),
        Text(_status),
        const Text(
          'إعدادات جاهزة: دقة عالية / دقة منخفضة / 3 ألوان / 6 ألوان / 16 لوناً / تدرج رمادي / أبيض وأسود / رسم خطي / شعار / صورة ظلية — اضبط العتبة والألوان والتفاصيل للوصول إليها.',
          style: TextStyle(fontSize: 12, color: KColors.inkSoft),
        ),
      ],
    );
  }

  Future<void> _pickImage() async {
    final bytes = await widget.onPickImage();
    if (bytes != null) {
      setState(() {
        _imageBytes = bytes;
        _status = 'تم تحميل الصورة (${bytes.length} بايت). جاهز للتتبع.';
      });
    }
  }

  Future<void> _runTrace() async {
    if (_imageBytes == null) return;
    setState(() {
      _busy = true;
      _status = 'جارٍ التتبع…';
    });
    try {
      final objects = await widget.onTrace(
        _imageBytes!,
        threshold: _threshold,
        colorCount: _colors,
        fidelity: _fidelity,
      );
      for (final o in objects) {
        widget.st.addObject(o, select: false);
      }
      setState(() => _status = 'تم: أُضيف ${objects.length} مساراً.');
    } catch (e) {
      setState(() => _status = 'فشل التتبع: $e');
    } finally {
      setState(() => _busy = false);
    }
  }
}

// ------------------------------------------------------------------ shapes

/// Shape grid like the prototype's «أضافة شكل» sheet: pick a shape,
/// then drag on the artboard to draw it.
class ShapesPanel extends StatelessWidget {
  final EditorState st;
  const ShapesPanel(this.st, {super.key});

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.crop_square, 'مستطيل', Tool.shapeRect),
      (Icons.circle_outlined, 'بيضاوي', Tool.shapeEllipse),
      (Icons.star_border, 'نجمة', Tool.shapeStar),
      (Icons.hexagon_outlined, 'مضلّع', Tool.shapePolygon),
      (Icons.horizontal_rule, 'خط', Tool.shapeLine),
      (Icons.arrow_right_alt, 'سهم', Tool.shapeArrow),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: items
              .map((it) => OutlinedButton(
                    onPressed: () {
                      st.tool = it.$3;
                      st.touch();
                      Navigator.of(context).pop();
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(it.$1, size: 28),
                        const SizedBox(height: 6),
                        Text(it.$2, style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ))
              .toList(),
        ),
        const SizedBox(height: 8),
        const Text(
          'يُضاف الشكل بالتعبئة الحالية؛ اسحب على لوحة الرسم لرسمه، ثم حرّكه وغيّر ألوانه وحدوده من شريط السياق.',
          style: TextStyle(fontSize: 12, color: KColors.inkSoft),
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------ pathfinder

/// Boolean operations on the two selected shapes/paths.
class PathfinderPanel extends StatelessWidget {
  final EditorState st;
  final void Function(ui.PathOperation op, String name) onRun;

  const PathfinderPanel(this.st, {required this.onRun, super.key});

  @override
  Widget build(BuildContext context) {
    final sel = st.selectedObjects;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          sel.length == 2
              ? 'المحدد: ${sel[0].name} + ${sel[1].name}'
              : 'حدد شكلين أو مسارين لتطبيق العملية.',
          style: const TextStyle(fontSize: 13),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pfBtn('اتحاد', Icons.add_circle_outline, ui.PathOperation.union),
            _pfBtn('طرح', Icons.remove_circle_outline,
                ui.PathOperation.difference),
            _pfBtn('تقاطع', Icons.circle_outlined, ui.PathOperation.intersect),
            _pfBtn('استثناء', Icons.blur_circular, ui.PathOperation.xor),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'النتيجة مسار فيكتور جديد يحل محل الشكلين المحددين.',
          style: TextStyle(fontSize: 12, color: KColors.inkSoft),
        ),
      ],
    );
  }

  Widget _pfBtn(String label, IconData icon, ui.PathOperation op) {
    return ElevatedButton.icon(
      onPressed: () => onRun(op, label),
      icon: Icon(icon, size: 18),
      label: Text(label),
    );
  }
}

// ------------------------------------------------------------------ PixelLab tools

/// «أدوات PL» — the PixelLab toolset from the prototype, grouped into
/// what already works (opens the real panel) and what is still
/// «قريباً» (shown honestly, never faked).
class PlPanel extends StatelessWidget {
  final EditorState st;
  final FontRegistry registry;
  final VoidCallback onFontsChanged;
  final Future<void> Function(VecObject obj)? onConvertToOutlines;
  final Future<List<VecObject>> Function(
    List<int> bytes, {
    double threshold,
    int colorCount,
    double fidelity,
  }) onTrace;
  final Future<List<int>?> Function() onPickImage;
  final VoidCallback onExport;
  final OpenPanel onOpen;

  const PlPanel({
    required this.st,
    required this.registry,
    required this.onFontsChanged,
    required this.onTrace,
    required this.onPickImage,
    required this.onExport,
    required this.onOpen,
    this.onConvertToOutlines,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KSection('متوفرة الآن', [
          _go(
            context,
            Icons.text_fields,
            'الخطوط وإعادة التسمية',
            'مكتبة الخطوط العربية + خطوطي، وإعادة التسمية أهم حاجة',
            () => onOpen('النصوص والخطوط',
                TextPanel(st, registry, onFontsChanged,
                    onConvertToOutlines: onConvertToOutlines)),
          ),
          _go(
            context,
            Icons.auto_fix_high,
            'OpenType والمَدّ',
            'liga / calt / salt / ss01، ومد تلقائي بالكشيدة مع تشكيل',
            () => onOpen('النصوص والخطوط',
                TextPanel(st, registry, onFontsChanged,
                    onConvertToOutlines: onConvertToOutlines)),
          ),
          _go(
            context,
            Icons.spellcheck,
            'فصل الحروف وتحويل النص لخطوط',
            'كل حرف عنصر مستقل، ومسارات فيكتور حقيقية من ملف الخط',
            () => onOpen('النصوص والخطوط',
                TextPanel(st, registry, onFontsChanged,
                    onConvertToOutlines: onConvertToOutlines)),
          ),
          _go(
            context,
            Icons.palette,
            'التدرج والألوان والمزج',
            'تعبئة متدرجة، حدود، شفافية، 33 وضع مزج',
            () => onOpen('المظهر', AppearancePanel(st)),
          ),
          _go(
            context,
            Icons.image,
            'تتبّع الصورة',
            'حوّل أي صورة لمسارات فيكتور',
            () => onOpen(
                'تتبّع الصورة', TracePanel(st, onTrace, onPickImage)),
          ),
          _go(
            context,
            Icons.align_horizontal_center,
            'المحاذاة والتوزيع',
            'محاذاة المحدد ولوحة الرسم، وتوزيع وقلب',
            () => onOpen('المحاذاة والتوزيع', AlignPanel(st)),
          ),
          _go(
            context,
            Icons.layers,
            'الطبقات',
            'طبقات بإظهار/قفل وإعادة ترتيب',
            () => onOpen('الطبقات', LayersPanel(st)),
          ),
          _go(
            context,
            Icons.share,
            'التصدير',
            'SVG وPDF وPNG وملف المشروع JSON',
            onExport,
          ),
        ]),
        KSection('قريباً', [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _SoonItem('أنماط نص جاهزة'),
              _SoonItem('Bevel & Emboss'),
              _SoonItem('ظل متقدم وتمويه'),
              _SoonItem('زخارف عربية وإسلامية'),
              _SoonItem('تكرار على مسار'),
              _SoonItem('مساطر بالسنتيمتر'),
              _SoonItem('خطوط إرشاد يدوية'),
              _SoonItem('باركود Code 39'),
              _SoonItem('استيراد صور جماعي'),
              _SoonItem('تخصيص الواجهة'),
              _SoonItem('مساحات عمل محفوظة'),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'هذه الأدوات موجودة في نموذج الويب فقط حتى الآن؛ ستُبنى في التطبيق الحقيقي واحدة واحدة.',
            style: TextStyle(fontSize: 12, color: KColors.inkSoft),
          ),
        ]),
      ],
    );
  }

  Widget _go(BuildContext context, IconData icon, String title, String sub,
      VoidCallback open) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: KColors.gold, size: 22),
      title: Text(title, style: const TextStyle(fontSize: 14)),
      subtitle: Text(sub, style: const TextStyle(fontSize: 11)),
      trailing: const Icon(Icons.chevron_left, color: KColors.inkSoft),
      onTap: () async {
        Navigator.of(context).pop();
        // Let the sheet close before opening the next one.
        await Future<void>.delayed(const Duration(milliseconds: 120));
        open();
      },
    );
  }
}

class _SoonItem extends StatelessWidget {
  final String label;
  const _SoonItem(this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: KColors.card2,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: KColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(fontSize: 12)),
          const SizedBox(width: 6),
          const SoonBadge(),
        ],
      ),
    );
  }
}
