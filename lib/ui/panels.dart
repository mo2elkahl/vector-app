import 'package:flutter/material.dart';

import '../models/brushes.dart';
import '../models/document.dart';
import '../services/project_io.dart';
import 'editor_state.dart';

// ------------------------------------------------------------------ helpers

class _SliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min, max;
  final ValueChanged<double> onChanged;
  final String Function(double)? format;

  const _SliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.format,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 13))),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            format != null ? format!(value) : value.toStringAsFixed(1),
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }
}

class _NumField extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const _NumField({required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 82,
      child: TextFormField(
        initialValue: value.toStringAsFixed(0),
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          isDense: true,
        ),
        onFieldSubmitted: (v) {
          final d = double.tryParse(v);
          if (d != null) onChanged(d);
        },
      ),
    );
  }
}

const List<int> _palette = [
  0xFF1C1E22, 0xFFFFFFFF, 0xFFD4AF37, 0xFFC0392B, 0xFFE74C3C, 0xFFE67E22,
  0xFFF1C40F, 0xFF2ECC71, 0xFF27AE60, 0xFF1ABC9C, 0xFF3498DB, 0xFF2980B9,
  0xFF9B59B6, 0xFF8E44AD, 0xFFEC87BF, 0xFF795548, 0xFF607D8B, 0xFF000000,
];

class _ColorRow extends StatelessWidget {
  final String label;
  final int color;
  final ValueChanged<int> onChanged;

  const _ColorRow({required this.label, required this.color, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _palette
              .map((c) => GestureDetector(
                    onTap: () => onChanged(c),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c == color ? Colors.blue : Colors.grey.shade400,
                          width: c == color ? 3 : 1,
                        ),
                      ),
                    ),
                  ))
              .toList(),
        ),
      ],
    );
  }
}

Widget _section(String title, List<Widget> children) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
      ),
      ...children,
    ],
  );
}

