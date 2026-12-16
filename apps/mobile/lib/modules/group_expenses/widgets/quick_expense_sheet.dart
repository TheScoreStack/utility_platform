import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api_client.dart';
import '../../../core/app_theme.dart';
import '../../../core/expense_categories.dart';
import '../../../core/formatters.dart';
import '../../../core/split_math.dart';
import '../../../models/models.dart';
import 'member_avatar.dart';

class QuickExpenseResult {
  final double total;
  final int peopleCount;
  final String currency;

  /// True when the expense was saved as a private draft.
  final bool draft;

  const QuickExpenseResult({
    required this.total,
    required this.peopleCount,
    required this.currency,
    this.draft = false,
  });
}

/// Compact bottom-sheet form for a manual, evenly split expense: big amount
/// field, description, payer, member chips. POSTs with `splitEvenly: true`
/// plus cent-exact allocations matching the server's even-split math.
///
/// With [initialExpense] it edits in place via PATCH, re-splitting evenly
/// across the selected members. Draft/published status is left untouched.
Future<QuickExpenseResult?> showQuickExpenseSheet({
  required BuildContext context,
  required ApiClient api,
  required TripSummary summary,
  Expense? initialExpense,
  bool duplicate = false,
}) {
  return showModalBottomSheet<QuickExpenseResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _QuickExpenseSheet(
      api: api,
      summary: summary,
      initialExpense: initialExpense,
      duplicate: duplicate,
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

  const _QuickExpenseSheet({
    required this.api,
    required this.summary,
    this.initialExpense,
    this.duplicate = false,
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

  @override
  Widget build(BuildContext context) {
    final blockedReason = _blockedReason;
    final perHead = _selectedMemberIds.isEmpty || _amount <= 0
        ? null
        : _amount / _selectedMemberIds.length;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 0,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 80,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(44, 36),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      _isEditing
                          ? (widget.initialExpense!.draft
                                ? 'Edit draft'
                                : 'Edit expense')
                          : 'Quick expense',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: 80),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _amountController,
                autofocus: true,
                enabled: !_saving,
                onChanged: (_) => setState(() {}),
                textAlign: TextAlign.center,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                ],
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w700,
                  fontFeatures: kTabularFigures,
                ),
                decoration: InputDecoration(
                  hintText: '0.00',
                  hintStyle: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: context.colors.text.withValues(alpha: 0.25),
                  ),
                  // Muted currency symbol so the amount reads unambiguously.
                  prefixText: '${currencySymbol(_currency)} ',
                  prefixStyle: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: context.colors.text3,
                  ),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  disabledBorder: InputBorder.none,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _descriptionController,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'What was it for?'),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: expenseCategories
                      .map(
                        (category) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text('${category.icon} ${category.label}'),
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
              const SizedBox(height: 20),
              Row(
                children: [
                  Text('Paid by', style: sectionHeaderStyle(context)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: DropdownButton<String>(
                      value: _payerId,
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      borderRadius: BorderRadius.circular(12),
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _payerId = value);
                              }
                            },
                      items: _members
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
              ),
              const SizedBox(height: 8),
              Text(switch (_splitMode) {
                'percent' => 'Split by percentage',
                'exact' => 'Split by exact amounts',
                _ => 'Split evenly between',
              }, style: sectionHeaderStyle(context)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _members
                    .map(
                      (member) => MemberToggleChip(
                        memberId: member.memberId,
                        displayName: firstName(member.displayName),
                        selected: _selectedMemberIds.contains(member.memberId),
                        onTap: _saving
                            ? () {}
                            : () {
                                setState(() {
                                  if (!_selectedMemberIds.remove(
                                    member.memberId,
                                  )) {
                                    _selectedMemberIds.add(member.memberId);
                                  }
                                });
                              },
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'even', label: Text('Evenly')),
                  ButtonSegment(value: 'percent', label: Text('By %')),
                  ButtonSegment(value: 'exact', label: Text('Exact')),
                ],
                selected: {_splitMode},
                showSelectedIcon: false,
                expandedInsets: EdgeInsets.zero,
                onSelectionChanged: _saving
                    ? null
                    : (selection) {
                        HapticFeedback.selectionClick();
                        setState(() {
                          _splitMode = selection.first;
                          // Recurring templates are even-split only.
                          if (_splitMode != 'even') _cadence = 'none';
                        });
                      },
              ),
              if (_splitMode != 'even') ...[
                const SizedBox(height: 8),
                ..._members
                    .where(
                      (member) => _selectedMemberIds.contains(member.memberId),
                    )
                    .map(
                      (member) => Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          children: [
                            MemberAvatar(
                              memberId: member.memberId,
                              displayName: member.displayName,
                              radius: 11,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                firstName(member.displayName),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            SizedBox(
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
                                ],
                                decoration: InputDecoration(
                                  hintText: '0',
                                  isDense: true,
                                  prefixText: _splitMode == 'exact'
                                      ? '${currencySymbol(_currency)} '
                                      : null,
                                  suffixText: _splitMode == 'percent'
                                      ? '%'
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                Text(
                  _splitMode == 'percent'
                      ? '${_selectedSharesSum.toStringAsFixed(1)}% of 100%'
                      : '${formatCurrency(_selectedSharesSum, _currency)} of '
                            '${formatCurrency(_amount, _currency)}',
                  style: TextStyle(
                    fontSize: 13,
                    color: _blockedReason == null
                        ? context.colors.text2
                        : context.colors.orange,
                  ),
                ),
              ],
              if (perHead != null && _splitMode == 'even') ...[
                const SizedBox(height: 8),
                Text(
                  '${formatCurrency(perHead, _currency)} each · '
                  '${_selectedMemberIds.length} '
                  '${_selectedMemberIds.length == 1 ? 'person' : 'people'}',
                  style: TextStyle(fontSize: 13, color: context.colors.text2),
                ),
              ],
              if (!_isEditing && _splitMode == 'even') ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text('Repeats', style: sectionHeaderStyle(context)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment(value: 'none', label: Text('Never')),
                          ButtonSegment(value: 'weekly', label: Text('Weekly')),
                          ButtonSegment(
                            value: 'monthly',
                            label: Text('Monthly'),
                          ),
                        ],
                        selected: {_cadence},
                        showSelectedIcon: false,
                        onSelectionChanged: _saving
                            ? null
                            : (selection) {
                                HapticFeedback.selectionClick();
                                setState(() => _cadence = selection.first);
                              },
                      ),
                    ),
                  ],
                ),
                if (_cadence != 'none') ...[
                  const SizedBox(height: 6),
                  Text(
                    'Adds this expense automatically every '
                    '${_cadence == 'weekly' ? 'week' : 'month'} — manage it '
                    'from the Recurring section.',
                    style: TextStyle(fontSize: 13, color: context.colors.text2),
                  ),
                ],
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: TextStyle(color: context.colors.red, fontSize: 13),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: blockedReason == null && !_saving
                    ? () => _save(draft: false)
                    : null,
                style: FilledButton.styleFrom(minimumSize: const Size(64, 50)),
                child: _saving && !_savingAsDraft
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        blockedReason ??
                            (_isEditing ? 'Save changes' : 'Save expense'),
                      ),
              ),
              if (!_isEditing && _cadence == 'none') ...[
                const SizedBox(height: 4),
                TextButton(
                  onPressed: blockedReason == null && !_saving
                      ? () => _save(draft: true)
                      : null,
                  child: _saving && _savingAsDraft
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save as draft'),
                ),
                Text(
                  'Only you can see drafts until you publish.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: context.colors.text2),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
