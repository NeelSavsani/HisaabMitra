import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:hisaabmitra/screens/dashboard_screen.dart';
import 'package:hisaabmitra/screens/onboard_screen.dart';
import 'package:hisaabmitra/services/auth_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _scaleAnimation = Tween<double>(
      begin: 0.5,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));

    _controller.forward().then((_) async {
      if (!mounted) return;

      // Wait for Firebase to restore a persisted Google/email session before
      // deciding whether this is a signed-out first launch.
      final user = await FirebaseAuth.instance.authStateChanges().first;
      if (user != null) {
        try {
          await AuthService().ensureProfile(user);
        } catch (_) {
          // Continue to the dashboard if the database is temporarily unavailable.
        }
      }
      if (!mounted) return;

      final destination = user == null
          ? const OnboardScreen()
          : const DashboardScreen();
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => destination),
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFDF9E8),
      body: Center(
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: Image.asset(
            'assets/images/splash_logo.png',
            width: 350,
            height: 350,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
