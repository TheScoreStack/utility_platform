import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_theme.dart';
import '../../../core/grouped_list.dart';
import '../../../core/person_colors.dart';

String initialsFor(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) {
    return parts.first
        .substring(0, parts.first.length >= 2 ? 2 : 1)
        .toUpperCase();
  }
  return (parts.first[0] + parts.last[0]).toUpperCase();
}

/// A member's initial on their identity color ([PersonColors]): grey for
/// you, a stable per-trip color for everyone else.
class MemberAvatar extends StatelessWidget {
  final String memberId;
  final String displayName;
  final double radius;

  /// Two-letter initials (profile header) instead of the first letter.
  final bool fullInitials;

  const MemberAvatar({
    super.key,
    required this.memberId,
    required this.displayName,
    this.radius = 14,
    this.fullInitials = false,
  });

  @override
  Widget build(BuildContext context) {
    return PersonAvatar(
      name: displayName,
      color: PersonColors.of(memberId),
      size: radius * 2,
      initials: fullInitials
          ? initialsFor(displayName)
          : (PersonColors.isYou(memberId) ? 'Y' : null),
    );
  }
}

/// Tappable name chip used for item assignment: ink with a check when
/// selected, plain fill when not.
class MemberToggleChip extends StatelessWidget {
  final String memberId;
  final String displayName;
  final bool selected;
  final VoidCallback onTap;

  const MemberToggleChip({
    super.key,
    required this.memberId,
    required this.displayName,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return FilterChip(
      selected: selected,
      showCheckmark: true,
      onSelected: (_) {
        HapticFeedback.selectionClick();
        onTap();
      },
      label: Text(displayName),
      labelStyle: TextStyle(
        fontSize: 15,
        color: selected ? colors.onInk : colors.text,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
      ),
      selectedColor: colors.ink,
      checkmarkColor: colors.onInk,
      backgroundColor: colors.fill,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}
