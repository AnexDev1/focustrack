import 'package:flutter/material.dart';
import 'package:focustrack/models/usage_group.dart';

/// Spacing scale. See DESIGN.md.
abstract final class Space {
  static const double xs = 4, s = 8, m = 12, l = 16, xl = 24, xxl = 32;

  /// Inside every card, so text lines up from one card to the next.
  static const double card = 20;
}

abstract final class Corner {
  static const card = BorderRadius.all(Radius.circular(26));
  static const control = BorderRadius.all(Radius.circular(16));
  static const mark = Radius.circular(5);
}

abstract final class Motion {
  static const fast = Duration(milliseconds: 120);
  static const normal = Duration(milliseconds: 220);
  static const curve = Curves.easeOutCubic;

  /// [duration], or nothing when the system asks for reduced motion.
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

abstract final class Breakpoint {
  static const double phone = 640, sidebar = 960;
}

/// Colours by role. Read them with `context.colors`.
class FtColors extends ThemeExtension<FtColors> {
  /// [frame] is the sidebar and title bar around the page.
  final Color frame, canvas, surface, raised, line;
  final Color ink, inkMuted, inkFaint;
  final Color accent, onAccent, accentText, accentWash;
  final Color good, warning, bad;
  final Map<UsageGroup, Color> groups;

  const FtColors({
    required this.frame,
    required this.canvas,
    required this.surface,
    required this.raised,
    required this.line,
    required this.ink,
    required this.inkMuted,
    required this.inkFaint,
    required this.accent,
    required this.onAccent,
    required this.accentText,
    required this.accentWash,
    required this.good,
    required this.warning,
    required this.bad,
    required this.groups,
  });

  static const light = FtColors(
    frame: Color(0xFFE9EDF6),
    canvas: Color(0xFFF1F3F8),
    surface: Color(0xFFFFFFFF),
    raised: Color(0xFFECEEF4),
    line: Color(0xFFE6E8EE),
    ink: Color(0xFF15181E),
    inkMuted: Color(0xFF515865),
    inkFaint: Color(0xFF5F6673),
    accent: Color(0xFF3346C0),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFF3346C0),
    accentWash: Color(0xFFE9ECFA),
    good: Color(0xFF1B7446),
    warning: Color(0xFF8F5A00),
    bad: Color(0xFFB3261E),
    groups: {
      UsageGroup.work: Color(0xFF3346C0),
      UsageGroup.communication: Color(0xFF1F9BBA),
      UsageGroup.browsing: Color(0xFFBE7C1C),
      UsageGroup.leisure: Color(0xFF9E174B),
      UsageGroup.other: Color(0xFF8B929E),
    },
  );

  static const dark = FtColors(
    frame: Color(0xFF101B30),
    canvas: Color(0xFF0B0E16),
    surface: Color(0xFF17191F),
    raised: Color(0xFF2A2D36),
    line: Color(0xFF282B33),
    ink: Color(0xFFECEEF1),
    inkMuted: Color(0xFFABB2BC),
    inkFaint: Color(0xFF8D95A0),
    accent: Color(0xFF516CE9),
    onAccent: Color(0xFFFFFFFF),
    accentText: Color(0xFF93A5FF),
    accentWash: Color(0xFF20263F),
    good: Color(0xFF4CC38A),
    warning: Color(0xFFE5A83B),
    bad: Color(0xFFF2786D),
    groups: {
      UsageGroup.work: Color(0xFF516CE9),
      UsageGroup.communication: Color(0xFF37ABCA),
      UsageGroup.browsing: Color(0xFFD58800),
      UsageGroup.leisure: Color(0xFFCF386B),
      UsageGroup.other: Color(0xFF747C87),
    },
  );

  Color group(UsageGroup g) => groups[g]!;

  /// The chosen option in a segmented control: always the lighter layer.
  Color get segment => canvas.computeLuminance() > 0.5
      ? surface
      : Color.lerp(raised, ink, 0.14)!;

  @override
  FtColors copyWith() => this;

  @override
  FtColors lerp(FtColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return FtColors(
      frame: mix(frame, other.frame),
      canvas: mix(canvas, other.canvas),
      surface: mix(surface, other.surface),
      raised: mix(raised, other.raised),
      line: mix(line, other.line),
      ink: mix(ink, other.ink),
      inkMuted: mix(inkMuted, other.inkMuted),
      inkFaint: mix(inkFaint, other.inkFaint),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      accentText: mix(accentText, other.accentText),
      accentWash: mix(accentWash, other.accentWash),
      good: mix(good, other.good),
      warning: mix(warning, other.warning),
      bad: mix(bad, other.bad),
      groups: {
        for (final g in UsageGroup.values) g: mix(group(g), other.group(g)),
      },
    );
  }
}

/// The coloured tiles. White text on both ends of each has at least 4.5:1.
enum TileTone {
  time(Color(0xFF3F62DB), Color(0xFF2A3FB8)),
  sleep(Color(0xFF5542B8), Color(0xFF2C2174)),
  move(Color(0xFF2E8040), Color(0xFF1C6238)),
  rest(Color(0xFFBA5316), Color(0xFF9C3D12)),
  body(Color(0xFFC03377), Color(0xFF8E2168)),
  guard(Color(0xFF7D46C4), Color(0xFF512A98)),
  trend(Color(0xFF15788A), Color(0xFF0E5470));

  final Color from, to;
  const TileTone(this.from, this.to);
}

/// Text styles by role, already coloured for the theme.
class FtText {
  final FtColors _c;
  const FtText(this._c);

  static const _tabular = [FontFeature.tabularFigures()];

  TextStyle get display => TextStyle(
    fontSize: 50,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.5,
    color: _c.ink,
    fontFeatures: _tabular,
  );
  TextStyle get title => TextStyle(
    fontSize: 28,
    height: 1.25,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
    color: _c.ink,
  );
  TextStyle get figure => TextStyle(
    letterSpacing: 0,
    fontSize: 19,
    height: 1.3,
    fontWeight: FontWeight.w700,
    color: _c.ink,
    fontFeatures: _tabular,
  );
  TextStyle get heading => TextStyle(
    letterSpacing: 0,
    fontSize: 15,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: _c.ink,
  );
  TextStyle get body =>
      TextStyle(fontSize: 14, height: 1.45, letterSpacing: 0, color: _c.ink);
  TextStyle get bodyStrong => body.copyWith(fontWeight: FontWeight.w600);
  TextStyle get muted => body.copyWith(color: _c.inkMuted);
  TextStyle get caption => TextStyle(
    fontSize: 12.5,
    height: 1.4,
    letterSpacing: 0,
    color: _c.inkFaint,
  );
  TextStyle get duration =>
      body.copyWith(fontWeight: FontWeight.w600, fontFeatures: _tabular);
}

extension DesignContext on BuildContext {
  FtColors get colors => Theme.of(this).extension<FtColors>()!;
  FtText get text => FtText(colors);
}
