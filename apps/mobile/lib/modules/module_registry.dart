import 'package:flutter/material.dart';
import 'package:meet_kit/meet_kit.dart';

import '../app_config.dart';
import '../core/app_theme.dart';
import '../core/auth_service.dart';
import 'atlas/screens/atlas_home_screen.dart';
import 'group_expenses/group_expenses_screen.dart';
import 'harmony/harmony_module_screen.dart';

class ModuleDefinition {
  final String id;
  final String name;

  /// Tile / nav label on the home screen, matching the web ("Trips",
  /// "Atlas", "Meet", "Harmony").
  final String shortName;
  final String description;

  /// Invite-only modules stay off the hub for accounts without access; when
  /// unlocked they sit in the home screen's "Work" section.
  final bool restricted;
  final List<String> tags;

  /// Monochrome glyph for the home tile (drawn in ink).
  final IconData icon;
  final WidgetBuilder builder;

  const ModuleDefinition({
    required this.id,
    required this.name,
    required this.shortName,
    required this.description,
    this.restricted = false,
    required this.tags,
    required this.icon,
    required this.builder,
  });
}

final List<ModuleDefinition> registeredModules = [
  ModuleDefinition(
    id: 'group-expenses',
    name: 'Group Expenses',
    shortName: 'Trips',
    description: 'Split trip costs and settle up',
    tags: ['travel', 'finance', 'receipts'],
    icon: Icons.receipt_long_outlined,
    builder: (_) => const GroupExpensesScreen(),
  ),
  ModuleDefinition(
    id: 'atlas',
    name: 'Atlas',
    shortName: 'Atlas',
    description: "Every place you've been, on one map.",
    tags: ['travel', 'map'],
    icon: Icons.public_rounded,
    // The map is designed dark-on-dark; it keeps the round-1 dark theme
    // until Atlas gets its own pass.
    builder: (_) =>
        Theme(data: AppTheme.atlas(), child: const AtlasHomeScreen()),
  ),
  ModuleDefinition(
    id: 'meet',
    name: 'Stack Meet',
    shortName: 'Meet',
    description: 'Find a time that works for everyone',
    tags: ['scheduling', 'groups', 'time'],
    icon: Icons.calendar_month_outlined,
    builder: (_) => MeetHomeScreen(
      // Mirrors how GroupExpensesScreen wires its ApiClient: shared backend
      // origin from AppConfig, Cognito bearer tokens from AuthService.
      config: MeetKitConfig(
        apiBaseUrl: AppConfig.apiBaseUrl,
        getAuthToken: AuthService.instance.getToken,
        shareBaseUrl: 'https://thestackcore.com/m/',
      ),
    ),
  ),
  ModuleDefinition(
    id: 'harmony-ledger',
    name: 'Harmony Collective',
    shortName: 'Harmony',
    description: 'Ledger, statements and balances',
    restricted: true,
    tags: ['finance', 'ledger', 'private'],
    icon: Icons.article_outlined,
    builder: (_) => const HarmonyModuleScreen(),
  ),
];
