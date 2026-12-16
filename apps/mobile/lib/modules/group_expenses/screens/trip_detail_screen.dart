import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/api_client.dart';
import '../../../core/app_theme.dart';
import '../../../core/expense_categories.dart';
import '../../../core/formatters.dart';
import '../../../core/grouped_list.dart';
import '../../../core/person_colors.dart';
import '../../../core/settlement_suggestions.dart';
import '../../../models/models.dart';
import '../widgets/animated_amount.dart';
import '../widgets/balance_chart.dart';
import '../widgets/expense_comments_sheet.dart';
import '../widgets/member_avatar.dart';
import '../widgets/quick_expense_sheet.dart';
import '../widgets/settle_up_view.dart';
import 'members_screen.dart';
import 'receipt_viewer_screen.dart';
import 'recently_deleted_screen.dart';
import 'scan_review_screen.dart';

/// One trip: large title, who you owe and how much, a balance chart, the
/// way into settling up, the expenses by day, and a pinned "Add expense"
/// bar with a receipt-scan button.
class TripDetailScreen extends StatefulWidget {
  final ApiClient api;
  final String tripId;
  final String tripName;

  /// Label on the back button ("Trips", or "Home" from the hub).
  final String backLabel;

  const TripDetailScreen({
    super.key,
    required this.api,
    required this.tripId,
    required this.tripName,
    this.backLabel = 'Trips',
  });

  @override
  State<TripDetailScreen> createState() => _TripDetailScreenState();
}

class _TripDetailScreenState extends State<TripDetailScreen> {
  final _picker = ImagePicker();
  TripSummary? _summary;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Reloads the trip; returns the fresh summary (null on failure) so
  /// pushed screens like settle up can refresh from it.
  Future<TripSummary?> _load() async {
    setState(() {
      _loading = _summary == null;
      _error = null;
    });
    try {
      final data =
          await widget.api.get('/trips/${widget.tripId}')
              as Map<String, dynamic>;
      final summary = TripSummary.fromJson(data);
      PersonColors.register(summary);
      if (!mounted) return summary;
      setState(() {
        _summary = summary;
        _loading = false;
      });
      return summary;
    } on ApiException catch (error) {
      if (!mounted) return null;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return null;
      setState(() {
        _error = 'Could not load this trip.';
        _loading = false;
      });
    }
    return null;
  }

  // ---------------------------------------------------------------- add flow

  /// "Add expense": the quick sheet straight away. Its "By item" split and
  /// "Scan the receipt instead" hand back here to open the itemized editor
  /// or the camera.
  Future<void> _addExpense() async {
    final summary = _summary;
    if (summary == null) return;
    final result = await showQuickExpenseSheet(
      context: context,
      api: widget.api,
      summary: summary,
      allowRedirects: true,
    );
    if (result == null || !mounted) return;
    switch (result.redirect) {
      case QuickExpenseRedirect.scan:
        await _scanReceipt(ImageSource.camera);
        return;
      case QuickExpenseRedirect.itemized:
        await _openItemized();
        return;
      case null:
        break;
    }
    await _load();
    if (!mounted) return;
    _showSavedSnackBar(
      total: result.total,
      currency: result.currency,
      peopleCount: result.peopleCount,
      draft: result.draft,
    );
  }

  /// No-photo manual mode of the review screen: skips analyze + upload.
  Future<void> _openItemized() async {
    final summary = _summary;
    if (summary == null) return;
    final result = await Navigator.of(context).push<ScanSaveResult>(
      MaterialPageRoute(
        builder: (_) => ScanReviewScreen(api: widget.api, summary: summary),
      ),
    );
    if (result == null || !mounted) return;
    await _load();
    if (!mounted) return;
    _showSavedSnackBar(
      total: result.total,
      currency: result.currency,
      peopleCount: result.peopleCount,
      draft: result.draft,
    );
  }

