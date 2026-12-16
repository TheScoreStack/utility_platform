import 'package:flutter/material.dart' show DateUtils;
import 'package:intl/intl.dart';

/// Formats an amount in the trip's currency, e.g. `$12.34` / `€12.34`.
String formatCurrency(double amount, String currencyCode) {
  final format = NumberFormat.simpleCurrency(
    name: currencyCode.isEmpty ? 'USD' : currencyCode,
  );
  return format.format(amount);
}

/// Just the currency symbol (`$`, `€`, …), for muted amount-field prefixes.
String currencySymbol(String currencyCode) {
  return NumberFormat.simpleCurrency(
    name: currencyCode.isEmpty ? 'USD' : currencyCode,
  ).currencySymbol;
}

DateTime? _tryParseDate(String? value) {
  if (value == null || value.isEmpty) return null;
  return DateTime.tryParse(value);
}

/// `2026-07-02T...` → `Jul 2, 2026`. Returns null when unparseable.
String? formatShortDate(String? isoDate) {
  final parsed = _tryParseDate(isoDate);
  if (parsed == null) return null;
  return DateFormat.yMMMd().format(parsed.toLocal());
}

/// Compact trip date range: `Jun 3 – Jun 9, 2026`, or a single date when only
/// one bound is present. Returns null when neither is set.
String? formatDateRange(String? startDate, String? endDate) {
  final start = _tryParseDate(startDate);
  final end = _tryParseDate(endDate);
  if (start == null && end == null) return null;
  if (start != null && end != null) {
    final startLabel = DateFormat.MMMd().format(start);
    final endLabel = DateFormat.yMMMd().format(end);
    return '$startLabel – $endLabel';
  }
  return DateFormat.yMMMd().format((start ?? end)!);
}

/// First word of a display name, for compact chips ("Hunter Adam" → "Hunter").
String firstName(String displayName) {
  final trimmed = displayName.trim();
  if (trimmed.isEmpty) return '?';
  return trimmed.split(RegExp(r'\s+')).first;
}

/// Section header for a day of expenses: `Today`, `Yesterday`,
/// `Sunday, Dec 13`, or `Dec 13, 2025` outside the current year.
String formatDayHeader(DateTime day, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final date = DateUtils.dateOnly(day);
  final diff = today.difference(date).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (date.year != today.year) return DateFormat.yMMMd().format(date);
  return DateFormat('EEEE, MMM d').format(date);
}

/// Tight trip date range: `Nov 20 – 23`, `Nov 28 – Dec 2`, with the year
/// appended (`Jun 2 – 9, 2025`) only outside the current year. A single
/// bound renders as one date. Null when neither is set.
String? formatCompactDateRange(
  String? startDate,
  String? endDate, {
  DateTime? now,
}) {
  final start = _tryParseDate(startDate);
  final end = _tryParseDate(endDate);
  if (start == null && end == null) return null;
  final year = (now ?? DateTime.now()).year;
  String withYear(String label, DateTime date) =>
      date.year == year ? label : '$label, ${date.year}';
  if (start == null || end == null || DateUtils.isSameDay(start, end)) {
    final date = (start ?? end)!;
    return withYear(DateFormat.MMMd().format(date), date);
  }
  if (start.year != end.year) {
    return '${DateFormat.yMMMd().format(start)} – '
        '${DateFormat.yMMMd().format(end)}';
  }
  final endLabel = start.month == end.month
      ? DateFormat.d().format(end)
      : DateFormat.MMMd().format(end);
  return withYear('${DateFormat.MMMd().format(start)} – $endLabel', end);
}

/// "Jordan", "Jordan and Priya", "Jordan, Priya and Maya",
/// "Jordan, Priya and 3 others".
String joinNames(List<String> names) {
  if (names.isEmpty) return '';
  if (names.length == 1) return names.first;
  if (names.length <= 3) {
    return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  }
  return '${names[0]}, ${names[1]} and ${names.length - 2} others';
}

/// "Three" for 3, up to ten; digits after that.
String numberWord(int n, {bool capitalized = true}) {
  const words = [
    'zero',
    'one',
    'two',
    'three',
    'four',
    'five',
    'six',
    'seven',
    'eight',
    'nine',
    'ten',
  ];
  if (n < 0 || n >= words.length) return '$n';
  final word = words[n];
  return capitalized ? '${word[0].toUpperCase()}${word.substring(1)}' : word;
}
