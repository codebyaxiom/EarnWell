import 'dart:io';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Dependency-inversion contract for optional Biometric / device PIN app lock.
abstract class AppLockGateway {
  Future<bool> isDeviceSupported();
  Future<bool> authenticate({required String reason});
}

/// Safe default for tests and unsupported environments.
class NoopAppLockGateway implements AppLockGateway {
  const NoopAppLockGateway();

  @override
  Future<bool> isDeviceSupported() async => false;

  @override
  Future<bool> authenticate({required String reason}) async => true;
}

/// Production Biometric + Device PIN lock powered by `local_auth`.
class LocalAuthAppLockGateway implements AppLockGateway {
  LocalAuthAppLockGateway({LocalAuthentication? localAuth})
      : _localAuth = localAuth ?? LocalAuthentication();

  final LocalAuthentication _localAuth;

  bool get _isSupportedPlatform => Platform.isAndroid || Platform.isIOS;

  @override
  Future<bool> isDeviceSupported() async {
    if (!_isSupportedPlatform) {
      return false;
    }
    try {
      return await _localAuth.isDeviceSupported();
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required String reason}) async {
    if (!_isSupportedPlatform) {
      return false;
    }
    try {
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } on PlatformException {
      return false;
    }
  }
}
