import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simple EN / HI string helper mirroring `lib/l10n/app_en.arb` and `app_hi.arb`.
///
/// Why keep this alongside `.arb` files?
/// So a beginner can open and read the code immediately without waiting for
/// `flutter gen-l10n` code generation. In production, you can swap directly to
/// `AppLocalizations.of(context)`.
class AppStrings {
  final String code;
  const AppStrings(this.code);

  bool get isHindi => code == 'hi';

  String get appName => isHindi ? 'सिविकलेंस (CivicLens)' : 'CivicLens';
  String get communityFeed => isHindi ? 'सामुदायिक फ़ीड' : 'Community Feed';
  String get mapTab => isHindi ? 'नक्शा' : 'Map';
  String get crewTab => isHindi ? 'मेरे कार्य' : 'My Jobs';
  String get analyticsTab => isHindi ? 'आँकड़े' : 'Stats';
  String get profileTab => isHindi ? 'प्रोफ़ाइल' : 'Profile';
  String get reportNewIssue => isHindi ? 'समस्या दर्ज करें' : 'Report Issue';
  String get neighborhoodStats => isHindi ? 'शहर के आँकड़े' : 'City Intelligence';
  String get totalReports => isHindi ? 'कुल शिकायतें' : 'Total Reports';
  String get pending => isHindi ? 'लंबित' : 'Pending';
  String get resolved => isHindi ? 'समाधान हो गया' : 'Resolved';
  String get avgResolution => isHindi ? 'औसत समय' : 'Avg Resolution';
  String get slaCompliance => isHindi ? 'SLA पालन' : 'SLA Compliance';
  String get overdue => isHindi ? 'समय-सीमा पार' : 'overdue';
  String get signOut => isHindi ? 'लॉग आउट' : 'Sign Out';
  String get signIn => isHindi ? 'लॉग इन' : 'Sign In';
  String get register => isHindi ? 'पंजीकरण' : 'Register';
  String get continueAsGuest => isHindi ? 'अतिथि के रूप में जारी रखें' : 'Continue as Guest';
  String get syncDrafts => isHindi ? 'ड्राफ्ट सिंक करें' : 'Sync Drafts';
  String get loadMore => isHindi ? 'और शिकायतें देखें' : 'Load More Reports';
  String get noMatchingIssues => isHindi ? 'कोई शिकायत नहीं मिली' : 'No matching issues';
  String get searchPlaceholder => isHindi
      ? 'शीर्षक, विवरण या लैंडमार्क खोजें...'
      : 'Search title, description, or landmark...';
  String get aiAutoDetect => isHindi ? 'AI से पहचानें' : 'AI Auto-Detect';
  String get useMyLocation => isHindi ? 'मेरा GPS स्थान लें' : 'Use My GPS Location';
  String get checkDuplicates => isHindi ? 'पास की डुप्लिकेट जाँचें' : 'Check Nearby Duplicates';
  String get submitReport => isHindi ? 'शिकायत भेजें' : 'Submit Report';
  String get saveOfflineDraft => isHindi
      ? 'ऑफ़लाइन ड्राफ्ट सहेजा गया। इंटरनेट आने पर सिंक होगा।'
      : 'Saved as offline draft. It will sync when online.';
  String get language => isHindi ? 'भाषा' : 'Language';
  String get darkMode => isHindi ? 'डार्क मोड' : 'Dark Mode';
  String get biometricLock => isHindi ? 'बायोमेट्रिक लॉक (स्टाफ)' : 'Biometric Lock (Staff)';
  String get telegramAlerts => isHindi ? 'टेलीग्राम चैट आईडी' : 'Telegram Chat ID';
  String get savePreferences => isHindi ? 'सेटिंग्स सहेजें' : 'Save Preferences';
  String get exportCsv => isHindi ? 'CSV निर्यात करें' : 'Export CSV';
  String get beforeAfter => isHindi ? 'पहले और बाद में' : 'Before & After';
  String get confirmFix => isHindi ? 'समाधान की पुष्टि करें' : 'Confirm Fix';
  String get reopenIssue => isHindi ? 'फिर से खोलें' : 'Reopen Issue';
  String get comments => isHindi ? 'टिप्पणियाँ' : 'Comments';
  String get timeline => isHindi ? 'स्थिति इतिहास' : 'Status Timeline';
  String get addComment => isHindi ? 'टिप्पणी लिखें...' : 'Write a comment...';
  String get voiceToReport => isHindi ? 'बोलकर विवरण लिखें' : 'Speak to fill description';
  String get myReports => isHindi ? 'मेरी शिकायतें' : 'My Reports';
  String get nearMe => isHindi ? 'मेरे पास' : 'Near Me';
  String get shareIssue => isHindi ? 'साझा करें' : 'Share Issue';
  String get showOnMap => isHindi ? 'नक्शे पर देखें' : 'Show on Map';
  String get flagIssue => isHindi ? 'स्पैम रिपोर्ट करें' : 'Flag / Report Spam';
  String get editDraft => isHindi ? 'ड्राफ्ट संपादित करें' : 'Edit Draft';
  String get camera => isHindi ? 'कैमरा' : 'Camera';
  String get gallery => isHindi ? 'गैलरी' : 'Gallery';
  String get issueTitle => isHindi ? 'शिकायत का शीर्षक' : 'Issue Title';
  String get description => isHindi ? 'विवरण' : 'Description';
  String get landmark => isHindi ? 'लैंडमार्क (वैकल्पिक)' : 'Landmark (Optional)';
  String get category => isHindi ? 'श्रेणी' : 'Category';
  String get nearbyContext => isHindi ? 'पास का स्थान' : 'Nearby';
  String get updateStatus => isHindi ? 'स्थिति अपडेट करें' : 'Update Status';
  String get assignCrew => isHindi ? 'टीम नियुक्त करें' : 'Assign Crew';
  String get checkUpdates => isHindi ? 'अपडेट जाँचें' : 'Check for Updates';
  String get offlineDrafts => isHindi ? 'ऑफ़लाइन ड्राफ्ट' : 'Offline Drafts';
  String get retry => isHindi ? 'फिर से प्रयास करें' : 'Retry';
  String get wakingServer => isHindi
      ? 'सर्वर शुरू हो रहा है… बस एक पल।'
      : 'Waking up server… almost ready.';
}

