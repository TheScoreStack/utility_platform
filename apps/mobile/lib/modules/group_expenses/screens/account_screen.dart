import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/api_client.dart';
import '../../../core/app_theme.dart';
import '../../../core/auth_messages.dart';
import '../../../core/auth_service.dart';
import '../../../models/models.dart';
import '../widgets/member_avatar.dart';
import '../widgets/payment_methods_sheet.dart';

/// Possible exit results the caller (trip list) reacts to.
enum AccountScreenResult { signedOut, deleted }

/// Profile + account management: display name/email, change password,
/// sign out, and permanent account deletion.
class AccountScreen extends StatefulWidget {
  final ApiClient api;

  const AccountScreen({super.key, required this.api});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  UserProfile? _profile;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _profile == null;
      _error = null;
    });
    try {
      final data = await widget.api.get('/profile') as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _profile = UserProfile.fromJson(
          (data['profile'] as Map<String, dynamic>?) ?? const {},
        );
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
        _error = 'Could not load your profile.';
        _loading = false;
      });
    }
  }

  Future<void> _openPaymentMethods() async {
    final saved = await showPaymentMethodsSheet(
      context: context,
      api: widget.api,
      current: _profile?.paymentMethods,
    );
    if (saved == true && mounted) {
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Payment methods updated', success: true);
      await _load();
    }
  }

  String get _paymentMethodsSummary {
    final methods = _profile?.paymentMethods;
    final set = <String>[
      if ((methods?.venmo ?? '').isNotEmpty) 'Venmo',
      if ((methods?.paypal ?? '').isNotEmpty) 'PayPal',
      if ((methods?.zelle ?? '').isNotEmpty) 'Zelle',
    ];
    return set.isEmpty
        ? 'Add Venmo, PayPal, or Zelle so people can pay you'
        : set.join(' · ');
  }

  Future<void> _setNotificationPref({bool? activity, bool? comments}) async {
    try {
      final data =
          await widget.api.post('/profile/notifications', {
                if (activity != null) 'activity': activity,
                if (comments != null) 'comments': comments,
              })
              as Map<String, dynamic>;
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() {
        _profile = UserProfile.fromJson(
          (data['profile'] as Map<String, dynamic>?) ?? const {},
        );
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      showAppSnackBar(context, error.message, error: true);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(context, 'Could not save the preference.', error: true);
    }
  }

  Future<void> _openChangePassword() async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _ChangePasswordSheet(),
    );
    if (changed == true && mounted) {
      HapticFeedback.mediumImpact();
      showAppSnackBar(context, 'Password updated', success: true);
    }
  }

  Future<void> _openDeleteAccount() async {
    final deleted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DeleteAccountSheet(api: widget.api),
    );
    if (deleted == true && mounted) {
      Navigator.of(context).pop(AccountScreenResult.deleted);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;

    return Scaffold(
      appBar: AppBar(title: const Text('Account'), centerTitle: false),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : profile == null
          ? Center(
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
                      _error ?? 'Could not load your profile.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.colors.text2),
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: context.colors.surface,
                  ),
                  child: Column(
                    children: [
                      MemberAvatar(
                        memberId: profile.userId,
                        displayName:
                            profile.displayName ?? profile.email ?? '?',
                        radius: 32,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        profile.displayName ?? profile.email ?? 'Your account',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (profile.email != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          profile.email!,
                          style: TextStyle(
                            fontSize: 13,
                            color: context.colors.text2,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.account_balance_wallet_rounded,
                        ),
                        title: const Text('Payment methods'),
                        subtitle: Text(
                          _paymentMethodsSummary,
                          style: TextStyle(
                            fontSize: 12,
                            color: context.colors.text2,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: context.colors.text3,
                        ),
                        onTap: _openPaymentMethods,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.password_rounded),
                        title: const Text('Change password'),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: context.colors.text3,
                        ),
                        onTap: _openChangePassword,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.logout_rounded),
                        title: const Text('Sign out'),
                        onTap: () => Navigator.of(
                          context,
                        ).pop(AccountScreenResult.signedOut),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        secondary: const Icon(
                          Icons.notifications_active_rounded,
                        ),
                        title: const Text('Activity notifications'),
                        subtitle: Text(
                          'New expenses, settlements, and people joining',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.colors.text2,
                          ),
                        ),
                        value: profile.notifyActivity,
                        onChanged: (value) =>
                            _setNotificationPref(activity: value),
                      ),
                      const Divider(height: 1),
                      SwitchListTile(
                        secondary: const Icon(Icons.mode_comment_outlined),
                        title: const Text('Comment notifications'),
                        subtitle: Text(
                          'Replies on expenses you added or commented on',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.colors.text2,
                          ),
                        ),
                        value: profile.notifyComments,
                        onChanged: (value) =>
                            _setNotificationPref(comments: value),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: Icon(
                      Icons.delete_forever_rounded,
                      color: context.colors.red,
                    ),
                    title: Text(
                      'Delete account',
                      style: TextStyle(color: context.colors.red),
                    ),
                    subtitle: Text(
                      'Permanently removes your login and profile.',
                      style: TextStyle(fontSize: 12, color: context.colors.text2),
                    ),
                    onTap: _openDeleteAccount,
                  ),
                ),
              ],
            ),
    );
  }
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _working = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? get _blockedReason {
    if (_currentController.text.isEmpty) return 'Enter your current password';
    final requirement = passwordRequirementError(_newController.text);
    if (requirement != null) return requirement;
    if (_confirmController.text != _newController.text) {
      return 'Passwords don’t match';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_working || _blockedReason != null) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await AuthService.instance.updatePassword(
        oldPassword: _currentController.text,
        newPassword: _newController.text,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = AuthService.describeError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final blockedReason = _blockedReason;
    final newError = passwordRequirementError(_newController.text);
    final showHintAsWarning =
        _newController.text.isNotEmpty && newError != null;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 8,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Change password',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _currentController,
                enabled: !_working,
                obscureText: _obscure,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Current password',
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _newController,
                enabled: !_working,
                obscureText: _obscure,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'New password',
                ),
              ),
              const SizedBox(height: 6),
              Text(
                showHintAsWarning ? newError : kPasswordRequirementsHint,
                style: TextStyle(
                  fontSize: 12,
                  color: showHintAsWarning ? context.colors.orange : context.colors.text2,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _confirmController,
                enabled: !_working,
                obscureText: _obscure,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'Confirm new password',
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
              FilledButton(
                onPressed: _working || blockedReason != null ? null : _submit,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _working
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(blockedReason ?? 'Update password'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeleteAccountSheet extends StatefulWidget {
  final ApiClient api;

  const _DeleteAccountSheet({required this.api});

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  final _confirmController = TextEditingController();
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  bool get _confirmed => _confirmController.text.trim() == 'DELETE';

  Future<void> _delete() async {
    if (_working || !_confirmed) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      // Platform data first, then the Cognito user; the pair is safe to
      // retry if the second step fails.
      await AuthService.instance.deleteAccount(widget.api);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _working = false;
        _error = AuthService.describeError(error);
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
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Delete your account?',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: context.colors.red,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Your login and profile are permanently deleted. Expenses you '
                'added to shared trips stay so balances remain correct.',
                style: TextStyle(fontSize: 13, color: context.colors.text2),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _confirmController,
                enabled: !_working,
                autocorrect: false,
                enableSuggestions: false,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Type DELETE to confirm',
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
              FilledButton(
                onPressed: _working || !_confirmed ? null : _delete,
                style: FilledButton.styleFrom(
                  backgroundColor: context.colors.red.withValues(alpha: 0.9),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _working
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Delete account forever'),
              ),
              TextButton(
                onPressed: _working
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: const Text('Keep my account'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