  /// Camera button in the bottom bar: take a photo or pick one.
  Future<void> _chooseReceiptSource() async {
    HapticFeedback.selectionClick();
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                kPageGutter,
                0,
                kPageGutter,
                4,
              ),
              child: Text(
                'Scan a receipt',
                style: sectionHeadingStyle(sheetContext),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                kPageGutter,
                0,
                kPageGutter,
                8,
              ),
              child: Text(
                'We read the items so you can split by item.',
                style: TextStyle(
                  fontSize: 15,
                  color: sheetContext.colors.text2,
                ),
              ),
            ),
            GroupedSection(
              separatorIndent: kPageGutter + 36 + 12,
              separatorAfterLast: false,
              children: [
                GroupedRow(
                  leading: const IconTile(icon: Icons.photo_camera_outlined),
                  title: 'Take a photo',
                  onTap: () => Navigator.of(sheetContext).pop('camera'),
                ),
                GroupedRow(
                  leading: const IconTile(icon: Icons.photo_library_outlined),
                  title: 'Choose from library',
                  onTap: () => Navigator.of(sheetContext).pop('gallery'),
                ),
                GroupedRow(
                  leading: const IconTile(icon: Icons.list_alt_rounded),
                  title: 'Type the items in',
                  onTap: () => Navigator.of(sheetContext).pop('itemized'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'itemized') {
      await _openItemized();
      return;
    }
    await _scanReceipt(
      choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
    );
  }

  Future<void> _scanReceipt(ImageSource source) async {
    final summary = _summary;
    if (summary == null) return;
    final XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        // Receipt OCR reads fine at 1600px; larger camera photos risk the
        // ~6MB API Gateway/Lambda payload cap once base64-encoded (413s).
        imageQuality: 78,
        maxWidth: 1600,
      );
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Could not open the camera or library.',
        error: true,
      );
      return;
    }
    if (picked == null || !mounted) return;

    final bytes = await picked.readAsBytes();
    final fileName = picked.name.isEmpty ? 'receipt.jpg' : picked.name;
    if (!mounted) return;

    final result = await Navigator.of(context).push<ScanSaveResult>(
      MaterialPageRoute(
        builder: (_) => ScanReviewScreen(
          api: widget.api,
          summary: summary,
          imageBytes: bytes,
          fileName: fileName,
        ),
      ),
    );
    if (result == null || !mounted) return;

    await _load();
    if (!mounted) return;
    _showSavedSnackBar(
      total: result.total,
      currency: result.currency,
      peopleCount: result.peopleCount,
      draft: result.draft,
    );
  }

  Future<void> _openSettleUp() async {
    final summary = _summary;
    if (summary == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SettleUpScreen(
          api: widget.api,
          initialSummary: summary,
          reload: _load,
        ),
      ),
    );
    if (mounted) await _load();
  }

  void _showSavedSnackBar({
    required double total,
    required String currency,
    required int peopleCount,
    required bool draft,
  }) {
    showAppSnackBar(
      context,
      draft
          ? 'Draft saved — only you can see it'
          : 'Added ${formatCurrency(total, currency)} · '
                'split across $peopleCount '
                '${peopleCount == 1 ? 'person' : 'people'}',
      success: true,
    );
  }

  // ------------------------------------------------------------------ invite

  /// Base URL for share links, matching the digest Lambda's APP_URL default.
  static const _appBaseUrl = 'https://thestackcore.com';

  Future<void> _openInvite() async {
    final summary = _summary;
    if (summary == null) return;

    try {
      // Fetching the invite auto-creates it server-side on first use, so
      // every member always has a shareable link — no setup step.
      final data =
          await widget.api.get('/trips/${widget.tripId}/invite')
              as Map<String, dynamic>;
      final invite = data['invite'] as Map<String, dynamic>?;
      final inviteId = invite?['inviteId'] as String?;
      if (inviteId == null || inviteId.isEmpty) {
        throw const ApiException('Invite link is unavailable', 500);
      }
      if (!mounted) return;

      // Same join route as the web app (App.tsx: /group-expenses/join/:id).
      final joinUrl = '$_appBaseUrl/group-expenses/join/$inviteId';
      final existingMemberIds = summary.members
          .map((member) => member.memberId)
          .toSet();
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.of(sheetContext).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Invite to ${summary.trip.name}',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Anyone with this link can join the trip.',
                    style: TextStyle(fontSize: 13, color: context.colors.text2),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: context.colors.fill,
                    ),
                    child: Text(
                      joinUrl,
                      style: TextStyle(fontSize: 13, color: context.colors.ink),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: joinUrl));
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                      }
                      if (mounted) {
                        showAppSnackBar(
                          context,
                          'Invite link copied',
                          success: true,
                        );
                      }
                    },
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    label: const Text('Copy link'),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Text(
                    'Add people directly',
                    style: Theme.of(sheetContext).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Search for someone already on Stack Core, or add anyone '
                    'by name — they can claim their spot from the link later.',
                    style: TextStyle(fontSize: 13, color: context.colors.text2),
                  ),
                  const SizedBox(height: 10),
                  _AddPeopleSection(
                    api: widget.api,
                    existingMemberIds: existingMemberIds,
                    onAddUser: (userId, name) async {
                      Navigator.of(sheetContext).pop();
                      await _addMember({'userId': userId}, name);
                    },
                    onAddPlaceholder: (name) async {
                      Navigator.of(sheetContext).pop();
                      await _addMember({'name': name}, name);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not load the invite link.', error: true);
    }
  }

  /// Fetches (auto-creating on first use, like the invite) the expense's
  /// split link — the public page where guests claim their items and pay
  /// without an account — and offers it for copying.
  Future<void> _shareSplitLink(Expense expense) async {
    try {
      final data =
          await widget.api.get(
                '/trips/${widget.tripId}/expenses/${expense.expenseId}/split-link',
              )
              as Map<String, dynamic>;
      final link = data['link'] as Map<String, dynamic>?;
      final shareId = link?['shareId'] as String?;
      if (shareId == null || shareId.isEmpty) {
        throw const ApiException('Split link is unavailable', 500);
      }
      if (!mounted) return;

      // Same claim route as the web app (App.tsx: /s/<shareId>).
      final splitUrl = '$_appBaseUrl/s/$shareId';
      final action = await showModalBottomSheet<String>(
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
                  'Split ${expense.description}',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Anyone with this link can pick the items they had, see '
                  'their share of tax & tip, and pay you — no account or '
                  'app needed.',
                  style: TextStyle(fontSize: 13, color: context.colors.text2),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: context.colors.fill,
                  ),
                  child: Text(
                    splitUrl,
                    style: TextStyle(fontSize: 13, color: context.colors.ink),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: splitUrl));
                    if (sheetContext.mounted) {
                      Navigator.of(sheetContext).pop('copied');
                    }
                  },
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  label: const Text('Copy link'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(sheetContext).pop('revoke'),
                  style: TextButton.styleFrom(
                    foregroundColor: context.colors.red,
                  ),
                  child: const Text(
                    'Revoke link — the current link stops working',
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (!mounted) return;
      if (action == 'copied') {
        showAppSnackBar(context, 'Split link copied', success: true);
      } else if (action == 'revoke') {
        await widget.api.delete(
          '/trips/${widget.tripId}/expenses/${expense.expenseId}/split-link',
        );
        if (!mounted) return;
        showAppSnackBar(
          context,
          'Split link revoked — sharing again creates a fresh one',
          success: true,
        );
      }
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not load the split link.', error: true);
    }
  }

  /// Adds a member — `{'userId': …}` for someone already on the app, or
  /// `{'name': …}` for a placeholder they can claim later via the invite link.
  Future<void> _addMember(
    Map<String, dynamic> entry,
    String displayName,
  ) async {
    try {
      await widget.api.post('/trips/${widget.tripId}/members', {
        'members': [entry],
      });
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Added $displayName to the trip', success: true);
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not add $displayName.', error: true);
    }
  }

  Future<void> _showComments(Expense expense) async {
    final summary = _summary;
    if (summary == null) return;
    await showExpenseCommentsSheet(
      context: context,
      api: widget.api,
      summary: summary,
      expense: expense,
    );
  }

  // --------------------------------------------------------- trip management

  Future<void> _openMembers() async {
    final summary = _summary;
    if (summary == null) return;
    final result = await Navigator.of(context).push<MembersScreenResult>(
      MaterialPageRoute(
        builder: (_) => MembersScreen(api: widget.api, summary: summary),
      ),
    );
    if (!mounted) return;
    if (result == MembersScreenResult.left) {
      // You're no longer on this trip — back to the trip list.
      Navigator.of(context).pop();
      return;
    }
    await _load();
    if (result == MembersScreenResult.invite && mounted) {
      await _openInvite();
    }
  }

  Future<void> _openRecentlyDeleted() async {
    final summary = _summary;
    if (summary == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            RecentlyDeletedScreen(api: widget.api, summary: summary),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openTripSettings() async {
    final summary = _summary;
    if (summary == null) return;
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TripSettingsSheet(api: widget.api, trip: summary.trip),
    );
    if (!mounted || result == null) return;
    if (result == 'archived') {
      showAppSnackBar(
        context,
        'Trip archived — balances are frozen',
        success: true,
      );
      Navigator.of(context).pop();
      return;
    }
    HapticFeedback.mediumImpact();
    await _load();
    if (!mounted) return;
    showAppSnackBar(
      context,
      result == 'unarchived' ? 'Trip unarchived' : 'Trip updated',
      success: true,
    );
  }

  // ------------------------------------------------------------------ drafts

  Future<void> _confirmPublishDraft(Expense draft) async {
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
                'Publish to the group?',
                style: Theme.of(sheetContext).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Everyone will see it and balances will update.',
                style: TextStyle(fontSize: 13, color: context.colors.text2),
              ),
              const SizedBox(height: 12),
              Text(
                '${draft.description} · '
                '${formatCurrency(draft.total, draft.currency)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(sheetContext).pop(true),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: const Text('Publish'),
              ),
              TextButton(
                onPressed: () => Navigator.of(sheetContext).pop(false),
                child: const Text('Not yet'),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.api.patch(
        '/trips/${widget.tripId}/expenses/${draft.expenseId}',
        {'draft': false},
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      await _load();
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Published "${draft.description}" to the group',
        success: true,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not publish the draft.', error: true);
    }
  }

  Future<void> _showDraftActions(Expense draft) async {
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
                draft.description,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                'Draft · ${formatCurrency(draft.total, draft.currency)}',
                style: TextStyle(color: context.colors.text2),
              ),
            ),
            const Divider(height: 1),
            if (draft.receiptId != null)
              ListTile(
                leading: const Icon(Icons.receipt_long_rounded),
                title: const Text('View receipt'),
                onTap: () => Navigator.of(sheetContext).pop('receipt'),
              ),
            ListTile(
              leading: const Icon(Icons.edit_rounded),
              title: const Text('Edit draft'),
              onTap: () => Navigator.of(sheetContext).pop('edit'),
            ),
            ListTile(
              leading: const Icon(Icons.publish_rounded),
              title: const Text('Publish to the group'),
              onTap: () => Navigator.of(sheetContext).pop('publish'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_forever_rounded,
                color: context.colors.red,
              ),
              title: Text(
                'Delete draft',
                style: TextStyle(color: context.colors.red),
              ),
              subtitle: Text(
                'Deletes permanently — drafts have no undo.',
                style: TextStyle(fontSize: 12, color: context.colors.text2),
              ),
              onTap: () => Navigator.of(sheetContext).pop('delete'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'receipt') {
      await _openReceipt(draft);
    } else if (action == 'edit') {
      await _editExpense(draft);
    } else if (action == 'publish') {
      await _confirmPublishDraft(draft);
    } else if (action == 'delete') {
      await _deleteDraft(draft);
    }
  }

  Future<void> _deleteDraft(Expense draft) async {
    try {
      // DELETE on a draft purges it permanently server-side (no soft delete).
      await widget.api.delete(
        '/trips/${widget.tripId}/expenses/${draft.expenseId}',
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      await _load();
      if (!mounted) return;
      showAppSnackBar(context, 'Draft deleted permanently', success: true);
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not delete the draft.', error: true);
    }
  }

  Future<void> _showRecurringActions(RecurringExpense template) async {
    final summary = _summary;
    if (summary == null) return;
    HapticFeedback.selectionClick();
    final canStop =
        template.createdBy == summary.currentUserId ||
        summary.trip.ownerId == summary.currentUserId;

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
                template.description,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${formatCurrency(template.total, template.currency)} · '
                '${template.cadence == 'weekly' ? 'every week' : 'every month'}'
                ' · next ${formatShortDate(template.nextRunAt) ?? 'soon'}',
                style: TextStyle(color: context.colors.text2),
              ),
            ),
            const Divider(height: 1),
            if (canStop)
              ListTile(
                leading: Icon(
                  Icons.stop_circle_outlined,
                  color: context.colors.red,
                ),
                title: Text(
                  'Stop repeating',
                  style: TextStyle(color: context.colors.red),
                ),
                subtitle: Text(
                  'Already-added expenses stay; no new ones are created.',
                  style: TextStyle(fontSize: 12, color: context.colors.text2),
                ),
                onTap: () => Navigator.of(sheetContext).pop('stop'),
              )
            else
              ListTile(
                leading: Icon(
                  Icons.lock_outline_rounded,
                  color: context.colors.text3,
                ),
                title: Text(
                  'Only whoever set this up (or the trip owner) can stop it.',
                  style: TextStyle(fontSize: 13, color: context.colors.text2),
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action != 'stop' || !mounted) return;

    try {
      await widget.api.delete(
        '/trips/${widget.tripId}/recurring/${template.recurringId}',
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      showAppSnackBar(
        context,
        'Stopped repeating "${template.description}"',
        success: true,
      );
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Could not stop the recurring expense.',
        error: true,
      );
    }
  }

  /// Mirrors the server's ownership rule: the person who entered the expense
  /// (payer for legacy expenses without `createdBy`) or the trip owner.
  bool _canModifyExpense(Expense expense) {
    final summary = _summary;
    if (summary == null) return false;
    final userId = summary.currentUserId;
    if (summary.trip.ownerId == userId) return true;
    return expense.createdBy != null
        ? expense.createdBy == userId
        : expense.paidByMemberId == userId;
  }

  // ----------------------------------------------------------- expense menu

  Future<void> _openReceipt(Expense expense) async {
    final receiptId = expense.receiptId;
    if (receiptId == null) return;
    try {
      final data =
          await widget.api.get('/trips/${widget.tripId}/receipts/$receiptId')
              as Map<String, dynamic>;
      final url = data['url'] as String?;
      if (url == null || url.isEmpty) {
        throw const ApiException('Receipt has no image yet', 404);
      }
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ReceiptViewerScreen(imageUrl: url)),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not open the receipt.', error: true);
    }
  }

  Future<void> _showExpenseActions(Expense expense) async {
    HapticFeedback.selectionClick();
    final canModify = _canModifyExpense(expense);
    final enteredBy = _summary?.members
        .where(
          (member) =>
              member.memberId == (expense.createdBy ?? expense.paidByMemberId),
        )
        .map((member) => member.displayName)
        .firstOrNull;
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
                expense.description,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                formatCurrency(expense.total, expense.currency),
                style: TextStyle(color: context.colors.text2),
              ),
            ),
            const Divider(height: 1),
            if (expense.receiptId != null)
              ListTile(
                leading: const Icon(Icons.receipt_long_rounded),
                title: const Text('View receipt'),
                onTap: () => Navigator.of(sheetContext).pop('receipt'),
              ),
            if (expense.lineItems?.isNotEmpty ?? false)
              ListTile(
                leading: const Icon(Icons.link_rounded),
                title: const Text('Split link'),
                subtitle: Text(
                  'Let anyone claim their items and pay — no account needed.',
                  style: TextStyle(fontSize: 12, color: context.colors.text2),
                ),
                onTap: () => Navigator.of(sheetContext).pop('split-link'),
              ),
            // Anyone can duplicate — it creates their own new expense.
            ListTile(
              leading: const Icon(Icons.copy_all_rounded),
              title: const Text('Duplicate expense'),
              subtitle: Text(
                'Start a new expense with the same details.',
                style: TextStyle(fontSize: 12, color: context.colors.text2),
              ),
              onTap: () => Navigator.of(sheetContext).pop('duplicate'),
            ),
            if (canModify) ...[
              ListTile(
                leading: const Icon(Icons.edit_rounded),
                title: const Text('Edit expense'),
                onTap: () => Navigator.of(sheetContext).pop('edit'),
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: context.colors.red,
                ),
                title: Text(
                  'Delete expense',
                  style: TextStyle(color: context.colors.red),
                ),
                onTap: () => Navigator.of(sheetContext).pop('delete'),
              ),
            ] else
              ListTile(
                leading: Icon(
                  Icons.lock_outline_rounded,
                  color: context.colors.text3,
                ),
                title: Text(
                  'Only ${enteredBy ?? 'the person who added this'} or the '
                  'trip owner can edit or delete it.',
                  style: TextStyle(fontSize: 13, color: context.colors.text2),
                ),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'receipt') {
      await _openReceipt(expense);
    } else if (action == 'split-link') {
      await _shareSplitLink(expense);
    } else if (action == 'duplicate') {
      await _duplicateExpense(expense);
    } else if (action == 'edit') {
      await _editExpense(expense);
    } else if (action == 'delete') {
      await _deleteExpense(expense);
    }
  }

  /// Opens the right editor seeded from [expense] and saves a NEW expense —
  /// the mobile counterpart of web's "Repeat".
  Future<void> _duplicateExpense(Expense expense) async {
    final summary = _summary;
    if (summary == null) return;

    if (expense.lineItems?.isNotEmpty ?? false) {
      final result = await Navigator.of(context).push<ScanSaveResult>(
        MaterialPageRoute(
          builder: (_) => ScanReviewScreen(
            api: widget.api,
            summary: summary,
            initialExpense: expense,
            duplicate: true,
          ),
        ),
      );
      if (result == null || !mounted) return;
      await _load();
      if (!mounted) return;
      _showSavedSnackBar(
        total: result.total,
        currency: result.currency,
        peopleCount: result.peopleCount,
        draft: result.draft,
      );
    } else {
      final result = await showQuickExpenseSheet(
        context: context,
        api: widget.api,
        summary: summary,
        initialExpense: expense,
        duplicate: true,
      );
      if (result == null || !mounted) return;
      await _load();
      if (!mounted) return;
      _showSavedSnackBar(
        total: result.total,
        currency: result.currency,
        peopleCount: result.peopleCount,
        draft: result.draft,
      );
    }
  }

  /// Routes to the right editor: the itemized review screen when the expense
  /// has line items, otherwise the quick (even-split) sheet.
  /// In-app claiming: rewrites the caller's own item selection on an
  /// itemized expense — the same math the split link uses, no link needed —
  /// then reloads so balances move right away.
  Future<void> _toggleClaim(Expense expense, ExpenseLineItem item) async {
    final summary = _summary;
    if (summary == null) return;
    final me = summary.currentUserId;
    final mine = (expense.lineItems ?? const <ExpenseLineItem>[])
        .where((i) => i.assignedMemberIds.contains(me))
        .map((i) => i.lineItemId)
        .toSet();
    if (!mine.remove(item.lineItemId)) {
      mine.add(item.lineItemId);
    }
    try {
      await widget.api.put(
        '/trips/${widget.tripId}/expenses/${expense.expenseId}/claims',
        {'lineItemIds': mine.toList()},
      );
      HapticFeedback.selectionClick();
      await _load();
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not save that claim.', error: true);
    }
  }

  Future<void> _editExpense(Expense expense) async {
    final summary = _summary;
    if (summary == null) return;

    final saved = (expense.lineItems?.isNotEmpty ?? false)
        ? await Navigator.of(context).push<ScanSaveResult>(
            MaterialPageRoute(
              builder: (_) => ScanReviewScreen(
                api: widget.api,
                summary: summary,
                initialExpense: expense,
              ),
            ),
          )
        : await showQuickExpenseSheet(
            context: context,
            api: widget.api,
            summary: summary,
            initialExpense: expense,
          );
    if (saved == null || !mounted) return;

    HapticFeedback.mediumImpact();
    await _load();
    if (!mounted) return;
    showAppSnackBar(context, 'Updated "${expense.description}"', success: true);
  }

  Future<void> _deleteExpense(Expense expense) async {
    try {
      await widget.api.delete(
        '/trips/${widget.tripId}/expenses/${expense.expenseId}',
      );
      if (!mounted) return;
      HapticFeedback.lightImpact();
      await _load();
      if (!mounted) return;
      showAppSnackBar(
        context,
        'Deleted "${expense.description}"',
        success: true,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not delete the expense.', error: true);
    }
  }

  // ----------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final summary = _summary;

    if (_loading || summary == null) {
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          toolbarHeight: 44,
          leadingWidth: 170,
          leading: Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Align(
              alignment: Alignment.centerLeft,
              child: PlainBackButton(label: widget.backLabel),
            ),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _ErrorState(
                message: _error ?? 'Could not load this trip.',
                onRetry: _load,
              ),
      );
    }

    final isOwner = summary.trip.ownerId == summary.currentUserId;
    final others = summary.members
        .where((member) => member.memberId != summary.currentUserId)
        .map((member) => firstName(member.displayName))
        .toList();
    final dates = formatCompactDateRange(
      summary.trip.startDate,
      summary.trip.endDate,
    );
    final withWhom = others.isEmpty ? null : 'with ${joinNames(others)}';
    final subtitle = [?dates, ?withWhom].join(' ');

    return LargeTitleScaffold(
      title: summary.trip.name,
      subtitle: subtitle.isEmpty
          ? null
          : '${subtitle[0].toUpperCase()}${subtitle.substring(1)}',
      backLabel: widget.backLabel,
      onRefresh: _load,
      actions: [
        MenuAnchor(
          alignmentOffset: const Offset(-150, 6),
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(
              context.colors.isDark
                  ? context.colors.surface2
                  : context.colors.bg,
            ),
            elevation: const WidgetStatePropertyAll(8),
            shadowColor: WidgetStatePropertyAll(
              Colors.black.withValues(alpha: 0.3),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          menuChildren: [
            _menuItem(
              'Invite people',
              Icons.person_add_alt_outlined,
              _openInvite,
            ),
            _menuItem('People', Icons.group_outlined, _openMembers),
            _menuItem(
              'Recently deleted',
              Icons.delete_outline_rounded,
              _openRecentlyDeleted,
            ),
            if (isOwner)
              _menuItem('Trip settings', Icons.tune_rounded, _openTripSettings),
          ],
          builder: (context, controller, _) => FillCircleButton(
            icon: Icons.more_horiz_rounded,
            tooltip: 'Trip options',
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
          ),
        ),
      ],
      bottomBar: BottomActionBar(
        child: Row(
          children: [
            Expanded(
              child: InkButton(
                label: 'Add expense',
                icon: Icons.add_rounded,
                onPressed: _addExpense,
              ),
            ),
            const SizedBox(width: 10),
            FillCircleButton(
              icon: Icons.photo_camera_outlined,
              tooltip: 'Scan a receipt',
              size: 50,
              iconSize: 24,
              onPressed: _chooseReceiptSource,
            ),
          ],
        ),
      ),
      children: [
        _TripHero(summary: summary, onSettleUp: _openSettleUp),
        _ExpensesSection(
          summary: summary,
          onExpenseLongPress: _showExpenseActions,
          onReceiptTap: _openReceipt,
          onCommentsTap: _showComments,
          onClaimToggle: _toggleClaim,
          onDraftPublish: _confirmPublishDraft,
          onDraftLongPress: _showDraftActions,
          onRecurringTap: _showRecurringActions,
        ),
      ],
    );
  }

  Widget _menuItem(String label, IconData icon, VoidCallback onPressed) =>
      MenuItemButton(
        onPressed: onPressed,
        trailingIcon: Icon(icon, size: 20, color: context.colors.ink),
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(Size(220, 44)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 16),
          ),
          textStyle: WidgetStatePropertyAll(context.buttonLabel(17)),
          foregroundColor: WidgetStatePropertyAll(context.colors.ink),
        ),
        child: Text(label),
      );
}

