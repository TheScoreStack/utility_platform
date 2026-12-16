import 'package:flutter/material.dart';

import 'package:flutter/services.dart';

import '../../../core/api_client.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/grouped_list.dart';
import '../../../models/models.dart';
import '../../../core/push_service.dart';
import '../widgets/join_trip_sheet.dart';
import '../widgets/new_trip_sheet.dart';
import '../widgets/payment_methods_sheet.dart';
import 'account_screen.dart';
import 'trip_detail_screen.dart';

/// Your trips, with a balance chip per trip. Pull to refresh; tap for detail.
class TripListScreen extends StatefulWidget {
  final ApiClient api;
  final Future<void> Function() onSignOut;

  /// When set (arriving via a universal invite link), the join sheet opens
  /// immediately with this invite prefilled.
  final String? initialInviteId;

  const TripListScreen({
    super.key,
    required this.api,
    required this.onSignOut,
    this.initialInviteId,
  });

  @override
  State<TripListScreen> createState() => _TripListScreenState();
}

class _TripListScreenState extends State<TripListScreen> {
  /// Once per app run: nudge people with no payment methods to add one so
  /// settling up works out of the box. Never re-shown after "Maybe later"
  /// within the same run.
  static bool _paymentPromptShown = false;

  List<TripListItem>? _trips;
  String? _error;
  bool _loading = true;
  bool _showArchived = false;

  @override
  void initState() {
    super.initState();
    _load();
    // Notification taps navigate straight into the trip.
    PushService.instance.onOpenTrip = _openTripFromNotification;

    final inviteId = widget.initialInviteId;
    if (inviteId != null && inviteId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await _joinTrip(initialInput: inviteId);
        if (mounted) await PushService.instance.register(widget.api);
        if (mounted) await PushService.instance.attachTapHandlers();
      });
    } else {
      // Don't compete with the join sheet when arriving via an invite link.
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        // One prompt at a time: payment setup first, then notifications.
        await _maybePromptPaymentSetup();
        if (mounted) await PushService.instance.register(widget.api);
        if (mounted) await PushService.instance.attachTapHandlers();
      });
    }
  }

  void _openTripFromNotification(String tripId) {
    if (!mounted) return;
    final known = _trips
        ?.where((item) => item.trip.tripId == tripId)
        .firstOrNull;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TripDetailScreen(
          api: widget.api,
          tripId: tripId,
          tripName: known?.trip.name ?? 'Trip',
        ),
      ),
    );
  }

  Future<void> _maybePromptPaymentSetup() async {
    if (_paymentPromptShown) return;
    _paymentPromptShown = true;
    try {
      final data = await widget.api.get('/profile') as Map<String, dynamic>;
      final profile = UserProfile.fromJson(
        (data['profile'] as Map<String, dynamic>?) ?? const {},
      );
      final methods = profile.paymentMethods;
      if (methods != null && !methods.isEmpty) return;
      if (!mounted) return;
      final saved = await showPaymentMethodsSheet(
        context: context,
        api: widget.api,
        current: methods,
        setupMode: true,
      );
      if (saved == true && mounted) {
        showAppSnackBar(context, 'Payment methods saved', success: true);
      }
    } catch (_) {
      // Purely a nudge — never block the trip list on it.
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = _trips == null;
      _error = null;
    });
    try {
      final data = await widget.api.get('/trips') as Map<String, dynamic>;
      final trips =
          (data['trips'] as List? ?? const [])
              .whereType<Map<String, dynamic>>()
              .map(TripListItem.fromJson)
              .toList()
            ..sort((a, b) => compareTripsNewestFirst(a.trip, b.trip));
      if (!mounted) return;
      setState(() {
        _trips = trips;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your trips.';
        _loading = false;
      });
    }
  }

  Future<void> _openAccount() async {
    final result = await Navigator.of(context).push<AccountScreenResult>(
      MaterialPageRoute(builder: (_) => AccountScreen(api: widget.api)),
    );
    if (result == null || !mounted) return;
    if (result == AccountScreenResult.deleted) {
      // Show before the gate swaps this screen out; the root
      // ScaffoldMessenger keeps the snackbar alive across the swap.
      showAppSnackBar(context, 'Account deleted', success: true);
    }
    // Stop pushes to this device before the session goes away.
    await PushService.instance.unregister(widget.api);
    await widget.onSignOut();
  }

  @override
  Widget build(BuildContext context) {
    final actions = [
      FillCircleButton(
        icon: Icons.person_outline_rounded,
        tooltip: 'Account',
        onPressed: _openAccount,
      ),
      const SizedBox(width: 8),
      FillCircleButton(
        icon: Icons.group_add_outlined,
        tooltip: 'Join a trip',
        onPressed: _joinTrip,
      ),
      const SizedBox(width: 8),
      FillCircleButton(
        icon: Icons.add_rounded,
        tooltip: 'New trip',
        iconSize: 24,
        onPressed: _loading ? null : _createTrip,
      ),
    ];
    if (_loading || (_error != null && _trips == null)) {
      return Scaffold(
        appBar: AppBar(
          toolbarHeight: 44,
          automaticallyImplyLeading: false,
          leadingWidth: 120,
          leading: Navigator.of(context).canPop()
              ? const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: PlainBackButton(label: 'Home'),
                  ),
                )
              : null,
          actions: [...actions, const SizedBox(width: 14)],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _ErrorState(message: _error!, onRetry: _load),
      );
    }
    return LargeTitleScaffold(
      title: 'Trips',
      backLabel: 'Home',
      actions: actions,
      onRefresh: _load,
      children: _buildRows(),
    );
  }

  Future<void> _joinTrip({String? initialInput}) async {
    final result = await showJoinTripSheet(
      context: context,
      api: widget.api,
      initialInput: initialInput,
    );
    if (result == null || !mounted || result.tripId.isEmpty) return;

    HapticFeedback.mediumImpact();
    showAppSnackBar(
      context,
      result.alreadyMember
          ? 'Opening "${result.tripName}"'
          : 'Joined "${result.tripName}"',
      success: true,
    );
    _load();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TripDetailScreen(
          api: widget.api,
          tripId: result.tripId,
          tripName: result.tripName,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _createTrip() async {
    final trip = await showNewTripSheet(context: context, api: widget.api);
    if (trip == null || !mounted) return;

    HapticFeedback.mediumImpact();
    showAppSnackBar(context, 'Trip "${trip.name}" created', success: true);
    // Refresh the list in the background and jump straight into the trip.
    _load();
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TripDetailScreen(
          api: widget.api,
          tripId: trip.tripId,
          tripName: trip.name,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _openTrip(TripListItem item) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TripDetailScreen(
          api: widget.api,
          tripId: item.trip.tripId,
          tripName: item.trip.name,
        ),
      ),
    );
    _load();
  }

  List<Widget> _buildRows() {
    final trips = _trips ?? const <TripListItem>[];
    if (trips.isEmpty) {
      return [
        const SizedBox(height: 96),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'No trips yet. Start one, or join a friend’s with their '
            'invite link.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, color: context.colors.text2),
          ),
        ),
        const SizedBox(height: 20),
        Center(
          child: SizedBox(
            width: 200,
            child: InkButton(
              label: 'New trip',
              icon: Icons.add_rounded,
              onPressed: _createTrip,
            ),
          ),
        ),
      ];
    }
    const indent = kPageGutter + 40 + 12;
    final active = trips.where((t) => t.trip.archivedAt == null).toList();
    final archived = trips.where((t) => t.trip.archivedAt != null).toList();
    return [
      const SizedBox(height: 14),
      if (active.isNotEmpty)
        GroupedSection(
          separatorIndent: indent,
          margin: EdgeInsets.zero,
          children: [
            for (final item in active)
              _TripRow(item: item, onTap: () => _openTrip(item)),
          ],
        ),
      if (archived.isNotEmpty) ...[
        SectionHeading(
          'Archived',
          trailing: TextButton(
            onPressed: () => setState(() => _showArchived = !_showArchived),
            style: TextButton.styleFrom(
              textStyle: context.buttonLabel(17),
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            child: Text(_showArchived ? 'Hide' : 'Show ${archived.length}'),
          ),
        ),
        if (_showArchived)
          GroupedSection(
            separatorIndent: indent,
            margin: EdgeInsets.zero,
            children: [
              for (final item in archived)
                _TripRow(item: item, onTap: () => _openTrip(item)),
            ],
          ),
      ],
    ];
  }
}

