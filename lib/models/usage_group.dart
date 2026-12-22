import 'package:focustrack/models/app_category.dart';

/// The five groups time is shown in. Categories are finer; colour isn't.
enum UsageGroup {
  work('Work'),
  communication('Communication'),
  browsing('Browsing'),
  leisure('Leisure'),
  other('Other');

  final String label;
  const UsageGroup(this.label);
}

extension CategoryGroup on AppCategory {
  UsageGroup get group => switch (this) {
    AppCategory.work ||
    AppCategory.development ||
    AppCategory.design ||
    AppCategory.productivity => UsageGroup.work,
    AppCategory.communication => UsageGroup.communication,
    AppCategory.browser => UsageGroup.browsing,
    AppCategory.entertainment ||
    AppCategory.social ||
    AppCategory.gaming => UsageGroup.leisure,
    AppCategory.system || AppCategory.other => UsageGroup.other,
  };
}