/// Under the title: who you owe (or who owes you), the amount, the balance
/// chart, and the way into settling up.
class _TripHero extends StatelessWidget {
  final TripSummary summary;
  final VoidCallback onSettleUp;

  const _TripHero({required this.summary, required this.onSettleUp});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final me = summary.currentUserId;
    final currency = summary.trip.currency;
    var balance = 0.0;
    for (final row in summary.balances) {
      if (row.memberId == me) {
        balance = row.balance;
        break;
      }
    }
    final suggestions = computeSettlementSuggestions(summary.balances);
    String name(String memberId) => firstName(
      summary.members
              .where((member) => member.memberId == memberId)
              .firstOrNull
              ?.displayName ??
          'Someone',
    );
    final iPay = suggestions.where((s) => s.from == me).toList();
    final paysMe = suggestions.where((s) => s.to == me).toList();

    final String label;
    if (balance < -0.01) {
      label = iPay.length == 1 ? 'You owe ${name(iPay.first.to)}' : 'You owe';
    } else if (balance > 0.01) {
      label = paysMe.length == 1
          ? '${name(paysMe.first.from)} owes you'
          : 'You’re owed';
    } else {
      label = 'You’re settled up';
    }
    final showChart = summary.members.length > 1 && summary.balances.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(kPageGutter, 26, kPageGutter, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 17,
              height: 22 / 17,
              color: colors.text2,
            ),
          ),
          if (balance.abs() > 0.01)
            AnimatedAmount(
              amount: balance.abs(),
              currency: currency,
              style: moneyStyle(
                size: 56,
                height: 62 / 56,
                letterSpacing: -1,
                color: colors.text,
              ),
            ),
          if (showChart) ...[
            const SizedBox(height: 18),
            BalanceChart(
              balances: summary.balances,
              currentUserId: me,
              currency: currency,
            ),
            const SizedBox(height: 20),
            FillButton(label: 'Settle up', onPressed: onSettleUp),
          ],
        ],
      ),
    );
  }
}

