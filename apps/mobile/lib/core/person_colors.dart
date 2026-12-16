import 'package:flutter/material.dart';

import '../models/models.dart';

/// Person identity colors for avatars (white initial on the fill).
///
/// "You" is always neutral grey; everyone else gets a stable color from
/// their position in the trip's member list (join order, current user
/// skipped), so the same trip always paints Jordan the same purple on the
/// trip screen, the add-expense sheet and settle up. People seen outside a
/// trip fall back to a hash of their id.
abstract final class PersonColors {
  static const you = Color(0xFF636366);

  static const palette = <Color>[
    Color(0xFF5753D6), // indigo
    Color(0xFFC8326A), // raspberry
    Color(0xFF1F7A70), // teal
    Color(0xFFA15C00), // amber
    Color(0xFF2F6FB5), // blue
    Color(0xFF8A44B8), // violet
    Color(0xFF3F7D2C), // green
    Color(0xFFB0413E), // brick
  ];

  static final Map<String, Color> _assigned = {};
  static String? _currentUserId;

  /// Colors for every member of [summary], by member id.
  static Map<String, Color> forSummary(TripSummary summary) =>
      forMembers(summary.members, summary.currentUserId);

  static Map<String, Color> forMembers(
    List<TripMember> members,
    String currentUserId,
  ) {
    final indexed = [for (var i = 0; i < members.length; i++) (i, members[i])]
      ..sort((a, b) {
        final byDate = a.$2.createdAt.compareTo(b.$2.createdAt);
        return byDate != 0 ? byDate : a.$1.compareTo(b.$1);
      });
    final colors = <String, Color>{};
    var next = 0;
    for (final (_, member) in indexed) {
      if (member.memberId == currentUserId) {
        colors[member.memberId] = you;
      } else {
        colors[member.memberId] = palette[next % palette.length];
        next += 1;
      }
    }
    return colors;
  }

  /// Remembers [summary]'s colors so avatars that only know a member id
  /// (sheets, pushed screens) paint the same color.
  static void register(TripSummary summary) {
    _currentUserId = summary.currentUserId;
    _assigned.addAll(forSummary(summary));
  }

  /// Remembers who "you" are before any trip is loaded (home screen).
  static void registerCurrentUser(String userId) {
    if (userId.isNotEmpty) _currentUserId = userId;
  }

  /// Whether [memberId] is the signed-in user (avatars read "Y").
  static bool isYou(String memberId) =>
      memberId.isNotEmpty && memberId == _currentUserId;

  static Color of(String memberId) {
    if (memberId.isNotEmpty && memberId == _currentUserId) return you;
    return _assigned[memberId] ?? palette[_hash(memberId) % palette.length];
  }

  static int _hash(String value) {
    var hash = 0;
    for (final code in (value.isEmpty ? 'anon' : value).codeUnits) {
      hash = (hash * 31 + code) & 0x7FFFFFFF;
    }
    return hash;
  }
}
