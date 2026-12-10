import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/helpers.dart';
import 'ride_setup_screen.dart';

// ─── NAME SCREEN ──────────────────────────────────────────────────
class NameScreen extends StatefulWidget {
  const NameScreen({super.key});
  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _controller = TextEditingController();

  Future<void> _continue() async {
    final name = _controller.text.trim();
    if (name.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('rider_name', name);
    if (!mounted) return;
    Navigator.pushReplacement(context, slide(RideSetupScreen(riderId: name)));
  }

  @override
  void dispose() { _controller.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: SafeArea(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 24),
          backButton(context),
          const SizedBox(height: 40),
          const Text('What do they\ncall you?', style: TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900, height: 1.1, letterSpacing: -1.5)),
          const SizedBox(height: 12),
          const Text('Your crew will see this name on the map.', style: TextStyle(color: Color(0xFF555555), fontSize: 15)),
          const SizedBox(height: 40),
          inputField(_controller, 'e.g. Arya, Ghost, Blaze...'),
          const Spacer(),
          primaryButton('Continue →', _continue),
          const SizedBox(height: 40),
        ]),
      )),
    );
  }
}

