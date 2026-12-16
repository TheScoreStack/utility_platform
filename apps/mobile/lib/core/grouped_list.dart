import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';

/// Horizontal page margin for plain pages.
const double kPageGutter = 20;

/// A section on a plain page: optional 22pt heading, then rows straight on
/// the ground with hairlines inset to the text column (no rounded box).
///
/// [separatorIndent] is where hairlines start, from the screen's left edge:
/// 20 for rows without a leading widget, 20 + leading width + 12 otherwise.
class GroupedSection extends StatelessWidget {
  final String? header;

  /// Widget on the right of the header (e.g. a "See all" button).
  final Widget? headerTrailing;
  final List<Widget> children;
  final String? footer;
  final double separatorIndent;

  /// Draws a hairline under the last row too (the mockups do).
  final bool separatorAfterLast;

  /// 15pt semibold secondary header ("Sunday, Nov 23") instead of the 22pt
  /// section heading.
  final bool smallHeader;
  final EdgeInsetsGeometry margin;

  const GroupedSection({
    super.key,
    this.header,
    this.headerTrailing,
    required this.children,
    this.footer,
    this.separatorIndent = kPageGutter,
    this.separatorAfterLast = true,
    this.smallHeader = false,
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      rows.add(children[i]);
      if (i < children.length - 1 || separatorAfterLast) {
        rows.add(
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: separatorIndent,
            endIndent: kPageGutter,
            color: colors.separator,
          ),
        );
      }
    }
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null || headerTrailing != null)
            smallHeader
                ? DayHeader(header ?? '')
                : SectionHeading(header ?? '', trailing: headerTrailing),
          ...rows,
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                kPageGutter,
                8,
                kPageGutter,
                0,
              ),
              child: Text(
                footer!,
                style: TextStyle(fontSize: 13, color: colors.text2),
              ),
            ),
        ],
      ),
    );
  }
}

/// 22/28 bold sentence-case heading with an optional trailing widget.
class SectionHeading extends StatelessWidget {
  final String text;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  const SectionHeading(
    this.text, {
    super.key,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(kPageGutter, 26, kPageGutter, 4),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: sectionHeadingStyle(context)),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: moneyStyle(
                      size: 15,
                      weight: FontWeight.w400,
                      color: context.colors.text2,
                      height: 20 / 15,
                    ),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Day header in an expense list: 15/20 semibold secondary.
class DayHeader extends StatelessWidget {
  final String text;

  const DayHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(kPageGutter, 18, kPageGutter, 2),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          height: 20 / 15,
          fontWeight: FontWeight.w600,
          color: context.colors.text2,
        ),
      ),
    );
  }
}

/// One plain row: leading, title/subtitle, trailing value, optional chevron.
class GroupedRow extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;

  /// Trailing text value in secondary color ("3 people", "$12.00").
  final String? value;
  final Color? valueColor;

  /// Arbitrary trailing widget, shown after [value].
  final Widget? trailing;
  final bool chevron;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? titleColor;
  final int subtitleMaxLines;

  const GroupedRow({
    super.key,
    this.leading,
    required this.title,
    this.subtitle,
    this.value,
    this.valueColor,
    this.trailing,
    this.chevron = false,
    this.onTap,
    this.onLongPress,
    this.titleColor,
    this.subtitleMaxLines = 2,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: subtitle == null ? 48 : 60),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            kPageGutter,
            subtitle == null ? 12 : 10,
            chevron ? 14 : kPageGutter,
            subtitle == null ? 12 : 10,
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        height: 22 / 17,
                        color: titleColor ?? colors.text,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        maxLines: subtitleMaxLines,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          height: 20 / 15,
                          color: colors.text2,
                        ),
                      ),
                  ],
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 8),
                Text(
                  value!,
                  style: moneyStyle(
                    size: 17,
                    weight: FontWeight.w500,
                    color: valueColor ?? colors.text2,
                  ),
                ),
              ],
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              if (chevron) ...[
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: colors.text3,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Monochrome glyph on a [fill] rounded square (replaces round 1's colored
/// Settings-style tiles).
class IconTile extends StatelessWidget {
  final IconData icon;
  final double size;

  /// Ignored in round 2 (icons are monochrome); kept so call sites compile.
  final Color? color;

  const IconTile({super.key, required this.icon, this.color, this.size = 36});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.colors.fill,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(icon, size: size * 0.58, color: context.colors.ink),
    );
  }
}

/// Initial(s) in white on a person's identity color.
class PersonAvatar extends StatelessWidget {
  final String name;
  final Color color;
  final double size;

  /// Overrides the single first-letter initial (e.g. "SR" for a profile).
  final String? initials;

  const PersonAvatar({
    super.key,
    required this.name,
    required this.color,
    this.size = 36,
    this.initials,
  });

