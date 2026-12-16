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
      IconButton(
        icon: const Icon(Icons.group_add_outlined),
        tooltip: 'Join a trip',
        onPressed: _joinTrip,
      ),
      IconButton(
        icon: const Icon(Icons.account_circle_outlined),
        tooltip: 'Account',
        onPressed: _openAccount,
      ),
      IconButton(
        icon: const Icon(Icons.add_rounded, size: 28),
        tooltip: 'New trip',
        onPressed: _loading ? null : _createTrip,
      ),
    ];
    if (_loading || (_error != null && _trips == null)) {
      return Scaffold(
        appBar: AppBar(actions: actions),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _ErrorState(message: _error!, onRetry: _load),
      );
    }
    return LargeTitleScaffold(
      title: 'Trips',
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
        const SizedBox(height: 120),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(
            'No trips yet. Start one, or join a friend’s with their '
            'invite link.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 17, color: context.colors.text2),
          ),
        ),
        const SizedBox(height: 16),
        Center(
          child: FilledButton(
            onPressed: _createTrip,
            child: const Text('New trip'),
          ),
        ),
      ];
    }
    final active = trips.where((t) => t.trip.archivedAt == null).toList();
    final archived = trips.where((t) => t.trip.archivedAt != null).toList();
    return [
      if (active.isNotEmpty)
        GroupedSection(
          children: [
            for (final item in active)
              _TripRow(item: item, onTap: () => _openTrip(item)),
          ],
        ),
      if (archived.isNotEmpty)
        GroupedSection(
          children: [
            GroupedRow(
              title: 'Archived',
              value: '${archived.length}',
              trailing: Icon(
                _showArchived
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.keyboard_arrow_down_rounded,
                color: context.colors.text3,
              ),
              onTap: () => setState(() => _showArchived = !_showArchived),
            ),
            if (_showArchived)
              for (final item in archived)
                _TripRow(item: item, onTap: () => _openTrip(item)),
          ],
        ),
    ];
  }
}

/// One trip: name, dates, and where you stand.
class _TripRow extends StatelessWidget {
  final TripListItem item;
  final VoidCallback onTap;

  const _TripRow({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final trip = item.trip;
    final currency = trip.currency;
    final String? caption;
    final String value;
    final Color valueColor;
    if (item.owedToYou > 0) {
      caption = 'you’re owed';
      value = formatCurrency(item.owedToYou, currency);
      valueColor = colors.green;
    } else if (item.outstandingBalance > 0) {
      caption = 'you owe';
      value = formatCurrency(item.outstandingBalance, currency);
      valueColor = colors.orange;
    } else {
      caption = null;
      value = 'Settled';
      valueColor = colors.text2;
    }
    final subtitle = [
      formatDateRange(trip.startDate, trip.endDate) ?? 'No dates',
      if (item.hasPendingActions) 'Pending payment',
    ].join(' · ');
    return GroupedRow(
      title: trip.name,
      subtitle: subtitle,
      subtitleMaxLines: 1,
      trailing: _Standing(caption: caption, value: value, color: valueColor),
      chevron: true,
      onTap: onTap,
    );
  }
}

/// "you owe / $12.00" stacked at the end of a trip row.
class _Standing extends StatelessWidget {
  final String? caption;
  final String value;
  final Color color;

  const _Standing({this.caption, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (caption != null)
          Text(
            caption!,
            style: TextStyle(fontSize: 12, color: context.colors.text2),
          ),
        Text(
          value,
          style: TextStyle(
            fontSize: caption == null ? 15 : 17,
            fontWeight: caption == null ? FontWeight.w400 : FontWeight.w600,
            color: color,
            fontFeatures: kTabularFigures,
          ),
        ),
      ],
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
