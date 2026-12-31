const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const weekDays = [
  'MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', //
  'FRIDAY', 'SATURDAY', 'SUNDAY',
];

/// The API sends money as a number in some places and as text in others.
double toNum(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}') ?? 0;
}

/// 125000.5 -> ₹1,25,000.50
String money(Object? value) {
  final amount = toNum(value);
  final parts = amount.abs().toStringAsFixed(2).split('.');
  var whole = parts[0];
  var tail = '';
  if (whole.length > 3) {
    tail = ',${whole.substring(whole.length - 3)}';
    whole = whole.substring(0, whole.length - 3);
    while (whole.length > 2) {
      tail = ',${whole.substring(whole.length - 2)}$tail';
      whole = whole.substring(0, whole.length - 2);
    }
  }
  final paise = parts[1] == '00' ? '' : '.${parts[1]}';
  return '${amount < 0 ? '-' : ''}₹$whole$tail$paise';
}

DateTime today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// Moves by calendar days, so clock changes cannot shift the date.
DateTime addDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

String _two(int n) => n.toString().padLeft(2, '0');

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

String longDate(DateTime d) =>
    '${titleCase(weekDays[d.weekday - 1]).substring(0, 3)}, ${shortDate(d)}';

String monthName(int month) => _months[month - 1];

DateTime? parseDate(Object? value) =>
    value == null ? null : DateTime.tryParse('$value');

String showDate(Object? value) {
  final d = parseDate(value);
  return d == null ? '–' : shortDate(d);
}

String titleCase(String text) => text
    .toLowerCase()
    .split(RegExp(r'[_\s]+'))
    .where((w) => w.isNotEmpty)
    .map((w) => w[0].toUpperCase() + w.substring(1))
    .join(' ');

/// "Mon, Thu" for the opening days of a bazaar.
String daysText(List<String> days) {
  if (days.isEmpty) return 'Days not set';
  if (days.length == 7) return 'Every day';
  return days.map((d) => titleCase(d).substring(0, 3)).join(', ');
}

/// "Vinod" when one person has every day, or "Vinod (Mon), Anil (Thu, Sat)".
String caretakersText(List<String> days, Map<String, String> caretakers) {
  final byPerson = <String, List<String>>{};
  for (final day in weekDays) {
    final person = caretakers[day];
    if (person != null) byPerson.putIfAbsent(person, () => []).add(day);
  }
  if (byPerson.length == 1 && days.every(caretakers.containsKey)) {
    return byPerson.keys.first;
  }
  return byPerson.entries
      .map((e) => '${e.key} (${daysText(e.value)})')
      .join(', ');
}
