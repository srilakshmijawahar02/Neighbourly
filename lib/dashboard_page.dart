import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:geolocator/geolocator.dart';

import 'chat/chat_list_page.dart';
import 'community/community.dart';
import 'services/services.dart';
import 'lostitems/lostitems.dart';
import 'profile/profile.dart';
import 'maketplace/marketplace.dart';
import 'map/map.dart';
import 'emergency/emergency_responder.dart';
import 'emergency/emergency.dart';
import 'package:hydro_glass_nav_bar/hydro_glass_nav_bar.dart';

// ─── Global constants ─────────────────────────────────────────────────────────
const _kAccent = Color.fromARGB(255, 195, 195, 14);
const _kPageBg = Color.fromARGB(255, 255, 255, 255);

// ─── Root page ────────────────────────────────────────────────────────────────
class NeighbourlyPage extends StatefulWidget {
  final int initialTab;
  
  const NeighbourlyPage({super.key, this.initialTab = 1});
  
  @override
  State<NeighbourlyPage> createState() => _NeighbourlyPageState();
}

class _NeighbourlyPageState extends State<NeighbourlyPage>
    with TickerProviderStateMixin {
  late final TabController _tab;
  Position? _myPosition;
  final Set<String> _dismissedAlerts = {};

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this, initialIndex: widget.initialTab);
    _tab.addListener(() {
      if (mounted) setState(() {});
    });
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
      ),
    );
    _loadPosition();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _loadPosition() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever)
        return;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      if (mounted) setState(() => _myPosition = pos);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      body: SafeArea(
        top: false,
        bottom: false,
        child: Stack(
          children: [
            SizedBox.expand(
              child: IndexedStack(
                index: _tab.index,
                children: const [
                  MapPage(),
                  _ServicesHub(),
                  ChatListPage(),
                  ProfilePage(),
                ],
              ),
            ),
            Theme(
              data: Theme.of(context).copyWith(
                colorScheme: Theme.of(context).colorScheme.copyWith(
                  surface: const Color.fromARGB(
                    255,
                    253,
                    0,
                    0,
                  ).withOpacity(1.0),
                  onSurface: const Color.fromARGB(
                    255,
                    0,
                    0,
                    0,
                  ).withOpacity(1.0),
                ),
              ),
              child: HydroGlassNavBar(
                controller: _tab,
                useLiquidGlass: false,
                indicatorColor: const Color.fromARGB(255, 245, 245, 245),
                items: const [
                  HydroGlassNavItem(
                    label: 'Map',
                    icon: Icons.map_outlined,
                    selectedIcon: Icons.map_rounded,
                  ),
                  HydroGlassNavItem(
                    label: 'Services',
                    icon: Icons.grid_view_outlined,
                    selectedIcon: Icons.grid_view_rounded,
                  ),
                  HydroGlassNavItem(
                    label: 'Chat',
                    icon: Icons.chat_bubble_outline_rounded,
                    selectedIcon: Icons.chat_bubble_rounded,
                  ),
                  HydroGlassNavItem(
                    label: 'Profile',
                    icon: Icons.person_outline_rounded,
                    selectedIcon: Icons.person_rounded,
                  ),
                ],
              ),
            ),
            // ── Nearby emergency banner ──────────────────────────────
            Positioned(
              bottom: 80.0 + MediaQuery.of(context).padding.bottom + 8,
              left: 12,
              right: 12,
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('emergency_alerts')
                    .where('active', isEqualTo: true)
                    .snapshots(),
                builder: (context, snap) {
                  if (!snap.hasData || _myPosition == null) {
                    return const SizedBox.shrink();
                  }
                  final myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
                  final nearby = snap.data!.docs.where((doc) {
                    final d = doc.data() as Map<String, dynamic>;
                    if (d['uid'] == myUid) return false;
                    if (_dismissedAlerts.contains(doc.id)) return false;
                    final loc = d['location'] as GeoPoint?;
                    if (loc == null) return false;
                    return Geolocator.distanceBetween(
                          _myPosition!.latitude,
                          _myPosition!.longitude,
                          loc.latitude,
                          loc.longitude,
                        ) <=
                        2000;
                  }).toList();
                  if (nearby.isEmpty) return const SizedBox.shrink();
                  final d = nearby.first.data() as Map<String, dynamic>;
                  final loc = d['location'] as GeoPoint;
                  final dist = Geolocator.distanceBetween(
                    _myPosition!.latitude,
                    _myPosition!.longitude,
                    loc.latitude,
                    loc.longitude,
                  );
                  final distStr = dist < 1000
                      ? '${dist.round()} m away'
                      : '${(dist / 1000).toStringAsFixed(1)} km away';
                  return _EmergencyBanner(
                    username: d['username'] as String? ?? 'Someone',
                    distStr: distStr,
                    alertId: nearby.first.id,
                    onDismiss: () =>
                        setState(() => _dismissedAlerts.add(nearby.first.id)),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServicesHub extends StatelessWidget {
  const _ServicesHub();

  @override
  Widget build(BuildContext context) {
    final name =
        FirebaseAuth.instance.currentUser?.displayName?.split(' ').first ??
        'Neighbour';
    final navBarPad = 80.0 + MediaQuery.of(context).padding.bottom;

    return SizedBox.expand(
      child: ColoredBox(
        color: _kPageBg,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 20, 20, navBarPad + 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - navBarPad - 16,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _GreetingBanner(name: name),
                  const SizedBox(height: 28),
                  const Text(
                    'QUICK ACCESS',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF7A5A30),
                      letterSpacing: 1.4,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _ServiceTile(
                          title: 'Services',
                          subtitle: 'Request & offer help',
                          imagePath: 'assets/images/services.png',
                          gradient: const LinearGradient(
                            colors: [
                              Color.fromARGB(255, 92, 175, 226),
                              Color.fromARGB(255, 179, 225, 253),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          glowColor: const Color.fromARGB(255, 25, 108, 252),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const ServicesPage(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ServiceTile(
                          title: 'Lost Items',
                          subtitle: 'Report & find items',
                          imagePath: 'assets/images/lost_items.png',
                          gradient: const LinearGradient(
                            colors: [
                              Color.fromARGB(255, 239, 230, 216),
                              Color.fromARGB(255, 227, 211, 192),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          glowColor: const Color.fromARGB(255, 255, 213, 0),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const LostItemsPage(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _ServiceTile(
                          title: 'Marketplace',
                          subtitle: 'Buy & sell locally',
                          imagePath: 'assets/images/marketplace.png',
                          gradient: const LinearGradient(
                            colors: [
                              Color.fromARGB(255, 213, 233, 214),
                              Color.fromARGB(255, 165, 238, 186),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          glowColor: const Color.fromARGB(255, 3, 190, 84),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const MarketplacePage(),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ServiceTile(
                          title: 'Community',
                          subtitle: 'Connect with neighbours',
                          imagePath: 'assets/images/community.png',
                          gradient: const LinearGradient(
                            colors: [
                              Color.fromARGB(255, 204, 175, 249),
                              Color.fromARGB(255, 168, 148, 229),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          glowColor: const Color.fromARGB(255, 78, 26, 234),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const CommunityPage(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 56),
                  const _SosSlider(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Greeting Banner ──────────────────────────────────────────────────────────
class _GreetingBanner extends StatelessWidget {
  final String name;
  const _GreetingBanner({required this.name});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color.fromARGB(255, 255, 201, 131),
            Color.fromARGB(255, 218, 237, 154),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kAccent.withOpacity(0.35)),
        boxShadow: [
          BoxShadow(
            color: _kAccent.withOpacity(0.12),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hey, $name 👋',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1C0F00),
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'What do you need today?',
                  style: TextStyle(fontSize: 16, color: Color(0xFF7A5A30)),
                ),
              ],
            ),
          ),
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _kAccent.withOpacity(0.18),
              border: Border.all(color: _kAccent.withOpacity(0.4), width: 1.5),
            ),
            child: const Icon(
              Icons.wb_sunny_outlined,
              color: _kAccent,
              size: 26,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── SOS Slider ───────────────────────────────────────────────────────────────
class _SosSlider extends StatefulWidget {
  const _SosSlider();
  @override
  State<_SosSlider> createState() => _SosSliderState();
}

class _SosSliderState extends State<_SosSlider>
    with SingleTickerProviderStateMixin {
  double _dragX = 0;
  bool _triggered = false;
  late AnimationController _resetCtrl;
  late Animation<double> _resetAnim;

  static const double _trackH = 82;
  static const double _thumbSz = 68;
  static const double _pad = 7;

  @override
  void initState() {
    super.initState();
    _resetCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
  }

  @override
  void dispose() {
    _resetCtrl.dispose();
    super.dispose();
  }

  void _onUpdate(DragUpdateDetails d, double maxDrag) {
    if (_triggered) return;
    setState(() => _dragX = (_dragX + d.delta.dx).clamp(0, maxDrag));
    if (_dragX >= maxDrag) _trigger();
  }

  void _onEnd(DragEndDetails d, double maxDrag) {
    if (_triggered) return;
    _resetAnim = Tween<double>(begin: _dragX, end: 0).animate(
      CurvedAnimation(parent: _resetCtrl, curve: Curves.easeOut),
    )..addListener(() => setState(() => _dragX = _resetAnim.value));
    _resetCtrl.forward(from: 0);
  }

  void _trigger() {
    setState(() => _triggered = true);
    HapticFeedback.heavyImpact();
    FlutterRingtonePlayer().playAlarm(looping: true, asAlarm: true);
    Future.delayed(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const EmergencyPage()))
          .then((_) {
            FlutterRingtonePlayer().stop();
            if (mounted)
              setState(() {
                _triggered = false;
                _dragX = 0;
              });
          });
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, constraints) {
        final maxDrag = constraints.maxWidth - _thumbSz - _pad * 2;
        final progress = maxDrag > 0 ? (_dragX / maxDrag).clamp(0.0, 1.0) : 0.0;

        return Container(
          height: _trackH,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_trackH / 2),
            gradient: LinearGradient(
              colors: [
                const Color(0xFF5c0a0a),
                Color.lerp(
                  const Color.fromARGB(255, 255, 0, 0),
                  const Color.fromARGB(255, 251, 33, 33),
                  progress,
                )!,
              ],
            ),
            border: Border.all(
              color: Color.lerp(
                const Color.fromARGB(255, 255, 255, 255).withOpacity(0.25),
                const Color.fromARGB(255, 245, 245, 245).withOpacity(0.7),
                progress,
              )!,
            ),
            boxShadow: [
              BoxShadow(
                color: Color.lerp(
                  const Color(0xFFf87171).withOpacity(0.15),
                  const Color(0xFFf87171).withOpacity(0.45),
                  progress,
                )!,
                blurRadius: 20,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: _trackH * 0.42,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(50),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withOpacity(0.10),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Center(
                child: Opacity(
                  opacity: (1 - progress * 2).clamp(0.0, 1.0),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.chevron_right,
                        color: Colors.white.withOpacity(0.5),
                        size: 18,
                      ),
                      Icon(
                        Icons.chevron_right,
                        color: Colors.white.withOpacity(0.7),
                        size: 18,
                      ),
                      Icon(
                        Icons.chevron_right,
                        color: Colors.white.withOpacity(0.9),
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _triggered ? 'SOS SENT' : 'Slide to SOS',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 24,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                left: _pad + _dragX,
                child: GestureDetector(
                  onHorizontalDragUpdate: (d) => _onUpdate(d, maxDrag),
                  onHorizontalDragEnd: (d) => _onEnd(d, maxDrag),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: _thumbSz,
                    height: _thumbSz,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const RadialGradient(
                        colors: [
                          Color.fromARGB(255, 255, 255, 255),
                          Color.fromARGB(255, 255, 255, 255),
                        ],
                        center: Alignment(-0.3, -0.3),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color.fromARGB(
                            255,
                            255,
                            255,
                            255,
                          ).withOpacity(0.6),
                          blurRadius: 14,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: _triggered
                        ? const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 24,
                          )
                        : Padding(
                            padding: const EdgeInsets.all(5),
                            child: Image.asset('assets/images/red_bell.png'),
                          ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ─── Service Tile ─────────────────────────────────────────────────────────────
class _ServiceTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final String imagePath;
  final Gradient gradient;
  final Color glowColor;
  final VoidCallback onTap;

  const _ServiceTile({
    required this.title,
    required this.subtitle,
    required this.imagePath,
    required this.gradient,
    required this.glowColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 1,
        child: Container(
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: glowColor.withOpacity(0.22)),
            boxShadow: [
              BoxShadow(
                color: glowColor.withOpacity(0.18),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Stack(
            children: [
              Positioned(
                top: 0,
                right: 0,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [glowColor.withOpacity(0.12), Colors.transparent],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 14,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Center(
                        child: Image.asset(imagePath, fit: BoxFit.contain),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF1C0F00),
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        letterSpacing: 0.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Color(0xFF7A5A30),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── SOS Alert Screen ─────────────────────────────────────────────────────────
class _SosAlertScreen extends StatefulWidget {
  const _SosAlertScreen();
  @override
  State<_SosAlertScreen> createState() => _SosAlertScreenState();
}

class _SosAlertScreenState extends State<_SosAlertScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;
  String? _alertDocId;

  @override
  void initState() {
    super.initState();
    // Keep screen on and lock to portrait during SOS
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(
      begin: 0.85,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
    _saveEmergency();
  }

  Future<void> _saveEmergency() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      GeoPoint? geoPoint;
      try {
        final perm = await Geolocator.checkPermission();
        if (perm != LocationPermission.denied &&
            perm != LocationPermission.deniedForever) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
            ),
          );
          geoPoint = GeoPoint(pos.latitude, pos.longitude);
        }
      } catch (_) {}
      final profile = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final username = profile.data()?['username'] as String? ?? 'User';
      final profilePhotoUrl = profile.data()?['profilePhotoUrl'] as String?;
      final ref = await FirebaseFirestore.instance
          .collection('emergency_alerts')
          .add({
            'uid': user.uid,
            'username': username,
            'profilePhotoUrl': profilePhotoUrl,
            'location': geoPoint,
            'createdAt': FieldValue.serverTimestamp(),
            'active': true,
          });
      if (mounted) setState(() => _alertDocId = ref.id);
    } catch (_) {}
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _stop() {
    if (_alertDocId != null) {
      FirebaseFirestore.instance
          .collection('emergency_alerts')
          .doc(_alertDocId)
          .update({'active': false})
          .catchError((_) {});
    }
    FlutterRingtonePlayer().stop();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFb91c1c),
      body: AnimatedBuilder(
        animation: _pulseAnim,
        builder: (_, __) => SizedBox.expand(
          child: Container(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                radius: _pulseAnim.value * 1.2,
                colors: const [Color(0xFFef4444), Color(0xFF7f1d1d)],
              ),
            ),
            child: SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Pulsing SOS icon
                  ScaleTransition(
                    scale: _pulseAnim,
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.15),
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red.withOpacity(0.6),
                            blurRadius: 60,
                            spreadRadius: 20,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.warning_amber_rounded,
                        color: Colors.white,
                        size: 80,
                      ),
                    ),
                  ),
                  // SOS text
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'S O S',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 64,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 16,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'EMERGENCY ALERT ACTIVE',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.8),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 3,
                        ),
                      ),
                    ],
                  ),
                  // Stop button
                  GestureDetector(
                    onTap: _stop,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 48,
                        vertical: 20,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(60),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.3),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Text(
                        'STOP ALARM',
                        style: TextStyle(
                          color: Color(0xFFb91c1c),
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Emergency Banner ─────────────────────────────────────────────────────────
class _EmergencyBanner extends StatelessWidget {
  final String username;
  final String distStr;
  final String alertId;
  final VoidCallback onDismiss;

  const _EmergencyBanner({
    required this.username,
    required this.distStr,
    required this.alertId,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: GestureDetector(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const EmergencyResponderPage(),
            ),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFb91c1c),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.red.withOpacity(0.45),
                blurRadius: 20,
                offset: const Offset(0, 4),
              ),
            ],
            border: Border.all(color: Colors.white.withOpacity(0.2), width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.15),
                ),
                child: const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.white,
                  size: 26,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '🚨 $username needs help!',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Emergency nearby · $distStr',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: onDismiss,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withOpacity(0.2),
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 18),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
