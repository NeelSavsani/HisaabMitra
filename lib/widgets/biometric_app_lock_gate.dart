import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:hisaabmitra/screens/login_screen.dart';
import 'package:hisaabmitra/services/auth_service.dart';
import 'package:hisaabmitra/services/biometric_lock_service.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class BiometricAppLockGate extends StatefulWidget {
  const BiometricAppLockGate({super.key, required this.child});

  final Widget child;

  @override
  State<BiometricAppLockGate> createState() => _BiometricAppLockGateState();
}

class _BiometricAppLockGateState extends State<BiometricAppLockGate>
    with WidgetsBindingObserver {
  final _lockService = BiometricLockService();
  StreamSubscription<User?>? _authSubscription;
  String? _verifiedUserId;
  String? _checkingUserId;
  bool _lockEnabled = false;
  bool _isLocked = false;
  bool _wasBackgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen(
      _handleAuthState,
    );
  }

  void _handleAuthState(User? user) {
    if (user == null) {
      _verifiedUserId = null;
      _lockEnabled = false;
      if (mounted && _isLocked) setState(() => _isLocked = false);
      return;
    }
    if (_verifiedUserId != user.uid) {
      unawaited(_verifyIfEnabled(user));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _wasBackgrounded = true;
      if (_lockEnabled && !_isLocked && mounted) {
        setState(() => _isLocked = true);
      }
      return;
    }

    if (state == AppLifecycleState.resumed && _wasBackgrounded) {
      _wasBackgrounded = false;
      if (_checkingUserId != null) return;
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) unawaited(_verifyIfEnabled(user, force: true));
    }
  }

  Future<void> _verifyIfEnabled(User user, {bool force = false}) async {
    if (_checkingUserId != null) return;
    if (!force && _verifiedUserId == user.uid) return;

    _checkingUserId = user.uid;
    try {
      final enabled = await _lockService.isEnabled(user.uid);
      _lockEnabled = enabled;
      if (!enabled) {
        _verifiedUserId = user.uid;
        if (mounted && _isLocked) setState(() => _isLocked = false);
        return;
      }

      if (mounted) setState(() => _isLocked = true);
      var authenticated = false;
      try {
        authenticated = await _lockService.authenticate(
          reason: 'Authenticate to unlock HisaabMitra.',
        );
      } catch (_) {
        authenticated = false;
      }

      if (authenticated) {
        _verifiedUserId = user.uid;
        if (mounted) setState(() => _isLocked = false);
        return;
      }

      await AuthService().signOut();
      _verifiedUserId = null;
      _lockEnabled = false;
      if (!mounted) return;
      setState(() => _isLocked = false);
      appNavigatorKey.currentState?.pushAndRemoveUntil<void>(
        MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    } catch (_) {
      // Fail closed if the enabled lock cannot be checked or verified.
      if (_lockEnabled) {
        await AuthService().signOut();
        _verifiedUserId = null;
        _lockEnabled = false;
        if (mounted) {
          setState(() => _isLocked = false);
          appNavigatorKey.currentState?.pushAndRemoveUntil<void>(
            MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
            (_) => false,
          );
        }
      } else {
        _verifiedUserId = user.uid;
      }
    } finally {
      _checkingUserId = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.child,
      if (_isLocked)
        const AbsorbPointer(
          absorbing: true,
          child: ColoredBox(
            color: Color(0xFFFDF9E8),
            child: Center(
              child: Image(
                image: AssetImage('assets/images/splash_logo.png'),
                width: 260,
                height: 260,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ),
    ],
  );
}
