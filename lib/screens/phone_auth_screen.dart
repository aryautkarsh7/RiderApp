import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../widgets/helpers.dart';
import 'name_screen.dart';

// ─── PHONE AUTH SCREEN ────────────────────────────────────────────
class PhoneAuthScreen extends StatefulWidget {
  const PhoneAuthScreen({super.key});
  @override
  State<PhoneAuthScreen> createState() => _PhoneAuthScreenState();
}

class _PhoneAuthScreenState extends State<PhoneAuthScreen> {
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();
  String _verificationId = '';
  bool _otpSent = false;
  bool _loading = false;
  String _error = '';

  Future<void> _sendOTP() async {
    final phone = '+91${_phoneController.text.trim()}';
    if (_phoneController.text.trim().length != 10) {
      setState(() => _error = 'Enter a valid 10-digit number');
      return;
    }
    setState(() { _loading = true; _error = ''; });
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: phone,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (PhoneAuthCredential credential) async {
        // Auto-verification (Android only)
        await FirebaseAuth.instance.signInWithCredential(credential);
        if (mounted) _goToNameScreen();
      },
      verificationFailed: (FirebaseAuthException e) {
        if (mounted) setState(() { _loading = false; _error = e.message ?? 'Verification failed'; });
      },
      codeSent: (String verificationId, int? resendToken) {
        if (mounted) setState(() { _verificationId = verificationId; _otpSent = true; _loading = false; });
      },
      codeAutoRetrievalTimeout: (String verificationId) {
        _verificationId = verificationId;
      },
    );
  }

  Future<void> _verifyOTP() async {
    if (_otpController.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6-digit OTP');
      return;
    }
    setState(() { _loading = true; _error = ''; });
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: _verificationId,
        smsCode: _otpController.text.trim(),
      );
      await FirebaseAuth.instance.signInWithCredential(credential);
      if (mounted) _goToNameScreen();
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message ?? 'Invalid OTP'; });
    }
  }

  void _goToNameScreen() {
    Navigator.pushReplacement(context, fade(const NameScreen()));
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 48),
            Container(
              width: 56, height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFF141414),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFF6B00).withOpacity(0.3)),
              ),
              child: const Icon(Icons.motorcycle, color: Color(0xFFFF6B00), size: 28),
            ),
            const SizedBox(height: 32),
            Text(
              _otpSent ? 'Enter the\nOTP.' : 'What\'s your\nnumber?',
              style: const TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900, height: 1.1, letterSpacing: -1.5),
            ),
            const SizedBox(height: 12),
            Text(
              _otpSent
                ? 'Sent to +91 ${_phoneController.text.trim()}'
                : 'We\'ll send a one-time password to verify you.',
              style: const TextStyle(color: Color(0xFF555555), fontSize: 15),
            ),
            const SizedBox(height: 40),
            if (!_otpSent) ...[
              Container(
                decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF1E1E1E))),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                    decoration: const BoxDecoration(border: Border(right: BorderSide(color: Color(0xFF1E1E1E)))),
                    child: const Text('+91', style: TextStyle(color: Color(0xFF888888), fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  Expanded(child: TextField(
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    maxLength: 10,
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
                    decoration: const InputDecoration(
                      hintText: '98765 43210',
                      hintStyle: TextStyle(color: Color(0xFF333333)),
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                      counterText: '',
                    ),
                  )),
                ]),
              ),
            ] else ...[
              Container(
                decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF1E1E1E))),
                child: TextField(
                  controller: _otpController,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  autofocus: true,
                  style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: 12),
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(
                    hintText: '······',
                    hintStyle: TextStyle(color: Color(0xFF333333), fontSize: 28, letterSpacing: 12),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              GestureDetector(
                onTap: _loading ? null : () => setState(() { _otpSent = false; _otpController.clear(); _error = ''; }),
                child: const Text('← Change number', style: TextStyle(color: Color(0xFF555555), fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ],
            if (_error.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(_error, style: const TextStyle(color: Colors.redAccent, fontSize: 13)),
            ],
            const Spacer(),
            GestureDetector(
              onTap: _loading ? null : (_otpSent ? _verifyOTP : _sendOTP),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: double.infinity, height: 60,
                decoration: BoxDecoration(
                  gradient: _loading ? null : const LinearGradient(colors: [Color(0xFFFF6B00), Color(0xFFFF8C42)]),
                  color: _loading ? const Color(0xFF222222) : null,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: _loading ? [] : [BoxShadow(color: const Color(0xFFFF6B00).withOpacity(0.35), blurRadius: 20, offset: const Offset(0, 8))],
                ),
                child: Center(
                  child: _loading
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                    : Text(_otpSent ? 'Verify OTP →' : 'Send OTP →', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}

