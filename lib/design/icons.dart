import 'package:flutter/widgets.dart';

/// The app's icons, from Phosphor (MIT, see assets/fonts). Outlined by
/// default; `filled` ones mark the chosen tab and a lock that is on.
///
/// The fonts are bundled directly because the phosphor_flutter package doesn't
/// build with current Flutter. Codes are listed on phosphoricons.com.
abstract final class AppIcons {
  static const _line = 'Phosphor', _fill = 'PhosphorFill';

  static const today = IconData(0xe19a, fontFamily: _line);
  static const todayFilled = IconData(0xe19a, fontFamily: _fill);
  static const trends = IconData(0xe150, fontFamily: _line);
  static const trendsFilled = IconData(0xe150, fontFamily: _fill);
  static const apps = IconData(0xe464, fontFamily: _line);
  static const appsFilled = IconData(0xe464, fontFamily: _fill);
  static const health = IconData(0xe2ac, fontFamily: _line);
  static const healthFilled = IconData(0xe2ac, fontFamily: _fill);
  static const blocker = IconData(0xe40c, fontFamily: _line);
  static const blockerFilled = IconData(0xe40c, fontFamily: _fill);
  static const settings = IconData(0xe272, fontFamily: _line);
  static const settingsFilled = IconData(0xe272, fontFamily: _fill);

  static const back = IconData(0xe138, fontFamily: _line);
  static const forward = IconData(0xe13a, fontFamily: _line);
  static const search = IconData(0xe30c, fontFamily: _line);
  static const play = IconData(0xe3d0, fontFamily: _fill);
  static const pause = IconData(0xe39e, fontFamily: _fill);
  static const add = IconData(0xe3d4, fontFamily: _line);
  static const edit = IconData(0xe3b4, fontFamily: _line);
  static const block = IconData(0xe3de, fontFamily: _line);
  static const timer = IconData(0xe492, fontFamily: _line);
  static const warning = IconData(0xe4e0, fontFamily: _line);
  static const person = IconData(0xe4c2, fontFamily: _line);
  static const copy = IconData(0xe1ca, fontFamily: _line);
  static const phone = IconData(0xe1e0, fontFamily: _line);
  static const computer = IconData(0xe560, fontFamily: _line);
  static const locked = IconData(0xe2fa, fontFamily: _fill);
  static const lock = IconData(0xe2fa, fontFamily: _line);
  static const unlocked = IconData(0xe306, fontFamily: _line);
  static const check = IconData(0xe182, fontFamily: _line);
  static const checkCircle = IconData(0xe184, fontFamily: _fill);
  static const circle = IconData(0xe18a, fontFamily: _line);
  static const up = IconData(0xe08e, fontFamily: _line);
  static const down = IconData(0xe03e, fontFamily: _line);
  static const refresh = IconData(0xe094, fontFamily: _line);
  static const moon = IconData(0xe330, fontFamily: _fill);
  static const walk = IconData(0xe73a, fontFamily: _fill);
  static const rest = IconData(0xe1c2, fontFamily: _fill);
  static const heart = IconData(0xe2a8, fontFamily: _fill);
}
