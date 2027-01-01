const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "3:01 pm"
String formatTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'am' : 'pm'}';
}

/// "17 Oct 2026"
String formatDay(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// "17 Oct 2026, 3:01 pm" in the phone's time zone.
String formatDate(DateTime d) => '${formatDay(d)}, ${formatTime(d)}';

/// "today at 3:01 pm", "yesterday at 3:01 pm", or "17 Oct at 3:01 pm".
String formatWhen(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
  final day = switch (days) {
    0 => 'today',
    1 => 'yesterday',
    _ => formatShortDay(d, now: n),
  };
  return '$day at ${formatTime(d)}';
}

/// "17 Oct", or "17 Oct 2025" when it isn't this year.
String formatShortDay(DateTime d, {DateTime? now}) {
  final full = formatDay(d);
  return d.year == (now ?? DateTime.now()).year ? full.substring(0, full.length - 5) : full;
}

/// "12.75", "320": the exact number, for a field the user edits.
String editNumber(double d) => d == d.roundToDouble() ? '${d.toInt()}' : '$d';

/// A UTR as the bank checks it: spaces and hyphens dropped, upper case.
String cleanUtr(String input) => input.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();

/// Same rule as the CRM: 10 to 22 letters or digits once cleaned.
bool isUtr(String cleaned) => RegExp(r'^[A-Z0-9]{10,22}$').hasMatch(cleaned);

/// "Ravi", "Ravi and Amit", "Ravi, Amit and Neha".
String joinNames(List<String> names) => switch (names.length) {
  0 => '',
  1 => names.first,
  _ => '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}',
};

/// "Just now", "5m ago", "2h ago", "Yesterday", then the short day.
String formatAgo(DateTime d, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final diff = n.difference(d);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  final today = DateTime(n.year, n.month, n.day);
  if (!d.isBefore(today)) return '${diff.inHours}h ago';
  if (!d.isBefore(today.subtract(const Duration(days: 1)))) return 'Yesterday';
  return formatShortDay(d, now: n);
}

/// "2026-11-21", the date format the CRM's filters take.
String apiDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
