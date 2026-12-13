import 'dart:io';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Biometric unlock (Face ID / fingerprint) as an alternative to the PIN.
///
/// Only attempted on Android/iOS. On Windows and other platforms, and on
/// any error or unsupported device, this reports false so the caller
/// falls back to PIN entry. Never throws.
class BiometricUnlock {
  static final _auth = LocalAuthentication();

  static bool get isSupportedPlatform => Platform.isAndroid || Platform.isIOS;

  /// True when the device has usable biometrics enrolled.
  static Future<bool> isAvailable() async {
    if (!isSupportedPlatform) return false;
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (!await _auth.canCheckBiometrics) return false;
      final enrolled = await _auth.getAvailableBiometrics();
      return enrolled.isNotEmpty;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Prompt for biometric authentication. True only on success.
  static Future<bool> authenticate() async {
    if (!isSupportedPlatform) return false;
    try {
      return await _auth.authenticate(
        localizedReason: 'StudyNotesのロックを解除します',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
