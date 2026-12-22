import 'package:material_ui/material_ui.dart';

import '../icons/app_icon.dart';
import '../masters.dart' show isoDay;
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'widgets.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// A mark under a day: its colour, and what it means for a screen reader.
typedef DayMark = ({Color color, String label});

/// One month, weeks starting on Sunday, with arrows to the months around it and dots under marked days.
class MonthGrid extends StatelessWidget {
  const MonthGrid({
    super.key,
    required this.month,
    required this.selected,
    required this.marks,
    required this.onMonth,
    required this.onDay,
  });

  final DateTime month;
  final DateTime selected;

  /// Day (`YYYY-MM-DD`) → its dots; the first three show.
  final Map<String, List<DayMark>> marks;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final daysIn = DateTime(month.year, month.month + 1, 0).day;
    final lead = DateTime(month.year, month.month).weekday % 7;
    return AppCard(
      child: Column(
        children: [
          Row(
            children: [
              IconTile(
                AppIcons.left,
                semanticLabel: 'Previous month',
                onTap: () => onMonth(DateTime(month.year, month.month - 1)),
              ),
              Expanded(
                child: Text(
                  '${_months[month.month - 1]} ${month.year}',
                  textAlign: TextAlign.center,
                  style: context.text.bodyStrong,
                ),
              ),
              IconTile(
                AppIcons.right,
                semanticLabel: 'Next month',
                onTap: () => onMonth(DateTime(month.year, month.month + 1)),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: [
              for (final d in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(
                  child: Text(d, textAlign: TextAlign.center, style: context.text.label),
                ),
            ],
          ),
          const SizedBox(height: Space.xs),
          for (var week = 0; week * 7 < lead + daysIn; week++)
            Row(
              children: [
                for (var col = 0; col < 7; col++)
                  Expanded(
                    child: switch (week * 7 + col - lead + 1) {
                      final n when n >= 1 && n <= daysIn => _day(context, DateTime(month.year, month.month, n)),
                      _ => const SizedBox(height: 44),
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _day(BuildContext context, DateTime d) {
    final c = context.colors;
    final key = isoDay(d);
    final on = key == isoDay(selected);
    final today = key == isoDay(DateTime.now());
    final dots = (marks[key] ?? const <DayMark>[]).take(3).toList();
    return Semantics(
      button: true,
      selected: on,
      label: ['${d.day}', for (final m in dots) m.label].join(', '),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onDay(d),
        child: Container(
          height: 44,
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: on ? c.accent : (today ? c.accentTint : null),
            borderRadius: BorderRadius.circular(Radii.tile),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${d.day}',
                style: context.text.body.copyWith(
                  color: on ? c.onPrimary : c.textPrimary,
                  fontWeight: today ? FontWeight.w600 : null,
                ),
              ),
              const SizedBox(height: 2),
              SizedBox(
                height: 5,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [for (final m in dots) MarkDot(on ? c.onPrimary : m.color)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MarkDot extends StatelessWidget {
  const MarkDot(this.color, {super.key, this.size = 5});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    margin: const EdgeInsets.symmetric(horizontal: 1),
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}
