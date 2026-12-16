import 'package:flutter/material.dart';

import 'app_theme.dart';

/// iOS-style grouped list section: optional header above, rows on a rounded
/// `surface` card with hairline separators inset to the text, optional footer.
class GroupedSection extends StatelessWidget {
  final String? header;

  /// Widget on the right of the header (e.g. a "See all" button).
  final Widget? headerTrailing;
  final List<Widget> children;
  final String? footer;

  /// Where separators start, measured from the card's left edge.
  final double separatorIndent;
  final EdgeInsetsGeometry margin;

  const GroupedSection({
    super.key,
    this.header,
    this.headerTrailing,
    required this.children,
    this.footer,
    this.separatorIndent = 16,
    this.margin = const EdgeInsets.fromLTRB(16, 0, 16, 24),
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: 0.5,
            thickness: 0.5,
            indent: separatorIndent,
            color: colors.separator,
          ),
        );
      }
      rows.add(children[i]);
    }
    return Padding(
      padding: margin,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null || headerTrailing != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      header ?? '',
                      style: sectionHeaderStyle(context),
                    ),
                  ),
                  ?headerTrailing,
                ],
              ),
            ),
          Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: rows,
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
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

/// One row in a [GroupedSection]: leading, title/subtitle, trailing value,
/// optional chevron. 44pt min height (more with a subtitle).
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
        constraints: const BoxConstraints(minHeight: 44),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            subtitle == null ? 11 : 10,
            chevron ? 10 : 16,
            subtitle == null ? 11 : 10,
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
                        color: titleColor ?? colors.text,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: subtitleMaxLines,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 15, color: colors.text2),
                      ),
                    ],
                  ],
                ),
              ),
              if (value != null) ...[
                const SizedBox(width: 8),
                Text(
                  value!,
                  style: TextStyle(
                    fontSize: 17,
                    color: valueColor ?? colors.text2,
                    fontFeatures: kTabularFigures,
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

/// Settings-style rounded square with a white glyph.
class IconTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const IconTile({
    super.key,
    required this.icon,
    required this.color,
    this.size = 30,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.23),
      ),
      child: Icon(icon, size: size * 0.62, color: Colors.white),
    );
  }
}

/// Large-title page scaffold: collapsing 32pt title, content as slivers or a
/// plain list of widgets.
class LargeTitleScaffold extends StatelessWidget {
  final String title;
  final List<Widget> actions;
  final List<Widget> children;
  final Widget? floatingActionButton;
  final Widget? bottomBar;
  final Future<void> Function()? onRefresh;

  const LargeTitleScaffold({
    super.key,
    required this.title,
    this.actions = const [],
    required this.children,
    this.floatingActionButton,
    this.bottomBar,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    Widget scroll = CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverAppBar.large(
          title: Text(title),
          centerTitle: false,
          actions: actions,
        ),
        SliverList.list(children: children),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
    if (onRefresh != null) {
      scroll = RefreshIndicator(onRefresh: onRefresh!, child: scroll);
    }
    return Scaffold(
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomBar,
      body: scroll,
    );
  }
}
