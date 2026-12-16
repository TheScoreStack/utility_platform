import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../../core/api_client.dart';
import '../../../core/app_theme.dart';
import '../../../core/expense_categories.dart';
import '../../../core/formatters.dart';
import '../../../core/grouped_list.dart';
import '../../../core/split_math.dart';
import '../../../models/models.dart';
import 'member_avatar.dart';

/// Where the sheet hands off instead of saving: the receipt camera or the
/// itemized ("By item") editor. The caller opens it.
enum QuickExpenseRedirect { scan, itemized }

class QuickExpenseResult {
  final double total;
  final int peopleCount;
  final String currency;

  /// True when the expense was saved as a private draft.
  final bool draft;

  /// Set when nothing was saved and the caller should open another flow.
  final QuickExpenseRedirect? redirect;

  const QuickExpenseResult({
    required this.total,
    required this.peopleCount,
    required this.currency,
    this.draft = false,
  }) : redirect = null;

  const QuickExpenseResult.redirect(QuickExpenseRedirect to)
    : total = 0,
      peopleCount = 0,
      currency = '',
      draft = false,
      redirect = to;
}

/// Full-height "Add expense" sheet: amount first (big, centered,
/// autofocused), what it was for, who paid (avatar row), and how to split
/// (Equally / Amounts / Percent, plus "By item" when [allowRedirects]).
/// Saves from the header so the action stays above the keyboard. POSTs
/// cent-exact allocations matching the server's even-split math.
///
/// With [initialExpense] it edits in place via PATCH. Draft/published
/// status is left untouched.
Future<QuickExpenseResult?> showQuickExpenseSheet({
  required BuildContext context,
  required ApiClient api,
  required TripSummary summary,
  Expense? initialExpense,
  bool duplicate = false,
  bool allowRedirects = false,
}) {
  return showModalBottomSheet<QuickExpenseResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _QuickExpenseSheet(
      api: api,
      summary: summary,
      initialExpense: initialExpense,
      duplicate: duplicate,
      allowRedirects: allowRedirects && initialExpense == null,
    ),
  );
}

class _QuickExpenseSheet extends StatefulWidget {
  final ApiClient api;
  final TripSummary summary;
  final Expense? initialExpense;

  /// With [initialExpense], saves a NEW expense seeded from it instead of
  /// editing in place.
  final bool duplicate;

  /// Offer "By item" and "Scan the receipt instead" (new expenses only).
  final bool allowRedirects;

  const _QuickExpenseSheet({
    required this.api,
    required this.summary,
    this.initialExpense,
    this.duplicate = false,
    this.allowRedirects = false,
  });

  @override
  State<_QuickExpenseSheet> createState() => _QuickExpenseSheetState();
}

class _QuickExpenseSheetState extends State<_QuickExpenseSheet> {
  final _amountController = TextEditingController();
  final _descriptionController = TextEditingController();
  late String _payerId;
  late final Set<String> _selectedMemberIds;
  bool _saving = false;
  bool _savingAsDraft = false;
  String? _error;

  /// 'none' | 'weekly' | 'monthly' — creates a repeating template alongside
  /// the expense. Only offered when creating (not editing) with even split.
  String _cadence = 'none';

  /// Canonical category id, or null for uncategorized.
  String? _categoryId;

  /// 'even' | 'percent' | 'exact'.
  String _splitMode = 'even';

  /// Per-member share inputs (percent or exact amount, per [_splitMode]).
  final Map<String, TextEditingController> _shareControllers = {};

  TextEditingController _shareController(String memberId) =>
      _shareControllers.putIfAbsent(memberId, () {
        final controller = TextEditingController();
        controller.addListener(() => setState(() {}));
        return controller;
      });

  double _shareValue(String memberId) =>
      double.tryParse(
        (_shareControllers[memberId]?.text ?? '').trim().replaceAll(',', '.'),
      ) ??
      0;

  List<TripMember> get _members => widget.summary.members;

  String get _currency => widget.summary.trip.currency;

  bool get _isEditing => widget.initialExpense != null && !widget.duplicate;