/// Shared preferences provider — overridden in `main.dart` after `getInstance()`.
final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('SharedPreferences must be initialized in main()');
});

class AppSettingsState {
  final String languageCode; // 'en' or 'hi'
  final bool isDarkMode;
  final bool biometricLockEnabled;

  const AppSettingsState({
    required this.languageCode,
    required this.isDarkMode,
    required this.biometricLockEnabled,
  });

  AppSettingsState copyWith({
    String? languageCode,
    bool? isDarkMode,
    bool? biometricLockEnabled,
  }) {
    return AppSettingsState(
      languageCode: languageCode ?? this.languageCode,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      biometricLockEnabled: biometricLockEnabled ?? this.biometricLockEnabled,
    );
  }
}

class AppSettingsNotifier extends StateNotifier<AppSettingsState> {
  final SharedPreferences _prefs;

  static const keyLanguage = 'settings_language_code';
  static const keyDarkMode = 'settings_dark_mode';
  static const keyBiometric = 'settings_biometric_lock';

  AppSettingsNotifier(this._prefs)
      : super(
          AppSettingsState(
            languageCode: _prefs.getString(keyLanguage) ?? 'en',
            isDarkMode: _prefs.getBool(keyDarkMode) ?? false,
            biometricLockEnabled: _prefs.getBool(keyBiometric) ?? false,
          ),
        );

  Future<void> setLanguage(String code) async {
    await _prefs.setString(keyLanguage, code);
    state = state.copyWith(languageCode: code);
  }

  Future<void> toggleDarkMode(bool enabled) async {
    await _prefs.setBool(keyDarkMode, enabled);
    state = state.copyWith(isDarkMode: enabled);
  }

  Future<void> toggleBiometricLock(bool enabled) async {
    await _prefs.setBool(keyBiometric, enabled);
    state = state.copyWith(biometricLockEnabled: enabled);
  }
}

final appSettingsProvider =
    StateNotifierProvider<AppSettingsNotifier, AppSettingsState>((ref) {
  return AppSettingsNotifier(ref.watch(sharedPreferencesProvider));
});

final appStringsProvider = Provider<AppStrings>((ref) {
  final code = ref.watch(appSettingsProvider).languageCode;
  return AppStrings(code);
});
