import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/app_strings.dart';
import '../../../core/utils/update_checker.dart';
import '../../auth/providers/auth_provider.dart';
import '../../issues/data/issues_repository.dart';
import '../../issues/models/issue_models.dart';

/// Profile & Settings screen:
/// - Shows signed-in role (`citizen`, `field_worker`, `authority`, `admin`)
/// - EN / हिं language switcher
/// - Dark mode toggle
/// - Biometric lock toggle for staff accounts
/// - Telegram Chat ID preference (`PATCH /users/me/preferences`)
/// - Shortcut to Offline Drafts & current app version / build info
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _telegramCtrl = TextEditingController();
  bool _savingPrefs = false;
  List<IssueModel> _cachedIssues = const [];

  @override
  void initState() {
    super.initState();
    _telegramCtrl.text = ref.read(authProvider).user?.telegramChatId ?? '';
    _loadImpactStats();
  }

  Future<void> _loadImpactStats() async {
    try {
      final cached = await ref.read(issuesRepositoryProvider).loadCachedIssues();
      if (mounted) setState(() => _cachedIssues = cached);
    } catch (_) {}
  }

  @override
  void dispose() {
    _telegramCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveTelegram() async {
    setState(() => _savingPrefs = true);
    try {
      await ref
          .read(authProvider.notifier)
          .updatePreferences(telegramChatId: _telegramCtrl.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Preferences saved!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(parseApiError(e))));
      }
    } finally {
      if (mounted) setState(() => _savingPrefs = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(appStringsProvider);
    final auth = ref.watch(authProvider);
    final settings = ref.watch(appSettingsProvider);
    final settingsNotifier = ref.read(appSettingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(title: Text(s.profileTab)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: auth.isLoggedIn
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          auth.user!.fullName,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(auth.user!.email),
                        const SizedBox(height: 8),
                        Chip(label: Text('Role: ${auth.user!.roleLabel}')),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('You are browsing as a Guest.'),
                        const SizedBox(height: 10),
                        ElevatedButton(
                          onPressed: () => context.push('/login'),
                          child: Text(s.signIn),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (auth.isLoggedIn) ...[
            Builder(builder: (_) {
              final uid = auth.user!.id;
              final mine = _cachedIssues.where((i) => i.reporterId == uid).toList();
              final reported = mine.length;
              final upvotes = mine.fold<int>(0, (sum, i) => sum + i.upvoteCount);
              final resolved = mine.where((i) => i.status == 'Resolved').length;
              final badges = <String>[
                if (reported >= 1) 'First Reporter',
                if (reported >= 3) 'Neighborhood Watch',
                if (upvotes >= 10) 'Civic Hero',
                if (resolved >= 1) 'Problem Solver',
              ];
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Community Impact',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _ImpactStat('Reported', '$reported', AppTheme.accentBlue),
                          _ImpactStat('Upvotes', '$upvotes', AppTheme.warningAmber),
                          _ImpactStat('Resolved', '$resolved', AppTheme.successGreen),
                        ],
                      ),
                      if (badges.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: badges
                              .map((b) => Chip(
                                    avatar: const Icon(Icons.military_tech_rounded,
                                        size: 16, color: AppTheme.accentBlue),
                                    label: Text(b, style: const TextStyle(fontSize: 11)),
                                  ))
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.translate_rounded),
                  title: Text(s.language),
                  trailing: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'en', label: Text('EN')),
                      ButtonSegment(value: 'hi', label: Text('हिं')),
                    ],
                    selected: {settings.languageCode},
                    onSelectionChanged: (sel) => settingsNotifier.setLanguage(sel.first),
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.dark_mode_outlined),
                  title: Text(s.darkMode),
                  value: settings.isDarkMode,
                  onChanged: settingsNotifier.toggleDarkMode,
                ),
                if (auth.isStaff) ...[
                  const Divider(height: 1),
                  SwitchListTile(
                    secondary: const Icon(Icons.fingerprint_rounded),
                    title: Text(s.biometricLock),
                    subtitle: const Text('Require fingerprint on launch'),
                    value: settings.biometricLockEnabled,
                    onChanged: settingsNotifier.toggleBiometricLock,
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.drafts_outlined),
                  title: Text(s.offlineDrafts),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/drafts'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.system_update_rounded),
                  title: Text(s.checkUpdates),
                  subtitle: Text('Current: v${AppConfig.appVersion}'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () async {
                    if (AppConfig.updateRepo.trim().isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Automatic update checks are not configured in this build.'),
                        ),
                      );
                      return;
                    }
                    final info = await UpdateChecker.checkForUpdate();
                    if (!context.mounted) return;
                    if (info != null) {
                      await UpdateChecker.showUpdateDialog(context, info);
                    } else {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('You are on the latest version!')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
          if (auth.isLoggedIn) ...[
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _telegramCtrl,
                      decoration: InputDecoration(
                        labelText: s.telegramAlerts,
                        prefixIcon: const Icon(Icons.send_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    ElevatedButton(
                      onPressed: _savingPrefs ? null : _saveTelegram,
                      child: _savingPrefs
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(s.savePreferences),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.logout_rounded),
              label: Text(s.signOut),
              onPressed: () async {
                await ref.read(authProvider.notifier).logout();
                if (context.mounted) context.go('/login');
              },
            ),
          ],
          const SizedBox(height: 24),
          Center(
            child: Column(
              children: [
                Text(
                  '${AppConfig.appName} v${AppConfig.appVersion}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 2),
                Text(
                  'Developed by ${AppConfig.developerName}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ImpactStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _ImpactStat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: color),
        ),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