/// One trip: calendar tile, name, dates, and where you stand.
class _TripRow extends StatelessWidget {
  final TripListItem item;
  final VoidCallback onTap;

  const _TripRow({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final trip = item.trip;
    final currency = trip.currency;
    final Widget trailing;
    if (item.owedToYou > 0.005) {
      trailing = Text(
        formatCurrency(item.owedToYou, currency),
        style: moneyStyle(size: 17, color: colors.owed),
      );
    } else if (item.outstandingBalance > 0.005) {
      trailing = Text(
        formatCurrency(item.outstandingBalance, currency),
        style: moneyStyle(size: 17, color: colors.owe),
      );
    } else {
      trailing = Text(
        'Settled',
        style: TextStyle(fontSize: 15, color: colors.text2),
      );
    }
    final subtitle = [
      formatCompactDateRange(trip.startDate, trip.endDate) ?? 'No dates',
      if (item.hasPendingActions) 'Payment to confirm',
    ].join(' · ');
    return Semantics(
      label: item.owedToYou > 0.005
          ? '${trip.name}, you’re owed'
          : item.outstandingBalance > 0.005
          ? '${trip.name}, you owe'
          : trip.name,
      child: GroupedRow(
        leading: CalendarTile(
          date: DateTime.tryParse(trip.startDate ?? trip.endDate ?? ''),
        ),
        title: trip.name,
        subtitle: subtitle,
        subtitleMaxLines: 1,
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 40,
              color: context.colors.text3,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.text2),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
