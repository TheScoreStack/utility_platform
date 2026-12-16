import 'package:flutter/material.dart';

import '../app_config.dart';
import '../core/api_client.dart';
import '../core/app_theme.dart';
import '../core/auth_service.dart';
import '../core/formatters.dart';
import '../core/grouped_list.dart';
import '../core/person_colors.dart';
import '../core/push_service.dart';
import '../models/models.dart';
import '../modules/group_expenses/screens/account_screen.dart';
import '../modules/group_expenses/screens/trip_detail_screen.dart';
import '../modules/group_expenses/widgets/member_avatar.dart';
import '../modules/harmony/harmony_api.dart';
import '../modules/module_registry.dart';

/// Home: "Stack Core" with your profile, trips where money is owed, the
/// next trip coming up, then the tools as a grid (invite-only tools the
/// account can open sit under "Work").
class ModuleHub extends StatefulWidget {
  final List<ModuleDefinition> modules;

  /// Injected in tests; the app builds one from [AppConfig].
  final ApiClient? api;

  const ModuleHub({super.key, required this.modules, this.api});

  @override
  State<ModuleHub> createState() => _ModuleHubState();
}

class _ModuleHubState extends State<ModuleHub> {
  late final ApiClient _api =
      widget.api ??
      ApiClient(
        baseUrl: AppConfig.apiBaseUrl,
        tokenProvider: AuthService.instance.getToken,
      );

  /// Restricted module ids this account is allowed to see.
  final Set<String> _unlocked = {};
  List<TripListItem> _trips = const [];
  UserProfile? _profile;

  @override
  void initState() {
    super.initState();
    _checkRestrictedAccess();
    _load();
  }

  /// Restricted modules are invite-only; the tile only appears once the
  /// backend confirms this account has access.
  Future<void> _checkRestrictedAccess() async {
    if (!widget.modules.any((module) => module.restricted)) return;
    try {
      final access = await HarmonyApi(_api).getAccess();
      if (!mounted || !access.allowed) return;
      setState(() => _unlocked.add('harmony-ledger'));
    } catch (_) {
      // Can't confirm access — keep invite-only modules hidden.
    }
  }

  /// Balances and "coming up" come from the trips list; the avatar from the
  /// profile. Both are best-effort: the tools grid never waits on them.
  Future<void> _load() async {
    await Future.wait([_loadTrips(), _loadProfile()]);
  }

