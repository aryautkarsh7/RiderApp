import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/helpers.dart';
import 'phone_auth_screen.dart';
import 'ride_setup_screen.dart';

// ─── SPLASH SCREEN ────────────────────────────────────────────────
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late AnimationController _iconController;
  late AnimationController _textController;
  late AnimationController _taglineController;
  late AnimationController _lineController;
  late AnimationController _fadeOutController;
  late Animation<double> _iconScale, _iconFade, _textFade, _taglineFade, _lineWidth, _fadeOut;
  late Animation<Offset> _textSlide;

  @override
  void initState() {
    super.initState();
    _iconController = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
    _textController = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _taglineController = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _lineController = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _fadeOutController = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _iconScale = Tween<double>(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: _iconController, curve: Curves.easeOutBack));
    _iconFade = Tween<double>(begin: 0.0, end: 1.0).animate(_iconController);
    _textSlide = Tween<Offset>(begin: const Offset(0, 0.4), end: Offset.zero).animate(CurvedAnimation(parent: _textController, curve: Curves.easeOutCubic));
    _textFade = Tween<double>(begin: 0.0, end: 1.0).animate(_textController);
    _taglineFade = Tween<double>(begin: 0.0, end: 1.0).animate(_taglineController);
    _lineWidth = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _lineController, curve: Curves.easeOutCubic));
    _fadeOut = Tween<double>(begin: 0.0, end: 1.0).animate(_fadeOutController);
    _runSequence();
  }

  Future<void> _runSequence() async {
    await Future.delayed(const Duration(milliseconds: 200));
    _iconController.forward();
    await Future.delayed(const Duration(milliseconds: 350));
    _textController.forward();
    await Future.delayed(const Duration(milliseconds: 250));
    _taglineController.forward();
    await Future.delayed(const Duration(milliseconds: 150));
    _lineController.forward();
    await Future.delayed(const Duration(milliseconds: 700));
    _fadeOutController.forward();
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;

    // ── AUTH CHECK ──
    final user = FirebaseAuth.instance.currentUser;
    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString('rider_name');

    if (!mounted) return;

    if (user != null && savedName != null && savedName.isNotEmpty) {
      // Already logged in — go straight to Ride Setup
      Navigator.pushReplacement(context, fade(RideSetupScreen(riderId: savedName)));
    } else {
      // Not logged in — go to phone auth
      Navigator.pushReplacement(context, fade(const PhoneAuthScreen()));
    }
  }

  @override
  void dispose() {
    _iconController.dispose(); _textController.dispose();
    _taglineController.dispose(); _lineController.dispose();
    _fadeOutController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _fadeOutController,
      builder: (context, child) => Opacity(opacity: 1.0 - _fadeOut.value, child: child),
      child: Scaffold(
        backgroundColor: const Color(0xFF080808),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AnimatedBuilder(
              animation: _iconController,
              builder: (_, __) => Transform.scale(
                scale: _iconScale.value,
                child: Opacity(
                  opacity: _iconFade.value,
                  child: Container(
                    width: 88, height: 88,
                    decoration: BoxDecoration(
                      color: const Color(0xFF141414),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: const Color(0xFFFF6B00).withOpacity(0.4), width: 1.5),
                    ),
                    child: const Icon(Icons.motorcycle, color: Color(0xFFFF6B00), size: 42),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 28),
            SlideTransition(
              position: _textSlide,
              child: AnimatedBuilder(
                animation: _textController,
                builder: (_, child) => Opacity(opacity: _textFade.value, child: child),
                child: const Text('RIDERAPP', style: TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: 6)),
              ),
            ),
            const SizedBox(height: 12),
            AnimatedBuilder(
              animation: _lineController,
              builder: (_, __) => FractionallySizedBox(
                widthFactor: _lineWidth.value,
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 60),
                  height: 2,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [Color(0xFFFF6B00), Color(0xFFFF8C42)]),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            AnimatedBuilder(
              animation: _taglineController,
              builder: (_, child) => Opacity(opacity: _taglineFade.value, child: child),
              child: const Text('Ride Together.', style: TextStyle(color: Color(0xFF666666), fontSize: 16, fontWeight: FontWeight.w500)),
            ),
          ]),
        ),
      ),
    );
  }
}

