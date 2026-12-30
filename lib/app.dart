import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import 'core/config/app_config.dart';
import 'core/network/api_client.dart';
import 'core/router/app_router.dart';
import 'core/storage/camera_recovery.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/app_strings.dart';
import 'core/utils/update_checker.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/onboarding/onboarding_screen.dart';

class CivicLensApp extends ConsumerStatefulWidget {
  final bool justUpdated;
  const CivicLensApp({super.key, this.justUpdated = false});

  @override
  ConsumerState<CivicLensApp> createState() => _CivicLensAppState();
}

class _CivicLensAppState extends ConsumerState<CivicLensApp>
    with WidgetsBindingObserver {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  bool _biometricInFlight = false;
  bool _locked = false;
  bool _showOnboarding = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final prefs = ref.read(sharedPreferencesProvider);
    _showOnboarding = !(prefs.getBool('has_seen_onboarding') ?? false);
    if (widget.justUpdated) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _messengerKey.currentState?.showSnackBar(
          const SnackBar(
            content: Text(
              'Updated to CivicLens v${AppConfig.appVersion} — your account & drafts are safe.',
            ),
          ),
        );
      });
    }
    _maybeLockForStaff();
    _checkForAppUpdate();
    _warmUpBackend();
  }

  /// Silent background ping to wake up free-tier cloud hosting while the user
  /// browses cached Feed issues.
  Future<void> _warmUpBackend() async {
    if (AppConfig.apiBaseUrl.trim().isEmpty) return;
    try {
      await ref.read(dioProvider).get('/health');
    } catch (_) {
      // Best-effort silent warm-up; ignore offline or timeout errors.
    }
  }

  Future<void> _completeOnboarding() async {
    await ref.read(sharedPreferencesProvider).setBool('has_seen_onboarding', true);
    if (mounted) setState(() => _showOnboarding = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final settings = ref.read(appSettingsProvider);
    final auth = ref.read(authProvider);
    if (!settings.biometricLockEnabled || !auth.isStaff) return;

    if (state == AppLifecycleState.paused) {
      if (mounted && !_biometricInFlight && !CameraRecovery.externalPickerActive) {
        setState(() => _locked = true);
      }
    } else if (state == AppLifecycleState.resumed && _locked) {
      _maybeLockForStaff();
    }
  }

  Future<void> _checkForAppUpdate() async {
    final info = await UpdateChecker.checkForUpdate();
    if (!mounted || info == null) return;
    final ctx = _messengerKey.currentContext;
    if (ctx != null && ctx.mounted) {
      await UpdateChecker.showUpdateDialog(ctx, info);
    }
  }

  Future<void> _maybeLockForStaff() async {
    final settings = ref.read(appSettingsProvider);
    final auth = ref.read(authProvider);
    if (!settings.biometricLockEnabled || !auth.isStaff || _biometricInFlight) return;
    _biometricInFlight = true;
    setState(() => _locked = true);
    try {
      final localAuth = LocalAuthentication();
      final supported = await localAuth.isDeviceSupported();
      if (!supported) {
        if (mounted) setState(() => _locked = false);
        return;
      }
      final ok = await localAuth.authenticate(
        localizedReason: 'Unlock CivicLens Staff Workspace',
        options: const AuthenticationOptions(
          biometricOnly: false, // Allows device PIN / pattern fallback
          stickyAuth: true,
        ),
      );
      if (mounted) setState(() => _locked = !ok);
    } catch (_) {
      if (mounted) setState(() => _locked = false);
    } finally {
      _biometricInFlight = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: AppConfig.appName,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.isDarkMode ? ThemeMode.dark : ThemeMode.light,
      locale: Locale(settings.languageCode),
      supportedLocales: const [Locale('en'), Locale('hi')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
      builder: (context, child) {
        if (_showOnboarding) {
          return OnboardingScreen(onComplete: _completeOnboarding);
        }
        if (_locked) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.fingerprint_rounded, size: 64, color: AppTheme.accentBlue),
                  const SizedBox(height: 16),
                  const Text('CivicLens is locked'),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _maybeLockForStaff,
                    child: const Text('Unlock'),
                  ),
                ],
              ),
            ),
          );
        }
        return child ?? const SizedBox.shrink();
      },
    );
  }
}