  Future<void> _loadTrips() async {
    try {
      final data = await _api.get('/trips') as Map<String, dynamic>;
      final trips = (data['trips'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TripListItem.fromJson)
          .where((item) => item.trip.archivedAt == null)
          .toList();
      if (!mounted) return;
      setState(() => _trips = trips);
    } catch (_) {
      // Home still works without balances.
    }
  }

  Future<void> _loadProfile() async {
    try {
      final data = await _api.get('/profile') as Map<String, dynamic>;
      final profile = UserProfile.fromJson(
        (data['profile'] as Map<String, dynamic>?) ?? const {},
      );
      PersonColors.registerCurrentUser(profile.userId);
      if (!mounted) return;
      setState(() => _profile = profile);
    } catch (_) {
      // Falls back to a generic avatar.
    }
  }

  Future<void> _openAccount() async {
    final result = await Navigator.of(context).push<AccountScreenResult>(
      MaterialPageRoute(builder: (_) => AccountScreen(api: _api)),
    );
    if (result == null || !mounted) return;
    if (result == AccountScreenResult.deleted) {
      showAppSnackBar(context, 'Account deleted', success: true);
    }
    // Stop pushes to this device before the session goes away.
    await PushService.instance.unregister(_api);
    await AuthService.instance.signOut();
  }

  Future<void> _openTrip(Trip trip) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TripDetailScreen(
          api: _api,
          tripId: trip.tripId,
          tripName: trip.name,
          backLabel: 'Home',
        ),
      ),
    );
    if (mounted) _loadTrips();
  }

  void _openModule(ModuleDefinition module) {
    Navigator.of(context).push(MaterialPageRoute(builder: module.builder)).then(
      (_) {
        if (mounted) _loadTrips();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.modules
        .where((module) => !module.restricted || _unlocked.contains(module.id))
        .toList();
    final tools = visible.where((module) => !module.restricted).toList();
    final work = visible.where((module) => module.restricted).toList();

    final owing = _trips
        .where(
          (item) => item.owedToYou > 0.005 || item.outstandingBalance > 0.005,
        )
        .toList();
    final today = DateUtils.dateOnly(DateTime.now());
    final upcoming = _trips.where((item) {
      final start = DateTime.tryParse(item.trip.startDate ?? '');
      return start != null && DateUtils.dateOnly(start).isAfter(today);
    }).toList()..sort((a, b) => a.trip.startDate!.compareTo(b.trip.startDate!));
    final next = upcoming.firstOrNull;

    final profileName = _profile?.displayName ?? _profile?.email ?? '';
    const rowIndent = kPageGutter + 40 + 12;

    return LargeTitleScaffold(
      title: 'Stack Core',
      navBar: false,
      onRefresh: _load,
      titleTrailing: Semantics(
        button: true,
        label: 'Your account',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: _openAccount,
          child: profileName.isEmpty
              ? Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: PersonColors.you,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.person_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                )
              : PersonAvatar(
                  name: profileName,
                  initials: initialsFor(profileName),
                  color: PersonColors.you,
                  size: 36,
                ),
        ),
      ),
      children: [
        if (owing.isNotEmpty)
          GroupedSection(
            header: 'Balances',
            separatorIndent: rowIndent,
            margin: EdgeInsets.zero,
            children: [for (final item in owing) _balanceRow(context, item)],
          ),
        if (next != null)
          GroupedSection(
            header: 'Coming up',
            separatorIndent: rowIndent,
            margin: EdgeInsets.zero,
            children: [
              GroupedRow(
                leading: CalendarTile(
                  date: DateTime.tryParse(next.trip.startDate!),
                ),
                title: next.trip.name,
                subtitle: _comingUpLine(next.trip, today),
                subtitleMaxLines: 1,
                onTap: () => _openTrip(next.trip),
              ),
            ],
          ),
        SectionHeading(
          'Tools',
          padding: const EdgeInsets.fromLTRB(kPageGutter, 28, kPageGutter, 10),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: kPageGutter),
          child: _TileGrid(
            columns: 3,
            children: [
              for (final module in tools)
                _ToolTile(module: module, onTap: () => _openModule(module)),
            ],
          ),
        ),
        if (work.isNotEmpty) ...[
          SectionHeading(
            'Work',
            padding: const EdgeInsets.fromLTRB(
              kPageGutter,
              28,
              kPageGutter,
              10,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: kPageGutter),
            child: _TileGrid(
              columns: 2,
              children: [
                for (final module in work)
                  _WorkTile(module: module, onTap: () => _openModule(module)),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _balanceRow(BuildContext context, TripListItem item) {
    final colors = context.colors;
    final owed = item.owedToYou > 0.005;
    final amount = owed ? item.owedToYou : item.outstandingBalance;
    return GroupedRow(
      leading: BalanceTile(youOwe: !owed),
      title: owed ? 'You’re owed' : 'You owe',
      subtitle: item.trip.name,
      subtitleMaxLines: 1,
      trailing: Text(
        formatCurrency(amount, item.trip.currency),
        style: moneyStyle(size: 17, color: owed ? colors.owed : colors.owe),
      ),
      onTap: () => _openTrip(item.trip),
    );
  }

  /// "In 30 days · Jan 15 – 19" / "Tomorrow · Jan 15 – 19".
  String _comingUpLine(Trip trip, DateTime today) {
    final start = DateUtils.dateOnly(DateTime.parse(trip.startDate!));
    final days = start.difference(today).inDays;
    final when = days == 1 ? 'Tomorrow' : 'In $days days';
    final range = formatCompactDateRange(trip.startDate, trip.endDate);
    return range == null ? when : '$when · $range';
  }
}

/// Lays tiles out in fixed columns with 10pt gaps.
class _TileGrid extends StatelessWidget {
  final int columns;
  final List<Widget> children;

  const _TileGrid({required this.columns, required this.children});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (i > 0) rows.add(const SizedBox(height: 10));
      rows.add(
        Row(
          children: [
            for (var j = 0; j < columns; j++) ...[
              if (j > 0) const SizedBox(width: 10),
              Expanded(
                child: i + j < children.length
                    ? children[i + j]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
    }
    return Column(children: rows);
  }
}

/// 76pt fill tile: monochrome icon top-left, name bottom-left.
class _ToolTile extends StatelessWidget {
  final ModuleDefinition module;
  final VoidCallback onTap;

  const _ToolTile({required this.module, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: module.shortName,
      hint: module.description,
      excludeSemantics: true,
      child: Material(
        color: colors.fill,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 76,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(module.icon, size: 24, color: colors.ink),
                  Text(
                    module.shortName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 20 / 15,
                      fontWeight: FontWeight.w600,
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

/// 52pt fill tile for invite-only work tools: icon + name in a row.
class _WorkTile extends StatelessWidget {
  final ModuleDefinition module;
  final VoidCallback onTap;

  const _WorkTile({required this.module, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: module.shortName,
      hint: module.description,
      excludeSemantics: true,
      child: Material(
        color: colors.fill,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(module.icon, size: 22, color: colors.ink),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      module.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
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
