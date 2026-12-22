import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focustrack/design/icons.dart';
import 'package:focustrack/design/tokens.dart';
import 'package:focustrack/models/usage_group.dart';

/// A soft card that holds one topic.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.card),
  });

  @override
  Widget build(BuildContext context) => Material(
    color: context.colors.surface,
    borderRadius: Corner.card,
    clipBehavior: Clip.antiAlias,
    child: Padding(padding: padding, child: child),
  );
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? hint;
  final Widget? trailing;
  const SectionTitle(this.title, {super.key, this.hint, this.trailing});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: context.text.heading),
            ),
            if (hint != null) Text(hint!, style: context.text.caption),
          ],
        ),
      ),
      ?trailing,
    ],
  );
}

/// The colour key for a group. Always shown next to the group's name.
class GroupMark extends StatelessWidget {
  final UsageGroup group;
  const GroupMark(this.group, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: context.colors.group(group),
      borderRadius: const BorderRadius.all(Corner.mark),
    ),
  );
}

/// A choice between a few options, all visible.
class Segmented<T> extends StatelessWidget {
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;
  const Segmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.ink.withValues(alpha: 0.07),
        borderRadius: Corner.control,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in options.entries)
            Semantics(
              button: true,
              selected: e.key == value,
              child: InkWell(
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                onTap: () => onChanged(e.key),
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.curve,
                  constraints: const BoxConstraints(minHeight: 32),
                  padding: const EdgeInsets.symmetric(horizontal: Space.m),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: e.key == value
                        ? c.segment
                        : c.segment.withValues(alpha: 0),
                    borderRadius: const BorderRadius.all(Radius.circular(8)),
                  ),
                  child: Text(
                    e.value,
                    style: context.text.body.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: e.key == value ? c.ink : c.inkMuted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A bar from zero to one.
class ProgressBar extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  final Color? track;
  const ProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 6,
    this.track,
  });

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(height / 2),
    child: ColoredBox(
      color: track ?? context.colors.raised,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: value.isFinite ? value.clamp(0.0, 1.0) : 0.0),
          duration: Motion.of(context, Motion.normal),
          curve: Motion.curve,
          builder: (_, v, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: v,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(height / 2),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A supporting number with its name.
class Figure extends StatelessWidget {
  final String label;
  final String value;
  const Figure(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: context.text.caption),
        const SizedBox(height: 2),
        Text(value, style: context.text.figure),
      ],
    ),
  );
}

class EmptyState extends StatelessWidget {
  final String title;
  final String message;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.action,
  });

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: Space.xl),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: context.text.heading,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: Space.xs),
            Text(
              message,
              style: context.text.muted,
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[const SizedBox(height: Space.l), action!],
          ],
        ),
      ),
    ),
  );
}

/// One line in a settings list.
class SettingRow extends StatelessWidget {
  final String title;
  final String? detail;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  const SettingRow({
    super.key,
    required this.title,
    this.detail,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.card,
        vertical: Space.m,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.body.copyWith(
                    fontWeight: FontWeight.w500,
                    color: danger ? context.colors.bad : null,
                  ),
                ),
                if (detail != null) Text(detail!, style: context.text.caption),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: Space.l), trailing!],
          if (onTap != null && !danger)
            Padding(
              padding: const EdgeInsets.only(left: Space.s),
              child: Icon(
                AppIcons.forward,
                size: 18,
                color: context.colors.inkFaint,
              ),
            ),
        ],
      ),
    ),
  );
}

