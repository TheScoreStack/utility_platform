import 'package:flutter/material.dart';

import '../app_config.dart';
import '../core/grouped_list.dart';
import '../core/api_client.dart';
import '../core/auth_service.dart';
import '../modules/harmony/harmony_api.dart';
import '../modules/module_registry.dart';

class ModuleHub extends StatefulWidget {
  final List<ModuleDefinition> modules;

  const ModuleHub({super.key, required this.modules});

  @override
  State<ModuleHub> createState() => _ModuleHubState();
}

class _ModuleHubState extends State<ModuleHub> {
  /// Restricted module ids this account is allowed to see.
  final Set<String> _unlocked = {};

  @override
  void initState() {
    super.initState();
    _checkRestrictedAccess();
  }

  /// Restricted modules are invite-only; the tile only appears once the
  /// backend confirms this account has access.
  Future<void> _checkRestrictedAccess() async {
    if (!widget.modules.any((module) => module.restricted)) return;
    try {
      final api = HarmonyApi(
        ApiClient(
          baseUrl: AppConfig.apiBaseUrl,
          tokenProvider: AuthService.instance.getToken,
        ),
      );
      final access = await api.getAccess();
      if (!mounted || !access.allowed) return;
      setState(() => _unlocked.add('harmony-ledger'));
    } catch (_) {
      // Can't confirm access — keep invite-only modules hidden.
    }
  }

  @override
  Widget build(BuildContext context) {
    final modules = widget.modules
        .where((module) => !module.restricted || _unlocked.contains(module.id))
        .toList();

    return LargeTitleScaffold(
      title: 'The Stack Core',
      children: [
        GroupedSection(
          separatorIndent: 58,
          children: [
            for (final module in modules)
              GroupedRow(
                leading: IconTile(icon: module.icon, color: module.tint),
                title: module.name,
                subtitle: module.description,
                subtitleMaxLines: 1,
                chevron: true,
                onTap: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute(builder: module.builder)),
              ),
          ],
        ),
      ],
    );
  }
}
