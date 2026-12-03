import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BiometricLockService {
  BiometricLockService({LocalAuthentication? authentication})
    : _authentication = authentication ?? LocalAuthentication();

  final LocalAuthentication _authentication;
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  String _key(String userId) => 'biometric_app_lock_$userId';

  Future<bool> isEnabled(String userId) async =>
      await _preferences.getBool(_key(userId)) ?? false;

  Future<void> setEnabled(String userId, bool enabled) async {
    final key = _key(userId);
    if (enabled) {
      await _preferences.setBool(key, true);
    } else {
      await _preferences.remove(key);
    }
  }

  Future<bool> hasEnrolledBiometrics() async {
    if (!await _authentication.isDeviceSupported()) return false;
    return (await _authentication.getAvailableBiometrics()).isNotEmpty;
  }

  Future<bool> authenticate({required String reason}) =>
      _authentication.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
}
