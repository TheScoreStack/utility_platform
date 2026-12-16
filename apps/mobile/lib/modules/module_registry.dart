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
  final String description;

  /// Invite-only modules stay off the hub for accounts without access.
  final bool restricted;
  final List<String> tags;
  final IconData icon;

  /// Fill of the hub's icon tile (white glyph on top).
  final Color tint;
  final WidgetBuilder builder;

  const ModuleDefinition({
    required this.id,
    required this.name,
    required this.description,
    this.restricted = false,
    required this.tags,
    required this.icon,
    required this.tint,
    required this.builder,
  });
}

final List<ModuleDefinition> registeredModules = [
  ModuleDefinition(
    id: 'group-expenses',
    name: 'Group Expenses',
    description: 'Split trip costs and settle up',
    tags: ['travel', 'finance', 'receipts'],
    icon: Icons.currency_exchange_rounded,
    tint: const Color(0xFF34C759),
    builder: (_) => const GroupExpensesScreen(),
  ),
  ModuleDefinition(
    id: 'meet',
    name: 'Stack Meet',
    description: 'Find a time that works for everyone',
    tags: ['scheduling', 'groups', 'time'],
    icon: Icons.event_available_rounded,
    tint: const Color(0xFFFF9500),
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
    id: 'atlas',
    name: 'Atlas',
    description: "Every place you've been, on one map.",
    tags: ['travel', 'map'],
    icon: Icons.public,
    tint: const Color(0xFF007AFF),
    // The map is designed dark-on-dark; it keeps the dark theme until Atlas
    // gets its own plain-native pass.
    builder: (_) =>
        Theme(data: AppTheme.dark(), child: const AtlasHomeScreen()),
  ),
  ModuleDefinition(
    id: 'harmony-ledger',
    name: 'Harmony Collective',
    description: 'Ledger, statements and balances',
    restricted: true,
    tags: ['finance', 'ledger', 'private'],
    icon: Icons.volunteer_activism_rounded,
    tint: const Color(0xFFFF2D55),
    builder: (_) => const HarmonyModuleScreen(),
  ),
];