class _ExpensesSection extends StatefulWidget {
  final TripSummary summary;
  final Future<void> Function(Expense) onExpenseLongPress;
  final Future<void> Function(Expense) onReceiptTap;
  final Future<void> Function(Expense) onCommentsTap;
  final Future<void> Function(Expense, ExpenseLineItem) onClaimToggle;
  final Future<void> Function(Expense) onDraftPublish;
  final Future<void> Function(Expense) onDraftLongPress;
  final Future<void> Function(RecurringExpense) onRecurringTap;

  const _ExpensesSection({
    required this.summary,
    required this.onExpenseLongPress,
    required this.onReceiptTap,
    required this.onCommentsTap,
    required this.onClaimToggle,
    required this.onDraftPublish,
    required this.onDraftLongPress,
    required this.onRecurringTap,
  });

  @override
  State<_ExpensesSection> createState() => _ExpensesSectionState();
}

class _ExpensesSectionState extends State<_ExpensesSection> {
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();
  bool _searchOpen = false;

  /// Normalized category key filter; empty = all.
  String _categoryFilter = '';

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  TripSummary get summary => widget.summary;

  void _toggleSearch() {
    HapticFeedback.selectionClick();
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _searchController.clear();
        _categoryFilter = '';
        _searchFocus.unfocus();
      }
    });
    if (_searchOpen) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _searchFocus.requestFocus(),
      );
    }
  }

  List<Expense> _applyFilters(
    List<Expense> expenses,
    Map<String, TripMember> membersById,
  ) {
    final query = _searchController.text.trim().toLowerCase();
    return expenses.where((expense) {
      if (_categoryFilter.isNotEmpty &&
          normalizeCategoryKey(expense.category) != _categoryFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      final payer =
          membersById[expense.paidByMemberId]?.displayName.toLowerCase() ?? '';
      return expense.description.toLowerCase().contains(query) ||
          (expense.vendor ?? '').toLowerCase().contains(query) ||
          payer.contains(query);
    }).toList();
  }

  /// Categories actually present, in catalog order, with any custom strings
  /// appended — only worth offering once there are two or more.
  List<(String, String)> _categoryOptions(List<Expense> expenses) {
    final present = <String>{
      for (final expense in expenses)
        if (normalizeCategoryKey(expense.category).isNotEmpty)
          normalizeCategoryKey(expense.category),
    };
    final options = <(String, String)>[];
    for (final category in expenseCategories) {
      if (present.remove(category.id) |
          present.remove(category.label.toLowerCase())) {
        options.add((category.id, category.label));
      }
    }
    for (final custom in present) {
      options.add((custom, custom));
    }
    return options.length >= 2 ? options : const [];
  }

  /// Consecutive expenses on the same local day, newest first.
  List<(DateTime, List<Expense>)> _byDay(List<Expense> expenses) {
    final groups = <(DateTime, List<Expense>)>[];
    for (final expense in expenses) {
      final parsed = DateTime.tryParse(expense.createdAt)?.toLocal();
      final day = parsed == null ? DateTime(1970) : DateUtils.dateOnly(parsed);
      if (groups.isNotEmpty && groups.last.$1 == day) {
        groups.last.$2.add(expense);
      } else {
        groups.add((day, [expense]));
      }
    }
    return groups;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final membersById = {
      for (final member in summary.members) member.memberId: member,
    };
    final drafts = summary.draftExpenses;
    final allExpenses = summary.expenses;
    final expenses = _applyFilters(allExpenses, membersById);
    final categoryOptions = _categoryOptions(allExpenses);
    final filtering =
        _searchController.text.trim().isNotEmpty || _categoryFilter.isNotEmpty;
    final activeCategoryLabel = categoryOptions
        .where((option) => option.$1 == _categoryFilter)
        .map((option) => option.$2)
        .firstOrNull;
    final total = allExpenses.fold<double>(0, (sum, e) => sum + e.total);
    const avatarIndent = kPageGutter + 36 + 12;

    String payerName(String memberId) => memberId == summary.currentUserId
        ? 'You'
        : firstName(membersById[memberId]?.displayName ?? 'Someone');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          'Expenses',
          subtitle: allExpenses.isEmpty
              ? null
              : '${formatCurrency(total, summary.trip.currency)} in total',
          padding: const EdgeInsets.fromLTRB(kPageGutter, 30, kPageGutter, 0),
          trailing: allExpenses.isEmpty && !filtering
              ? null
              : FillCircleButton(
                  icon: _searchOpen
                      ? Icons.close_rounded
                      : Icons.search_rounded,
                  tooltip: _searchOpen ? 'Close search' : 'Search expenses',
                  iconSize: 20,
                  onPressed: _toggleSearch,
                ),
        ),
        if (_searchOpen)
          Padding(
            padding: const EdgeInsets.fromLTRB(kPageGutter, 12, 8, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocus,
                        onChanged: (_) => setState(() {}),
                        textInputAction: TextInputAction.search,
                        textCapitalization: TextCapitalization.none,
                        autocorrect: false,
                        maxLength: 100,
                        decoration: InputDecoration(
                          hintText: 'Search expenses',
                          counterText: '',
                          isDense: true,
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                          ),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear',
                                  onPressed: () =>
                                      setState(() => _searchController.clear()),
                                  icon: Icon(
                                    Icons.cancel_rounded,
                                    size: 18,
                                    color: colors.text2,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                    if (categoryOptions.isNotEmpty)
                      PopupMenuButton<String>(
                        tooltip: 'Filter by category',
                        position: PopupMenuPosition.under,
                        icon: Icon(
                          Icons.filter_list_rounded,
                          color: colors.ink,
                        ),
                        onSelected: (value) =>
                            setState(() => _categoryFilter = value),
                        itemBuilder: (_) => [
                          CheckedPopupMenuItem(
                            value: '',
                            checked: _categoryFilter.isEmpty,
                            child: const Text('All categories'),
                          ),
                          for (final option in categoryOptions)
                            CheckedPopupMenuItem(
                              value: option.$1,
                              checked: _categoryFilter == option.$1,
                              child: Text(option.$2),
                            ),
                        ],
                      )
                    else
                      const SizedBox(width: 12),
                  ],
                ),
                if (activeCategoryLabel != null) ...[
                  const SizedBox(height: 8),
                  InputChip(
                    label: Text(activeCategoryLabel),
                    onDeleted: () => setState(() => _categoryFilter = ''),
                    deleteIconColor: colors.onInk,
                    labelStyle: TextStyle(fontSize: 15, color: colors.onInk),
                    backgroundColor: colors.ink,
                  ),
                ],
              ],
            ),
          ),
        if (drafts.isEmpty && allExpenses.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(kPageGutter, 8, kPageGutter, 0),
            child: Text(
              'No expenses yet. Add the first one with the button below.',
              style: TextStyle(
                fontSize: 15,
                height: 20 / 15,
                color: colors.text2,
              ),
            ),
          ),
        // Drafts are the caller's private list from a separate field;
        // never merged into the group expenses or money math.
        if (drafts.isNotEmpty)
          GroupedSection(
            header: 'Drafts · only you can see these',
            smallHeader: true,
            separatorIndent: avatarIndent,
            margin: EdgeInsets.zero,
            children: [
              for (final draft in drafts)
                _PlainExpenseRow(
                  avatar: MemberAvatar(
                    memberId: draft.paidByMemberId,
                    displayName: payerName(draft.paidByMemberId),
                    radius: 18,
                  ),
                  title: draft.description,
                  subtitle: [
                    'Draft',
                    if ((draft.lineItems?.length ?? 0) > 0)
                      '${draft.lineItems!.length} '
                          '${draft.lineItems!.length == 1 ? 'item' : 'items'}',
                  ].join(' · '),
                  amount: formatCurrency(draft.total, draft.currency),
                  trailing: TextButton(
                    onPressed: () => widget.onDraftPublish(draft),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 32),
                      padding: const EdgeInsets.only(left: 12),
                      textStyle: context.buttonLabel(15, FontWeight.w600),
                    ),
                    child: const Text('Publish'),
                  ),
                  onTap: () => widget.onDraftLongPress(draft),
                  onLongPress: () => widget.onDraftLongPress(draft),
                ),
            ],
          ),
        if (summary.recurringExpenses.isNotEmpty)
          GroupedSection(
            header: 'Repeating',
            smallHeader: true,
            separatorIndent: avatarIndent,
            margin: EdgeInsets.zero,
            children: [
              for (final template in summary.recurringExpenses)
                _PlainExpenseRow(
                  avatar: const IconTile(icon: Icons.repeat_rounded),
                  title: template.description,
                  subtitle:
                      '${template.cadence == 'weekly' ? 'Every week' : 'Every month'}'
                      ' · next ${formatShortDate(template.nextRunAt) ?? 'soon'}',
                  amount: formatCurrency(template.total, template.currency),
                  onTap: () => widget.onRecurringTap(template),
                ),
            ],
          ),
        if (expenses.isEmpty && filtering)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Text(
              'No expenses match.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, color: colors.text2),
            ),
          ),
        for (final (day, dayExpenses) in _byDay(expenses))
          GroupedSection(
            header: formatDayHeader(day),
            smallHeader: true,
            separatorIndent: avatarIndent,
            margin: EdgeInsets.zero,
            children: [
              for (final expense in dayExpenses)
                _ExpenseRow(
                  expense: expense,
                  membersById: membersById,
                  currentUserId: summary.currentUserId,
                  onLongPress: () => widget.onExpenseLongPress(expense),
                  onReceiptTap: () => widget.onReceiptTap(expense),
                  onCommentsTap: () => widget.onCommentsTap(expense),
                  onClaimToggle: (item) => widget.onClaimToggle(expense, item),
                ),
            ],
          ),
      ],
    );
  }
}