  @override
  void initState() {
    super.initState();
    final memberIds = _members.map((member) => member.memberId).toSet();
    final initial = widget.initialExpense;
    if (initial != null) {
      _amountController.text = initial.total.toStringAsFixed(2);
      _descriptionController.text = initial.description;
      _categoryId = resolveExpenseCategory(initial.category)?.id;
      _payerId = memberIds.contains(initial.paidByMemberId)
          ? initial.paidByMemberId
          : _members.first.memberId;
      final shared = initial.sharedWithMemberIds
          .where(memberIds.contains)
          .toSet();
      _selectedMemberIds = shared.isEmpty ? {...memberIds} : shared;

      // Uneven allocations (from web custom splits or a previous exact
      // split) open in exact mode with the amounts prefilled.
      final allocations = initial.allocations;
      if (allocations.length > 1) {
        final amounts = allocations.map((a) => a.amount).toList()..sort();
        if ((amounts.last - amounts.first).abs() > 0.011) {
          _splitMode = 'exact';
          for (final allocation in allocations) {
            if (memberIds.contains(allocation.memberId)) {
              _shareController(allocation.memberId).text = allocation.amount
                  .toStringAsFixed(2);
            }
          }
        }
      }
    } else {
      _payerId = memberIds.contains(widget.summary.currentUserId)
          ? widget.summary.currentUserId
          : _members.first.memberId;
      _selectedMemberIds = {...memberIds};
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    for (final controller in _shareControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  double get _amount =>
      double.tryParse(_amountController.text.trim().replaceAll(',', '.')) ?? 0;

  double get _selectedSharesSum => _members
      .map((member) => member.memberId)
      .where(_selectedMemberIds.contains)
      .fold(0.0, (sum, id) => sum + _shareValue(id));

  String? get _blockedReason {
    if (_amount <= 0) return 'Enter an amount';
    if (_selectedMemberIds.isEmpty) return 'Pick who shared it';
    if (_splitMode == 'percent' && (_selectedSharesSum - 100).abs() > 0.5) {
      return 'Percentages must total 100';
    }
    if (_splitMode == 'exact' && (_selectedSharesSum - _amount).abs() > 0.05) {
      return 'Shares must add up to the total';
    }
    return null;
  }

  /// Cent-exact custom allocations for percent/exact mode. Rounding drift
  /// lands on the largest share (percent uses largest-remainder).
  List<MapEntry<String, double>> _customAllocations(double total) {
    final ids = _members
        .map((member) => member.memberId)
        .where(_selectedMemberIds.contains)
        .toList();
    final totalCents = (total * 100).round();

    if (_splitMode == 'exact') {
      final entries = [
        for (final id in ids)
          if (_shareValue(id) > 0) MapEntry(id, roundCents(_shareValue(id))),
      ];
      final sumCents = entries.fold<int>(
        0,
        (sum, entry) => sum + (entry.value * 100).round(),
      );
      final diff = totalCents - sumCents;
      if (diff != 0 && entries.isNotEmpty) {
        entries.sort((a, b) => b.value.compareTo(a.value));
        entries[0] = MapEntry(
          entries[0].key,
          roundCents(entries[0].value + diff / 100),
        );
      }
      return entries;
    }

    // Percent: floor everyone, then hand out leftover cents by largest
    // fractional part.
    final raw = [for (final id in ids) totalCents * _shareValue(id) / 100];
    final cents = [for (final value in raw) value.floor()];
    var remainder = totalCents - cents.fold<int>(0, (a, b) => a + b);
    final order = List.generate(ids.length, (i) => i)
      ..sort((a, b) => (raw[b] - cents[b]).compareTo(raw[a] - cents[a]));
    var cursor = 0;
    while (remainder > 0 && order.isNotEmpty) {
      cents[order[cursor % order.length]] += 1;
      remainder -= 1;
      cursor += 1;
    }
    while (remainder < 0 && order.isNotEmpty) {
      cents[order[order.length - 1 - (cursor % order.length)]] -= 1;
      remainder += 1;
      cursor += 1;
    }
    return [
      for (var i = 0; i < ids.length; i++)
        if (cents[i] > 0) MapEntry(ids[i], cents[i] / 100),
    ];
  }

  Future<void> _save({required bool draft}) async {
    final total = roundCents(_amount);
    final List<Map<String, dynamic>> allocationMaps;
    final List<String> sharedWith;
    if (_splitMode == 'even') {
      final memberIds = _members
          .map((member) => member.memberId)
          .where(_selectedMemberIds.contains)
          .toList();
      // Matches the server's resolveRemainderTarget: paidBy absorbs leftover
      // cents when included in the split, otherwise the last member does.
      final allocations = buildEvenSplitAllocations(
        total,
        memberIds,
        remainderMemberId: _payerId,
      );
      allocationMaps = [
        for (final allocation in allocations)
          {'memberId': allocation.memberId, 'amount': allocation.amount},
      ];
      sharedWith = memberIds;
    } else {
      final custom = _customAllocations(total);
      allocationMaps = [
        for (final entry in custom)
          {'memberId': entry.key, 'amount': entry.value},
      ];
      sharedWith = [for (final entry in custom) entry.key];
    }
    final description = _descriptionController.text.trim();

    setState(() {
      _saving = true;
      _savingAsDraft = draft;
      _error = null;
    });
    try {
      final payload = {
        'description': description.isEmpty ? 'Expense' : description,
        if (_categoryId != null) 'category': _categoryId,
        'total': total,
        'currency': _currency,
        'paidByMemberId': _payerId,
        'sharedWithMemberIds': sharedWith,
        'splitEvenly': _splitMode == 'even',
        'allocations': allocationMaps,
        if (draft) 'draft': true,
      };
      final tripId = widget.summary.trip.tripId;
      if (_isEditing) {
        // PATCH keeps draft/published status as-is; publishing stays a
        // separate explicit action.
        await widget.api.patch(
          '/trips/$tripId/expenses/${widget.initialExpense!.expenseId}',
          payload,
        );
      } else {
        await widget.api.post('/trips/$tripId/expenses', payload);
        if (_cadence != 'none') {
          // Today's expense was just recorded; the template takes over from
          // the next cycle.
          await widget.api.post('/trips/$tripId/recurring', {
            'description': description.isEmpty ? 'Expense' : description,
            'total': total,
            'currency': _currency,
            'paidByMemberId': _payerId,
            'sharedWithMemberIds': sharedWith,
            'cadence': _cadence,
          });
        }
      }
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(
        QuickExpenseResult(
          total: total,
          peopleCount: sharedWith.length,
          currency: _currency,
          draft: _isEditing ? widget.initialExpense!.draft : draft,
        ),
      );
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
        _error = 'Could not save the expense.';
      });
    }
  }

  void _trySave({required bool draft}) {
    if (_saving) return;
    final blocked = _blockedReason;
    if (blocked != null) {
      HapticFeedback.lightImpact();
      setState(() => _error = blocked);
      return;
    }
    _save(draft: draft);
  }

  void _redirect(QuickExpenseRedirect to) {
    if (_saving) return;
    Navigator.of(context).pop(QuickExpenseResult.redirect(to));
  }

  String _displayName(TripMember member) =>
      member.memberId == widget.summary.currentUserId
      ? 'You'
      : firstName(member.displayName);

  /// Cent-exact even shares for display, matching what gets saved.
  Map<String, double> get _evenShares {
    if (_amount <= 0 || _selectedMemberIds.isEmpty) return const {};
    final ids = _members
        .map((member) => member.memberId)
        .where(_selectedMemberIds.contains)
        .toList();
    return {
      for (final allocation in buildEvenSplitAllocations(
        roundCents(_amount),
        ids,
        remainderMemberId: _payerId,
      ))
        allocation.memberId: allocation.amount,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final blocked = _blockedReason != null;
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final title = _isEditing
        ? (widget.initialExpense!.draft ? 'Edit draft' : 'Edit expense')
        : 'Add expense';
    final evenShares = _splitMode == 'even' ? _evenShares : const {};
    final date = _isEditing
        ? DateTime.tryParse(widget.initialExpense!.createdAt)?.toLocal()
        : DateTime.now();
    final labelStyle = sectionHeaderStyle(context);

    return SizedBox(
      height: double.infinity,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header: Cancel | title | Save — always above the keyboard.
            SizedBox(
              height: 52,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: _saving
                              ? null
                              : () => Navigator.of(context).pop(),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                    ),
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: _saving && !_savingAsDraft
                            ? const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 14),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : TextButton(
                                onPressed: _saving
                                    ? null
                                    : () => _trySave(draft: false),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  foregroundColor: blocked
                                      ? colors.text3
                                      : colors.ink,
                                  textStyle: context.buttonLabel(
                                    17,
                                    FontWeight.w600,
                                  ),
                                ),
                                child: const Text('Save'),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  kPageGutter,
                  0,
                  kPageGutter,
                  24,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 26),
                    // Amount first: big, centered, small muted symbol.
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          currencySymbol(_currency),
                          style: moneyStyle(
                            size: 32,
                            height: 44 / 32,
                            color: colors.text2,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Flexible(
                          child: IntrinsicWidth(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 48),
                              child: TextField(
                                controller: _amountController,
                                autofocus: true,
                                enabled: !_saving,
                                onChanged: (_) => setState(() => _error = null),
                                textAlign: TextAlign.center,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                inputFormatters: [
                                  FilteringTextInputFormatter.allow(
                                    RegExp(r'[0-9.,]'),
                                  ),
                                  LengthLimitingTextInputFormatter(9),
                                ],
                                style: moneyStyle(
                                  size: 64,
                                  height: 70 / 64,
                                  letterSpacing: -1.5,
                                  color: colors.text,
                                ),
                                decoration: InputDecoration.collapsed(
                                  hintText: '0',
                                  hintStyle: moneyStyle(
                                    size: 64,
                                    height: 70 / 64,
                                    letterSpacing: -1.5,
                                    color: colors.text3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _descriptionController,
                      enabled: !_saving,
                      textAlign: TextAlign.center,
                      textCapitalization: TextCapitalization.sentences,
                      autocorrect: true,
                      maxLength: 200,
                      textInputAction: TextInputAction.done,
                      style: TextStyle(
                        fontSize: 20,
                        height: 28 / 20,
                        color: colors.text,
                      ),
                      decoration: InputDecoration.collapsed(
                        hintText: 'What was it for?',
                        hintStyle: TextStyle(
                          fontSize: 20,
                          height: 28 / 20,
                          color: colors.text2,
                        ),
                      ).copyWith(counterText: ''),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: expenseCategories
                            .map(
                              (category) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(
                                    '${category.icon} ${category.label}',
                                  ),
                                  selected: _categoryId == category.id,
                                  onSelected: _saving
                                      ? null
                                      : (_) {
                                          HapticFeedback.selectionClick();
                                          setState(
                                            () => _categoryId =
                                                _categoryId == category.id
                                                ? null
                                                : category.id,
                                          );
                                        },
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Text('Paid by', style: labelStyle),
                    const SizedBox(height: 10),
                    _PayerPicker(
                      members: _members,
                      selectedId: _payerId,
                      nameOf: _displayName,
                      onSelected: _saving
                          ? null
                          : (memberId) {
                              HapticFeedback.selectionClick();
                              setState(() => _payerId = memberId);
                            },
                    ),
                    const SizedBox(height: 26),
                    Row(
                      children: [
                        Text('Split', style: labelStyle),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: PlainSegmented<String>(
                                value: _splitMode,
                                options: [
                                  ('even', 'Equally'),
                                  ('exact', 'Amounts'),
                                  ('percent', 'Percent'),
                                  if (widget.allowRedirects)
                                    ('item', 'By item'),
                                ],
                                onChanged: _saving
                                    ? null
                                    : (mode) {
                                        HapticFeedback.selectionClick();
                                        if (mode == 'item') {
                                          _redirect(
                                            QuickExpenseRedirect.itemized,
                                          );
                                          return;
                                        }
                                        setState(() {
                                          _splitMode = mode;
                                          _error = null;
                                          // Recurring templates are
                                          // even-split only.
                                          if (_splitMode != 'even') {
                                            _cadence = 'none';
                                          }
                                        });
                                      },
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (final member in _members)
                      _SplitMemberRow(
                        name: _displayName(member),
                        selected: _selectedMemberIds.contains(member.memberId),
                        onToggle: _saving
                            ? null
                            : () => setState(() {
                                _error = null;
                                if (!_selectedMemberIds.remove(
                                  member.memberId,
                                )) {
                                  _selectedMemberIds.add(member.memberId);
                                }
                              }),
                        trailing: !_selectedMemberIds.contains(member.memberId)
                            ? null
                            : _splitMode == 'even'
                            ? (evenShares[member.memberId] == null
                                  ? null
                                  : Text(
                                      formatCurrency(
                                        evenShares[member.memberId]!,
                                        _currency,
                                      ),
                                      style: moneyStyle(
                                        size: 17,
                                        weight: FontWeight.w500,
                                      ),
                                    ))
                            : SizedBox(
                                width: 110,
                                child: TextField(
                                  controller: _shareController(member.memberId),
                                  enabled: !_saving,
                                  textAlign: TextAlign.right,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'[0-9.,]'),
                                    ),
                                    LengthLimitingTextInputFormatter(9),
                                  ],
                                  style: moneyStyle(
                                    size: 17,
                                    weight: FontWeight.w500,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: '0',
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    prefixText: _splitMode == 'exact'
                                        ? '${currencySymbol(_currency)} '
                                        : null,
                                    suffixText: _splitMode == 'percent'
                                        ? '%'
                                        : null,
                                  ),
                                ),
                              ),
                      ),
                    if (_splitMode != 'even')
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _splitMode == 'percent'
                              ? '${_selectedSharesSum.toStringAsFixed(1)}% of 100%'
                              : '${formatCurrency(_selectedSharesSum, _currency)} of '
                                    '${formatCurrency(_amount, _currency)}',
                          style: moneyStyle(
                            size: 15,
                            weight: FontWeight.w400,
                            color: _blockedReason == null
                                ? colors.text2
                                : colors.owe,
                          ),
                        ),
                      ),
                    if (date != null)
                      SizedBox(
                        height: 52,
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Date',
                                style: TextStyle(fontSize: 17),
                              ),
                            ),
                            Text(
                              DateUtils.isSameDay(date, DateTime.now())
                                  ? 'Today'
                                  : DateFormat('EEE, MMM d').format(date),
                              style: TextStyle(
                                fontSize: 17,
                                color: colors.text2,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (!_isEditing && _splitMode == 'even') ...[
                      Divider(
                        height: 0.5,
                        thickness: 0.5,
                        color: colors.separator,
                      ),
                      SizedBox(
                        height: 52,
                        child: Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Repeats',
                                style: TextStyle(fontSize: 17),
                              ),
                            ),
                            PlainSegmented<String>(
                              value: _cadence,
                              options: const [
                                ('none', 'Never'),
                                ('weekly', 'Weekly'),
                                ('monthly', 'Monthly'),
                              ],
                              onChanged: _saving
                                  ? null
                                  : (value) {
                                      HapticFeedback.selectionClick();
                                      setState(() => _cadence = value);
                                    },
                            ),
                          ],
                        ),
                      ),
                      if (_cadence != 'none')
                        Text(
                          'Adds this expense automatically every '
                          '${_cadence == 'weekly' ? 'week' : 'month'} — manage '
                          'it from the Repeating section.',
                          style: TextStyle(fontSize: 13, color: colors.text2),
                        ),
                    ],
                    if (_error != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _error!,
                        style: TextStyle(color: colors.red, fontSize: 15),
                      ),
                    ],
                    if (!_isEditing && _cadence == 'none') ...[
                      const SizedBox(height: 12),
                      Center(
                        child: _saving && _savingAsDraft
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : TextButton(
                                onPressed: _saving
                                    ? null
                                    : () => _trySave(draft: true),
                                style: TextButton.styleFrom(
                                  textStyle: context.buttonLabel(
                                    15,
                                    FontWeight.w600,
                                  ),
                                ),
                                child: const Text('Save as draft'),
                              ),
                      ),
                      Text(
                        'Only you can see drafts until you publish.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: colors.text2),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (widget.allowRedirects && !keyboardOpen)
              Padding(
                padding: EdgeInsets.fromLTRB(
                  kPageGutter,
                  8,
                  kPageGutter,
                  bottomInset > 12 ? bottomInset : 12,
                ),
                child: Center(
                  child: FillButton(
                    label: 'Scan the receipt instead',
                    icon: Icons.photo_camera_outlined,
                    fontSize: 15,
                    compact: true,
                    onPressed: _saving
                        ? null
                        : () => _redirect(QuickExpenseRedirect.scan),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Row of 52pt member avatars with names under; the payer gets a 2pt ink
/// ring with a 3pt ground gap.
class _PayerPicker extends StatelessWidget {
  final List<TripMember> members;
  final String selectedId;
  final String Function(TripMember) nameOf;
  final void Function(String memberId)? onSelected;

  const _PayerPicker({
    required this.members,
    required this.selectedId,
    required this.nameOf,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    Widget item(TripMember member) {
      final selected = member.memberId == selectedId;
      return Semantics(
        button: true,
        selected: selected,
        label: 'Paid by ${nameOf(member)}',
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onSelected == null ? null : () => onSelected!(member.memberId),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? colors.ink : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: MemberAvatar(
                    memberId: member.memberId,
                    displayName: member.displayName,
                    radius: 26,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  nameOf(member),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 18 / 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    color: selected ? colors.text : colors.text2,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (members.length <= 5) {
      return Row(
        children: [
          for (final member in members) Expanded(child: item(member)),
          for (var i = members.length; i < 4; i++) const Spacer(),
        ],
      );
    }
    return SizedBox(
      height: 84,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final member in members)
            SizedBox(width: 76, child: item(member)),
        ],
      ),
    );
  }
}

/// Check circle, name, and the member's share (or a share input) with a
/// hairline under the text column.
class _SplitMemberRow extends StatelessWidget {
  final String name;
  final bool selected;
  final VoidCallback? onToggle;
  final Widget? trailing;

  const _SplitMemberRow({
    required this.name,
    required this.selected,
    required this.onToggle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      checked: selected,
      label: name,
      child: InkWell(
        onTap: onToggle,
        child: SizedBox(
          height: 52,
          child: Row(
            children: [
              CheckCircle(checked: selected),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: colors.separator, width: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 17,
                            color: selected ? colors.text : colors.text2,
                          ),
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
