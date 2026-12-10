import 'package:flutter/material.dart';

Widget backButton(BuildContext context) => GestureDetector(
  onTap: () => Navigator.pop(context),
  child: Container(width: 40, height: 40, decoration: BoxDecoration(color: const Color(0xFF151515), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF222222))), child: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 15)),
);

Widget inputField(TextEditingController c, String hint, {IconData? icon}) => Container(
  decoration: BoxDecoration(color: const Color(0xFF111111), borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF1E1E1E))),
  child: TextField(
    controller: c,
    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
    decoration: InputDecoration(hintText: hint, hintStyle: const TextStyle(color: Color(0xFF333333)), border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18), prefixIcon: icon != null ? Icon(icon, color: const Color(0xFF333333), size: 18) : null),
  ),
);

Widget primaryButton(String label, VoidCallback onTap) => GestureDetector(
  onTap: onTap,
  child: Container(
    width: double.infinity, height: 60,
    decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFF6B00), Color(0xFFFF8C42)]), borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: const Color(0xFFFF6B00).withOpacity(0.35), blurRadius: 20, offset: const Offset(0, 8))]),
    child: Center(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800))),
  ),
);

PageRouteBuilder slide(Widget page) => PageRouteBuilder(
  pageBuilder: (_, __, ___) => page,
  transitionsBuilder: (_, a, __, child) => SlideTransition(position: Tween(begin: const Offset(1, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)), child: child),
  transitionDuration: const Duration(milliseconds: 350),
);

PageRouteBuilder fade(Widget page) => PageRouteBuilder(
  pageBuilder: (_, __, ___) => page,
  transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
  transitionDuration: const Duration(milliseconds: 300),
);
