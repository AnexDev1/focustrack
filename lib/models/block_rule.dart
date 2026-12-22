/// When an app is blocked.
enum BlockWhen { always, limit, hours }

/// One blocked app. On Android [id] is the package name; on a PC it is the
/// app's name in lower case, as the tracker reports it.
class BlockRule {
  final String id;
  final String name;
  final BlockWhen when;

  /// Minutes allowed each day, for [BlockWhen.limit].
  final int limitMinutes;

  /// Minutes since midnight, for [BlockWhen.hours]. An end before the start
  /// runs past midnight.
  final int from, to;

  /// Weekdays [from] falls on, 1 = Monday, for [BlockWhen.hours].
  final Set<int> days;

  const BlockRule({
    required this.id,
    required this.name,
    this.when = BlockWhen.always,
    this.limitMinutes = 60,
    this.from = 22 * 60,
    this.to = 7 * 60,
    this.days = const {1, 2, 3, 4, 5, 6, 7},
  });

  BlockRule forApp(String id, String name) => BlockRule(
    id: id,
    name: name,
    when: when,
    limitMinutes: limitMinutes,
    from: from,
    to: to,
    days: days,
  );

  /// Whether the app is blocked at [now], having been used for [usedMs] today.
  bool blocks(DateTime now, int usedMs) => switch (when) {
    BlockWhen.always => true,
    BlockWhen.limit => usedMs >= limitMinutes * 60000,
    BlockWhen.hours => _inHours(now),
  };

  bool _inHours(DateTime now) {
    final minute = now.hour * 60 + now.minute;
    final yesterday = now.weekday == 1 ? 7 : now.weekday - 1;
    if (from == to) return days.contains(now.weekday);
    if (from < to) {
      return days.contains(now.weekday) && minute >= from && minute < to;
    }
    return (days.contains(now.weekday) && minute >= from) ||
        (days.contains(yesterday) && minute < to);
  }

  /// Whether replacing this rule with [next] could only block more. Anything
  /// else needs the password once a lock is on.
  bool isTightenedBy(BlockRule next) {
    if (next.when == BlockWhen.always) return true;
    if (when != next.when) return false;
    return switch (when) {
      BlockWhen.always => true,
      BlockWhen.limit => next.limitMinutes <= limitMinutes,
      BlockWhen.hours =>
        next.from == from && next.to == to && next.days.containsAll(days),
    };
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'when': when.name,
    'limit': limitMinutes,
    'from': from,
    'to': to,
    'days': days.toList(),
  };

  factory BlockRule.fromJson(Map<String, dynamic> j) => BlockRule(
    id: j['id'] as String,
    name: j['name'] as String,
    when: BlockWhen.values.byName(j['when'] as String),
    limitMinutes: j['limit'] as int,
    from: j['from'] as int,
    to: j['to'] as int,
    days: {for (final d in j['days'] as List) d as int},
  );
}