/// A titled group of [SettingRow]s.
class SettingGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const SettingGroup({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.s),
          child: SectionTitle(title),
        ),
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, child) in children.indexed) ...[
                if (i > 0)
                  Divider(height: 1, thickness: 1, color: context.colors.line),
                child,
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// Shows loaded data, and keeps showing the last data while new data loads,
/// so nothing flashes when the day or range changes.
class Loaded<T> extends StatefulWidget {
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback? onRetry;
  const Loaded(this.value, {super.key, required this.builder, this.onRetry});

  @override
  State<Loaded<T>> createState() => _LoadedState<T>();
}

class _LoadedState<T> extends State<Loaded<T>> {
  T? _last;

  @override
  Widget build(BuildContext context) {
    if (widget.value.hasValue) _last = widget.value.requireValue;
    if (widget.value.hasError && !widget.value.isLoading) {
      return EmptyState(
        title: "Couldn't load your activity",
        message: '${widget.value.error}',
        action: widget.onRetry == null
            ? null
            : OutlinedButton(
                onPressed: widget.onRetry,
                child: const Text('Try again'),
              ),
      );
    }
    final data = _last;
    if (data == null) return const SizedBox(height: 240);
    return widget.builder(data);
  }
}

/// What sits in the top right corner of every screen on a phone.
class ScreenCorner extends InheritedWidget {
  final Widget corner;
  const ScreenCorner({super.key, required this.corner, required super.child});

  static Widget? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ScreenCorner>()?.corner;

  @override
  bool updateShouldNotify(ScreenCorner old) => old.corner != corner;
}

/// The scrolling frame every screen sits in.
class ScreenBody extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final List<Widget> children;
  final double maxWidth;
  final Future<void> Function()? onRefresh;
  const ScreenBody({
    super.key,
    required this.title,
    this.trailing,
    required this.children,
    this.maxWidth = 1160,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < Breakpoint.phone;
    final side = phone ? Space.l : Space.xxl;
    final corner = ScreenCorner.maybeOf(context);
    final heading = Semantics(
      header: true,
      child: Text(title, style: context.text.title),
    );
    final list = ListView(
      // The last card can be scrolled clear of the floating bar.
      padding: EdgeInsets.fromLTRB(
        side,
        phone ? Space.l : 28,
        side,
        phone ? 116 + MediaQuery.viewPaddingOf(context).bottom : 40,
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (corner != null) ...[
                  Row(
                    children: [
                      Expanded(child: heading),
                      corner,
                    ],
                  ),
                  if (trailing != null) ...[
                    const SizedBox(height: Space.s),
                    Align(alignment: Alignment.centerLeft, child: trailing),
                  ],
                ] else
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: Space.l,
                    runSpacing: Space.m,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Align(
                          widthFactor: 1,
                          heightFactor: 1,
                          alignment: Alignment.centerLeft,
                          child: heading,
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                const SizedBox(height: Space.xl),
                ...children,
              ],
            ),
          ),
        ),
      ],
    );
    return SafeArea(
      bottom: false,
      child: onRefresh == null
          ? list
          : RefreshIndicator(
              color: context.colors.accentText,
              backgroundColor: context.colors.surface,
              onRefresh: onRefresh!,
              child: list,
            ),
    );
  }
}

/// A sheet on phones, a dialog on a PC. [builder] draws the padded contents.
Future<T?> showPanel<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  double width = 460,
  EdgeInsets padding = const EdgeInsets.all(Space.xl),
}) {
  if (MediaQuery.sizeOf(context).width < Breakpoint.phone) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => SingleChildScrollView(
        // Stays above the keyboard.
        padding: padding.copyWith(
          top: 0,
          bottom: padding.bottom + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: builder(ctx),
      ),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width, maxHeight: 680),
        child: SingleChildScrollView(padding: padding, child: builder(ctx)),
      ),
    ),
  );
}

Future<T?> showChoice<T>(
  BuildContext context, {
  required String title,
  required Map<T, String> options,
  required T selected,
}) {
  return showPanel<T>(
    context,
    width: 360,
    padding: EdgeInsets.zero,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, Space.l, Space.xl, 8),
          child: Text(title, style: ctx.text.heading.copyWith(fontSize: 17)),
        ),
        for (final e in options.entries)
          Semantics(
            selected: e.key == selected,
            child: InkWell(
              onTap: () => Navigator.pop(ctx, e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.xl,
                  vertical: Space.m,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.value,
                        style: e.key == selected
                            ? ctx.text.bodyStrong
                            : ctx.text.body,
                      ),
                    ),
                    if (e.key == selected)
                      Icon(
                        AppIcons.check,
                        size: 18,
                        color: ctx.colors.accentText,
                      ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: Space.l),
      ],
    ),
  );
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        // The fixed width is for PCs; phones use the full width.
        width: MediaQuery.sizeOf(context).width < 460
            ? MediaQuery.sizeOf(context).width - 32
            : null,
      ),
    );
}

void copyText(BuildContext context, String text) {
  Clipboard.setData(ClipboardData(text: text));
  showMessage(context, 'Copied $text');
}