  static String initialOf(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return String.fromCharCode(trimmed.runes.first).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final label = initials ?? initialOf(name);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * (label.length > 1 ? 0.39 : 0.42),
          fontWeight: FontWeight.w600,
          height: 1,
        ),
      ),
    );
  }
}

/// Selection mark: ink-filled circle with a check, or an empty hairline
/// circle.
class CheckCircle extends StatelessWidget {
  final bool checked;
  final double size;

  const CheckCircle({super.key, required this.checked, this.size = 24});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: checked ? colors.ink : Colors.transparent,
        border: checked ? null : Border.all(color: colors.text3, width: 1.5),
      ),
      child: checked
          ? Icon(Icons.check_rounded, size: size * 0.62, color: colors.onInk)
          : null,
    );
  }
}

/// iOS-style segmented control: [fill] track, the selected segment raised
/// on the ground color (grey in dark) with a soft shadow.
class PlainSegmented<T> extends StatelessWidget {
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T>? onChanged;

  const PlainSegmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (option, label) in options)
            Semantics(
              button: true,
              selected: option == value,
              label: label,
              excludeSemantics: true,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onChanged == null ? null : () => onChanged!(option),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 28,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: option == value
                        ? (colors.isDark ? const Color(0xFF636366) : colors.bg)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    boxShadow: option == value && !colors.isDark
                        ? const [
                            BoxShadow(
                              color: Color(0x1F000000),
                              blurRadius: 2,
                              offset: Offset(0, 1),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: option == value
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: colors.text,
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

/// 40pt calendar tile on [fill]: month (10pt bold secondary caps) over day
/// (18pt rounded). Without a date it shows a calendar glyph.
class CalendarTile extends StatelessWidget {
  final DateTime? date;
  final double size;

  const CalendarTile({super.key, required this.date, this.size = 40});

  static const _months = [
    'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', //
    'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final day = date;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(10),
      ),
      child: day == null
          ? Icon(Icons.calendar_today_outlined, size: 20, color: colors.ink)
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  _months[day.month - 1],
                  style: TextStyle(
                    fontSize: 10,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    color: colors.text2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${day.day}',
                  style: moneyStyle(size: 18, height: 1, color: colors.text),
                ),
              ],
            ),
    );
  }
}

/// 40pt tile tinted with a money color at 14% holding a diagonal arrow:
/// ↗ money you owe (orange), ↙ money coming back to you (green).
class BalanceTile extends StatelessWidget {
  final bool youOwe;
  final double size;

  const BalanceTile({super.key, required this.youOwe, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final color = youOwe ? colors.owe : colors.owed;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        youOwe ? Icons.north_east_rounded : Icons.south_west_rounded,
        size: 22,
        color: color,
      ),
    );
  }
}

/// Two avatars overlapping ("Maya pays Jordan"): 36pt + 32pt with a ground
/// ring.
class AvatarPair extends StatelessWidget {
  final PersonAvatar first;
  final PersonAvatar second;

  const AvatarPair({super.key, required this.first, required this.second});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      height: 36,
      child: Stack(
        // The front avatar's ring hangs past the 52pt box, like the mockup.
        clipBehavior: Clip.none,
        children: [
          Positioned(left: 0, top: 0, child: first),
          Positioned(
            left: 20,
            top: 0,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: context.colors.bg,
                shape: BoxShape.circle,
              ),
              child: second,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ink-filled stadium button (black in light, white in dark): the primary
/// action on a screen.
class InkButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;
  final bool loading;

  const InkButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.height = 50,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onPressed != null && !loading;
    final fg = enabled ? colors.onInk : colors.text3;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: enabled ? colors.ink : colors.fill,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                }
              : null,
          highlightColor: colors.onInk.withValues(alpha: 0.12),
          child: SizedBox(
            height: height,
            child: Center(
              child: loading
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.text2,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (icon != null) ...[
                          Icon(icon, size: 20, color: fg, weight: 700),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fg,
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Secondary stadium button on the [fill] color with ink text.
class FillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final double height;
  final double fontSize;
  final EdgeInsetsGeometry padding;

  /// Overrides the fill (e.g. ground color on a fill card).
  final Color? background;

  /// Shrink to the label instead of filling the width.
  final bool compact;

  const FillButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.height = 44,
    this.fontSize = 17,
    this.padding = const EdgeInsets.symmetric(horizontal: 18),
    this.compact = false,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = onPressed == null ? colors.text3 : colors.ink;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: fontSize,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: background ?? colors.fill,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: SizedBox(
            height: height,
            child: Padding(
              padding: padding,
              child: compact ? content : Center(child: content),
            ),
          ),
        ),
      ),
    );
  }
}

