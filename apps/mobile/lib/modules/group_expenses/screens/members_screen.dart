import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api_client.dart';
import '../../../core/app_theme.dart';
import '../../../core/grouped_list.dart';
import '../../../models/models.dart';
import '../widgets/member_avatar.dart';

/// Result the trip detail screen reacts to.
enum MembersScreenResult { invite, left }

/// Full member management: who's on the trip, their payment methods,
/// placeholder status, owner removal, and self-service "leave trip".
class MembersScreen extends StatefulWidget {
  final ApiClient api;
  final TripSummary summary;

  const MembersScreen({super.key, required this.api, required this.summary});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  late final List<TripMember> _members = List.of(widget.summary.members);
  String? _busyMemberId;

  Trip get _trip => widget.summary.trip;

  bool get _isOwner => _trip.ownerId == widget.summary.currentUserId;

  String _methodsSummary(TripMember member) {
    final methods = member.paymentMethods;
    if (methods == null || methods.isEmpty) return 'No payment methods yet';
    return methods.orderedKeys
        .map((key) {
          final label = switch (key) {
            'venmo' => 'Venmo',
            'paypal' => 'PayPal',
            _ => 'Zelle',
          };
          return methods.primary == key ? '$label ★' : label;
        })
        .join(' · ');
  }

  Future<void> _confirmRemove(TripMember member) async {
    final leaving = member.memberId == widget.summary.currentUserId;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                leaving
                    ? 'Leave ${_trip.name}?'
                    : 'Remove ${member.displayName}?',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                leaving
                    ? 'You’ll disappear from the trip. This only works while '
                          'you have no recorded expenses or settlements.'
                    : 'This only works while they have no recorded expenses '
                          'or settlements.',
                style: TextStyle(fontSize: 13, color: context.colors.text2),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: context.colors.red,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text(leaving ? 'Leave trip' : 'Remove'),
              ),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(false),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyMemberId = member.memberId);
    try {
      await widget.api.delete(
        '/trips/${_trip.tripId}/members/${member.memberId}',
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      if (leaving) {
        Navigator.of(context).pop(MembersScreenResult.left);
        return;
      }
      setState(() {
        _members.removeWhere((item) => item.memberId == member.memberId);
        _busyMemberId = null;
      });
      showAppSnackBar(
        context,
        'Removed ${member.displayName} from the trip',
        success: true,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busyMemberId = null);
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busyMemberId = null);
      showAppSnackBar(
        context,
        leaving ? 'Could not leave the trip.' : 'Could not remove them.',
        error: true,
      );
    }
  }

  /// A placeholder someone added by name turns out to be you. The join flow
  /// offers this too, but only in the moment you join — once you're on the
  /// trip this is the way back to it.
  Future<void> _confirmClaim(TripMember member) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Are you ${member.displayName}?',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Everything ${member.displayName} is on — expenses, shares '
                'and settlements — moves onto your account, and the '
                'placeholder is removed. This can’t be undone.',
                style: TextStyle(fontSize: 13, color: context.colors.text2),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(true),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: Text('Yes, I’m ${member.displayName}'),
              ),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(false),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busyMemberId = member.memberId);
    try {
      await widget.api.post(
        '/trips/${_trip.tripId}/members/${member.memberId}/claim',
        const <String, dynamic>{},
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _members.removeWhere((item) => item.memberId == member.memberId);
        _busyMemberId = null;
      });
      showAppSnackBar(
        context,
        'Claimed — everything ${member.displayName} was on is yours now',
        success: true,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _busyMemberId = null);
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busyMemberId = null);
      showAppSnackBar(context, 'Could not claim that spot.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = widget.summary.currentUserId;
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(title: const Text('People')),
      body: ListView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        children: [
          GroupedSection(
            separatorIndent: 64,
            children: [
              for (final member in _members)
                Builder(
                  builder: (context) {
                    final isSelf = member.memberId == currentUserId;
                    final isTripOwner = member.memberId == _trip.ownerId;
                    // Owners remove others; everyone else can remove themselves.
                    final canRemove =
                        !isTripOwner && (_isOwner ? true : isSelf);
                    final canClaim = member.placeholder == true;
                    final busy = _busyMemberId == member.memberId;
                    final subtitle = [
                      if (isTripOwner) 'Owner',
                      if (member.placeholder == true) 'Hasn’t joined yet',
                      if (member.email != null && member.email!.isNotEmpty)
                        member.email!,
                      _methodsSummary(member),
                    ].join(' · ');
                    return GroupedRow(
                      leading: MemberAvatar(
                        memberId: member.memberId,
                        displayName: member.displayName,
                        radius: 18,
                      ),
                      title: isSelf
                          ? '${member.displayName} (you)'
                          : member.displayName,
                      subtitle: subtitle,
                      trailing: busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : (canClaim || canRemove)
                          ? PopupMenuButton<String>(
                              tooltip: 'Options for ${member.displayName}',
                              icon: Icon(
                                Icons.more_horiz_rounded,
                                color: colors.accent,
                              ),
                              enabled: _busyMemberId == null,
                              position: PopupMenuPosition.under,
                              onSelected: (value) {
                                if (value == 'claim') _confirmClaim(member);
                                if (value == 'remove') _confirmRemove(member);
                              },
                              itemBuilder: (_) => [
                                if (canClaim)
                                  const PopupMenuItem(
                                    value: 'claim',
                                    child: Text('This is me'),
                                  ),
                                if (canRemove)
                                  PopupMenuItem(
                                    value: 'remove',
                                    child: Text(
                                      isSelf
                                          ? 'Leave trip'
                                          : 'Remove from trip',
                                      style: TextStyle(color: colors.red),
                                    ),
                                  ),
                              ],
                            )
                          : null,
                    );
                  },
                ),
            ],
          ),
          GroupedSection(
            children: [
              GroupedRow(
                leading: Icon(
                  Icons.person_add_alt_outlined,
                  color: colors.accent,
                ),
                title: 'Invite people',
                titleColor: colors.accent,
                onTap: () =>
                    Navigator.of(context).pop(MembersScreenResult.invite),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
