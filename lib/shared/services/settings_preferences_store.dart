import 'package:shared_preferences/shared_preferences.dart';

/// UID-scoped SharedPreferences keys for notification preferences.
///
/// Every key is namespaced with the user's UID so toggles for one account can
/// never leak into another account that signs in on the same device.
abstract interface class NotificationPreferencesStore {
  Future<bool> getPreference(String uid, String key, {required bool fallback});

  Future<void> setPreference(String uid, String key, bool value);
}

final class SharedPrefsNotificationPreferencesStore
    implements NotificationPreferencesStore {
  static String scopedKey(String uid, String key) => 'notif_${uid}_$key';

  @override
  Future<bool> getPreference(
    String uid,
    String key, {
    required bool fallback,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(scopedKey(uid, key)) ?? fallback;
  }

  @override
  Future<void> setPreference(String uid, String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(scopedKey(uid, key), value);
  }
}

/// UID-scoped SharedPreferences for account security toggles and history.
///
/// The app does not manage a real TOTP/2FA provider, so the toggles persist a
/// real per-user preference (and are reflected back in the UI) rather than
/// silently doing nothing.
abstract interface class SecurityPreferencesStore {
  Future<bool> getTwoFactorEnabled(String uid);

  Future<void> setTwoFactorEnabled(String uid, bool enabled);

  Future<bool> getLoginAlertsEnabled(String uid);

  Future<void> setLoginAlertsEnabled(String uid, bool enabled);

  Future<List<String>> getSecurityHistory(String uid);

  Future<void> addSecurityEvent(String uid, String event);
}

final class SharedPrefsSecurityPreferencesStore
    implements SecurityPreferencesStore {
  static String _key(String uid, String name) => 'security_${uid}_$name';
  static const int _maxHistory = 12;

  @override
  Future<bool> getTwoFactorEnabled(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(uid, 'two_factor_enabled')) ?? false;
  }

  @override
  Future<void> setTwoFactorEnabled(String uid, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(uid, 'two_factor_enabled'), enabled);
  }

  @override
  Future<bool> getLoginAlertsEnabled(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key(uid, 'login_alerts_enabled')) ?? false;
  }

  @override
  Future<void> setLoginAlertsEnabled(String uid, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key(uid, 'login_alerts_enabled'), enabled);
  }

  @override
  Future<List<String>> getSecurityHistory(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(_key(uid, 'history')) ?? const [];
  }

  @override
  Future<void> addSecurityEvent(String uid, String event) async {
    final prefs = await SharedPreferences.getInstance();
    final history = [
      ...(prefs.getStringList(_key(uid, 'history')) ?? const <String>[]),
    ];
    history.insert(0, event);
    if (history.length > _maxHistory) {
      history.removeRange(_maxHistory, history.length);
    }
    await prefs.setStringList(_key(uid, 'history'), history);
  }
}
