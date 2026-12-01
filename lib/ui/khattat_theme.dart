import 'package:flutter/material.dart';

/// «خطاط» — visual identity, ported from the polished web prototype
/// (~/workspace/ts-spaces/tsmym-wjh-ttbyq-lfyktwr/index.html).
///
/// The prototype's phone frame is dark graphite with a warm accent; the
/// brand accent is the app's gold (#D4AF37) on graphite (#1C1E22),
/// with cream (#F2F1EC) reserved for light surfaces. All UI text is
/// Arabic (Cairo) and the layout is RTL.
abstract final class KColors {
  static const graphite = Color(0xFF1C1E22);
  static const canvasBg = Color(0xFF26262C);
  static const header = Color(0xFF1B1B20);
  static const surface = Color(0xFF1E1E21);
  static const card = Color(0xFF2A2A2E);
  static const card2 = Color(0xFF26262E);
  static const line = Color(0xFF3A3A44);
  static const ink = Color(0xFFF0EDE6);
  static const inkSoft = Color(0xFFA8A29A);
  static const inkFaint = Color(0xFF9A9AA5);
  static const gold = Color(0xFFD4AF37);
  static const goldDeep = Color(0xFFB8962E);
  static const onGold = Color(0xFF201304);
  static const cream = Color(0xFFF2F1EC);
  static const danger = Color(0xFFFF8F8F);
  static const railBg = Color(0xE818181D);
}

abstract final class KhattatTheme {
  static ThemeData get theme {
    const gold = KColors.gold;
    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: KColors.canvasBg,
      colorScheme: const ColorScheme.dark(
        primary: gold,
        secondary: gold,
        surface: KColors.surface,
        onSurface: KColors.ink,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: KColors.header,
        foregroundColor: KColors.ink,
        elevation: 0,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: KColors.surface,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: KColors.surface,
        titleTextStyle: TextStyle(
            fontFamily: 'Cairo',
            color: KColors.ink,
            fontSize: 18,
            fontWeight: FontWeight.bold),
        contentTextStyle: TextStyle(
            fontFamily: 'Cairo', color: KColors.ink, fontSize: 14),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: KColors.surface,
        textStyle: TextStyle(fontFamily: 'Cairo', color: KColors.ink),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: KColors.card,
        contentTextStyle:
            TextStyle(fontFamily: 'Cairo', color: KColors.ink),
      ),
      sliderTheme: const SliderThemeData(
        activeTrackColor: gold,
        inactiveTrackColor: KColors.line,
        thumbColor: gold,
        overlayColor: Color(0x33D4AF37),
        valueIndicatorColor: gold,
        valueIndicatorTextStyle:
            TextStyle(fontFamily: 'Cairo', color: KColors.onGold),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? KColors.onGold : KColors.inkSoft),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? gold : KColors.line),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: KColors.card2,
        selectedColor: gold,
        labelStyle: TextStyle(fontFamily: 'Cairo', color: KColors.ink),
        secondaryLabelStyle:
            TextStyle(fontFamily: 'Cairo', color: KColors.onGold),
        side: BorderSide(color: KColors.line),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(10))),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: gold,
          foregroundColor: KColors.onGold,
          textStyle: const TextStyle(
              fontFamily: 'Cairo', fontWeight: FontWeight.bold),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: KColors.ink,
          side: const BorderSide(color: KColors.line),
          textStyle: const TextStyle(fontFamily: 'Cairo'),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: gold,
          textStyle: const TextStyle(
              fontFamily: 'Cairo', fontWeight: FontWeight.bold),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        fillColor: KColors.card2,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
          borderSide: BorderSide(color: KColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
          borderSide: BorderSide(color: KColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(10)),
          borderSide: BorderSide(color: gold),
        ),
        labelStyle: TextStyle(fontFamily: 'Cairo', color: KColors.inkSoft),
        hintStyle: TextStyle(fontFamily: 'Cairo', color: KColors.inkSoft),
      ),
      textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Cairo'),
    );
  }
}

// ------------------------------------------------------------------ widgets

/// Section heading inside a panel, like the prototype's `h4`.
class KSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const KSection(this.title, this.children, {super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              color: KColors.inkSoft,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        ...children,
      ],
    );
  }
}

/// Label + slider + value, gold like the prototype's accent controls.
class KSliderRow extends StatelessWidget {
  final String label;
  final double value;
  final double min, max;
  final ValueChanged<double> onChanged;
  final String Function(double)? format;

  const KSliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.format,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 104,
          child: Text(label, style: const TextStyle(fontSize: 13)),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 52,
          child: Text(
            format != null ? format!(value) : value.toStringAsFixed(1),
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 12, color: KColors.inkSoft),
          ),
        ),
      ],
    );
  }
}

/// Small numeric field (X / Y / عرض / ارتفاع …) on a dark card.
class KNumField extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  const KNumField({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 82,
      child: TextFormField(
        initialValue: value.toStringAsFixed(0),
        keyboardType: TextInputType.number,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        ),
        onFieldSubmitted: (v) {
          final d = double.tryParse(v);
          if (d != null) onChanged(d);
        },
      ),
    );
  }
}

const List<int> kPalette = [
  0xFF1C1E22, 0xFFFFFFFF, 0xFFD4AF37, 0xFFC0392B, 0xFFE74C3C, 0xFFE67E22,
  0xFFF1C40F, 0xFF2ECC71, 0xFF27AE60, 0xFF1ABC9C, 0xFF3498DB, 0xFF2980B9,
  0xFF9B59B6, 0xFF8E44AD, 0xFFEC87BF, 0xFF795548, 0xFF607D8B, 0xFF000000,
];

/// Palette circles; the selected one gets a gold ring.
class KColorRow extends StatelessWidget {
  final String label;
  final int color;
  final ValueChanged<int> onChanged;

  const KColorRow({
    required this.label,
    required this.color,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                fontSize: 13, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: kPalette
              .map((c) => GestureDetector(
                    onTap: () => onChanged(c),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: c == color
                              ? KColors.gold
                              : KColors.line,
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

/// Small «قريباً» badge for prototype features the engine has no
/// equivalent for yet — shown, never faked as working.
class SoonBadge extends StatelessWidget {
  const SoonBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: KColors.card2,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: KColors.line),
      ),
      child: const Text(
        'قريباً',
        style: TextStyle(fontSize: 11, color: KColors.inkSoft),
      ),
    );
  }
}

/// Dark bottom sheet like the prototype's sheet: grab handle, bold
/// Arabic title, close button.
Future<void> showKhattatSheet(
    BuildContext context, String title, Widget child) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: KColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scroll) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: KColors.line,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Expanded(
              child: SingleChildScrollView(controller: scroll, child: child),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A full-width menu row inside the File / Edit / View sheets.
class KMenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? hint;
  final VoidCallback? onTap;
  final bool danger;

  const KMenuRow({
    required this.icon,
    required this.label,
    this.hint,
    this.onTap,
    this.danger = false,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        icon,
        color: danger ? KColors.danger : KColors.gold,
        size: 22,
      ),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          color: danger ? KColors.danger : KColors.ink,
        ),
      ),
      subtitle: hint == null
          ? null
          : Text(hint!, style: const TextStyle(fontSize: 11)),
      onTap: onTap,
    );
  }
}