/// 36pt (or [size]) circle on the [fill] color with an ink glyph: ⋯, search,
/// camera.
class FillCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final bool selected;

  const FillCircleButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.size = 36,
    this.iconSize = 20,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: selected ? colors.ink : colors.fill,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(
                icon,
                size: iconSize,
                color: selected ? colors.onInk : colors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// iOS-style back: chevron + label in ink.
class PlainBackButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const PlainBackButton({super.key, required this.label, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: 'Back to $label',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed ?? () => Navigator.of(context).maybePop(),
        child: SizedBox(
          height: 44,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chevron_left_rounded, size: 30, color: colors.ink),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 17, color: colors.ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plain page: 44pt nav row (back label + actions) pinned on the ground, a
/// 34pt large title that hands off to a small centered title once scrolled,
/// then the content.
class LargeTitleScaffold extends StatefulWidget {
  final String title;

  /// Secondary line under the title (15/20).
  final String? subtitle;
  final TextStyle? subtitleStyle;

  /// Widget on the right of the large title (home's profile avatar).
  final Widget? titleTrailing;

  /// Back label; defaults to a plain chevron when the route can pop.
  final String? backLabel;
  final List<Widget> actions;
  final List<Widget> children;

  /// False drops the nav row (home): the title sits under the status bar.
  final bool navBar;
  final Widget? floatingActionButton;
  final Widget? bottomBar;
  final Future<void> Function()? onRefresh;

  const LargeTitleScaffold({
    super.key,
    required this.title,
    this.subtitle,
    this.subtitleStyle,
    this.titleTrailing,
    this.backLabel,
    this.actions = const [],
    required this.children,
    this.navBar = true,
    this.floatingActionButton,
    this.bottomBar,
    this.onRefresh,
  });

  @override
  State<LargeTitleScaffold> createState() => _LargeTitleScaffoldState();
}

class _LargeTitleScaffoldState extends State<LargeTitleScaffold> {
  bool _collapsed = false;

  /// Room for the back chevron + label: as wide as the label needs, capped
  /// so a long trip name can't crowd out the collapsed title.
  double _backWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: widget.backLabel ?? '',
        style: const TextStyle(fontSize: 17),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = 6 + 30 + painter.width + 8;
    painter.dispose();
    final cap = MediaQuery.sizeOf(context).width * 0.5;
    return width.clamp(56.0, cap);
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    final collapsed = notification.metrics.pixels > 40;
    if (collapsed != _collapsed) setState(() => _collapsed = collapsed);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    final topInset = MediaQuery.paddingOf(context).top;

    final titleBlock = Padding(
      padding: EdgeInsets.fromLTRB(
        kPageGutter,
        widget.navBar ? 4 : topInset + 10,
        kPageGutter,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(widget.title, style: largeTitleStyle(context)),
              ),
              if (widget.titleTrailing != null) ...[
                const SizedBox(width: 12),
                widget.titleTrailing!,
              ],
            ],
          ),
          if (widget.subtitle != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                widget.subtitle!,
                style:
                    widget.subtitleStyle ??
                    TextStyle(
                      fontSize: 15,
                      height: 20 / 15,
                      color: colors.text2,
                    ),
              ),
            ),
        ],
      ),
    );

    Widget scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (widget.navBar)
          SliverAppBar(
            pinned: true,
            toolbarHeight: 44,
            automaticallyImplyLeading: false,
            backgroundColor: colors.bg,
            leadingWidth: _backWidth(context),
            leading: canPop
                ? Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: PlainBackButton(label: widget.backLabel ?? ''),
                    ),
                  )
                : null,
            centerTitle: true,
            title: AnimatedOpacity(
              opacity: _collapsed ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: Text(widget.title),
            ),
            actions: [...widget.actions, const SizedBox(width: 14)],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(0.5),
              child: AnimatedOpacity(
                opacity: _collapsed ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: Container(height: 0.5, color: colors.separator),
              ),
            ),
          ),
        SliverToBoxAdapter(child: titleBlock),
        SliverList.list(children: widget.children),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
    if (widget.onRefresh != null) {
      scroll = RefreshIndicator(
        onRefresh: widget.onRefresh!,
        edgeOffset: widget.navBar ? topInset + 44 : topInset,
        child: scroll,
      );
    }
    return Scaffold(
      floatingActionButton: widget.floatingActionButton,
      bottomNavigationBar: widget.bottomBar,
      body: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: scroll,
      ),
    );
  }
}

/// Pinned bottom action bar: ground background, top hairline, kept above
/// the home indicator.
class BottomActionBar extends StatelessWidget {
  final Widget child;

  const BottomActionBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: BoxDecoration(
        color: colors.bg,
        border: Border(top: BorderSide(color: colors.separator, width: 0.5)),
      ),
      padding: EdgeInsets.fromLTRB(
        kPageGutter,
        12,
        kPageGutter,
        bottom > 12 ? bottom : 12,
      ),
      child: child,
    );
  }
}
