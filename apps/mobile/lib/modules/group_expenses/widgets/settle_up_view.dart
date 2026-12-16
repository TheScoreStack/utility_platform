import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api_client.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/grouped_list.dart';
import '../../../core/payment_links.dart';
import '../../../core/person_colors.dart';
import '../../../core/settlement_suggestions.dart';
import '../../../models/models.dart';
import 'member_avatar.dart';

/// Settle up, pushed from the trip: your own payment as a card (pay / mark
/// as paid, or record what someone paid you), everyone else's suggested
/// payments, payments waiting for confirmation, and the paid history.
class SettleUpScreen extends StatefulWidget {
  final ApiClient api;
  final TripSummary initialSummary;

  /// Reloads the trip (the trip screen's loader) and returns the fresh
  /// summary, or null when it failed.
  final Future<TripSummary?> Function() reload;

  const SettleUpScreen({
    super.key,
    required this.api,
    required this.initialSummary,
    required this.reload,
  });

  @override
  State<SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends State<SettleUpScreen> {
  late TripSummary _summary = widget.initialSummary;

  ApiClient get api => widget.api;
  TripSummary get summary => _summary;

  Future<void> onRefresh() async {
    final fresh = await widget.reload();
    if (fresh != null && mounted) setState(() => _summary = fresh);
  }

  TripMember? _member(String memberId) {
    for (final member in summary.members) {
      if (member.memberId == memberId) return member;
    }
    return null;
  }

  String _name(String memberId) =>
      firstName(_member(memberId)?.displayName ?? 'Someone');

  /// "You" for the signed-in user, otherwise the first name.
  String _who(String memberId, {bool lower = false}) =>
      memberId == summary.currentUserId
      ? (lower ? 'you' : 'You')
      : _name(memberId);

  Widget _avatar(String memberId, double size) => MemberAvatar(
    memberId: memberId,
    displayName: _member(memberId)?.displayName ?? '?',
    radius: size / 2,
  );

  /// Mirrors the server rule: participants, whoever recorded it, or the
  /// trip owner can edit/delete a settlement.
  bool _canModify(Settlement settlement) {
    final userId = summary.currentUserId;
    return settlement.fromMemberId == userId ||
        settlement.toMemberId == userId ||
        settlement.createdBy == userId ||
        summary.trip.ownerId == userId;
  }

  /// Without [suggestion] the sheet is free-form: pick who pays whom and
  /// any amount — for money that moved outside the suggested pairings.
  Future<void> _recordSettlement([SettlementSuggestion? suggestion]) async {
    final recorded = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RecordSettlementSheet(
        api: api,
        summary: summary,
        suggestion: suggestion,
        onPay: (method, handle, amount) => _openPaymentLink(
          method,
          handle,
          amount: amount,
          currency: summary.trip.currency,
        ),
      ),
    );
    if (recorded == true && mounted) {
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Payment recorded', success: true);
      await onRefresh();
    }
  }

