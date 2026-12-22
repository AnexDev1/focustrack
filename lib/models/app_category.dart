enum AppCategory {
  work,
  development,
  communication,
  entertainment,
  social,
  gaming,
  design,
  productivity,
  browser,
  system,
  other,
}

extension AppCategoryExtension on AppCategory {
  String get displayName {
    switch (this) {
      case AppCategory.work:
        return 'Work';
      case AppCategory.development:
        return 'Development';
      case AppCategory.communication:
        return 'Communication';
      case AppCategory.entertainment:
        return 'Entertainment';
      case AppCategory.social:
        return 'Social';
      case AppCategory.gaming:
        return 'Gaming';
      case AppCategory.design:
        return 'Design';
      case AppCategory.productivity:
        return 'Productivity';
      case AppCategory.browser:
        return 'Browser';
      case AppCategory.system:
        return 'System';
      case AppCategory.other:
        return 'Other';
    }
  }

  /// Whether time here counts towards the focus score, goal and streak.
  /// Browsers don't: without the site we can't tell work from play.
  bool get isProductive => switch (this) {
    AppCategory.work ||
    AppCategory.development ||
    AppCategory.design ||
    AppCategory.productivity => true,
    _ => false,
  };

  static final _cache = <String, AppCategory>{};

  /// Categories the user picked themselves, by lower-case app name.
  static Map<String, AppCategory> overrides = const {};

  static AppCategory fromAppName(String appName) =>
      overrides[appName.trim().toLowerCase()] ??
      _cache.putIfAbsent(appName.trim().toLowerCase(), () {
        final name = appName.trim().toLowerCase();
        // Only the desktop itself, not Telegram Desktop or Docker Desktop.
        if (name == 'desktop') return AppCategory.system;
        for (final (category, pattern) in _rules) {
          if (pattern.hasMatch(name)) return category;
        }
        return AppCategory.other;
      });

  /// First match wins. Keywords match whole words only, so "word" doesn't
  /// claim 1Password and "git" doesn't claim Digital Clock.
  static final List<(AppCategory, RegExp)> _rules = [
    for (final (category, words) in _keywords)
      (
        category,
        RegExp(
          '(?<![a-z0-9])(?:${words.map(RegExp.escape).join('|')})(?![a-z0-9])',
        ),
      ),
  ];

  static const List<(AppCategory, List<String>)> _keywords = [
    (
      AppCategory.system,
      [
        'file explorer',
        'files',
        'file manager',
        'task manager',
        'settings',
        'control panel',
        'calculator',
        'clock',
        'registry editor',
        'remote desktop',
        'remote desktop connection',
        'snipping tool',
        '1password',
        'bitwarden',
        'launcher',
        '7-zip',
      ],
    ),
    (
      AppCategory.development,
      [
        'visual studio',
        'visual studio code',
        'code',
        'vscodium',
        'cursor',
        'antigravity',
        'windsurf',
        'zed',
        'terminal',
        'git',
        'git bash',
        'github',
        'github desktop',
        'gitlab',
        'android studio',
        'intellij',
        'intellij idea',
        'pycharm',
        'webstorm',
        'phpstorm',
        'rider',
        'clion',
        'goland',
        'datagrip',
        'sublime text',
        'notepad++',
        'powershell',
        'command prompt',
        'postman',
        'docker',
        'docker desktop',
        'filezilla',
        'putty',
        'winscp',
        'termux',
        'claude code',
      ],
    ),
    (
      AppCategory.entertainment,
      [
        'spotify',
        'music',
        'video',
        'videos',
        'vlc',
        'media player',
        'foobar2000',
        'netflix',
        'youtube',
        'twitch',
        'plex',
        'prime video',
        'disney+',
        'movies',
        'podcasts',
      ],
    ),
    (
      AppCategory.communication,
      [
        'telegram',
        'ayugram',
        '64gram',
        'slack',
        'discord',
        'teams',
        'zoom',
        'meet',
        'skype',
        'signal',
        'whatsapp',
        'messenger',
        'viber',
        'imo',
        'thunderbird',
        'outlook',
        'gmail',
        'mail',
        'messages',
        'phone',
        'contacts',
      ],
    ),
    (
      AppCategory.social,
      [
        'twitter',
        'facebook',
        'instagram',
        'reddit',
        'tiktok',
        'snapchat',
        'linkedin',
        'pinterest',
        'threads',
      ],
    ),
    (
      AppCategory.gaming,
      [
        'steam',
        'game',
        'games',
        'epic games',
        'gog galaxy',
        'battle.net',
        'blizzard',
        'xbox',
        'minecraft',
        'roblox',
        'valorant',
      ],
    ),
    (
      AppCategory.design,
      [
        'figma',
        'photoshop',
        'illustrator',
        'after effects',
        'premiere',
        'premiere pro',
        'gimp',
        'inkscape',
        'blender',
        'canva',
        'lightroom',
        'davinci resolve',
      ],
    ),
    (
      AppCategory.productivity,
      [
        'notion',
        'obsidian',
        'trello',
        'todoist',
        'asana',
        'clickup',
        'jira',
        'calendar',
        'keep',
        'keep notes',
        'drive',
        'onenote',
        'evernote',
        'planner',
        'notes',
        'claude',
        'chatgpt',
      ],
    ),
    (
      AppCategory.browser,
      [
        'chrome',
        'chromium',
        'firefox',
        'safari',
        'edge',
        'opera',
        'brave',
        'vivaldi',
        'librewolf',
        'browser',
        'internet explorer',
      ],
    ),
    (
      AppCategory.work,
      [
        'office',
        'excel',
        'word',
        'powerpoint',
        'access',
        'sheets',
        'docs',
        'slides',
        'acrobat',
        'libreoffice',
      ],
    ),
    (AppCategory.system, ['notepad', 'paint']),
  ];
}

class AppStats {
  final String appName;
  final int totalTimeMs;
  final int sessionCount;
  final AppCategory category;
  final DateTime? lastUsed;

  AppStats({
    required this.appName,
    required this.totalTimeMs,
    required this.sessionCount,
    required this.category,
    this.lastUsed,
  });

  String get formattedTime {
    final hours = totalTimeMs ~/ (1000 * 60 * 60);
    final minutes = (totalTimeMs % (1000 * 60 * 60)) ~/ (1000 * 60);

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    } else {
      return '${minutes}m';
    }
  }

  double get hours => totalTimeMs / (1000 * 60 * 60);
}
