import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:math';
import '../widgets/helpers.dart';
import 'map_screen.dart';
import 'phone_auth_screen.dart';

class RideSetupScreen extends StatefulWidget {
  final String riderId;
  const RideSetupScreen({super.key, required this.riderId});
  @override
  State<RideSetupScreen> createState() => _RideSetupScreenState();
}

class _RideSetupScreenState extends State<RideSetupScreen> {
  bool _isJoining = false;
  
  // Create mode controllers
  final TextEditingController _destController = TextEditingController();
  int _riderCount = 2;
  final List<String> _suggestions = ['Nandi Hills', 'Coorg', 'Chikmagalur', 'Mysore', 'Hampi', 'Sakleshpur', 'Ooty', 'Kodaikanal'];
  List<String> _filtered = [];

  // Join mode controllers
  final TextEditingController _codeController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _destController.addListener(() {
      final q = _destController.text.toLowerCase();
      setState(() => _filtered = q.isEmpty ? [] : _suggestions.where((s) => s.toLowerCase().contains(q)).toList());
    });
  }

  String _generateRideCode() {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random();
    return String.fromCharCodes(Iterable.generate(5, (_) => chars.codeUnitAt(random.nextInt(chars.length))));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: SafeArea(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 24),
          // Sign out button (top right)
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            backButton(context),
            GestureDetector(
              onTap: () async {
                await FirebaseAuth.instance.signOut();
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('rider_name');
                if (!context.mounted) return;
                Navigator.pushAndRemoveUntil(context, fade(const PhoneAuthScreen()), (_) => false);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(10), border: Border.all(color: const Color(0xFF222222))),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.logout_rounded, color: Color(0xFF555555), size: 14),
                  SizedBox(width: 6),
                  Text('Sign out', style: TextStyle(color: Color(0xFF555555), fontSize: 12, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 40),
          Text('Hey ${widget.riderId},', style: const TextStyle(color: Color(0xFFFF6B00), fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text("Set up\nyour ride.", style: TextStyle(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900, height: 1.1, letterSpacing: -1.5)),
          const SizedBox(height: 20),
          
          // Toggle Create/Join
          Container(
            height: 50,
            decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF1E1E1E))),
            child: Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => setState(() => _isJoining = false),
                child: Container(decoration: BoxDecoration(color: !_isJoining ? const Color(0xFF222222) : Colors.transparent, borderRadius: BorderRadius.circular(10)), child: Center(child: Text('Create Ride', style: TextStyle(color: !_isJoining ? Colors.white : const Color(0xFF666666), fontWeight: FontWeight.w700)))),
              )),
              Expanded(child: GestureDetector(
                onTap: () => setState(() => _isJoining = true),
                child: Container(decoration: BoxDecoration(color: _isJoining ? const Color(0xFF222222) : Colors.transparent, borderRadius: BorderRadius.circular(10)), child: Center(child: Text('Join Ride', style: TextStyle(color: _isJoining ? Colors.white : const Color(0xFF666666), fontWeight: FontWeight.w700)))),
              )),
            ]),
          ),
          const SizedBox(height: 32),

          if (!_isJoining) ...[
            const Text('DESTINATION', style: TextStyle(color: Color(0xFF444444), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
            const SizedBox(height: 10),
            inputField(_destController, 'e.g. Nandi Hills, Coorg...', icon: Icons.location_on),
            if (_filtered.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF1E1E1E))),
                child: Column(children: _filtered.map((s) => GestureDetector(
                  onTap: () { _destController.text = s; setState(() => _filtered = []); },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Row(children: [
                      const Icon(Icons.location_on, color: Color(0xFFFF6B00), size: 16),
                      const SizedBox(width: 12),
                      Text(s, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                )).toList()),
              ),
            const SizedBox(height: 32),
            const Text('HOW MANY RIDERS', style: TextStyle(color: Color(0xFF444444), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
            const SizedBox(height: 16),
            Row(children: List.generate(6, (i) {
              final count = i + 2;
              final selected = _riderCount == count;
              return GestureDetector(
                onTap: () => setState(() => _riderCount = count),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(right: 10),
                  width: 52, height: 52,
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xFFFF6B00) : const Color(0xFF151515),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: selected ? const Color(0xFFFF6B00) : const Color(0xFF222222)),
                    boxShadow: selected ? [BoxShadow(color: const Color(0xFFFF6B00).withOpacity(0.3), blurRadius: 12, offset: const Offset(0, 4))] : [],
                  ),
                  child: Center(child: Text('$count', style: TextStyle(color: selected ? Colors.white : const Color(0xFF555555), fontSize: 18, fontWeight: FontWeight.w800))),
                ),
              );
            })),
          ] else ...[
            const Text('RIDE CODE', style: TextStyle(color: Color(0xFF444444), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
            const SizedBox(height: 10),
            inputField(_codeController, 'e.g. A8X9F', icon: Icons.group),
            const SizedBox(height: 12),
            const Text('Ask the ride creator for the 5-digit code to join their map.', style: TextStyle(color: Color(0xFF555555), fontSize: 13)),
          ],

          const Spacer(),
          primaryButton(_isJoining ? 'Join Ride 🏍️' : 'Start the Ride 🏍️', () {
            if (_isJoining) {
              final code = _codeController.text.trim().toUpperCase();
              if (code.isEmpty) return;
              Navigator.push(context, slide(MapScreen(riderId: widget.riderId, destination: 'Open Ride', riderCount: 99, rideCode: code)));
            } else {
              final dest = _destController.text.trim();
              final code = _generateRideCode();
              Navigator.push(context, slide(MapScreen(riderId: widget.riderId, destination: dest.isEmpty ? 'Open Ride' : dest, riderCount: _riderCount, rideCode: code)));
            }
          }),
          const SizedBox(height: 40),
        ]),
      )),
    );
  }
}