  Future<void> _showSettlementActions(Settlement settlement) async {
    HapticFeedback.selectionClick();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                '${_who(settlement.fromMemberId)} paid '
                '${_who(settlement.toMemberId, lower: true)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                formatCurrency(settlement.amount, settlement.currency),
                style: TextStyle(color: context.colors.text2),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit payment'),
              subtitle: settlement.confirmedAt != null
                  ? Text(
                      'Changing the amount resets the confirmation.',
                      style: TextStyle(
                        fontSize: 13,
                        color: context.colors.text2,
                      ),
                    )
                  : null,
              onTap: () => Navigator.of(sheetContext).pop('edit'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: context.colors.red,
              ),
              title: Text(
                'Delete payment',
                style: TextStyle(color: context.colors.red),
              ),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'edit') {
      await _editSettlement(settlement);
    } else if (action == 'delete') {
      await _deleteSettlement(settlement);
    }
  }

  Future<void> _editSettlement(Settlement settlement) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RecordSettlementSheet(
        api: api,
        summary: summary,
        initial: settlement,
      ),
    );
    if (saved == true && mounted) {
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Payment updated', success: true);
      await onRefresh();
    }
  }

  Future<void> _deleteSettlement(Settlement settlement) async {
    try {
      await api.delete(
        '/trips/${summary.trip.tripId}/settlements/${settlement.settlementId}',
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showAppSnackBar(context, 'Payment deleted', success: true);
      await onRefresh();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not delete the payment.', error: true);
    }
  }

  Future<void> _confirmSettlement(Settlement settlement) async {
    try {
      await api.patch(
        '/trips/${summary.trip.tripId}/settlements/${settlement.settlementId}',
        {'confirmed': true},
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Marked as received', success: true);
      await onRefresh();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not confirm the payment.', error: true);
    }
  }

  Future<void> _openPaymentLink(
    String method,
    String handle, {
    required double amount,
    required String currency,
  }) async {
    if (method == 'zelle') {
      await Clipboard.setData(ClipboardData(text: handle));
      if (mounted) {
        showAppSnackBar(context, 'Zelle handle copied: $handle', success: true);
      }
      return;
    }

    final note = 'Settling up: ${summary.trip.name}';

    // Venmo: prefer the native scheme (guaranteed app-open when installed);
    // universal links occasionally stay in the browser.
    if (method == 'venmo') {
      final appLink = buildVenmoAppLink(
        handle,
        amount: amount,
        currency: currency,
        note: note,
      );
      if (appLink != null) {
        final appUri = Uri.parse(appLink);
        if (await canLaunchUrl(appUri)) {
          final opened = await launchUrl(
            appUri,
            mode: LaunchMode.externalApplication,
          );
          if (opened) return;
        }
      }
    }

    final link = buildPaymentLink(
      method,
      handle,
      amount: amount,
      currency: currency,
      note: note,
    );
    if (link == null) {
      await Clipboard.setData(ClipboardData(text: handle));
      if (mounted) {
        showAppSnackBar(context, 'Payment handle copied: $handle');
      }
      return;
    }
    final launched = await launchUrl(
      Uri.parse(link),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && mounted) {
      showAppSnackBar(context, 'Could not open the payment app.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final me = summary.currentUserId;
    final suggestions = computeSettlementSuggestions(summary.balances);
    final mine = suggestions.where((s) => s.from == me || s.to == me).toList();
    final others = suggestions
        .where((s) => s.from != me && s.to != me)
        .toList();
    final pending = summary.pendingSettlements;
    final confirmed = summary.settlements
        .where((settlement) => settlement.confirmedAt != null)
        .toList();
    final count = suggestions.length;
    final subtitle = count == 0
        ? 'Everyone’s settled up.'
        : '${numberWord(count)} ${count == 1 ? 'payment clears' : 'payments clear'} '
              'every balance.';
    const pairIndent = kPageGutter + 52 + 12;

    return LargeTitleScaffold(
      title: 'Settle up',
      subtitle: subtitle,
      subtitleStyle: TextStyle(
        fontSize: 17,
        height: 22 / 17,
        color: colors.text2,
      ),
      backLabel: summary.trip.name,
      onRefresh: onRefresh,
      children: [
        for (final suggestion in mine)
          Padding(
            padding: const EdgeInsets.fromLTRB(kPageGutter, 24, kPageGutter, 0),
            child: _YourPaymentCard(
              suggestion: suggestion,
              youPay: suggestion.from == me,
              currency: summary.trip.currency,
              fromAvatar: _avatar(suggestion.from, 40),
              toAvatar: _avatar(suggestion.to, 40),
              otherName: _name(
                suggestion.from == me ? suggestion.to : suggestion.from,
              ),
              recipientMethods: suggestion.from == me
                  ? _member(suggestion.to)?.paymentMethods
                  : null,
              onRecord: () => _recordSettlement(suggestion),
              onPay: (method, handle) => _openPaymentLink(
                method,
                handle,
                amount: suggestion.amount,
                currency: summary.trip.currency,
              ),
            ),
          ),
        if (pending.isNotEmpty)
          GroupedSection(
            header: 'Waiting for confirmation',
            separatorIndent: pairIndent,
            margin: const EdgeInsets.only(top: 4),
            children: [
              for (final settlement in pending)
                _PendingSettlementRow(
                  settlement: settlement,
                  summary: summary,
                  who: _who,
                  memberOf: _member,
                  avatars: AvatarPair(
                    first: _avatarWidget(settlement.fromMemberId, 36),
                    second: _avatarWidget(settlement.toMemberId, 32),
                  ),
                  onConfirm: () => _confirmSettlement(settlement),
                  onPay: (method, handle) => _openPaymentLink(
                    method,
                    handle,
                    amount: settlement.amount,
                    currency: settlement.currency,
                  ),
                  onMore: _canModify(settlement)
                      ? () => _showSettlementActions(settlement)
                      : null,
                ),
            ],
          ),
        if (others.isNotEmpty)
          GroupedSection(
            header: mine.isEmpty ? 'Payments' : 'Everyone else',
            separatorIndent: pairIndent,
            margin: const EdgeInsets.only(top: 4),
            children: [
              for (final suggestion in others)
                _PairRow(
                  avatars: AvatarPair(
                    first: _avatarWidget(suggestion.from, 36),
                    second: _avatarWidget(suggestion.to, 32),
                  ),
                  title:
                      '${_name(suggestion.from)} pays ${_name(suggestion.to)}',
                  subtitle: 'Not paid yet',
                  amount: formatCurrency(
                    suggestion.amount,
                    summary.trip.currency,
                  ),
                  onTap: () => _recordSettlement(suggestion),
                ),
            ],
          ),
        // Free-form escape hatch: any payer, any recipient, any amount —
        // for money that moved outside the suggested pairings.
        if (summary.members.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(kPageGutter, 16, kPageGutter, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FillButton(
                label: 'Record a different payment',
                icon: Icons.add_rounded,
                fontSize: 15,
                compact: true,
                onPressed: () => _recordSettlement(),
              ),
            ),
          ),
        SectionHeading(
          'Paid',
          padding: const EdgeInsets.fromLTRB(kPageGutter, 30, kPageGutter, 4),
        ),
        if (confirmed.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: kPageGutter),
            child: Text(
              'Payments show up here once someone marks one as paid.',
              style: TextStyle(
                fontSize: 15,
                height: 20 / 15,
                color: colors.text2,
              ),
            ),
          )
        else
          GroupedSection(
            separatorIndent: pairIndent,
            margin: EdgeInsets.zero,
            children: [
              for (final settlement in confirmed)
                _PairRow(
                  avatars: AvatarPair(
                    first: _avatarWidget(settlement.fromMemberId, 36),
                    second: _avatarWidget(settlement.toMemberId, 32),
                  ),
                  title:
                      '${_who(settlement.fromMemberId)} paid '
                      '${_who(settlement.toMemberId, lower: true)}',
                  subtitle:
                      (settlement.note != null && settlement.note!.isNotEmpty)
                      ? settlement.note!
                      : (formatShortDate(settlement.createdAt) ?? ''),
                  amount: formatCurrency(
                    settlement.amount,
                    settlement.currency,
                  ),
                  // Only those allowed to edit/delete get the tap target.
                  onTap: _canModify(settlement)
                      ? () => _showSettlementActions(settlement)
                      : null,
                ),
            ],
          ),
      ],
    );
  }

  PersonAvatar _avatarWidget(String memberId, double size) => PersonAvatar(
    name: _who(memberId),
    color: PersonColors.of(memberId),
    size: size,
  );
}

/// Your own suggested payment, as a fill card: who → who, the amount, and
/// the one action ("Mark as paid" / "Record payment"). When you're paying
/// and the recipient has payment handles, their preferred one is a
/// secondary button.
class _YourPaymentCard extends StatelessWidget {
  final SettlementSuggestion suggestion;
  final bool youPay;
  final String currency;
  final Widget fromAvatar;
  final Widget toAvatar;
  final String otherName;
  final PaymentMethods? recipientMethods;
  final VoidCallback onRecord;
  final void Function(String method, String handle) onPay;

  const _YourPaymentCard({
    required this.suggestion,
    required this.youPay,
    required this.currency,
    required this.fromAvatar,
    required this.toAvatar,
    required this.otherName,
    required this.recipientMethods,
    required this.onRecord,
    required this.onPay,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final methods = recipientMethods;
    final payKeys = methods == null ? const <String>[] : methods.orderedKeys;
    String label(String method) => switch (method) {
      'venmo' => 'Venmo',
      'paypal' => 'PayPal',
      _ => 'Zelle',
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.fill,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              fromAvatar,
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward_rounded, size: 22, color: colors.text2),
              const SizedBox(width: 8),
              toAvatar,
            ],
          ),
          const SizedBox(height: 14),
          Text(
            youPay ? 'You pay $otherName' : '$otherName pays you',
            style: TextStyle(
              fontSize: 17,
              height: 22 / 17,
              color: colors.text2,
            ),
          ),
          Text(
            formatCurrency(suggestion.amount, currency),
            style: moneyStyle(size: 44, height: 50 / 44, letterSpacing: -0.8),
          ),
          const SizedBox(height: 16),
          InkButton(
            label: youPay ? 'Mark as paid' : 'Record payment',
            onPressed: onRecord,
          ),
          if (youPay && payKeys.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final method in payKeys)
                  FillButton(
                    label: method == 'zelle'
                        ? 'Copy Zelle'
                        : 'Pay with ${label(method)}',
                    icon: method == 'zelle'
                        ? Icons.copy_rounded
                        : Icons.open_in_new_rounded,
                    fontSize: 15,
                    compact: true,
                    background: colors.bg,
                    onPressed: () => onPay(method, methods!.handleFor(method)!),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Avatar pair + "Maya pays Jordan" / status + amount.
class _PairRow extends StatelessWidget {
  final Widget avatars;
  final String title;
  final String subtitle;
  final String amount;
  final VoidCallback? onTap;

  const _PairRow({
    required this.avatars,
    required this.title,
    required this.subtitle,
    required this.amount,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(kPageGutter, 10, kPageGutter, 10),
          child: Row(
            children: [
              avatars,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, height: 22 / 17),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          height: 20 / 15,
                          color: colors.text2,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                amount,
                style: moneyStyle(size: 17, weight: FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PendingSettlementRow extends StatelessWidget {
  final Settlement settlement;
  final TripSummary summary;
  final String Function(String memberId, {bool lower}) who;
  final TripMember? Function(String memberId) memberOf;
  final Widget avatars;
  final VoidCallback onConfirm;
  final void Function(String method, String handle) onPay;

  /// Opens edit/delete actions; null when the viewer isn't allowed.
  final VoidCallback? onMore;

  const _PendingSettlementRow({
    required this.settlement,
    required this.summary,
    required this.who,
    required this.memberOf,
    required this.avatars,
    required this.onConfirm,
    required this.onPay,
    this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currentUserId = summary.currentUserId;
    final isPayer = settlement.fromMemberId == currentUserId;
    final canConfirm =
        settlement.fromMemberId == currentUserId ||
        settlement.toMemberId == currentUserId ||
        summary.trip.ownerId == currentUserId;
    final recipientMethods = memberOf(settlement.toMemberId)?.paymentMethods;

    final payButtons = <Widget>[];
    if (isPayer && recipientMethods != null) {
      // Preferred method first — "pay this person through this method"
      // should be a single obvious tap.
      for (final method in recipientMethods.orderedKeys) {
        final handle = recipientMethods.handleFor(method)!;
        final label = method == 'venmo'
            ? 'Venmo'
            : method == 'paypal'
            ? 'PayPal'
            : 'Zelle';
        payButtons.add(
          FillButton(
            label: method == 'zelle' ? 'Copy Zelle' : 'Pay with $label',
            height: 36,
            fontSize: 15,
            compact: true,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            onPressed: () => onPay(method, handle),
          ),
        );
      }
    }

    return InkWell(
      onTap: onMore,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kPageGutter, 10, kPageGutter, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            avatars,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${who(settlement.fromMemberId)} paid '
                          '${who(settlement.toMemberId, lower: true)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, height: 22 / 17),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        formatCurrency(settlement.amount, settlement.currency),
                        style: moneyStyle(size: 17, weight: FontWeight.w500),
                      ),
                    ],
                  ),
                  Text(
                    (settlement.note != null && settlement.note!.isNotEmpty)
                        ? settlement.note!
                        : 'Not confirmed yet',
                    style: TextStyle(
                      fontSize: 15,
                      height: 20 / 15,
                      color: colors.text2,
                    ),
                  ),
                  if (payButtons.isNotEmpty || canConfirm) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...payButtons,
                        if (canConfirm)
                          Material(
                            color: colors.ink,
                            shape: const StadiumBorder(),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: onConfirm,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                child: Text(
                                  'Confirm received',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: colors.onInk,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Records a new settlement from a [suggestion], edits an existing one with
/// [initial] (amount + note; participants stay fixed), or — with neither —
/// records a free-form payment between any two members.
class _RecordSettlementSheet extends StatefulWidget {
  final ApiClient api;
  final TripSummary summary;
  final SettlementSuggestion? suggestion;
  final Settlement? initial;

  /// Launches a payment deep link for (method, handle, amount). Only used
  /// when the signed-in user is the payer.
  final void Function(String method, String handle, double amount)? onPay;

  const _RecordSettlementSheet({
    required this.api,
    required this.summary,
    this.suggestion,
    this.initial,
    this.onPay,
  });

  @override
  State<_RecordSettlementSheet> createState() => _RecordSettlementSheetState();
}

class _RecordSettlementSheetState extends State<_RecordSettlementSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late String _fromMemberId;
  late String _toMemberId;
  bool _saving = false;
  String? _error;

  bool get _isEditing => widget.initial != null;

  /// No suggestion, no existing settlement: the caller picks who pays whom.
  bool get _isFreeForm => widget.initial == null && widget.suggestion == null;

  @override
  void initState() {
    super.initState();
    final members = widget.summary.members;
    if (widget.initial != null) {
      _fromMemberId = widget.initial!.fromMemberId;
      _toMemberId = widget.initial!.toMemberId;
    } else if (widget.suggestion != null) {
      _fromMemberId = widget.suggestion!.from;
      _toMemberId = widget.suggestion!.to;
    } else {
      // Default to "I pay someone" — the most common way people reach for a
      // custom settlement.
      final currentUserId = widget.summary.currentUserId;
      _fromMemberId = members.any((m) => m.memberId == currentUserId)
          ? currentUserId
          : members.first.memberId;
      _toMemberId = members
          .firstWhere(
            (m) => m.memberId != _fromMemberId,
            orElse: () => members.first,
          )
          .memberId;
    }
    final amount = widget.initial?.amount ?? widget.suggestion?.amount;
    _amountController = TextEditingController(
      text: amount?.toStringAsFixed(2) ?? '',
    );
    _noteController = TextEditingController(text: widget.initial?.note ?? '');
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _name(String memberId) {
    for (final member in widget.summary.members) {
      if (member.memberId == memberId) return member.displayName;
    }
    return 'Someone';
  }

  double get _enteredAmount =>
      double.tryParse(_amountController.text.trim().replaceAll(',', '.')) ?? 0;

  Widget _memberDropdown({
    required String label,
    required String value,
    required void Function(String) onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(label, style: sectionHeaderStyle(context)),
        ),
        Expanded(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            onChanged: _saving
                ? null
                : (next) {
                    if (next != null) onChanged(next);
                  },
            items: widget.summary.members
                .map(
                  (member) => DropdownMenuItem(
                    value: member.memberId,
                    child: Row(
                      children: [
                        MemberAvatar(
                          memberId: member.memberId,
                          displayName: member.displayName,
                          radius: 11,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            member.displayName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }

  /// "Pay first, then record" — shown when the signed-in user is the payer
  /// and the recipient has payment handles. Preferred method leads.
  List<Widget> _buildPaySection() {
    final onPay = widget.onPay;
    if (_isEditing ||
        onPay == null ||
        _fromMemberId != widget.summary.currentUserId) {
      return const [];
    }
    PaymentMethods? methods;
    for (final member in widget.summary.members) {
      if (member.memberId == _toMemberId) {
        methods = member.paymentMethods;
        break;
      }
    }
    if (methods == null || methods.isEmpty) return const [];

    final ordered = methods.orderedKeys;
    final recipient = firstName(_name(_toMemberId));
    final resolvedMethods = methods;

    return [
      const SizedBox(height: 16),
      Text('Pay $recipient with', style: sectionHeaderStyle(context)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < ordered.length; i++)
            FillButton(
              label: [
                switch (ordered[i]) {
                  'venmo' => 'Venmo',
                  'paypal' => 'PayPal',
                  _ => 'Zelle',
                },
                if (i == 0 && resolvedMethods.primary == ordered[i])
                  'preferred',
              ].join(' · '),
              icon: ordered[i] == 'zelle'
                  ? Icons.copy_rounded
                  : Icons.open_in_new_rounded,
              height: 36,
              fontSize: 15,
              compact: true,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              onPressed: () => onPay(
                ordered[i],
                resolvedMethods.handleFor(ordered[i])!,
                _enteredAmount,
              ),
            ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        'Send the money there, then record it below so balances update.',
        style: TextStyle(fontSize: 13, color: context.colors.text2),
      ),
    ];
  }

  Future<void> _save() async {
    final amount =
        double.tryParse(_amountController.text.trim().replaceAll(',', '.')) ??
        0;
    if (amount <= 0) {
      setState(() => _error = 'Enter an amount greater than zero.');
      return;
    }
    if (_fromMemberId == _toMemberId) {
      setState(() => _error = 'Pick two different people.');
      return;
    }
    final note = _noteController.text.trim();

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final tripId = widget.summary.trip.tripId;
      if (_isEditing) {
        // Note is always sent — an empty string clears it server-side.
        await widget.api.patch(
          '/trips/$tripId/settlements/${widget.initial!.settlementId}',
          {'amount': (amount * 100).roundToDouble() / 100, 'note': note},
        );
      } else {
        await widget.api.post('/trips/$tripId/settlements', {
          'fromMemberId': _fromMemberId,
          'toMemberId': _toMemberId,
          'amount': (amount * 100).roundToDouble() / 100,
          'currency': widget.summary.trip.currency,
          if (note.isNotEmpty) 'note': note,
        });
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Could not record the settlement.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEditing ? 'Edit payment' : 'Record a payment',
              style: sectionHeadingStyle(context),
            ),
            const SizedBox(height: 4),
            if (_isFreeForm) ...[
              Text(
                'Any amount, between anyone — useful when money moved '
                'outside the suggestions.',
                style: TextStyle(fontSize: 13, color: context.colors.text2),
              ),
              const SizedBox(height: 12),
              _memberDropdown(
                label: 'From',
                value: _fromMemberId,
                onChanged: (value) => setState(() => _fromMemberId = value),
              ),
              const SizedBox(height: 8),
              _memberDropdown(
                label: 'To',
                value: _toMemberId,
                onChanged: (value) => setState(() => _toMemberId = value),
              ),
            ] else
              Text(
                '${_name(_fromMemberId)} pays ${_name(_toMemberId)}',
                style: TextStyle(fontSize: 13, color: context.colors.text2),
              ),
            if (_isEditing && widget.initial!.confirmedAt != null) ...[
              const SizedBox(height: 6),
              Text(
                'This payment was confirmed — changing the amount resets it '
                'to pending.',
                style: TextStyle(fontSize: 12, color: context.colors.orange),
              ),
            ],
            ..._buildPaySection(),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              enabled: !_saving,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
              ],
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: '${currencySymbol(widget.summary.trip.currency)} ',
                prefixStyle: TextStyle(
                  color: context.colors.text3,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              enabled: !_saving,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                counterText: '',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: context.colors.red, fontSize: 13),
              ),
            ],
            const SizedBox(height: 16),
            InkButton(
              label: _isEditing ? 'Save changes' : 'Record payment',
              loading: _saving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