Future<void> showPanel(BuildContext context, String title, Widget child) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade400, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Expanded(child: SingleChildScrollView(controller: scroll, child: child)),
          ],
        ),
      ),
    ),
  );
}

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
                onPressed: () => st.addLayer('Layer ${st.doc.layers.length + 1}'),
                icon: const Icon(Icons.add),
                label: const Text('New layer'),
              ),
            ],
          ),
          ...st.doc.layers.reversed.map((layer) {
            final isActive = layer.id == st.selectedLayerId;
            return Card(
              color: isActive ? Colors.blue.shade50 : null,
              child: ExpansionTile(
                key: ValueKey(layer.id),
                title: Row(
                  children: [
                    IconButton(
                      icon: Icon(layer.visible ? Icons.visibility : Icons.visibility_off, size: 20),
                      onPressed: () {
                        layer.visible = !layer.visible;
                        st.touch();
                      },
                    ),
                    IconButton(
                      icon: Icon(layer.locked ? Icons.lock : Icons.lock_open, size: 20),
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
                        child: Text(layer.name, style: TextStyle(fontWeight: isActive ? FontWeight.bold : FontWeight.normal)),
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
            Text('${sel.length} object(s) selected', style: const TextStyle(fontSize: 13)),
            _section('Align (selection)', [
              Wrap(
                spacing: 6,
                children: [
                  _alignBtn('Left', Icons.align_horizontal_left, () => st.align('left')),
                  _alignBtn('Center H', Icons.align_horizontal_center, () => st.align('centerH')),
                  _alignBtn('Right', Icons.align_horizontal_right, () => st.align('right')),
                  _alignBtn('Top', Icons.align_vertical_top, () => st.align('top')),
                  _alignBtn('Center V', Icons.align_vertical_center, () => st.align('centerV')),
                  _alignBtn('Bottom', Icons.align_vertical_bottom, () => st.align('bottom')),
                ],
              ),
            ]),
            _section('Align to artboard', [
              Wrap(
                spacing: 6,
                children: [
                  _alignBtn('Center H', Icons.center_focus_strong, () => st.align('centerArtboardH')),
                  _alignBtn('Center V', Icons.center_focus_weak, () => st.align('centerArtboardV')),
                ],
              ),
            ]),
            _section('Distribute', [
              Wrap(
                spacing: 6,
                children: [
                  _alignBtn('Horizontal', Icons.horizontal_distribute, () => st.distribute('h')),
                  _alignBtn('Vertical', Icons.vertical_distribute, () => st.distribute('v')),
                ],
              ),
            ]),
            _section('Flip', [
              Wrap(
                spacing: 6,
                children: [
                  _alignBtn('Flip H', Icons.flip, () {
                    for (final o in sel) {
                      o.flipH = !o.flipH;
                    }
                    st.commit();
                  }),
                  _alignBtn('Flip V', Icons.flip, () {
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
          return const Text('Select one object to transform it.');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(o.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              children: [
                _NumField(label: 'X', value: o.x, onChanged: (v) { o.x = v; st.commit(); }),
                const SizedBox(width: 8),
                _NumField(label: 'Y', value: o.y, onChanged: (v) { o.y = v; st.commit(); }),
                const SizedBox(width: 8),
                _NumField(label: 'W', value: o.w, onChanged: (v) { o.w = v.clamp(1, 4000); st.commit(); }),
                const SizedBox(width: 8),
                _NumField(label: 'H', value: o.h, onChanged: (v) { o.h = v.clamp(1, 4000); st.commit(); }),
              ],
            ),
            _SliderRow(
              label: 'Rotation °',
              value: o.rotationDeg,
              min: -180,
              max: 180,
              onChanged: (v) {
                o.rotationDeg = v;
                st.touch();
              },
              format: (v) => v.toStringAsFixed(0),
            ),
            _SliderRow(
              label: 'Shear °',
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
            Text('Artboard: ${st.doc.artboardW.toStringAsFixed(0)} × ${st.doc.artboardH.toStringAsFixed(0)} pt — tap empty canvas to select it, then drag its orange handles to resize by hand.'),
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
          return const Text('Select an object to change its appearance.');
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ColorRow(
              label: 'Fill',
              color: o.fill.color,
              onChanged: (c) {
                o.fill = o.fill.copyWith(color: c, gradient: false);
                st.touch();
              },
            ),
            Row(
              children: [
                const Text('Gradient', style: TextStyle(fontSize: 13)),
                Switch(
                  value: o.fill.gradient,
                  onChanged: (v) {
                    o.fill = o.fill.copyWith(gradient: v, color2: o.fill.color2 ?? 0xFFD4AF37);
                    st.touch();
                  },
                ),
                if (o.fill.gradient) ...[
                  const Text('2nd', style: TextStyle(fontSize: 13)),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () async {
                      final c = await _pickColor(context, o.fill.color2 ?? 0xFFD4AF37);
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
                        border: Border.all(color: Colors.grey),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Text('Radial'),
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
              _SliderRow(
                label: 'Angle °',
                value: o.fill.angleDeg,
                min: 0,
                max: 360,
                onChanged: (v) {
                  o.fill = o.fill.copyWith(angleDeg: v);
                  st.touch();
                },
                format: (v) => v.toStringAsFixed(0),
              ),
            _ColorRow(
              label: 'Stroke',
              color: o.stroke.color,
              onChanged: (c) {
                o.stroke = o.stroke.copyWith(color: c);
                st.touch();
              },
            ),
            _SliderRow(
              label: 'Stroke width',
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
                  label: const Text('Solid'),
                  selected: !o.stroke.dashed && !o.stroke.dotted,
                  onSelected: (_) {
                    o.stroke = o.stroke.copyWith(dashed: false, dotted: false);
                    st.touch();
                  },
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('Dashed'),
                  selected: o.stroke.dashed,
                  onSelected: (_) {
                    o.stroke = o.stroke.copyWith(dashed: true, dotted: false);
                    st.touch();
                  },
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('Dotted'),
                  selected: o.stroke.dotted,
                  onSelected: (_) {
                    o.stroke = o.stroke.copyWith(dashed: false, dotted: true);
                    st.touch();
                  },
                ),
              ],
            ),
            _SliderRow(
              label: 'Opacity',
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
            const Text('Blend mode', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            DropdownButton<int>(
              value: o.blendMode,
              isExpanded: true,
              items: blendModes
                  .asMap()
                  .entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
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
        title: const Text('Pick a colour'),
        content: StatefulBuilder(
          builder: (context, setS) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 120, height: 60, color: Color.fromARGB(255, r, g, b)),
              _SliderRow(label: 'R', value: r.toDouble(), min: 0, max: 255, onChanged: (v) => setS(() => r = v.round()), format: (v) => v.toStringAsFixed(0)),
              _SliderRow(label: 'G', value: g.toDouble(), min: 0, max: 255, onChanged: (v) => setS(() => g = v.round()), format: (v) => v.toStringAsFixed(0)),
              _SliderRow(label: 'B', value: b.toDouble(), min: 0, max: 255, onChanged: (v) => setS(() => b = v.round()), format: (v) => v.toStringAsFixed(0)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, 0xFF000000 | (r << 16) | (g << 8) | b),
            child: const Text('OK'),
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

class _BrushPanelState extends State<BrushPanel> with SingleTickerProviderStateMixin {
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
        Text('Active: ${st.activeBrushName}', style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Row(
          children: [
            ChoiceChip(
              label: const Text('Illustrator (17)'),
              selected: _category == 'Illustrator',
              onSelected: (_) => setState(() => _category = 'Illustrator'),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label: const Text('Calligraphy (IP)'),
              selected: _category == 'Calligraphy',
              onSelected: (_) => setState(() => _category = 'Calligraphy'),
            ),
            const SizedBox(width: 6),
            ChoiceChip(
              label: const Text('All 175 (IP)'),
              selected: _category == 'All',
              onSelected: (_) => setState(() => _category = 'All'),
            ),
          ],
        ),
        TextField(
          decoration: const InputDecoration(
            hintText: 'Search brushes…',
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
        const Divider(),
        TabBar(
          controller: _tabs,
          isScrollable: true,
          labelColor: Colors.blue,
          tabs: const [
            Tab(text: 'Stroke'),
            Tab(text: 'Head'),
            Tab(text: 'Texture'),
            Tab(text: 'Paint'),
            Tab(text: 'Special'),
            Tab(text: 'Dynamics'),
            Tab(text: 'Jitter'),
          ],
        ),
        SizedBox(
          height: 260,
          child: TabBarView(
            controller: _tabs,
            children: [
              // Stroke
              ListView(children: [
                _SliderRow(label: 'Size', value: s.size, min: 1, max: 100, onChanged: (v) { s.size = v; st.touch(); }),
                _SliderRow(label: 'Size max', value: s.sizeMaximum, min: 0.03, max: 1.5, onChanged: (v) { s.sizeMaximum = v; st.touch(); }),
                _SliderRow(label: 'Opacity', value: s.opacity, min: 0, max: 1, onChanged: (v) { s.opacity = v; st.touch(); }, format: (v) => '${(v * 100).round()}%'),
                _SliderRow(label: 'Lazy stroke', value: s.lazyStroke, min: 0, max: 0.61, onChanged: (v) { s.lazyStroke = v; st.touch(); }),
                const Text('Blend mode'),
                DropdownButton<int>(
                  value: s.blendMode,
                  isExpanded: true,
                  items: blendModes.asMap().entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
                  onChanged: (v) {
                    if (v != null) {
                      s.blendMode = v;
                      st.touch();
                    }
                  },
                ),
                const Text('Size profile: flat by default — tap a preset above for IP profile curves (Oval Lettering tapers mid-stroke).'),
              ]),
              // Head
              ListView(children: [
                const Text('Head shape (procedural — our own drawing)'),
                Wrap(
                  spacing: 6,
                  children: HeadShape.values.map((h) => ChoiceChip(
                    label: Text(h.name),
                    selected: s.headShape == h,
                    onSelected: (_) {
                      s.headShape = h;
                      st.touch();
                    },
                  )).toList(),
                ),
                _SliderRow(label: 'Angle °', value: s.angleDeg, min: -90, max: 180, onChanged: (v) { s.angleDeg = v; st.touch(); }, format: (v) => v.toStringAsFixed(0)),
                _SliderRow(label: 'Roundness', value: s.roundness, min: 0, max: 1, onChanged: (v) { s.roundness = v; st.touch(); }, format: (v) => '${(v * 100).round()}%'),
                _SliderRow(label: 'Spacing', value: s.spacing, min: 0.01, max: 0.2, onChanged: (v) { s.spacing = v; st.touch(); }),
                _SliderRow(label: 'Softness', value: s.softness, min: 0, max: 1, onChanged: (v) { s.softness = v; st.touch(); }),
                Row(children: [
                  const Text('Follow stroke direction'),
                  Switch(value: s.useTrajectory, onChanged: (v) { s.useTrajectory = v; st.touch(); }),
                ]),
              ]),
              // Texture
              ListView(children: [
                _SliderRow(label: 'Scale', value: s.textureScale, min: 0.1, max: 5, onChanged: (v) { s.textureScale = v; st.touch(); }),
                _SliderRow(label: 'Stretch', value: s.textureStretch, min: 1, max: 20, onChanged: (v) { s.textureStretch = v; st.touch(); }),
                _SliderRow(label: 'Angle °', value: s.textureAngleDeg, min: 0, max: 180, onChanged: (v) { s.textureAngleDeg = v; st.touch(); }, format: (v) => v.toStringAsFixed(0)),
                _SliderRow(label: 'Softness', value: s.textureSoftness, min: 0, max: 1, onChanged: (v) { s.textureSoftness = v; st.touch(); }),
                Row(children: [
                  const Text('Invert'),
                  Switch(value: s.textureInvert, onChanged: (v) { s.textureInvert = v; st.touch(); }),
                ]),
              ]),
              // Paint
              ListView(children: [
                _SliderRow(label: 'Mix-in', value: s.mixIn, min: 0, max: 1, onChanged: (v) { s.mixIn = v; st.touch(); }),
                _SliderRow(label: 'Mix dilution', value: s.mixDilution, min: 0, max: 1, onChanged: (v) { s.mixDilution = v; st.touch(); }),
                _SliderRow(label: 'Mix wet', value: s.mixWet, min: 0, max: 1, onChanged: (v) { s.mixWet = v; st.touch(); }),
                _SliderRow(label: 'Smudge', value: s.smudge, min: 0, max: 1, onChanged: (v) { s.smudge = v; st.touch(); }),
              ]),
              // Special
              ListView(children: [
                Row(children: [
                  const Text('Watercolor'),
                  Switch(value: s.watercolor, onChanged: (v) { s.watercolor = v; st.touch(); }),
                ]),
                _SliderRow(label: 'Bleed', value: s.bleedRate, min: 0, max: 1, onChanged: (v) { s.bleedRate = v; st.touch(); }),
                _SliderRow(label: 'Glaze', value: s.bleedGlaze, min: 0, max: 1, onChanged: (v) { s.bleedGlaze = v; st.touch(); }),
                _SliderRow(label: 'Mix-in', value: s.bleedMix, min: 0, max: 1, onChanged: (v) { s.bleedMix = v; st.touch(); }),
                _SliderRow(label: 'Dryout', value: s.bleedDryout, min: 0, max: 1, onChanged: (v) { s.bleedDryout = v; st.touch(); }),
                const Text('Vector approximation: bleed softens the stroke edge (no raster simulation).'),
              ]),
              // Dynamics
              ListView(children: [
                _dynRow('Pressure → size', s.pressureSize, (v) { s.pressureSize = v; st.touch(); }),
                _dynRow('Pressure → flow', s.pressureFlow, (v) { s.pressureFlow = v; st.touch(); }),
                _dynRow('Tilt → size', s.tiltSize, (v) { s.tiltSize = v; st.touch(); }),
                _dynRow('Velocity → size', s.velocitySize, (v) { s.velocitySize = v; st.touch(); }),
                const Text('Stylus pressure is read from the pointer when the device reports it.'),
              ]),
              // Jitter
              ListView(children: [
                _SliderRow(label: 'Angle jitter', value: s.jitterAngle, min: 0, max: 1, onChanged: (v) { s.jitterAngle = v; st.touch(); }),
                _SliderRow(label: 'Scatter', value: s.jitterScatter, min: 0, max: 1, onChanged: (v) { s.jitterScatter = v; st.touch(); }),
                _SliderRow(label: 'Size jitter', value: s.jitterSize, min: 0, max: 1, onChanged: (v) { s.jitterSize = v; st.touch(); }),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dynRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Row(children: [Expanded(child: Text(label)), Switch(value: value, onChanged: onChanged)]);
  }

  List<Widget> _brushRows() {
    final rows = <Widget>[];
    void addRow(String name, String sub, VoidCallback onTap) {
      if (_query.isNotEmpty && !name.toLowerCase().contains(_query)) return;
      final active = st.activeBrushName == name;
      rows.add(ListTile(
        dense: true,
        selected: active,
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
        addRow(b.name, '${b.diameterPt}pt · ${b.roundnessMid.toStringAsFixed(0)}% · ${b.angleMid.toStringAsFixed(0)}°', () {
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
            roundness: p.headShape == HeadShape.round ? 1 : (p.headShape == HeadShape.flatOval ? 0.05 : 0.2),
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
        addRow(name, 'Infinite Painter preset', () {
          st.activeBrushName = name;
          st.tool = Tool.brush;
          st.touch();
        });
      }
    }
    if (rows.isEmpty) rows.add(const ListTile(title: Text('No brushes match.')));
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
            const Text('Font', style: TextStyle(fontWeight: FontWeight.bold)),
            DropdownButton<String>(
              value: _families.contains(family) ? family : _families.first,
              isExpanded: true,
              items: _families
                  .map((f) => DropdownMenuItem(value: f, child: Text(f, style: TextStyle(fontFamily: f))))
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
            _SliderRow(
              label: 'Size',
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
                  label: const Text('Bold'),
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
                  label: const Text('Italic'),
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
                  label: const Text('On path'),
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
              _SliderRow(
                label: 'Arc °',
                value: o.pathArcDeg,
                min: 30,
                max: 360,
                onChanged: (v) {
                  o.pathArcDeg = v;
                  st.touch();
                },
                format: (v) => v.toStringAsFixed(0),
              ),
            _section('OpenType', [
              Wrap(
                spacing: 6,
                children: ['liga', 'calt', 'salt', 'ss01', 'kern', 'smcp', 'frac']
                    .map((f) => FilterChip(
                          label: Text(f),
                          selected: (isText ? o.openTypeFeatures : st.openTypeFeatures).contains(f),
                          onSelected: (sel) {
                            final list = isText ? o.openTypeFeatures : st.openTypeFeatures;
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
            _section('Madd (kashida) — MaddTool', [
              _SliderRow(
                label: 'Madd level',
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
                            // Auto madd: insert kashidas at best positions.
                            final shaped = _applyMaddToText(o);
                            o.text = shaped;
                            st.commit();
                          }
                        : null,
                    icon: const Icon(Icons.auto_fix_high, size: 18),
                    label: const Text('Auto madd'),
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
                    label: const Text('Clear'),
                  ),
                ],
              ),
              const Text('Tap a word to madd it by hand in the next version; auto madd picks the best kashida spots now.'),
            ]),
            _section('Convert', [
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: isText ? () => _convertToOutlines(context, o) : null,
                    icon: const Icon(Icons.shape_line, size: 18),
                    label: const Text('Text → outlines'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: isText ? () => _separateLetters(o) : null,
                    icon: const Icon(Icons.spellcheck, size: 18),
                    label: const Text('Separate letters'),
                  ),
                ],
              ),
              const Text('Outlines are true vector glyph paths from the font file (Arabic shaped first). Separate letters splits the text into one movable object per letter.'),
            ]),
            _section('Imported fonts (rename — most important)', [
              ...widget.registry.imported.map((f) => ListTile(
                    dense: true,
                    title: Text(f.displayName),
                    subtitle: Text(f.fileName, style: const TextStyle(fontSize: 11)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.edit, size: 18),
                          onPressed: () async {
                            final name = await _askText(context, 'Rename font', f.displayName);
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
                const Text('No imported fonts yet — use Import in the header (TTF/OTF from WhatsApp / Telegram / Files).'),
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
        name: 'Letter $ch',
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

  Future<String?> _askText(BuildContext context, String title, String initial) {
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
  String _status = 'Pick an image first.';

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ElevatedButton.icon(
          onPressed: _pickImage,
          icon: const Icon(Icons.image),
          label: const Text('Pick image…'),
        ),
        const SizedBox(height: 8),
        _SliderRow(label: 'Threshold', value: _threshold, min: 0.05, max: 0.95, onChanged: (v) => setState(() => _threshold = v), format: (v) => v.toStringAsFixed(2)),
        _SliderRow(label: 'Colours', value: _colors.toDouble(), min: 1, max: 16, onChanged: (v) => setState(() => _colors = v.round()), format: (v) => v.toStringAsFixed(0)),
        _SliderRow(label: 'Detail', value: _fidelity, min: 0.1, max: 1, onChanged: (v) => setState(() => _fidelity = v), format: (v) => '${(v * 100).round()}%'),
        const SizedBox(height: 8),
        ElevatedButton.icon(
          onPressed: (_imageBytes == null || _busy) ? null : _runTrace,
          icon: const Icon(Icons.auto_fix_high),
          label: Text(_busy ? 'Tracing…' : 'Trace image'),
        ),
        const SizedBox(height: 8),
        Text(_status),
        const Text('Presets: High fidelity / Low fidelity / 3 colours / 6 colours / 16 colours / Grayscale / Black & white / Line art / Logo / Silhouette — set Threshold, Colours and Detail to match.'),
      ],
    );
  }

  Future<void> _pickImage() async {
    final bytes = await widget.onPickImage();
    if (bytes != null) {
      setState(() {
        _imageBytes = bytes;
        _status = 'Image loaded (${bytes.length} bytes). Ready to trace.';
      });
    }
  }

  Future<void> _runTrace() async {
    if (_imageBytes == null) return;
    setState(() {
      _busy = true;
      _status = 'Tracing…';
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
      setState(() => _status = 'Done: ${objects.length} path object(s) added.');
    } catch (e) {
      setState(() => _status = 'Trace failed: $e');
    } finally {
      setState(() => _busy = false);
    }
  }
}
