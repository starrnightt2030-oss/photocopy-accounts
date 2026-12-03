import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../services/settings.dart';

const cardShadow = [BoxShadow(color: Color(0x121D2B64), blurRadius: 18, offset: Offset(0, 6))];

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final double radius;
  final Color? borderColor;

  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap, this.color = Colors.white, this.radius = 20, this.borderColor});

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(
        color: color,
        borderRadius: r,
        boxShadow: cardShadow,
        border: borderColor == null ? null : Border.all(color: borderColor!, width: 1.4),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: r,
        child: InkWell(borderRadius: r, onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
  }
}

/// Amount in pounds that hides itself when the eye toggle is on.
class MoneyText extends StatelessWidget {
  final int piasters;
  final TextStyle? style;
  final bool currency;
  final bool alwaysShow;
  final String prefix;

  const MoneyText(this.piasters, {super.key, this.style, this.currency = true, this.alwaysShow = false, this.prefix = ''});

  @override
  Widget build(BuildContext context) {
    final hidden = !alwaysShow && context.select<AppSettings, bool>((s) => s.hideBalances);
    final text = hidden ? '••••' : '$prefix${Money.format(piasters)}${currency ? ' ج.م' : ''}';
    return Text(text, style: style, textDirection: TextDirection.rtl);
  }
}

String moneyOrHidden(BuildContext context, int piasters, {bool currency = true}) {
  final hidden = context.read<AppSettings>().hideBalances;
  return hidden ? '••••' : '${Money.format(piasters)}${currency ? ' ج.م' : ''}';
}

/// Navy header with rounded bottom corners, used at the top of main screens.
class CurvedHeader extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const CurvedHeader({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 22)});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.vertical(bottom: Radius.circular(34))),
      child: SafeArea(bottom: false, child: Padding(padding: padding, child: child)),
    );
  }
}

class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String tooltip;
  final bool onDark;
  final int badge;
  const RoundIconButton({super.key, required this.icon, required this.onPressed, required this.tooltip, this.onDark = true, this.badge = 0});

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: onDark ? Colors.white.withValues(alpha: 0.12) : Colors.white,
      shape: const CircleBorder(),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: onDark ? Colors.white : AppColors.ink, size: 22),
      ),
    );
    if (badge <= 0) return btn;
    return Stack(clipBehavior: Clip.none, children: [
      btn,
      PositionedDirectional(
        top: 2,
        end: 2,
        child: Container(
          constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(color: const Color(0xFFE5484D), borderRadius: BorderRadius.circular(9)),
          alignment: Alignment.center,
          child: Text(badge > 99 ? '99+' : '$badge', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
        ),
      ),
    ]);
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
          ?trailing,
        ]),
      );
}

class InitialAvatar extends StatelessWidget {
  final String name;
  final Color bg;
  final Color fg;
  final double size;
  const InitialAvatar(this.name, {super.key, this.bg = AppColors.skyTint, this.fg = AppColors.navy, this.size = 44});

  static String initialOf(String name) {
    final clean = name.replaceFirst(RegExp(r'^(أ\.|أ/|م\.|د\.)\s*'), '').trim();
    return clean.isEmpty ? '؟' : clean.characters.first;
  }

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size / 2)),
        alignment: Alignment.center,
        child: Text(initialOf(name), style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: size * 0.4)),
      );
}

/// Pill segmented control (أساسية / زيادة, وش / وشين...).
class PillSegments<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool onDark;
  const PillSegments({super.key, required this.options, required this.value, required this.onChanged, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: onDark ? Colors.white.withValues(alpha: 0.10) : AppColors.line, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        for (final (v, label) in options)
          Expanded(
            child: Semantics(
              selected: v == value,
              button: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: v == value ? (onDark ? AppColors.teal : Colors.white) : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: v == value ? FontWeight.w700 : FontWeight.w500,
                        color: onDark ? (v == value ? AppColors.navyInk : Colors.white) : AppColors.ink,
                      )),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

/// Filter chips row.
class FilterChips<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T> onChanged;
  final bool onDark;
  const FilterChips({super.key, required this.options, required this.value, required this.onChanged, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final (v, label) in options)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: ChoiceChip(
              label: Text(label),
              selected: v == value,
              onSelected: (_) => onChanged(v),
              showCheckmark: false,
              labelStyle: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: v == value ? (onDark ? AppColors.navyInk : Colors.white) : (onDark ? Colors.white : AppColors.ink),
              ),
              backgroundColor: onDark ? Colors.white.withValues(alpha: 0.10) : Colors.white,
              selectedColor: onDark ? AppColors.teal : AppColors.navy,
              side: BorderSide(color: v == value ? Colors.transparent : (onDark ? Colors.white24 : AppColors.line)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            ),
          ),
      ]),
    );
  }
}

/// Four-step progress bar for a batch: اتطلبت ← في المطبعة ← استلمتها ← اتسلمت.
class StageBar extends StatelessWidget {
  final Batch batch;
  final String Function(DateTime) dateLabel;
  const StageBar({super.key, required this.batch, required this.dateLabel});

  @override
  Widget build(BuildContext context) {
    final current = batch.stage.index;
    return Row(children: [
      for (final s in BatchStage.values)
        Expanded(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(height: 5, decoration: BoxDecoration(color: s.index <= current ? AppColors.blue : AppColors.line, borderRadius: BorderRadius.circular(3))),
              const SizedBox(height: 5),
              Text(batchStageLabels[s]!, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: s.index <= current ? AppColors.navy : AppColors.muted)),
              Text(batch.dateOf(s) == null ? ' ' : dateLabel(batch.dateOf(s)!), style: const TextStyle(fontSize: 10.5, color: AppColors.muted)),
            ]),
          ),
        ),
    ]);
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.body = '', this.action});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: AppColors.skyTint, borderRadius: BorderRadius.circular(24)),
            child: Icon(icon, size: 34, color: AppColors.blueDeep),
          ),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600), textAlign: TextAlign.center),
          if (body.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(body, style: const TextStyle(color: AppColors.muted, height: 1.5), textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ]),
      );
}

/// Key/value row used in summaries.
class KVRow extends StatelessWidget {
  final String label;
  final Widget value;
  final bool bold;
  const KVRow(this.label, this.value, {super.key, this.bold = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          Expanded(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w400))),
          DefaultTextStyle.merge(style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w600), child: value),
        ]),
      );
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirm(BuildContext context, String title, String body, {String ok = 'تأكيد', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 44), backgroundColor: danger ? AppColors.red : AppColors.navy),
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

const appName = 'Printora';
const developerName = 'Mohamed-Eldawly';

/// "Developed by Mohamed-Eldawly", shown at the bottom of the main screens.
class DeveloperCredit extends StatelessWidget {
  final bool onDark;
  const DeveloperCredit({super.key, this.onDark = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(
          '$appName · Developed by $developerName',
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
          style: TextStyle(fontSize: 11.5, letterSpacing: 0.3, color: onDark ? AppColors.onNavyMuted : AppColors.muted),
        ),
      );
}

/// The Printora logo (the launcher icon) at a given size.
class AppLogo extends StatelessWidget {
  final double size;
  const AppLogo({super.key, this.size = 76});

  @override
  Widget build(BuildContext context) => Image.asset('assets/icon.png', width: size, height: size, filterQuality: FilterQuality.medium);
}
