import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/earnwell_theme.dart';
import '../../domain/models/budget_models.dart';
import '../../state/earnwell_controller.dart';

/// Full offline Settings screen covering preferences, Biometric/PIN lock,
/// all 6 local notifications, XOS battery check, keyword rules, JSON backup,
/// and Phase 5 Cloud Sync status.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
  });

  static const List<String> _currencies = <String>['PHP', 'USD', 'EUR', 'SGD'];

  final EarnWellController controller;

  String _formatTime(int hour, int minute) {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _pickTime(
    BuildContext context, {
    required int initialHour,
    required int initialMinute,
    required Future<void> Function(int hour, int minute) onPicked,
  }) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initialHour, minute: initialMinute),
    );
    if (picked != null) {
      await onPicked(picked.hour, picked.minute);
    }
  }

  Future<void> _showAddKeywordSheet(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddKeywordRuleSheet(
        controller: controller,
        parentMessenger: messenger,
      ),
    );
  }

  Future<void> _showRestoreSheet(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _RestoreBackupSheet(
        controller: controller,
        parentMessenger: messenger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final theme = Theme.of(context);
          final prefs = controller.notificationPrefs;

          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                _SectionHeader('Preferences'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Currency',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: <Widget>[
                            for (final code in _currencies)
                              ChoiceChip(
                                key: Key('settings-currency-$code'),
                                label: Text(code),
                                selected: controller.currencyCode == code,
                                onSelected: (_) =>
                                    controller.setCurrencyCode(code),
                              ),
                          ],
                        ),
                        const Divider(height: 20),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Dark mode'),
                          subtitle: const Text('Strict dark #09090b default'),
                          value: controller.themeMode == ThemeMode.dark,
                          onChanged: (_) => controller.toggleThemeMode(),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Hide amounts (privacy mask)'),
                          subtitle: const Text('Masks values as ••••'),
                          value: controller.hideAmounts,
                          onChanged: (_) => controller.toggleHideAmounts(),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _SectionHeader('Security'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SwitchListTile(
                          key: const Key('settings-app-lock-switch'),
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Biometric / PIN app lock'),
                          subtitle: Text(
                            controller.appLockTimeoutMinutes == 0
                                ? 'Locks immediately when you leave the app.'
                                : 'Locks after ${controller.appLockTimeoutMinutes} min away from the app.',
                          ),
                          value: controller.appLockEnabled,
                          onChanged: (next) async {
                            final messenger = ScaffoldMessenger.of(context);
                            final res =
                                await controller.setAppLockEnabled(next);
                            messenger.clearSnackBars();
                            if (res.message != null) {
                              messenger.showSnackBar(
                                SnackBar(content: Text(res.message!)),
                              );
                            }
                          },
                        ),
                        if (controller.appLockEnabled) ...<Widget>[
                          const Divider(height: 12),
                          Text(
                            'Auto-lock delay',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: EarnWellController.appLockTimeoutOptions
                                .map((minutes) {
                              final label = minutes == 0
                                  ? 'Immediately'
                                  : '$minutes min';
                              return ChoiceChip(
                                key: Key('settings-lock-timeout-$minutes'),
                                label: Text(label),
                                selected:
                                    controller.appLockTimeoutMinutes == minutes,
                                onSelected: (_) => controller
                                    .setAppLockTimeoutMinutes(minutes),
                              );
                            }).toList(growable: false),
                          ),
                          const SizedBox(height: 6),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _SectionHeader('Local notifications (6 reminders)'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: Column(
                      children: <Widget>[
                        SwitchListTile(
                          key: const Key('notif-toggle-bills'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Bill & loan due reminders'),
                          subtitle: const Text(
                            '3 days before and due day at 08:30. Skips family loans.',
                          ),
                          value: prefs.billRemindersEnabled,
                          onChanged: (v) =>
                              controller.updateNotificationPreferences(
                            prefs.copyWith(billRemindersEnabled: v),
                          ),
                        ),
                        SwitchListTile(
                          key: const Key('notif-toggle-payday'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Payday morning reminder'),
                          subtitle: const Text('08:00 Asia/Manila on payday'),
                          value: prefs.paydayReminderEnabled,
                          onChanged: (v) =>
                              controller.updateNotificationPreferences(
                            prefs.copyWith(paydayReminderEnabled: v),
                          ),
                        ),
                        SwitchListTile(
                          key: const Key('notif-toggle-overspend'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Daily overspend warning'),
                          subtitle: const Text('At most 1 alert per day'),
                          value: prefs.overspendWarningEnabled,
                          onChanged: (v) =>
                              controller.updateNotificationPreferences(
                            prefs.copyWith(overspendWarningEnabled: v),
                          ),
                        ),
                        SwitchListTile(
                          key: const Key('notif-toggle-goals'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Goal / Bucket List reached'),
                          subtitle: const Text('Celebrates hitting 100%'),
                          value: prefs.goalReachedEnabled,
                          onChanged: (v) =>
                              controller.updateNotificationPreferences(
                            prefs.copyWith(goalReachedEnabled: v),
                          ),
                        ),
                        SwitchListTile(
                          key: const Key('notif-toggle-daily'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Daily evening check-in'),
                          subtitle: Text(
                            'Scheduled at ${_formatTime(prefs.dailyCheckInHour, prefs.dailyCheckInMinute)}',
                          ),
                          value: prefs.dailyCheckInEnabled,
                          onChanged: (v) =>
                              controller.updateNotificationPreferences(
                            prefs.copyWith(dailyCheckInEnabled: v),
                          ),
                        ),
                        if (prefs.dailyCheckInEnabled)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _pickTime(
                                context,
                                initialHour: prefs.dailyCheckInHour,
                                initialMinute: prefs.dailyCheckInMinute,
                                onPicked: (h, m) =>
                                    controller.updateNotificationPreferences(
                                  prefs.copyWith(
                                    dailyCheckInHour: h,
                                    dailyCheckInMinute: m,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.schedule_rounded, size: 16),
                              label: Text(
                                'Change time (${_formatTime(prefs.dailyCheckInHour, prefs.dailyCheckInMinute)})',
                              ),
                            ),
                          ),
                        SwitchListTile(
                          key: const Key('notif-toggle-weekly'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Weekly Sunday summary'),
                          subtitle: Text(
                            'Sundays at ${_formatTime(prefs.weeklySummaryHour, prefs.weeklySummaryMinute)}',
                          ),
                          value: prefs.weeklySummaryEnabled,
                          onChanged: (v) =>
                              controller.updateNotificationPreferences(
                            prefs.copyWith(weeklySummaryEnabled: v),
                          ),
                        ),
                        if (prefs.weeklySummaryEnabled)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton.icon(
                              onPressed: () => _pickTime(
                                context,
                                initialHour: prefs.weeklySummaryHour,
                                initialMinute: prefs.weeklySummaryMinute,
                                onPicked: (h, m) =>
                                    controller.updateNotificationPreferences(
                                  prefs.copyWith(
                                    weeklySummaryHour: h,
                                    weeklySummaryMinute: m,
                                  ),
                                ),
                              ),
                              icon: const Icon(Icons.schedule_rounded, size: 16),
                              label: Text(
                                'Change time (${_formatTime(prefs.weeklySummaryHour, prefs.weeklySummaryMinute)})',
                              ),
                            ),
                          ),
                        const Divider(height: 18),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: theme.scaffoldBackgroundColor,
                            borderRadius: BorderRadius.circular(12),
                            border:
                                Border.all(color: theme.colorScheme.outline),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                'Infinix / XOS Battery Health Check',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: EarnWellColors.amber,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Set EarnWell battery usage to Unrestricted and allow Auto-start so reminders stay reliable offline. Uses Play-safe inexact scheduling.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                key: const Key('settings-test-notif-btn'),
                                onPressed: () async {
                                  final messenger =
                                      ScaffoldMessenger.of(context);
                                  await controller.sendTestNotification();
                                  messenger.clearSnackBars();
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text('Sent test notification.'),
                                    ),
                                  );
                                },
                                icon: const Icon(
                                  Icons.notifications_active_outlined,
                                  size: 16,
                                ),
                                label: const Text('Send test alert'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _SectionHeader('Quick-Add keyword rules'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(
                              '${controller.keywordRules.length} local rules',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            OutlinedButton.icon(
                              key: const Key('settings-add-keyword-btn'),
                              onPressed: () => _showAddKeywordSheet(context),
                              icon: const Icon(Icons.add_rounded, size: 16),
                              label: const Text('Add rule'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          title: const Text('View & manage rules'),
                          children: <Widget>[
                            for (final rule in controller.keywordRules)
                              ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text(rule.keyword),
                                subtitle: Text(
                                  '${rule.bucket == ExpenseBucket.funMoney ? 'Fun money' : 'Needs'} · ${rule.category}',
                                ),
                                trailing: IconButton(
                                  key: Key('delete-keyword-${rule.keyword}'),
                                  tooltip: 'Delete keyword rule',
                                  onPressed: () =>
                                      controller.deleteKeywordRule(rule.id),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _SectionHeader('Local JSON backup & restore'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'Save an offline snapshot of all cycles, bills, loans, savings, bucket items, expenses, and keyword rules.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: <Widget>[
                            FilledButton.icon(
                              key: const Key('settings-backup-export-btn'),
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                try {
                                  final file =
                                      await controller.exportBackupToFile();
                                  messenger.clearSnackBars();
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Backup saved: ${file.uri.pathSegments.last}',
                                      ),
                                    ),
                                  );
                                } catch (err) {
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text('Backup failed: $err'),
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.save_outlined, size: 16),
                              label: const Text('Save backup'),
                            ),
                            OutlinedButton.icon(
                              key: const Key('settings-backup-copy-btn'),
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final jsonStr =
                                    await controller.exportBackupJson();
                                await Clipboard.setData(
                                  ClipboardData(text: jsonStr),
                                );
                                messenger.clearSnackBars();
                                messenger.showSnackBar(
                                  const SnackBar(
                                    content:
                                        Text('Backup JSON copied to clipboard.'),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: const Text('Copy JSON'),
                            ),
                            OutlinedButton.icon(
                              key: const Key('settings-backup-restore-btn'),
                              onPressed: () => _showRestoreSheet(context),
                              icon: const Icon(Icons.restore_rounded, size: 16),
                              label: const Text('Restore'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                _SectionHeader('Cloud account & sync'),
                _CloudSyncCard(controller: controller),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CloudSyncCard extends StatelessWidget {
  const _CloudSyncCard({required this.controller});

  final EarnWellController controller;

  String _formatSyncTime(String? iso) {
    if (iso == null || iso.isEmpty) {
      return 'Never synced';
    }
    if (iso.length >= 16) {
      return '${iso.substring(0, 10)} ${iso.substring(11, 16)}';
    }
    return iso;
  }

  Future<void> _showEditUrlDialog(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final urlController = TextEditingController(text: controller.apiBaseUrl);
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Cloud server URL'),
          content: TextField(
            key: const Key('settings-api-url-input'),
            controller: urlController,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: 'Base URL',
              hintText: 'https://earnwell.example.com',
              errorText: errorText,
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('settings-api-url-save-btn'),
              onPressed: () async {
                try {
                  await controller.updateApiBaseUrl(urlController.text);
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                  messenger.clearSnackBars();
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Updated cloud server URL.')),
                  );
                } catch (err) {
                  setDialogState(() {
                    errorText = err.toString().replaceFirst('Invalid argument(s): ', '');
                  });
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    urlController.dispose();
  }

  Future<void> _showAuthSheet(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CloudAuthSheet(
        controller: controller,
        parentMessenger: messenger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = controller.cloudUser;
    final pending = controller.pendingDirtyCount;
    final syncError = controller.lastSyncError;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Server URL',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        controller.apiBaseUrl,
                        key: const Key('settings-api-url-text'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                TextButton(
                  key: const Key('settings-edit-api-url-btn'),
                  onPressed: () => _showEditUrlDialog(context),
                  child: const Text('Edit URL'),
                ),
              ],
            ),
            const Divider(height: 18),
            if (user == null) ...<Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.cloud_off_outlined,
                    color: EarnWellColors.emerald,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text(
                          'Offline-first mode active',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '$pending pending local ${pending == 1 ? 'change' : 'changes'}. Sign in to back up and sync across devices.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (syncError != null && syncError.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  syncError,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: EarnWellColors.amber,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('settings-cloud-auth-btn'),
                  onPressed: () => _showAuthSheet(context),
                  icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                  label: const Text('Sign in / Create account'),
                ),
              ),
            ] else ...<Widget>[
              Row(
                children: <Widget>[
                  const Icon(
                    Icons.cloud_done_outlined,
                    color: EarnWellColors.emerald,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          user.email,
                          key: const Key('settings-cloud-email-text'),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Last sync: ${_formatSyncTime(controller.lastSyncAtIso)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        Text(
                          pending == 0
                              ? 'All synced'
                              : '$pending pending ${pending == 1 ? 'change' : 'changes'}',
                          key: const Key('settings-sync-status-text'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: pending == 0
                                ? EarnWellColors.emerald
                                : EarnWellColors.amber,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (syncError != null && syncError.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  syncError,
                  key: const Key('settings-sync-error-text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: EarnWellColors.amber,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.icon(
                    key: const Key('settings-sync-now-btn'),
                    onPressed: controller.isSyncing
                        ? null
                        : () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final res = await controller.syncNow();
                            if (res != null) {
                              messenger.clearSnackBars();
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Synced ${res.pushedCount} up, ${res.pulledCount} down.',
                                  ),
                                ),
                              );
                            }
                          },
                    icon: controller.isSyncing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.sync_rounded, size: 16),
                    label: Text(controller.isSyncing ? 'Syncing...' : 'Sync now'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('settings-sign-out-btn'),
                    onPressed: controller.isSyncing
                        ? null
                        : () async {
                            await controller.signOutCloud();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Signed out. Local data remains available offline.',
                                    ),
                                  ),
                                );
                            }
                          },
                    icon: const Icon(Icons.logout_rounded, size: 16),
                    label: const Text('Sign out'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CloudAuthSheet extends StatefulWidget {
  const _CloudAuthSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_CloudAuthSheet> createState() => _CloudAuthSheetState();
}

class _CloudAuthSheetState extends State<_CloudAuthSheet> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _inviteCodeController = TextEditingController();

  bool _isRegisterMode = false;
  bool _inviteCodeRequired = false;
  bool _loadingConfig = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAuthConfig();
  }

  Future<void> _loadAuthConfig() async {
    try {
      final cfg = await widget.controller.fetchAuthConfig();
      if (mounted) {
        setState(() {
          _inviteCodeRequired = cfg.inviteCodeRequired;
          _loadingConfig = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _loadingConfig = false);
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _displayNameController.dispose();
    _inviteCodeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter a valid email address.');
      return;
    }
    if (password.isEmpty || (_isRegisterMode && password.length < 8)) {
      setState(
        () => _error = _isRegisterMode
            ? 'Password must be at least 8 characters.'
            : 'Enter your password.',
      );
      return;
    }
    if (_isRegisterMode &&
        _inviteCodeRequired &&
        _inviteCodeController.text.trim().isEmpty) {
      setState(() => _error = 'An invite code is required to register.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      if (_isRegisterMode) {
        await widget.controller.registerWithCloud(
          email: email,
          password: password,
          displayName: _displayNameController.text.trim(),
          inviteCode: _inviteCodeController.text.trim(),
        );
      } else {
        await widget.controller.signInWithCloud(
          email: email,
          password: password,
        );
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.parentMessenger.clearSnackBars();
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(
            _isRegisterMode
                ? 'Account created and local records claimed.'
                : 'Signed in and local records claimed.',
          ),
        ),
      );
    } catch (err) {
      if (mounted) {
        setState(() => _error = err.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              _isRegisterMode ? 'Create cloud account' : 'Sign in to Cloud Sync',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Your existing offline budget stays on this phone and is linked to your account.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: <Widget>[
                ChoiceChip(
                  key: const Key('cloud-auth-mode-signin'),
                  label: const Text('Sign in'),
                  selected: !_isRegisterMode,
                  onSelected: _submitting
                      ? null
                      : (_) => setState(() {
                            _isRegisterMode = false;
                            _error = null;
                          }),
                ),
                ChoiceChip(
                  key: const Key('cloud-auth-mode-register'),
                  label: const Text('Create account'),
                  selected: _isRegisterMode,
                  onSelected: _submitting
                      ? null
                      : (_) => setState(() {
                            _isRegisterMode = true;
                            _error = null;
                          }),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_isRegisterMode) ...<Widget>[
              TextField(
                key: const Key('cloud-auth-name-input'),
                controller: _displayNameController,
                enabled: !_submitting,
                decoration: const InputDecoration(
                  labelText: 'Display name (optional)',
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              key: const Key('cloud-auth-email-input'),
              controller: _emailController,
              enabled: !_submitting,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                hintText: 'you@example.com',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('cloud-auth-password-input'),
              controller: _passwordController,
              enabled: !_submitting,
              obscureText: true,
              decoration: InputDecoration(
                labelText: _isRegisterMode ? 'Password (min 8 chars)' : 'Password',
              ),
            ),
            if (_isRegisterMode && (_inviteCodeRequired || _loadingConfig)) ...<Widget>[
              const SizedBox(height: 12),
              TextField(
                key: const Key('cloud-auth-invite-input'),
                controller: _inviteCodeController,
                enabled: !_submitting,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: _inviteCodeRequired
                      ? 'Invite code (required)'
                      : 'Invite code (checking server...)',
                ),
              ),
            ],
            if (_error != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _error!,
                key: const Key('cloud-auth-error-text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: EarnWellColors.rose,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('cloud-auth-submit-btn'),
                onPressed: _submitting ? null : _submit,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _submitting
                        ? 'Working...'
                        : (_isRegisterMode ? 'Create account & sync' : 'Sign in & sync'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AddKeywordRuleSheet extends StatefulWidget {
  const _AddKeywordRuleSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_AddKeywordRuleSheet> createState() => _AddKeywordRuleSheetState();
}

class _AddKeywordRuleSheetState extends State<_AddKeywordRuleSheet> {
  final TextEditingController _keywordController = TextEditingController();
  final TextEditingController _categoryController =
      TextEditingController(text: 'Food');
  ExpenseBucket _bucket = ExpenseBucket.needs;
  String? _error;

  @override
  void dispose() {
    _keywordController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final keyword = _keywordController.text.trim().toLowerCase();
    final category = _categoryController.text.trim();
    if (keyword.isEmpty || category.isEmpty) {
      setState(() => _error = 'Enter both a keyword and a category.');
      return;
    }
    await widget.controller.saveKeywordRule(
      keyword: keyword,
      bucket: _bucket,
      category: category,
    );
    if (mounted) {
      Navigator.of(context).pop();
    }
    widget.parentMessenger.clearSnackBars();
    widget.parentMessenger.showSnackBar(
      SnackBar(content: Text('Saved keyword rule "$keyword".')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Add keyword rule',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('keyword-rule-input'),
              controller: _keywordController,
              decoration: InputDecoration(
                labelText: 'Keyword',
                hintText: 'e.g. taho or laundry',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('keyword-category-input'),
              controller: _categoryController,
              decoration: const InputDecoration(
                labelText: 'Category',
                hintText: 'e.g. Food, Transport, Treats',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: <Widget>[
                ChoiceChip(
                  label: const Text('Needs'),
                  selected: _bucket == ExpenseBucket.needs,
                  onSelected: (_) =>
                      setState(() => _bucket = ExpenseBucket.needs),
                ),
                ChoiceChip(
                  label: const Text('Fun money'),
                  selected: _bucket == ExpenseBucket.funMoney,
                  onSelected: (_) =>
                      setState(() => _bucket = ExpenseBucket.funMoney),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('keyword-save-btn'),
                onPressed: _submit,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('Save rule'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RestoreBackupSheet extends StatefulWidget {
  const _RestoreBackupSheet({
    required this.controller,
    required this.parentMessenger,
  });

  final EarnWellController controller;
  final ScaffoldMessengerState parentMessenger;

  @override
  State<_RestoreBackupSheet> createState() => _RestoreBackupSheetState();
}

class _RestoreBackupSheetState extends State<_RestoreBackupSheet> {
  final TextEditingController _jsonController = TextEditingController();
  bool _isRestoring = false;
  String? _error;

  @override
  void dispose() {
    _jsonController.dispose();
    super.dispose();
  }

  Future<void> _restore(String rawJson) async {
    if (_isRestoring) return;
    setState(() {
      _error = null;
      _isRestoring = true;
    });
    try {
      final summary = await widget.controller.restoreBackupFromJson(rawJson);
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.parentMessenger.clearSnackBars();
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${summary.totalRows} rows (${summary.currencyCode}).',
          ),
        ),
      );
    } on FormatException catch (err) {
      if (mounted) {
        setState(() => _error = err.message);
      }
    } catch (err) {
      if (mounted) {
        setState(() => _error = 'Restore failed: $err');
      }
    } finally {
      if (mounted) {
        setState(() => _isRestoring = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Restore local backup',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(
              'Replaces current offline data with the chosen JSON snapshot.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 12),
            FutureBuilder(
              future: widget.controller.listBackupFiles(),
              builder: (context, snapshot) {
                final files = snapshot.data ?? const [];
                if (files.isEmpty) {
                  return const SizedBox.shrink();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Saved device backups',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    for (final file in files.take(5))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(file.fileName),
                        subtitle: Text('${file.sizeBytes} bytes'),
                        trailing: FilledButton.tonal(
                          onPressed: _isRestoring
                              ? null
                              : () async {
                                  final content =
                                      await File(file.path).readAsString();
                                  await _restore(content);
                                },
                          child: const Text('Restore'),
                        ),
                      ),
                    const Divider(height: 16),
                  ],
                );
              },
            ),
            TextField(
              key: const Key('restore-json-input'),
              controller: _jsonController,
              maxLines: 5,
              decoration: InputDecoration(
                labelText: 'Or paste backup JSON',
                hintText: '{"format":"earnwell_backup", ...}',
                errorText: _error,
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const Key('restore-json-confirm-btn'),
                onPressed: _isRestoring
                    ? null
                    : () => _restore(_jsonController.text.trim()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(_isRestoring ? 'Restoring...' : 'Restore JSON'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