/// Avatar + title/subtitle + amount, the shape every expense-like row
/// shares (drafts, repeating templates).
class _PlainExpenseRow extends StatelessWidget {
  final Widget avatar;
  final String title;
  final String subtitle;
  final String amount;
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const _PlainExpenseRow({
    required this.avatar,
    required this.title,
    required this.subtitle,
    required this.amount,
    this.trailing,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kPageGutter, 10, kPageGutter, 10),
        child: Row(
          children: [
            avatar,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, height: 22 / 17),
                  ),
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
              style: moneyStyle(
                size: 17,
                weight: FontWeight.w500,
                height: 22 / 17,
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// One expense: payer avatar, what, who paid, total and your share. Tap to
/// expand details (items you can claim, receipt, comments, more actions).
class _ExpenseRow extends StatefulWidget {
  final Expense expense;
  final Map<String, TripMember> membersById;
  final String currentUserId;
  final VoidCallback onLongPress;
  final VoidCallback onReceiptTap;
  final VoidCallback onCommentsTap;

  /// Tapping a line item claims or unclaims it for the current user.
  final Future<void> Function(ExpenseLineItem) onClaimToggle;

  const _ExpenseRow({
    required this.expense,
    required this.membersById,
    required this.currentUserId,
    required this.onLongPress,
    required this.onReceiptTap,
    required this.onCommentsTap,
    required this.onClaimToggle,
  });

  @override
  State<_ExpenseRow> createState() => _ExpenseRowState();
}

class _ExpenseRowState extends State<_ExpenseRow> {
  bool _expanded = false;

  /// Line item whose claim is in flight; taps are ignored until it lands so
  /// two quick toggles can't race each other with stale "what's mine" sets.
  String? _savingItemId;

  String _memberName(String memberId) =>
      firstName(widget.membersById[memberId]?.displayName ?? 'Someone');

  Future<void> _toggleClaim(ExpenseLineItem item) async {
    if (_savingItemId != null) return;
    setState(() => _savingItemId = item.lineItemId);
    try {
      await widget.onClaimToggle(item);
    } finally {
      if (mounted) setState(() => _savingItemId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final expense = widget.expense;
    final currency = expense.currency;
    final lineItems = expense.lineItems ?? const <ExpenseLineItem>[];
    final hasItems = lineItems.isNotEmpty;
    final me = widget.currentUserId;
    final payer = expense.paidByMemberId == me
        ? 'You'
        : _memberName(expense.paidByMemberId);
    final canClaim = hasItems && !expense.draft;
    final unclaimedCount = lineItems
        .where((item) => item.assignedMemberIds.isEmpty)
        .length;
    final shared = expense.sharedWithMemberIds;
    final split = hasItems
        ? 'Split by item'
        : shared.length == 1
        ? 'For ${shared.first == me ? 'you' : _memberName(shared.first)}'
        : 'Split ${shared.length} ways';
    final myShare = expense.allocations
        .where((allocation) => allocation.memberId == me)
        .fold<double>(0, (sum, allocation) => sum + allocation.amount);
    final category =
        resolveExpenseCategory(expense.category)?.label ??
        ((expense.category ?? '').trim().isEmpty
            ? null
            : expense.category!.trim());
    final details = [
      split,
      ?category,
      if ((expense.tax ?? 0) > 0)
        'Tax ${formatCurrency(expense.tax!, currency)}',
      if ((expense.tip ?? 0) > 0)
        'Tip ${formatCurrency(expense.tip!, currency)}',
      if ((expense.fees ?? 0) > 0)
        'Fees ${formatCurrency(expense.fees!, currency)}',
    ];
    final actionStyle = TextButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: context.buttonLabel(15, FontWeight.w600),
    );
    final secondary = TextStyle(
      fontSize: 15,
      height: 20 / 15,
      color: colors.text2,
    );

    return InkWell(
      onTap: () => setState(() => _expanded = !_expanded),
      onLongPress: widget.onLongPress,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(kPageGutter, 10, kPageGutter, 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: MemberAvatar(
                memberId: expense.paidByMemberId,
                displayName: payer,
                radius: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              expense.description,
                              maxLines: _expanded ? 3 : 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 17,
                                height: 22 / 17,
                              ),
                            ),
                            Text(
                              '$payer paid'
                              '${unclaimedCount > 0 ? ' · $unclaimedCount unclaimed' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: secondary,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            formatCurrency(expense.total, currency),
                            style: moneyStyle(
                              size: 17,
                              weight: FontWeight.w500,
                              height: 22 / 17,
                            ),
                          ),
                          if (myShare > 0.005)
                            Text(
                              'you ${formatCurrency(myShare, currency)}',
                              style: moneyStyle(
                                size: 15,
                                weight: FontWeight.w400,
                                height: 20 / 15,
                                color: colors.text2,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                  if (_expanded) ...[
                    const SizedBox(height: 8),
                    Text(details.join(' · '), style: secondary),
                    if (hasItems) ...[
                      const SizedBox(height: 10),
                      if (canClaim)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            unclaimedCount > 0
                                ? 'Tap an item to claim it. Anything nobody '
                                      'claims stays with ${payer == 'You' ? 'you' : payer}.'
                                : 'Tap an item to claim or unclaim it.',
                            style: TextStyle(fontSize: 13, color: colors.text2),
                          ),
                        ),
                      ...lineItems.map((item) {
                        final mine = item.assignedMemberIds.contains(me);
                        final names = [
                          if (mine) 'you',
                          ...item.assignedMemberIds
                              .where((id) => id != me)
                              .map(_memberName),
                        ];
                        final saving = _savingItemId == item.lineItemId;
                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: canClaim ? () => _toggleClaim(item) : null,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                if (canClaim)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 10),
                                    child: saving
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: Padding(
                                              padding: EdgeInsets.all(2),
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            ),
                                          )
                                        : CheckCircle(checked: mine, size: 22),
                                  ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.description,
                                        style: const TextStyle(fontSize: 15),
                                      ),
                                      Text(
                                        names.isEmpty
                                            ? 'Unclaimed'
                                            : names.join(', '),
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: names.isEmpty
                                              ? colors.owe
                                              : colors.text2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  formatCurrency(item.total, currency),
                                  style: moneyStyle(
                                    size: 15,
                                    weight: FontWeight.w400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        if (expense.receiptId != null)
                          TextButton.icon(
                            onPressed: widget.onReceiptTap,
                            style: actionStyle,
                            icon: const Icon(
                              Icons.receipt_long_outlined,
                              size: 18,
                            ),
                            label: const Text('Receipt'),
                          ),
                        TextButton.icon(
                          onPressed: widget.onCommentsTap,
                          style: actionStyle,
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                          ),
                          label: const Text('Comments'),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: widget.onLongPress,
                          style: actionStyle,
                          child: const Text('More'),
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

/// Search-and-add used in the invite sheet: matches existing Stack Core
/// accounts by name or email, with an add-by-name fallback for people who
/// don't have an account yet.
class _AddPeopleSection extends StatefulWidget {
  final ApiClient api;
  final Set<String> existingMemberIds;
  final Future<void> Function(String userId, String name) onAddUser;
  final Future<void> Function(String name) onAddPlaceholder;

  const _AddPeopleSection({
    required this.api,
    required this.existingMemberIds,
    required this.onAddUser,
    required this.onAddPlaceholder,
  });

  @override
  State<_AddPeopleSection> createState() => _AddPeopleSectionState();
}

class _AddPeopleSectionState extends State<_AddPeopleSection> {
  final _controller = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  List<Map<String, dynamic>> _results = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _search);
    setState(() {});
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.length < 2) {
      setState(() {
        _results = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    try {
      final data =
          await widget.api.get(
                '/users?query=${Uri.encodeQueryComponent(query)}',
              )
              as Map<String, dynamic>;
      if (!mounted || _controller.text.trim() != query) return;
      setState(() {
        _results = ((data['users'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
        _searching = false;
      });
    } catch (_) {
      if (!mounted) return;
      // Search is best-effort; the add-by-name fallback below still works.
      setState(() {
        _results = const [];
        _searching = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _controller.text.trim();
    final showPlaceholderAdd = query.length >= 2 && !query.contains('@');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          autocorrect: false,
          onChanged: _onChanged,
          decoration: InputDecoration(
            hintText: 'Name or email',
            isDense: true,
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _searching
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
        ),
        ..._results.map((user) {
          final userId = (user['userId'] as String?) ?? '';
          final name =
              (user['displayName'] as String?) ??
              (user['email'] as String?) ??
              userId;
          final email = user['email'] as String?;
          final alreadyIn = widget.existingMemberIds.contains(userId);
          return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: context.colors.surface2,
                  child: Text(
                    name.isEmpty ? '?' : name[0].toUpperCase(),
                    style: const TextStyle(fontSize: 14),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (email != null && email.isNotEmpty)
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.colors.text2,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                alreadyIn
                    ? Text(
                        'In trip',
                        style: TextStyle(
                          fontSize: 13,
                          color: context.colors.text3,
                        ),
                      )
                    : FilledButton.tonal(
                        onPressed: () => widget.onAddUser(userId, name),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        child: const Text('Add'),
                      ),
              ],
            ),
          );
        }),
        if (!_searching && query.length >= 2 && _results.isEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'No one on Stack Core matches that yet.',
            style: TextStyle(fontSize: 13, color: context.colors.text2),
          ),
        ],
        if (showPlaceholderAdd) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => widget.onAddPlaceholder(query),
            icon: const Icon(Icons.person_add_alt_rounded, size: 18),
            label: Text('Add “$query” without an account'),
          ),
        ],
      ],
    );
  }
}

/// Owner-only trip settings: rename and archive/unarchive.
class _TripSettingsSheet extends StatefulWidget {
  final ApiClient api;
  final Trip trip;

  const _TripSettingsSheet({required this.api, required this.trip});

  @override
  State<_TripSettingsSheet> createState() => _TripSettingsSheetState();
}

class _TripSettingsSheetState extends State<_TripSettingsSheet> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.trip.name,
  );
  bool _working = false;
  String? _error;

  bool get _archived => widget.trip.archivedAt != null;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.api.patch('/trips/${widget.trip.tripId}', {'name': name});
      if (!mounted) return;
      Navigator.of(context).pop('saved');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = 'Could not update the trip.';
      });
    }
  }

  Future<void> _toggleArchive() async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.api.post(
        '/trips/${widget.trip.tripId}/${_archived ? 'unarchive' : 'archive'}',
        const {},
      );
      if (!mounted) return;
      Navigator.of(context).pop(_archived ? 'unarchived' : 'archived');
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = 'Could not update the trip.';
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
          top: 8,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Trip settings',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _nameController,
              enabled: !_working,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _saveName(),
              decoration: const InputDecoration(labelText: 'Trip name'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed:
                  _working ||
                      _nameController.text.trim().isEmpty ||
                      _nameController.text.trim() == widget.trip.name
                  ? null
                  : _saveName,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _working
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save name'),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Text(
              _archived
                  ? 'This trip is archived — unarchive to keep adding '
                        'expenses.'
                  : 'Done settling up? Archiving hides the trip from active '
                        'lists and stops recurring expenses.',
              style: TextStyle(fontSize: 13, color: context.colors.text2),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _working ? null : _toggleArchive,
              icon: Icon(
                _archived ? Icons.unarchive_rounded : Icons.archive_outlined,
                size: 18,
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                foregroundColor: context.colors.orange,
                side: BorderSide(
                  color: context.colors.orange.withValues(alpha: 0.45),
                ),
              ),
              label: Text(_archived ? 'Unarchive trip' : 'Archive trip'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: context.colors.red, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
