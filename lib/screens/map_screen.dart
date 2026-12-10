import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:math' as math;
import 'dart:async';
import 'dart:ui' as ui;
import '../widgets/helpers.dart';
import '../widgets/pulsing_dot.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _mapStyle = '''
[
  {"elementType": "geometry","stylers": [{"color": "#212121"}]},
  {"elementType": "labels.icon","stylers": [{"visibility": "off"}]},
  {"elementType": "labels.text.fill","stylers": [{"color": "#757575"}]},
  {"elementType": "labels.text.stroke","stylers": [{"color": "#212121"}]},
  {"featureType": "administrative","elementType": "geometry","stylers": [{"color": "#757575"}]},
  {"featureType": "administrative.country","elementType": "labels.text.fill","stylers": [{"color": "#9e9e9e"}]},
  {"featureType": "administrative.locality","elementType": "labels.text.fill","stylers": [{"color": "#bdbdbd"}]},
  {"featureType": "poi","elementType": "labels.text.fill","stylers": [{"color": "#757575"}]},
  {"featureType": "poi.park","elementType": "geometry","stylers": [{"color": "#181818"}]},
  {"featureType": "poi.park","elementType": "labels.text.fill","stylers": [{"color": "#616161"}]},
  {"featureType": "poi.park","elementType": "labels.text.stroke","stylers": [{"color": "#1b1b1b"}]},
  {"featureType": "road","elementType": "geometry.fill","stylers": [{"color": "#2c2c2c"}]},
  {"featureType": "road","elementType": "labels.text.fill","stylers": [{"color": "#8a8a8a"}]},
  {"featureType": "road.arterial","elementType": "geometry","stylers": [{"color": "#373737"}]},
  {"featureType": "road.highway","elementType": "geometry","stylers": [{"color": "#3c3c3c"}]},
  {"featureType": "road.highway.controlled_access","elementType": "geometry","stylers": [{"color": "#4e4e4e"}]},
  {"featureType": "road.local","elementType": "labels.text.fill","stylers": [{"color": "#616161"}]},
  {"featureType": "transit","elementType": "labels.text.fill","stylers": [{"color": "#757575"}]},
  {"featureType": "water","elementType": "geometry","stylers": [{"color": "#000000"}]},
  {"featureType": "water","elementType": "labels.text.fill","stylers": [{"color": "#3d3d3d"}]}
]
''';

// ─── MAP SCREEN ─────────────────────────────── (unchanged) ───────
class MapScreen extends StatefulWidget {
  final String riderId;
  final String destination;
  final int riderCount;
  final String rideCode;
  const MapScreen({super.key, required this.riderId, required this.destination, required this.riderCount, required this.rideCode});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with TickerProviderStateMixin {
  int _currentTab = 0;
  GoogleMapController? mapController;
  late final DatabaseReference _sosDb;
  late final DatabaseReference _alertsDb;
  late final DatabaseReference _db;
  final Map<String, Marker> _markers = {};
  final Map<String, Map<String, double>> _riderPositions = {};
  final Set<Polyline> _polylines = {};
  bool _navMode = false;
  bool _showLetsRide = false;
  double _bearing = 0;
  LatLng? _myPosition;
  BitmapDescriptor? _myMarkerIcon;
  List<LatLng> _routePoints = [];
  int _offRouteConsecutive = 0;
  bool _isOffRoute = false;
  String? _alertMessage;
  bool _showAlertBanner = false;
  bool _demoMode = false;
  bool _sosActive = false;
  double _currentSpeed = 0.0;
  bool _showSosConfirm = false;
  bool _showSosAlert = false;
  String? _sosRiderName;
  final List<String> _demoBotIds = ['Arya', 'Ghost', 'Blaze', 'Raven'];
  Timer? _offRouteTimer;

  bool _prefAlerts = true;
  bool _prefHaptic = true;
  bool _prefDarkMap = true;
  int _totalRides = 0;
  double _totalDistance = 0.0;
  int _totalHours = 0;

  late AnimationController _letsRideController;
  late Animation<double> _letsRideFade;
  late Animation<double> _letsRideScale;

  @override
  void initState() {
    super.initState();
    final dbBase = FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: 'https://riderapp-3cecd-default-rtdb.asia-southeast1.firebasedatabase.app');
    _sosDb = dbBase.ref('rides/${widget.rideCode}/sos_alerts');
    _alertsDb = dbBase.ref('rides/${widget.rideCode}/ride_alerts');
    _db = dbBase.ref('rides/${widget.rideCode}/riders');
    
    _loadPreferences();
    _loadProfileStats();
    
    _letsRideController = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
    _letsRideFade = TweenSequence([
      TweenSequenceItem(tween: Tween<double>(begin: 0, end: 1).chain(CurveTween(curve: Curves.easeOut)), weight: 30),
      TweenSequenceItem(tween: ConstantTween<double>(1), weight: 40),
      TweenSequenceItem(tween: Tween<double>(begin: 1, end: 0).chain(CurveTween(curve: Curves.easeIn)), weight: 30),
    ]).animate(_letsRideController);
    _letsRideScale = TweenSequence([
      TweenSequenceItem(tween: Tween<double>(begin: 0.8, end: 1.05).chain(CurveTween(curve: Curves.easeOut)), weight: 30),
      TweenSequenceItem(tween: ConstantTween<double>(1.05), weight: 40),
      TweenSequenceItem(tween: Tween<double>(begin: 1.05, end: 1.2).chain(CurveTween(curve: Curves.easeIn)), weight: 30),
    ]).animate(_letsRideController);
    _cleanupOldRiders();
    _startTracking();
    _listenToRiders();
    _startBotRider();
    _createMyMarker();
    _listenToAlerts();
    _listenToSOS();
    _startOffRouteTimer();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() {
      _prefAlerts = prefs.getBool('pref_alerts') ?? true;
      _prefHaptic = prefs.getBool('pref_haptic') ?? true;
      _prefDarkMap = prefs.getBool('pref_darkmap') ?? true;
      if (mapController != null) {
        mapController!.setMapStyle(_prefDarkMap ? _mapStyle : '[]');
      }
    });
  }

  Future<void> _togglePreference(String key, bool current) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, !current);
    _loadPreferences();
  }

  Future<void> _loadProfileStats() async {
    final dbBase = FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: 'https://riderapp-3cecd-default-rtdb.asia-southeast1.firebasedatabase.app');
    final statRef = dbBase.ref('users/${widget.riderId}/stats');
    final snapshot = await statRef.get();
    if (snapshot.exists) {
      final data = snapshot.value as Map<dynamic, dynamic>;
      if (mounted) setState(() {
        _totalRides = (data['rides'] ?? 0) as int;
        _totalDistance = (data['distance'] ?? 0.0).toDouble();
        _totalHours = (data['hours'] ?? 0) as int;
      });
    }
  }

  @override
  void dispose() {
    _letsRideController.dispose();
    _offRouteTimer?.cancel();
    super.dispose();
  }

  Future<void> _createMyMarker() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const size = 80.0;
    const center = Offset(size / 2, size / 2);
    canvas.drawCircle(center, 30, Paint()..color = const Color(0xFFFF6B00).withOpacity(0.2)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
    final path = Path();
    path.moveTo(center.dx, 8);
    path.lineTo(center.dx + 18, center.dy + 20);
    path.lineTo(center.dx, center.dy + 10);
    path.lineTo(center.dx - 18, center.dy + 20);
    path.close();
    canvas.drawPath(path, Paint()..color = Colors.black.withOpacity(0.4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawPath(path, Paint()..color = const Color(0xFFFF6B00));
    final innerPath = Path();
    innerPath.moveTo(center.dx, 14);
    innerPath.lineTo(center.dx + 10, center.dy + 14);
    innerPath.lineTo(center.dx, center.dy + 6);
    innerPath.lineTo(center.dx - 10, center.dy + 14);
    innerPath.close();
    canvas.drawPath(innerPath, Paint()..color = Colors.white.withOpacity(0.3));
    final picture = recorder.endRecording();
    final image = await picture.toImage(size.toInt(), size.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes != null && mounted) setState(() => _myMarkerIcon = BitmapDescriptor.fromBytes(bytes.buffer.asUint8List()));
  }

  Future<void> _startTracking() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 10),
    ).listen((Position position) {
      if (!mounted) return;
      _db.child(widget.riderId).set({'lat': position.latitude, 'lng': position.longitude});
      setState(() {
        _myPosition = LatLng(position.latitude, position.longitude);
        _bearing = position.heading;
        _currentSpeed = (position.speed * 3.6).clamp(0.0, 999.0);
      });
      _checkOffRoute(LatLng(position.latitude, position.longitude));
      if (_navMode && mapController != null) {
        mapController!.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(
          target: LatLng(position.latitude, position.longitude),
          zoom: 15, tilt: 45, bearing: position.heading,
        )));
      }
    });
  }

  void _listenToRiders() {
    _db.onValue.listen((event) {
      if (!mounted) return;
      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null) return;
      final newMarkers = <String, Marker>{};
      final newPositions = <String, Map<String, double>>{};
      data.forEach((key, value) {
        final lat = (value['lat'] as num).toDouble();
        final lng = (value['lng'] as num).toDouble();
        final isMe = key == widget.riderId;
        newPositions[key] = {'lat': lat, 'lng': lng};
        newMarkers[key] = Marker(
          markerId: MarkerId(key),
          position: LatLng(lat, lng),
          infoWindow: InfoWindow(title: isMe ? '${widget.riderId} (You)' : key),
          icon: isMe ? (_myMarkerIcon ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange)) : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          zIndex: isMe ? 2 : 1,
          flat: true,
          rotation: isMe ? _bearing : 0,
          anchor: isMe ? const Offset(0.5, 0.5) : const Offset(0.5, 1.0),
        );
      });
      if (!mounted) return;
      setState(() {
        _markers.clear(); _markers.addAll(newMarkers);
        _riderPositions.clear(); _riderPositions.addAll(newPositions);
      });
    });
  }

  void _startBotRider() {
    const botId = 'Ghost_Bot';
    double lat = 12.9716, lng = 77.5946;
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 5));
      if (!mounted) return false;
      lat += (0.001 * (DateTime.now().millisecond % 3 - 1));
      lng += (0.001 * (DateTime.now().second % 3 - 1));
      _db.child(botId).set({'lat': lat, 'lng': lng});
      return true;
    });
  }

  void _listenToSOS() {
    _sosDb.onValue.listen((event) {
      if (!mounted) return;
      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null || data.isEmpty) {
        if (mounted) setState(() { _showSosAlert = false; _sosRiderName = null; });
        return;
      }
      final entry = data.entries.first;
      final name = (entry.value['name'] as String?) ?? entry.key.toString();
      if (mounted) setState(() { _sosRiderName = name; _showSosAlert = true; });
    });
  }

  void _triggerSOS() {
    setState(() { _sosActive = true; _showSosConfirm = false; });
    HapticFeedback.heavyImpact();
    _sosDb.child(widget.riderId).set({
      'name': widget.riderId,
      'lat': _myPosition?.latitude ?? 0,
      'lng': _myPosition?.longitude ?? 0,
      'timestamp': ServerValue.timestamp,
    });
  }

  void _cancelSOS() {
    setState(() { _sosActive = false; _showSosAlert = false; _sosRiderName = null; });
    _sosDb.child(widget.riderId).remove();
  }

  Widget _buildSOSAlert() {
    final isMe = _sosRiderName == widget.riderId;
    return Positioned.fill(
      child: GestureDetector(
        onTap: isMe ? _cancelSOS : null,
        child: Container(
          color: const Color(0xEE0D0000),
          child: SafeArea(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.8, end: 1.0),
              duration: const Duration(milliseconds: 600),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(scale: v, child: child),
              child: Container(
                width: 100, height: 100,
                decoration: BoxDecoration(color: Colors.red.withOpacity(0.2), shape: BoxShape.circle, border: Border.all(color: Colors.red, width: 3)),
                child: const Icon(Icons.sos_rounded, color: Colors.red, size: 52),
              ),
            ),
            const SizedBox(height: 32),
            const Text('EMERGENCY SOS', style: TextStyle(color: Colors.red, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 3)),
            const SizedBox(height: 16),
            Text(
              isMe ? 'You sent an SOS alert!\nYour crew is notified.' : '$_sosRiderName needs help!\nCheck on them immediately.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800, height: 1.3),
            ),
            const SizedBox(height: 48),
            if (isMe)
              GestureDetector(
                onTap: _cancelSOS,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withOpacity(0.3))),
                  child: const Text("I'm OK — Cancel SOS", style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                decoration: BoxDecoration(color: Colors.red.withOpacity(0.15), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.red.withOpacity(0.3))),
                child: const Text('Waiting for rider to cancel...', style: TextStyle(color: Color(0xFFFF8888), fontSize: 14, fontWeight: FontWeight.w600)),
              ),
          ])),
        ),
      ),
    );
  }

  Future<void> _cleanupOldRiders() async {
    final snapshot = await _db.get();
    if (!snapshot.exists) return;
    final data = snapshot.value as Map<dynamic, dynamic>?;
    if (data == null) return;
    final validIds = [widget.riderId, 'Ghost_Bot', ..._demoBotIds];
    for (final key in data.keys) {
      if (!validIds.contains(key.toString())) _db.child(key.toString()).remove();
    }
  }

  void _startDemoMode() {
    if (!_demoMode) return;
    final destCoords = _destinationCoords(widget.destination);
    final startCoords = _myPosition ?? const LatLng(12.9716, 77.5946);
    final offsets = [
      {'latO': 0.001, 'lngO': 0.001, 'speed': 0.0003},
      {'latO': -0.001, 'lngO': 0.002, 'speed': 0.0004},
      {'latO': 0.002, 'lngO': -0.001, 'speed': 0.00035},
      {'latO': -0.002, 'lngO': -0.001, 'speed': 0.00025},
    ];
    for (int i = 0; i < _demoBotIds.length; i++) {
      final botId = _demoBotIds[i];
      double lat = startCoords.latitude + (offsets[i]['latO'] as double);
      double lng = startCoords.longitude + (offsets[i]['lngO'] as double);
      final speed = offsets[i]['speed'] as double;
      final targetLat = destCoords.latitude;
      final targetLng = destCoords.longitude;
      Future.doWhile(() async {
        await Future.delayed(const Duration(seconds: 3));
        if (!mounted || !_demoMode) { _db.child(botId).remove(); return false; }
        final dLat = targetLat - lat;
        final dLng = targetLng - lng;
        final dist = math.sqrt(dLat * dLat + dLng * dLng);
        if (dist < 0.005) {
          lat = startCoords.latitude + (offsets[i]['latO'] as double);
          lng = startCoords.longitude + (offsets[i]['lngO'] as double);
        } else {
          lat += (dLat / dist) * speed * (0.8 + math.Random().nextDouble() * 0.4);
          lng += (dLng / dist) * speed * (0.8 + math.Random().nextDouble() * 0.4);
        }
        _db.child(botId).set({'lat': lat, 'lng': lng});
        return true;
      });
    }
  }

  void _toggleDemoMode() {
    setState(() => _demoMode = !_demoMode);
    if (_demoMode) _startDemoMode();
    else { for (final id in _demoBotIds) { _db.child(id).remove(); } }
  }

  Future<void> _getRoute() async {
    await Future.delayed(const Duration(milliseconds: 100));
    if (!mounted) return;
    final destCoords = _destinationCoords(widget.destination);
    final url = Uri.parse('https://api.openrouteservice.org/v2/directions/driving-car'
      '?api_key=$dotenv.env['ORS_API_KEY']!'
      '&start=${_myPosition?.longitude ?? 77.6093},${_myPosition?.latitude ?? 12.9784}'
      '&end=${destCoords.longitude},${destCoords.latitude}');
    try {
      final response = await http.get(url, headers: {'Accept': 'application/json, application/geo+json'});
      if (!mounted) return;
      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        final coords = data['features'][0]['geometry']['coordinates'] as List;
        _routePoints = coords.map((c) => LatLng(c[1].toDouble(), c[0].toDouble())).toList();
        _drawRoute();
        if (!_navMode && mapController != null) {
          mapController!.animateCamera(CameraUpdate.newLatLngBounds(
            LatLngBounds(
              southwest: LatLng(_routePoints.map((c) => c.latitude).reduce((a, b) => a < b ? a : b), _routePoints.map((c) => c.longitude).reduce((a, b) => a < b ? a : b)),
              northeast: LatLng(_routePoints.map((c) => c.latitude).reduce((a, b) => a > b ? a : b), _routePoints.map((c) => c.longitude).reduce((a, b) => a > b ? a : b)),
            ), 80));
        }
      }
    } catch (e) { debugPrint('Route error: $e'); }
  }

  void _drawRoute() {
    if (!mounted || _routePoints.isEmpty) return;
    setState(() {
      _polylines.clear();
      _polylines.add(Polyline(polylineId: const PolylineId('route_glow'), points: _routePoints, color: const Color(0xFFFF6B00).withOpacity(0.25), width: 18, startCap: Cap.roundCap, endCap: Cap.roundCap, jointType: JointType.round));
      _polylines.add(Polyline(polylineId: const PolylineId('route'), points: _routePoints, color: const Color(0xFFFF6B00), width: 7, startCap: Cap.roundCap, endCap: Cap.roundCap, jointType: JointType.round));
    });
  }

  void _startOffRouteTimer() {
    _offRouteTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_myPosition != null) _checkOffRoute(_myPosition!);
    });
  }

  double _distanceToRoute(LatLng point) {
    if (_routePoints.length < 2) return 0;
    double minDist = double.infinity;
    final latRad = point.latitude * 3.141592653589793 / 180;
    final mLat = 111320.0;
    final mLon = 111320.0 * math.cos(latRad);
    for (int i = 0; i < _routePoints.length - 1; i++) {
      final a = _routePoints[i]; final b = _routePoints[i + 1];
      final dx = (b.longitude - a.longitude) * mLon;
      final dy = (b.latitude - a.latitude) * mLat;
      final px = (point.longitude - a.longitude) * mLon;
      final py = (point.latitude - a.latitude) * mLat;
      final lenSq = dx * dx + dy * dy;
      double d;
      if (lenSq == 0) {
        d = math.sqrt(px * px + py * py);
      } else {
        final t = ((px * dx + py * dy) / lenSq).clamp(0.0, 1.0);
        d = math.sqrt(math.pow(px - dx * t, 2) + math.pow(py - dy * t, 2));
      }
      if (d < minDist) minDist = d;
    }
    return minDist;
  }

  void _checkOffRoute(LatLng position) {
    if (!_navMode || _routePoints.isEmpty) return;
    final dist = _distanceToRoute(position);
    const threshold = 50.0;
    if (dist > threshold) {
      _offRouteConsecutive++;
      if (_offRouteConsecutive >= 2 && !_isOffRoute) {
        _isOffRoute = true;
        _triggerOffRouteAlert();
      }
    } else {
      if (_isOffRoute) {
        _isOffRoute = false;
        _alertsDb.child(widget.riderId).remove();
        if (mounted) setState(() { _showAlertBanner = false; _alertMessage = null; });
      }
      _offRouteConsecutive = 0;
    }
  }

  void _triggerOffRouteAlert() {
    if (_prefAlerts) {
      _alertsDb.child(widget.riderId).set({'name': widget.riderId, 'type': 'off_route', 'timestamp': ServerValue.timestamp});
    }
    if (_prefHaptic) HapticFeedback.heavyImpact();
    Future.delayed(const Duration(seconds: 1), () { if (mounted && _prefHaptic) HapticFeedback.heavyImpact(); });
  }

  void _listenToAlerts() {
    _alertsDb.onValue.listen((event) {
      if (!mounted) return;
      final data = event.snapshot.value as Map<dynamic, dynamic>?;
      if (data == null || data.isEmpty) {
        if (mounted) setState(() { _showAlertBanner = false; _alertMessage = null; });
        return;
      }
      final alerts = data.entries.toList();
      if (alerts.isNotEmpty) {
        final name = (alerts.first.value['name'] as String?) ?? alerts.first.key.toString();
        final isMe = name == widget.riderId;
        if (mounted) setState(() {
          _alertMessage = isMe ? 'You missed a turn! Rerouting...' : '$name missed a turn!';
          _showAlertBanner = true;
        });
        Future.delayed(const Duration(seconds: 6), () { if (mounted) setState(() => _showAlertBanner = false); });
      }
    });
  }

  Widget _buildAlertBanner() {
    return TweenAnimationBuilder<double>(
      key: ValueKey(_alertMessage),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Transform.translate(
        offset: Offset(0, -24 * (1 - value)),
        child: Opacity(opacity: value, child: child),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xF0200808),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.redAccent.withOpacity(0.5), width: 1),
          boxShadow: [BoxShadow(color: Colors.red.withOpacity(0.25), blurRadius: 24, offset: const Offset(0, 6))],
        ),
        child: Row(children: [
          Container(width: 38, height: 38, decoration: BoxDecoration(color: Colors.red.withOpacity(0.2), borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Text(_alertMessage ?? '', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14))),
          GestureDetector(onTap: () => setState(() => _showAlertBanner = false), child: Container(width: 28, height: 28, decoration: BoxDecoration(color: Colors.white.withOpacity(0.07), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.close, color: Color(0xFF888888), size: 14))),
        ]),
      ),
    );
  }

  LatLng _destinationCoords(String dest) {
    final map = {
      'Nandi Hills': const LatLng(13.3619, 77.6848), 'Coorg': const LatLng(12.4244, 75.7382),
      'Chikmagalur': const LatLng(13.3161, 75.7720), 'Mysore': const LatLng(12.2958, 76.6394),
      'Hampi': const LatLng(15.3350, 76.4600), 'Sakleshpur': const LatLng(12.9474, 75.7848),
      'Ooty': const LatLng(11.4102, 76.6950), 'Kodaikanal': const LatLng(10.2381, 77.4892),
    };
    return map[dest] ?? const LatLng(13.3619, 77.6848);
  }

  void _toggleNavMode() async {
    if (!_navMode) {
      setState(() => _showLetsRide = true);
      _letsRideController.forward(from: 0);
      await Future.delayed(const Duration(milliseconds: 1800));
      if (!mounted) return;
      setState(() { _showLetsRide = false; _navMode = true; });
      final target = _myPosition ?? const LatLng(12.9716, 77.5946);
      if (mapController != null) {
        await mapController!.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(target: target, zoom: 15, tilt: 45, bearing: _bearing)));
      }
      if (_routePoints.isNotEmpty) _drawRoute(); else await _getRoute();
    } else {
      setState(() => _navMode = false);
      if (mapController != null) {
        mapController!.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(target: _myPosition ?? const LatLng(12.9716, 77.5946), zoom: 14, tilt: 0, bearing: 0)));
      }
      if (_routePoints.isNotEmpty) _drawRoute();
    }
  }

  void _focusOnRider(String riderId) {
    final pos = _riderPositions[riderId];
    if (pos == null || mapController == null) return;
    mapController!.animateCamera(CameraUpdate.newLatLngZoom(LatLng(pos['lat']!, pos['lng']!), 16));
    setState(() => _currentTab = 0);
  }

  String _getETA() {
    if (_myPosition == null) return '--';
    final dist = _distanceBetween(_myPosition!, _destinationCoords(widget.destination));
    final mins = (dist / 60.0 * 60).round();
    return mins < 60 ? '${mins}m' : '${(mins / 60).floor()}h ${mins % 60}m';
  }

  double _distanceBetween(LatLng a, LatLng b) {
    const R = 6371.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180;
    final dLon = (b.longitude - a.longitude) * math.pi / 180;
    final x = math.sin(dLat/2) * math.sin(dLat/2) + math.cos(a.latitude * math.pi / 180) * math.cos(b.latitude * math.pi / 180) * math.sin(dLon/2) * math.sin(dLon/2);
    return R * 2 * math.atan2(math.sqrt(x), math.sqrt(1-x));
  }

  double _riderDistToDestination(String id) {
    final pos = _riderPositions[id];
    if (pos == null) return double.infinity;
    return _distanceBetween(LatLng(pos['lat']!, pos['lng']!), _destinationCoords(widget.destination));
  }

  List<MapEntry<String, double>> _getRanking() {
    final entries = _riderPositions.keys.where((id) => id != 'Ghost_Bot').map((id) => MapEntry(id, _riderDistToDestination(id))).toList();
    entries.sort((a, b) => a.value.compareTo(b.value));
    return entries;
  }

  Color _speedColor(double speed) {
    if (speed < 40) return Colors.white;
    if (speed < 80) return const Color(0xFFFF6B00);
    return Colors.redAccent;
  }

  Widget _buildSpeedometer() {
    final speed = _currentSpeed;
    final color = _speedColor(speed);
    return Container(
      width: 80, height: 80,
      decoration: BoxDecoration(color: const Color(0xEE0D0D0D), shape: BoxShape.circle, border: Border.all(color: color.withOpacity(0.4), width: 1.5), boxShadow: [BoxShadow(color: color.withOpacity(0.15), blurRadius: 16)]),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(speed.toStringAsFixed(0), style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -1, height: 1)),
        Text('km/h', style: TextStyle(color: color.withOpacity(0.6), fontSize: 10, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _glassBtn(IconData icon, VoidCallback onTap, {bool active = false}) => GestureDetector(
    onTap: onTap,
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: 46, height: 46,
      decoration: BoxDecoration(
        color: active ? const Color(0xFFFF6B00) : const Color(0xEE0D0D0D),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: active ? const Color(0xFFFF6B00) : Colors.white.withOpacity(0.08)),
        boxShadow: [if (active) BoxShadow(color: const Color(0xFFFF6B00).withOpacity(0.4), blurRadius: 16, offset: const Offset(0, 4)), BoxShadow(color: Colors.black.withOpacity(0.4), blurRadius: 10)],
      ),
      child: Icon(icon, color: Colors.white, size: 18),
    ),
  );

  Widget _buildNavBar() {
    final tabs = [
      {'icon': Icons.map_rounded, 'label': 'Map'},
      {'icon': Icons.group_rounded, 'label': 'Crew'},
      {'icon': Icons.person_rounded, 'label': 'Profile'},
    ];
    return Positioned(
      bottom: 24, left: 24, right: 24,
      child: Container(
        height: 72,
        decoration: BoxDecoration(
          color: const Color(0xF0080808),
          borderRadius: BorderRadius.circular(32),
          border: Border.all(color: Colors.white.withOpacity(0.08), width: 0.5),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.6), blurRadius: 30, offset: const Offset(0, 10))],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(tabs.length, (i) {
            final isActive = _currentTab == i;
            return GestureDetector(
              onTap: () => setState(() => _currentTab = i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                decoration: BoxDecoration(
                  color: isActive ? Colors.white.withOpacity(0.1) : Colors.transparent,
                  borderRadius: BorderRadius.circular(20),
                  border: isActive ? Border.all(color: Colors.white.withOpacity(0.12), width: 0.5) : null,
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(tabs[i]['icon'] as IconData, color: isActive ? const Color(0xFFFF6B00) : Colors.white.withOpacity(0.35), size: isActive ? 24 : 22),
                  const SizedBox(height: 4),
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 250),
                    style: TextStyle(color: isActive ? const Color(0xFFFF6B00) : Colors.white.withOpacity(0.35), fontSize: 10, fontWeight: isActive ? FontWeight.w700 : FontWeight.w500, letterSpacing: 0.5),
                    child: Text(tabs[i]['label'] as String),
                  ),
                ]),
              ),
            );
          }),
        ),
      ),
    );
  }

  Widget _buildCrewTab() {
    final ranking = _getRanking();
    return Container(
      color: const Color(0xFF080808),
      child: SafeArea(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Your Crew', style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -1)),
            const SizedBox(height: 4),
            Text('${_riderPositions.length} riders online', style: const TextStyle(color: Color(0xFF555555), fontSize: 14)),
          ]),
        ),
        const SizedBox(height: 24),
        Expanded(child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
          itemCount: ranking.length,
          itemBuilder: (context, i) {
            final entry = ranking[i];
            final name = entry.key;
            final dist = entry.value;
            final isMe = name == widget.riderId;
            final isFirst = i == 0;
            return GestureDetector(
              onTap: () => _focusOnRider(name),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isMe ? const Color(0xFF1A0D00) : const Color(0xFF0F0F0F),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: isMe ? const Color(0xFFFF6B00).withOpacity(0.3) : Colors.white.withOpacity(0.05)),
                ),
                child: Row(children: [
                  Container(
                    width: 52, height: 52,
                    decoration: BoxDecoration(color: isMe ? const Color(0xFFFF6B00) : _avatarColor(name).withOpacity(0.15), borderRadius: BorderRadius.circular(16), border: Border.all(color: isMe ? const Color(0xFFFF6B00).withOpacity(0.5) : _avatarColor(name).withOpacity(0.4))),
                    child: Center(child: Text(name[0].toUpperCase(), style: TextStyle(color: isMe ? Colors.white : _avatarColor(name), fontSize: 20, fontWeight: FontWeight.w800))),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Text(isMe ? 'You' : name, style: TextStyle(color: isMe ? const Color(0xFFFF6B00) : Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                      if (isMe) ...[
                        const SizedBox(width: 8),
                        Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFFF6B00).withOpacity(0.15), borderRadius: BorderRadius.circular(4)), child: const Text('YOU', style: TextStyle(color: Color(0xFFFF6B00), fontSize: 9, fontWeight: FontWeight.w800))),
                      ],
                    ]),
                    const SizedBox(height: 4),
                    Row(children: [
                      Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF4CAF50), shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text('${dist.toStringAsFixed(1)} km to destination', style: const TextStyle(color: Color(0xFF555555), fontSize: 13)),
                    ]),
                  ])),
                  Container(width: 36, height: 36, decoration: BoxDecoration(color: isFirst ? const Color(0xFFFF6B00) : const Color(0xFF1A1A1A), borderRadius: BorderRadius.circular(10)), child: Center(child: Text('#${i+1}', style: TextStyle(color: isFirst ? Colors.white : const Color(0xFF444444), fontSize: 12, fontWeight: FontWeight.w800)))),
                ]),
              ),
            );
          },
        )),
      ])),
    );
  }

  Widget _buildProfileTab() {
    return Container(
      color: const Color(0xFF080808),
      child: SafeArea(child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Profile', style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, letterSpacing: -1)),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFF1A0D00), Color(0xFF0F0F0F)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFFF6B00).withOpacity(0.2))),
            child: Row(children: [
              Container(
                width: 64, height: 64,
                decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFFF6B00), Color(0xFFFF8C42)], begin: Alignment.topLeft, end: Alignment.bottomRight), borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: const Color(0xFFFF6B00).withOpacity(0.3), blurRadius: 16)]),
                child: Center(child: Text(widget.riderId[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900))),
              ),
              const SizedBox(width: 16),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.riderId, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: -0.5)),
                const SizedBox(height: 4),
                Row(children: [
                  Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFF4CAF50), shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  const Text('Active rider', style: TextStyle(color: Color(0xFF4CAF50), fontSize: 13, fontWeight: FontWeight.w600)),
                ]),
              ]),
            ]),
          ),
          const SizedBox(height: 32),
          const Text('ALL TIME', style: TextStyle(color: Color(0xFF444444), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _allTimeStatCard('Total Rides', '$_totalRides', Icons.flag_rounded, const Color(0xFFFF6B00))),
            const SizedBox(width: 12),
            Expanded(child: _allTimeStatCard('Distance', '${_totalDistance.toStringAsFixed(1)} km', Icons.straighten, const Color(0xFF6C63FF))),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _allTimeStatCard('Crew Ridden', '0 riders', Icons.group_rounded, const Color(0xFF29B6F6))),
            const SizedBox(width: 12),
            Expanded(child: _allTimeStatCard('Hours Riding', '$_totalHours hrs', Icons.access_time_rounded, const Color(0xFF4CAF50))),
          ]),
          const SizedBox(height: 32),
          const Text('THIS RIDE', style: TextStyle(color: Color(0xFF444444), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _statCard('Destination', widget.destination, Icons.location_on)),
            const SizedBox(width: 12),
            Expanded(child: _statCard('Riders', '${_riderPositions.length}/${widget.riderCount}', Icons.group)),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: _statCard('ETA', _getETA(), Icons.access_time)),
            const SizedBox(width: 12),
            Expanded(child: _statCard('Distance', _myPosition != null ? '${_distanceBetween(_myPosition!, _destinationCoords(widget.destination)).toStringAsFixed(1)} km' : '--', Icons.straighten)),
          ]),
          const SizedBox(height: 32),
          const Text('PREFERENCES', style: TextStyle(color: Color(0xFF444444), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.5)),
          const SizedBox(height: 12),
          _settingRow(Icons.notifications_rounded, 'Missed turn alerts', _prefAlerts, () => _togglePreference('pref_alerts', _prefAlerts)),
          _settingRow(Icons.vibration_rounded, 'Haptic feedback', _prefHaptic, () => _togglePreference('pref_haptic', _prefHaptic)),
          _settingRow(Icons.dark_mode_rounded, 'Dark map', _prefDarkMap, () => _togglePreference('pref_darkmap', _prefDarkMap)),
          const SizedBox(height: 32),
          if (_showSosConfirm)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: const Color(0xFF1A0000), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.red.withOpacity(0.4))),
              child: Column(children: [
                const Text('Send SOS to your entire crew?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                const Text('Only use in real emergencies.', style: TextStyle(color: Color(0xFF888888), fontSize: 13)),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: GestureDetector(onTap: () => setState(() => _showSosConfirm = false), child: Container(height: 48, decoration: BoxDecoration(color: const Color(0xFF1A1A1A), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withOpacity(0.1))), child: const Center(child: Text('Cancel', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)))))),
                  const SizedBox(width: 12),
                  Expanded(child: GestureDetector(onTap: _triggerSOS, child: Container(height: 48, decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.red.withOpacity(0.4), blurRadius: 16)]), child: const Center(child: Text('SEND SOS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, letterSpacing: 1)))))),
                ]),
              ]),
            ),
          GestureDetector(
            onTap: _sosActive ? _cancelSOS : () => setState(() => _showSosConfirm = true),
            child: Container(
              width: double.infinity, height: 64,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: _sosActive ? Colors.red : const Color(0xFF1A0000), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.red.withOpacity(_sosActive ? 1.0 : 0.5), width: _sosActive ? 2 : 1), boxShadow: [if (_sosActive) BoxShadow(color: Colors.red.withOpacity(0.5), blurRadius: 24)]),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.sos_rounded, color: _sosActive ? Colors.white : Colors.red, size: 28),
                const SizedBox(width: 12),
                Text(_sosActive ? 'SOS ACTIVE — Tap to Cancel' : 'SOS Emergency Alert', style: TextStyle(color: _sosActive ? Colors.white : Colors.red, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ),
          ),
          GestureDetector(
            onTap: () {
              _db.child(widget.riderId).remove();
              if (_demoMode) { for (final id in _demoBotIds) { _db.child(id).remove(); } }
              
              // Increment rides on exit
              final dbBase = FirebaseDatabase.instanceFor(app: Firebase.app(), databaseURL: 'https://riderapp-3cecd-default-rtdb.asia-southeast1.firebasedatabase.app');
              final statRef = dbBase.ref('users/${widget.riderId}/stats');
              statRef.update({'rides': ServerValue.increment(1)});
              
              Navigator.pop(context);
            },
            child: Container(
              width: double.infinity, height: 56,
              decoration: BoxDecoration(color: const Color(0xFF1A0808), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.red.withOpacity(0.3))),
              child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.exit_to_app_rounded, color: Colors.redAccent, size: 20),
                SizedBox(width: 10),
                Text('End Ride', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700, fontSize: 16)),
              ]),
            ),
          ),
        ]),
      )),
    );
  }

  Color _avatarColor(String name) {
    final colors = [const Color(0xFFFF6B00), const Color(0xFF6C63FF), const Color(0xFF29B6F6), const Color(0xFF4CAF50), const Color(0xFFFF4081), const Color(0xFFFFB300), const Color(0xFF00BCD4), const Color(0xFFE91E63), const Color(0xFF8BC34A), const Color(0xFFFF5722)];
    final index = name.codeUnits.fold(0, (a, b) => a + b) % colors.length;
    return colors[index];
  }

  Widget _allTimeStatCard(String label, String value, IconData icon, Color color) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFF0F0F0F), borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withOpacity(0.15))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 32, height: 32, decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(10)), child: Icon(icon, color: color, size: 16)),
      const SizedBox(height: 10),
      Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: -0.5)),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(color: Color(0xFF444444), fontSize: 11)),
    ]),
  );

  Widget _statCard(String label, String value, IconData icon) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: const Color(0xFF0F0F0F), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withOpacity(0.05))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: const Color(0xFFFF6B00), size: 18),
      const SizedBox(height: 8),
      Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16, letterSpacing: -0.3)),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(color: Color(0xFF444444), fontSize: 11)),
    ]),
  );

  Widget _settingRow(IconData icon, String label, bool value, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(color: const Color(0xFF0F0F0F), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withOpacity(0.05))),
      child: Row(children: [
        Icon(icon, color: const Color(0xFF555555), size: 18),
        const SizedBox(width: 14),
        Expanded(child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600))),
        Container(
          width: 44, height: 26,
          decoration: BoxDecoration(color: value ? const Color(0xFFFF6B00) : const Color(0xFF222222), borderRadius: BorderRadius.circular(13)),
          child: Align(alignment: value ? Alignment.centerRight : Alignment.centerLeft, child: Padding(padding: const EdgeInsets.all(3), child: Container(width: 20, height: 20, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)))),
        ),
      ]),
    ),
  );

  Widget _buildMapTab() {
    final waitingFor = widget.riderCount - _riderPositions.length;
    return Stack(children: [
      RepaintBoundary(
        child: GoogleMap(
          onMapCreated: (c) { mapController = c; c.setMapStyle(_mapStyle); },
          initialCameraPosition: const CameraPosition(target: LatLng(12.9716, 77.5946), zoom: 14),
          markers: Set<Marker>.of(_markers.values),
          polylines: _polylines,
          myLocationEnabled: false,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          mapToolbarEnabled: false,
        ),
      ),
      SafeArea(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            _glassBtn(Icons.arrow_back_ios_new, () => Navigator.pop(context)),
            const SizedBox(width: 10),
            Expanded(child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: const Color(0xEE0D0D0D), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withOpacity(0.08))),
              child: Row(children: [
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFFF6B00), shape: BoxShape.circle)),
                const SizedBox(width: 10),
                Expanded(child: Text(widget.destination, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14), overflow: TextOverflow.ellipsis)),
                const SizedBox(width: 10),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _riderPositions.length >= widget.riderCount ? const Color(0xFF0D2A0D) : const Color(0xFF2A1A0D),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _riderPositions.length >= widget.riderCount ? const Color(0xFF4CAF50).withOpacity(0.4) : const Color(0xFFFF6B00).withOpacity(0.4)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 6, height: 6, decoration: BoxDecoration(color: _riderPositions.length >= widget.riderCount ? const Color(0xFF4CAF50) : const Color(0xFFFF6B00), shape: BoxShape.circle)),
                    const SizedBox(width: 6),
                    Text('${_riderPositions.length}/${widget.riderCount}', style: TextStyle(color: _riderPositions.length >= widget.riderCount ? const Color(0xFF4CAF50) : const Color(0xFFFF6B00), fontSize: 12, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ]),
            )),
            const SizedBox(width: 10),
            _glassBtn(_navMode ? Icons.navigation : Icons.navigation_outlined, _toggleNavMode, active: _navMode),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: _toggleDemoMode,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: _demoMode ? const Color(0xFF6C63FF) : const Color(0xEE0D0D0D), borderRadius: BorderRadius.circular(14), border: Border.all(color: _demoMode ? const Color(0xFF6C63FF) : Colors.white.withOpacity(0.08)), boxShadow: [if (_demoMode) BoxShadow(color: const Color(0xFF6C63FF).withOpacity(0.4), blurRadius: 16)]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.play_circle_outline, color: _demoMode ? Colors.white : const Color(0xFF888888), size: 14),
                  const SizedBox(width: 5),
                  Text(_demoMode ? 'LIVE' : 'DEMO', style: TextStyle(color: _demoMode ? Colors.white : const Color(0xFF888888), fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
                ]),
              ),
            ),
          ]),
          if (waitingFor > 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xEE1A0D00), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFF6B00).withOpacity(0.3), width: 0.5)),
              child: Row(children: [
                PulsingDot(),
                const SizedBox(width: 10),
                Text('Waiting for $waitingFor more rider${waitingFor > 1 ? 's' : ''} to join', style: const TextStyle(color: Color(0xFFFF9944), fontSize: 13, fontWeight: FontWeight.w600)),
              ]),
            ),
          ],
        ]),
      )),
      Positioned(bottom: 200, left: 16, child: _buildSpeedometer()),
      Positioned(bottom: 110, left: 16, right: 16,
        child: Column(children: [
          if (_myPosition != null && _routePoints.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(color: const Color(0xEE0D0D0D), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withOpacity(0.08))),
              child: Row(children: [
                Container(width: 36, height: 36, decoration: BoxDecoration(color: const Color(0xFFFF6B00).withOpacity(0.15), borderRadius: BorderRadius.circular(10)), child: const Icon(Icons.flag_rounded, color: Color(0xFFFF6B00), size: 18)),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.destination, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
                  Text('ETA ~${_getETA()}', style: const TextStyle(color: Color(0xFF777777), fontSize: 12)),
                ]),
                const Spacer(),
                Text('${_distanceBetween(_myPosition!, _destinationCoords(widget.destination)).toStringAsFixed(1)} km', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16)),
              ]),
            ),
          Row(children: [
            Expanded(child: GestureDetector(
              onTap: _getRoute,
              child: Container(
                height: 54,
                decoration: BoxDecoration(color: const Color(0xEE0D0D0D), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withOpacity(0.08))),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(width: 28, height: 28, decoration: BoxDecoration(color: const Color(0xFFFF6B00).withOpacity(0.15), borderRadius: BorderRadius.circular(8)), child: const Icon(Icons.route, color: Color(0xFFFF6B00), size: 16)),
                  const SizedBox(width: 10),
                  const Text('Route', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
                ]),
              ),
            )),
            const SizedBox(width: 10),
            Expanded(child: GestureDetector(
              onTap: _toggleNavMode,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                height: 54,
                decoration: BoxDecoration(
                  gradient: _navMode ? const LinearGradient(colors: [Color(0xFFFF6B00), Color(0xFFFF8C42)]) : null,
                  color: _navMode ? null : const Color(0xEE0D0D0D),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _navMode ? Colors.transparent : Colors.white.withOpacity(0.08)),
                  boxShadow: _navMode ? [BoxShadow(color: const Color(0xFFFF6B00).withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 4))] : [],
                ),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(width: 28, height: 28, decoration: BoxDecoration(color: _navMode ? Colors.white.withOpacity(0.2) : const Color(0xFFFF6B00).withOpacity(0.15), borderRadius: BorderRadius.circular(8)), child: Icon(Icons.navigation, color: _navMode ? Colors.white : const Color(0xFFFF6B00), size: 16)),
                  const SizedBox(width: 10),
                  Text(_navMode ? 'Nav ON' : 'Navigate', style: TextStyle(color: _navMode ? Colors.white : const Color(0xFFFF6B00), fontWeight: FontWeight.w700, fontSize: 14)),
                ]),
              ),
            )),
          ]),
        ]),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080808),
      body: Stack(children: [
        IndexedStack(index: _currentTab, children: [
          _buildMapTab(),
          _buildCrewTab(),
          _buildProfileTab(),
        ]),
        _buildNavBar(),
        if (_showSosAlert && _sosRiderName != null) _buildSOSAlert(),
        if (_showAlertBanner && _alertMessage != null)
          Positioned(top: MediaQuery.of(context).padding.top + 76, left: 16, right: 16, child: _buildAlertBanner()),
        if (_showLetsRide)
          AnimatedBuilder(
            animation: _letsRideController,
            builder: (context, _) => Container(
              color: Colors.black.withOpacity(0.85 * _letsRideFade.value),
              child: Center(
                child: Transform.scale(
                  scale: _letsRideScale.value,
                  child: Opacity(
                    opacity: _letsRideFade.value,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: const Color(0xFFFF6B00).withOpacity(0.2), borderRadius: BorderRadius.circular(8)), child: const Text('NAVIGATION STARTING', style: TextStyle(color: Color(0xFFFF6B00), fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 2))),
                      const SizedBox(height: 20),
                      const Text("LET'S\nRIDE.", textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 72, fontWeight: FontWeight.w900, height: 0.9, letterSpacing: -3)),
                      const SizedBox(height: 24),
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFFFF6B00), shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Text(widget.destination, style: const TextStyle(color: Color(0xFF888888), fontSize: 16, fontWeight: FontWeight.w600)),
                      ]),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}

