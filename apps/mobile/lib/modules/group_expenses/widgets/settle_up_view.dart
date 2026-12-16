import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/api_client.dart';
import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../core/grouped_list.dart';
import '../../../core/payment_links.dart';
import '../../../core/settlement_suggestions.dart';
import '../../../models/models.dart';
import 'animated_amount.dart';
import 'member_avatar.dart';

/// "Settle up" tab: per-member balances, suggested payments, pending
/// settlements (with confirm + payment deep links), and confirmed history.
class SettleUpView extends StatelessWidget {
  final ApiClient api;
  final TripSummary summary;
  final Future<void> Function() onRefresh;

  const SettleUpView({
    super.key,
    required this.api,
    required this.summary,
    required this.onRefresh,
  });

  TripMember? _member(String memberId) {
    for (final member in summary.members) {
      if (member.memberId == memberId) return member;
    }
    return null;
  }

  String _name(String memberId) =>
      firstName(_member(memberId)?.displayName ?? 'Someone');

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
  Future<void> _recordSettlement(
    BuildContext context, [
    SettlementSuggestion? suggestion,
  ]) async {
    final recorded = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _RecordSettlementSheet(
        api: api,
        summary: summary,
        suggestion: suggestion,
        onPay: (method, handle, amount) => _openPaymentLink(
          context,
          method,
          handle,
          amount: amount,
          currency: summary.trip.currency,
        ),
      ),
    );
    if (recorded == true && context.mounted) {
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Settlement recorded', success: true);
      await onRefresh();
    }
  }

  Future<void> _showSettlementActions(
    BuildContext context,
    Settlement settlement,
  ) async {
    HapticFeedback.selectionClick();
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              title: Text(
                '${_name(settlement.fromMemberId)} → '
                '${_name(settlement.toMemberId)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                formatCurrency(settlement.amount, settlement.currency),
                style: TextStyle(color: context.colors.text2),
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Edit payment'),
              subtitle: settlement.confirmedAt != null
                  ? Text(
                      'Changing the amount resets the confirmation.',
                      style: TextStyle(
                        fontSize: 12,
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
                'Delete settlement',
                style: TextStyle(color: context.colors.red),
              ),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    if (action == 'edit') {
      await _editSettlement(context, settlement);
    } else if (action == 'delete') {
      await _deleteSettlement(context, settlement);
    }
  }

  Future<void> _editSettlement(
    BuildContext context,
    Settlement settlement,
  ) async {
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
    if (saved == true && context.mounted) {
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Settlement updated', success: true);
      await onRefresh();
    }
  }

  Future<void> _deleteSettlement(
    BuildContext context,
    Settlement settlement,
  ) async {
    try {
      await api.delete(
        '/trips/${summary.trip.tripId}/settlements/${settlement.settlementId}',
      );
      if (!context.mounted) return;
      HapticFeedback.lightImpact();
      showAppSnackBar(context, 'Settlement deleted', success: true);
      await onRefresh();
    } on ApiException catch (error) {
      if (!context.mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!context.mounted) return;
      showAppSnackBar(context, 'Could not delete the settlement.', error: true);
    }
  }

  Future<void> _confirmSettlement(
    BuildContext context,
    Settlement settlement,
  ) async {
    try {
      await api.patch(
        '/trips/${summary.trip.tripId}/settlements/${settlement.settlementId}',
        {'confirmed': true},
      );
      if (!context.mounted) return;
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Marked as received', success: true);
      await onRefresh();
    } on ApiException catch (error) {
      if (!context.mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!context.mounted) return;
      showAppSnackBar(
        context,
        'Could not confirm the settlement.',
        error: true,
      );
    }
  }

  Future<void> _openPaymentLink(
    BuildContext context,
    String method,
    String handle, {
    required double amount,
    required String currency,
  }) async {
    if (method == 'zelle') {
      await Clipboard.setData(ClipboardData(text: handle));
      if (context.mounted) {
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
      if (context.mounted) {
        showAppSnackBar(context, 'Payment handle copied: $handle');
      }
      return;
    }
    final launched = await launchUrl(
      Uri.parse(link),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      showAppSnackBar(context, 'Could not open the payment app.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final currency = summary.trip.currency;
    final suggestions = computeSettlementSuggestions(summary.balances);
    final pending = summary.pendingSettlements;
    final confirmed = summary.settlements
        .where((settlement) => settlement.confirmedAt != null)
        .toList();
    final allSettled = suggestions.isEmpty && pending.isEmpty;

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 96),
        children: [
          if (allSettled)
            Padding(
              padding: const EdgeInsets.fromLTRB(32, 8, 32, 24),
              child: Text(
                'Everyone’s settled up.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 17, color: colors.text2),
              ),
            ),
          if (suggestions.isNotEmpty)
            GroupedSection(
              header: 'Suggested payments',
              footer: 'The fewest payments that square everyone up.',
              children: [
                for (final suggestion in suggestions)
                  GroupedRow(
                    title:
                        '${_name(suggestion.from)} → ${_name(suggestion.to)}',
                    value: formatCurrency(suggestion.amount, currency),
                    valueColor: colors.text,
                    trailing: TextButton(
                      onPressed: () => _recordSettlement(context, suggestion),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 32),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        textStyle: context.buttonLabel(17, FontWeight.w600),
                      ),
                      child: const Text('Record'),
                    ),
                  ),
              ],
            ),
          if (pending.isNotEmpty)
            GroupedSection(
              header: 'Waiting for confirmation',
              children: [
                for (final settlement in pending)
                  _PendingSettlementCard(
                    settlement: settlement,
                    summary: summary,
                    nameOf: _name,
                    memberOf: _member,
                    onConfirm: () => _confirmSettlement(context, settlement),
                    onPay: (method, handle) => _openPaymentLink(
                      context,
                      method,
                      handle,
                      amount: settlement.amount,
                      currency: settlement.currency,
                    ),
                    onMore: _canModify(settlement)
                        ? () => _showSettlementActions(context, settlement)
                        : null,
                  ),
              ],
            ),
          GroupedSection(
            header: 'Balances',
            separatorIndent: 56,
            children: [
              for (final row in summary.balances)
                GroupedRow(
                  leading: MemberAvatar(
                    memberId: row.memberId,
                    displayName: row.displayName,
                    radius: 14,
                  ),
                  title: row.memberId == summary.currentUserId
                      ? '${row.displayName} (you)'
                      : row.displayName,
                  trailing: _BalanceValue(
                    balance: row.balance,
                    currency: currency,
                  ),
                ),
            ],
          ),
          // Free-form escape hatch: any payer, any recipient, any amount —
          // for money that moved outside the suggested pairings.
          if (summary.members.length > 1)
            GroupedSection(
              children: [
                GroupedRow(
                  title: 'Record a different payment',
                  titleColor: colors.accent,
                  onTap: () => _recordSettlement(context),
                ),
              ],
            ),
          if (confirmed.isNotEmpty)
            GroupedSection(
              header: 'History',
              children: [
                for (final settlement in confirmed)
                  GroupedRow(
                    title:
                        '${_name(settlement.fromMemberId)} paid '
                        '${_name(settlement.toMemberId)}',
                    subtitle:
                        (settlement.note != null && settlement.note!.isNotEmpty)
                        ? settlement.note
                        : formatShortDate(settlement.createdAt),
                    value: formatCurrency(
                      settlement.amount,
                      settlement.currency,
                    ),
                    // Only those allowed to edit/delete get the tap target.
                    onTap: _canModify(settlement)
                        ? () => _showSettlementActions(context, settlement)
                        : null,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// "owes $12.00" (orange) / "gets $12.00" (green) / "settled".
class _BalanceValue extends StatelessWidget {
  final double balance;
  final String currency;

  const _BalanceValue({required this.balance, required this.currency});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (balance.abs() <= 0.01) {
      return Text(
        'settled',
        style: TextStyle(fontSize: 17, color: colors.text2),
      );
    }
    final owed = balance > 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          owed ? 'gets ' : 'owes ',
          style: TextStyle(fontSize: 15, color: colors.text2),
        ),
        AnimatedAmount(
          amount: balance.abs(),
          currency: currency,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: owed ? colors.green : colors.orange,
          ),
        ),
      ],
    );
  }
}

class _PendingSettlementCard extends StatelessWidget {
  final Settlement settlement;
  final TripSummary summary;
  final String Function(String memberId) nameOf;
  final TripMember? Function(String memberId) memberOf;
  final VoidCallback onConfirm;
  final void Function(String method, String handle) onPay;

  /// Opens edit/delete actions; null when the viewer isn't allowed.
  final VoidCallback? onMore;

  const _PendingSettlementCard({
    required this.settlement,
    required this.summary,
    required this.nameOf,
    required this.memberOf,
    required this.onConfirm,
    required this.onPay,
    this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final currentUserId = summary.currentUserId;
    final isPayer = settlement.fromMemberId == currentUserId;
    final canConfirm =
        settlement.fromMemberId == currentUserId ||
        settlement.toMemberId == currentUserId ||
        summary.trip.ownerId == currentUserId;
    final recipientMethods = memberOf(settlement.toMemberId)?.paymentMethods;

    final payButtons = <Widget>[];
    if (isPayer && recipientMethods != null) {
      // Preferred method first, and visually loudest — "pay this person
      // through this method" should be a single obvious tap.
      final ordered = recipientMethods.orderedKeys;
      for (var i = 0; i < ordered.length; i++) {
        final method = ordered[i];
        final handle = recipientMethods.handleFor(method)!;
        final icon = method == 'venmo'
            ? Icons.bolt_rounded
            : method == 'paypal'
            ? Icons.account_balance_wallet_rounded
            : Icons.copy_rounded;
        final label = method == 'venmo'
            ? 'Venmo'
            : method == 'paypal'
            ? 'PayPal'
            : 'Zelle';
        final isPreferred = i == 0 && recipientMethods.primary == method;
        payButtons.add(
          isPreferred
              ? FilledButton.icon(
                  onPressed: () => onPay(method, handle),
                  icon: Icon(icon, size: 16),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    textStyle: context.buttonLabel(15, FontWeight.w600),
                  ),
                  label: Text('Pay with $label'),
                )
              : OutlinedButton.icon(
                  onPressed: () => onPay(method, handle),
                  icon: Icon(icon, size: 16),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    textStyle: context.buttonLabel(15, FontWeight.w600),
                  ),
                  label: Text(label),
                ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${nameOf(settlement.fromMemberId)} → '
                  '${nameOf(settlement.toMemberId)}',
                  style: const TextStyle(fontSize: 17),
                ),
              ),
              Text(
                formatCurrency(settlement.amount, settlement.currency),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  fontFeatures: kTabularFigures,
                ),
              ),
              if (onMore != null)
                IconButton(
                  onPressed: onMore,
                  icon: const Icon(Icons.more_horiz_rounded, size: 22),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Edit or delete',
                )
              else
                const SizedBox(width: 8),
            ],
          ),
          if (settlement.note != null && settlement.note!.isNotEmpty)
            Text(
              settlement.note!,
              style: TextStyle(fontSize: 15, color: context.colors.text2),
            ),
          if (payButtons.isNotEmpty || canConfirm) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...payButtons,
                if (canConfirm)
                  OutlinedButton(
                    onPressed: onConfirm,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      textStyle: context.buttonLabel(15, FontWeight.w600),
                    ),
                    child: const Text('Confirm received'),
                  ),
              ],
            ),
          ],
        ],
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
        runSpacing: 6,
        children: [
          for (var i = 0; i < ordered.length; i++)
            (i == 0 && resolvedMethods.primary == ordered[i])
                ? FilledButton.tonalIcon(
                    onPressed: () => onPay(
                      ordered[i],
                      resolvedMethods.handleFor(ordered[i])!,
                      _enteredAmount,
                    ),
                    icon: Icon(
                      ordered[i] == 'venmo'
                          ? Icons.bolt_rounded
                          : ordered[i] == 'paypal'
                          ? Icons.account_balance_wallet_rounded
                          : Icons.copy_rounded,
                      size: 16,
                    ),
                    label: Text(
                      '${ordered[i] == 'venmo'
                          ? 'Venmo'
                          : ordered[i] == 'paypal'
                          ? 'PayPal'
                          : 'Zelle'} · preferred',
                    ),
                  )
                : OutlinedButton.icon(
                    onPressed: () => onPay(
                      ordered[i],
                      resolvedMethods.handleFor(ordered[i])!,
                      _enteredAmount,
                    ),
                    icon: Icon(
                      ordered[i] == 'venmo'
                          ? Icons.bolt_rounded
                          : ordered[i] == 'paypal'
                          ? Icons.account_balance_wallet_rounded
                          : Icons.copy_rounded,
                      size: 16,
                    ),
                    style: OutlinedButton.styleFrom(),
                    label: Text(
                      ordered[i] == 'venmo'
                          ? 'Venmo'
                          : ordered[i] == 'paypal'
                          ? 'PayPal'
                          : 'Zelle',
                    ),
                  ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        'Send the money there, then record it below so balances update.',
        style: TextStyle(fontSize: 12, color: context.colors.text2),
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
              style: Theme.of(context).textTheme.titleMedium,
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
                label: 'FROM',
                value: _fromMemberId,
                onChanged: (value) => setState(() => _fromMemberId = value),
              ),
              const SizedBox(height: 8),
              _memberDropdown(
                label: 'TO',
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
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: context.colors.red, fontSize: 13),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(_isEditing ? 'Save changes' : 'Record payment'),
            ),
          ],
        ),
      ),
    );
  }
}
