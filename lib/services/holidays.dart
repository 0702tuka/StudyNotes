/// Japanese national holidays (国民の祝日), computed by rule so any year
/// works: fixed dates, Happy Monday, equinox approximations, substitute
/// holidays (振替休日) and citizens' holidays (国民の休日).
///
/// Equinox days use the standard approximation valid for 1980-2099:
///   spring: floor(20.8431 + 0.242194*(y-1980) - floor((y-1980)/4))
///   autumn: floor(23.2488 + 0.242194*(y-1980) - floor((y-1980)/4))
/// One-off holidays (imperial events, Olympic shifts in 2020/2021) are
/// not covered.

final _cache = <int, Map<String, String>>{};

String _key(DateTime d) => '${d.month}-${d.day}';

/// nth [weekday] of [month] in [year] (n starts at 1).
DateTime _nthWeekday(int year, int month, int weekday, int n) {
  final first = DateTime(year, month, 1);
  final delta = (weekday - first.weekday) % 7;
  return DateTime(year, month, 1 + delta + (n - 1) * 7);
}

int _springEquinoxDay(int y) =>
    (20.8431 + 0.242194 * (y - 1980) - ((y - 1980) ~/ 4)).floor();

int _autumnEquinoxDay(int y) =>
    (23.2488 + 0.242194 * (y - 1980) - ((y - 1980) ~/ 4)).floor();

/// Base holidays of [year] before substitute/citizens' rules.
/// Keys are 'month-day'.
Map<String, String> _baseHolidays(int year) {
  final map = <String, String>{};
  void add(DateTime d, String name) => map[_key(d)] = name;
  void fixed(int m, int d, String name) => add(DateTime(year, m, d), name);

  fixed(1, 1, '元日');
  add(_nthWeekday(year, 1, DateTime.monday, 2), '成人の日');
  fixed(2, 11, '建国記念の日');
  // 天皇誕生日: Feb 23 since 2020, Dec 23 until 2018, none in 2019.
  if (year >= 2020) fixed(2, 23, '天皇誕生日');
  if (year <= 2018) fixed(12, 23, '天皇誕生日');
  fixed(3, _springEquinoxDay(year), '春分の日');
  fixed(4, 29, '昭和の日');
  fixed(5, 3, '憲法記念日');
  fixed(5, 4, 'みどりの日');
  fixed(5, 5, 'こどもの日');
  add(_nthWeekday(year, 7, DateTime.monday, 3), '海の日');
  if (year >= 2016) fixed(8, 11, '山の日');
  add(_nthWeekday(year, 9, DateTime.monday, 3), '敬老の日');
  fixed(9, _autumnEquinoxDay(year), '秋分の日');
  add(_nthWeekday(year, 10, DateTime.monday, 2), 'スポーツの日');
  fixed(11, 3, '文化の日');
  fixed(11, 23, '勤労感謝の日');
  return map;
}

/// All holidays of [year] including 振替休日 and 国民の休日.
/// Keys are 'month-day', values are holiday names.
Map<String, String> japaneseHolidays(int year) {
  final cached = _cache[year];
  if (cached != null) return cached;
  final map = _baseHolidays(year);
  bool isHoliday(DateTime d) => d.year == year
      ? map.containsKey(_key(d))
      : _baseHolidays(d.year).containsKey(_key(d));

  // 国民の休日: a weekday sandwiched between two holidays.
  final citizens = <String>[];
  for (var m = 1; m <= 12; m++) {
    final daysInMonth = DateTime(year, m + 1, 0).day;
    for (var d = 1; d <= daysInMonth; d++) {
      final day = DateTime(year, m, d);
      if (day.weekday == DateTime.sunday || isHoliday(day)) continue;
      final prev = day.subtract(const Duration(days: 1));
      final next = day.add(const Duration(days: 1));
      if (isHoliday(prev) && isHoliday(next)) citizens.add(_key(day));
    }
  }
  for (final k in citizens) {
    map[k] = '国民の休日';
  }

  // 振替休日: a holiday on Sunday moves to the next non-holiday weekday.
  final substitutes = <DateTime>[];
  for (final entry in _baseHolidays(year).entries) {
    final parts = entry.key.split('-');
    final day = DateTime(year, int.parse(parts[0]), int.parse(parts[1]));
    if (day.weekday != DateTime.sunday) continue;
    var sub = day.add(const Duration(days: 1));
    while (isHoliday(sub) || map.containsKey(_key(sub))) {
      sub = sub.add(const Duration(days: 1));
    }
    if (sub.year == year) substitutes.add(sub);
  }
  for (final d in substitutes) {
    map[_key(d)] = '振替休日';
  }

  _cache[year] = map;
  return map;
}

/// Holiday name for [date], or null when it is not a holiday.
String? holidayName(DateTime date) => japaneseHolidays(date.year)[_key(date)];

bool isJapaneseHoliday(DateTime date) => holidayName(date) != null;
