import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';

import 'request_tracking.dart';
import '../services/services.dart';

double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> {
  GoogleMapController? _controller;
  final Set<Marker> _markers = {};
  final Map<String, BitmapDescriptor> _emergencyMarkerCache = {};
  final Map<String, String?> _userPhotoCache = {};
  Position? _myPosition;

  static const CameraPosition _defaultPosition = CameraPosition(
    target: LatLng(1.3521, 103.8198),
    zoom: 14,
  );

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _goToCurrentLocation();
    if (_myPosition != null) _loadMarkers();
  }

  Future<void> _goToCurrentLocation() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    if (permission == LocationPermission.deniedForever) return;

    final Position position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
    _myPosition = position;

    _controller?.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: LatLng(position.latitude, position.longitude),
          zoom: 15,
        ),
      ),
    );
  }

  Future<void> _loadMarkers() async {
    final pos = _myPosition;
    if (pos == null) return;

    final myLat = pos.latitude;
    final myLon = pos.longitude;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final Set<Marker> markers = {};

    // User's own accepted requests (green - being serviced)
    final myAcceptedSnap = await FirebaseFirestore.instance
        .collection('requests')
        .where('uid', isEqualTo: uid)
        .where('status', isEqualTo: 'accepted')
        .get();
    for (final doc in myAcceptedSnap.docs) {
      final d = doc.data();
      final geo = d['location'] as GeoPoint?;
      if (geo == null) continue;
      final markerIcon = await _createMarkerIcon(
        d,
        color: const Color(0x22c55e), // Green for active requests
      );
      markers.add(
        Marker(
          markerId: MarkerId('req_active_${doc.id}'),
          position: LatLng(geo.latitude, geo.longitude),
          icon: markerIcon,
          infoWindow: InfoWindow(
            title: '✓ ${d['serviceType'] as String? ?? 'Request'} (In Progress)',
            snippet: 'Tap to track responder',
          ),
          onTap: () => _showAcceptedRequestSheet(d, doc.id, uid),
        ),
      );
    }

    // Nearby pending requests (blue)
    final reqSnap = await FirebaseFirestore.instance
        .collection('requests')
        .where('status', isEqualTo: 'pending')
        .get();
    for (final doc in reqSnap.docs) {
      final d = doc.data();
      if (d['uid'] == uid) continue; // skip own requests
      final geo = d['location'] as GeoPoint?;
      if (geo == null) continue;
      if (_haversineKm(myLat, myLon, geo.latitude, geo.longitude) > 5) continue;
      final markerIcon = await _createMarkerIcon(
        d,
        color: const Color(0xFF2563EB),
      );
      markers.add(
        Marker(
          markerId: MarkerId('req_${doc.id}'),
          position: LatLng(geo.latitude, geo.longitude),
          icon: markerIcon,
          infoWindow: InfoWindow(
            title: d['serviceType'] as String? ?? 'Request',
            snippet: d['username'] as String? ?? 'Neighbour',
          ),
          onTap: () => _showRequestSheet(d, doc.id, uid),
        ),
      );
    }

    // Nearby lost items (orange)
    final lostSnap = await FirebaseFirestore.instance
        .collection('lost_items')
        .where('status', isEqualTo: 'active')
        .get();
    for (final doc in lostSnap.docs) {
      final d = doc.data();
      final geo = d['location'] as GeoPoint?;
      if (geo == null) continue;
      if (_haversineKm(myLat, myLon, geo.latitude, geo.longitude) > 5) continue;
      final markerIcon = await _createMarkerIcon(
        d,
        color: const Color(0xFFd97706),
      );
      final docId = doc.id; // Capture docId in closure
      markers.add(
        Marker(
          markerId: MarkerId('lost_${docId}'),
          position: LatLng(geo.latitude, geo.longitude),
          icon: markerIcon,
          infoWindow: InfoWindow(
            title: d['category'] as String? ?? 'Lost Item',
            snippet: d['username'] as String? ?? 'Neighbour',
            onTap: () {
              try {
                _showLostItemSheet(d, docId);
              } catch (e) {
                debugPrint('Lost item sheet error: $e');
              }
            },
          ),
          onTap: () {
            try {
              _showLostItemSheet(d, docId);
            } catch (e) {
              debugPrint('Lost item marker tap error: $e');
            }
          },
        ),
      );
    }

    // Nearby emergency alerts (red)
    final emerSnap = await FirebaseFirestore.instance
        .collection('emergency_alerts')
        .where('active', isEqualTo: true)
        .get();
    for (final doc in emerSnap.docs) {
      final d = doc.data();
      final geo = d['location'] as GeoPoint?;
      if (geo == null) continue;
      if (_haversineKm(myLat, myLon, geo.latitude, geo.longitude) > 5) continue;
      final markerIcon = await _emergencyMarkerIcon(d);
      markers.add(
        Marker(
          markerId: MarkerId('emer_${doc.id}'),
          position: LatLng(geo.latitude, geo.longitude),
          icon: markerIcon,
          infoWindow: InfoWindow(
            title: '🚨 Emergency',
            snippet: d['username'] as String? ?? '',
          ),
          onTap: () => _showEmergencySheet(d, doc.id),
        ),
      );
    }

    if (mounted) setState(() => _markers.addAll(markers));
  }

  /// Create custom marker with user profile picture in bubble
  Future<BitmapDescriptor> _createMarkerIcon(
    Map<String, dynamic> data, {
    required Color color,
  }) async {
    final directUrl = (data['profilePhotoUrl'] as String?)?.trim();
    String? photoUrl = (directUrl != null && directUrl.isNotEmpty)
        ? directUrl
        : null;

    if (photoUrl == null) {
      final uid = data['uid'] as String?;
      if (uid != null && uid.isNotEmpty) {
        photoUrl = await _photoUrlForUser(uid);
      }
    }

    // If no photo, use default colored bubble
    if (photoUrl == null || photoUrl.isEmpty) {
      return await _createDefaultBubbleMarker(color);
    }

    final cacheKey = '${photoUrl}_${color.value}';
    final cached = _emergencyMarkerCache[cacheKey];
    if (cached != null) return cached;

    final bytes = await _downloadImageBytes(photoUrl);
    if (bytes == null) {
      return await _createDefaultBubbleMarker(color);
    }

    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 120,
        targetHeight: 120,
      );
      final frame = await codec.getNextFrame();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      const markerSize = 120.0;
      const center = Offset(markerSize / 2, markerSize / 2);
      const imageRadius = 38.0;

      // Draw outer bubble with color
      canvas.drawCircle(center, 50, Paint()..color = color);
      // Draw white border
      canvas.drawCircle(center, 45, Paint()..color = Colors.white);

      // Draw profile image in circle
      final imageRect = Rect.fromCircle(center: center, radius: imageRadius);
      canvas.save();
      canvas.clipPath(Path()..addOval(imageRect));
      canvas.drawImageRect(
        frame.image,
        Rect.fromLTWH(
          0,
          0,
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        ),
        imageRect,
        Paint(),
      );
      canvas.restore();

      final image = await recorder.endRecording().toImage(
        markerSize.toInt(),
        markerSize.toInt(),
      );
      final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (pngBytes == null) {
        return await _createDefaultBubbleMarker(color);
      }

      final icon = BitmapDescriptor.fromBytes(pngBytes.buffer.asUint8List());
      _emergencyMarkerCache[cacheKey] = icon;
      return icon;
    } catch (_) {
      return await _createDefaultBubbleMarker(color);
    }
  }

  /// Create default bubble marker without profile image
  Future<BitmapDescriptor> _createDefaultBubbleMarker(Color color) async {
    try {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      const markerSize = 120.0;
      const center = Offset(markerSize / 2, markerSize / 2);

      // Draw outer bubble
      canvas.drawCircle(center, 50, Paint()..color = color);
      // Draw white border
      canvas.drawCircle(center, 45, Paint()..color = Colors.white);
      
      // Draw person icon in center
      final paint = Paint()
        ..color = color
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;

      // Head
      canvas.drawCircle(Offset(center.dx, center.dy - 10), 12, paint);
      // Body
      canvas.drawLine(
        Offset(center.dx, center.dy + 2),
        Offset(center.dx, center.dy + 20),
        paint,
      );
      // Arms
      canvas.drawLine(
        Offset(center.dx - 15, center.dy + 8),
        Offset(center.dx + 15, center.dy + 8),
        paint,
      );

      final image = await recorder.endRecording().toImage(
        markerSize.toInt(),
        markerSize.toInt(),
      );
      final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (pngBytes == null) {
        return BitmapDescriptor.defaultMarkerWithHue(
          color == const Color(0xFF2563EB)
              ? BitmapDescriptor.hueBlue
              : BitmapDescriptor.hueOrange,
        );
      }

      return BitmapDescriptor.fromBytes(pngBytes.buffer.asUint8List());
    } catch (_) {
      return BitmapDescriptor.defaultMarkerWithHue(
        color == const Color(0xFF2563EB)
            ? BitmapDescriptor.hueBlue
            : BitmapDescriptor.hueOrange,
      );
    }
  }

  Future<BitmapDescriptor> _emergencyMarkerIcon(
    Map<String, dynamic> emergency,
  ) async {
    final directUrl = (emergency['profilePhotoUrl'] as String?)?.trim();
    String? photoUrl = (directUrl != null && directUrl.isNotEmpty)
        ? directUrl
        : null;

    if (photoUrl == null) {
      final uid = emergency['uid'] as String?;
      if (uid != null && uid.isNotEmpty) {
        photoUrl = await _photoUrlForUser(uid);
      }
    }

    if (photoUrl == null || photoUrl.isEmpty) {
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
    }

    final cached = _emergencyMarkerCache[photoUrl];
    if (cached != null) return cached;

    final bytes = await _downloadImageBytes(photoUrl);
    if (bytes == null) {
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
    }

    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 120,
        targetHeight: 120,
      );
      final frame = await codec.getNextFrame();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);

      const markerSize = 120.0;
      const center = Offset(markerSize / 2, markerSize / 2);
      const imageRadius = 38.0;

      canvas.drawCircle(center, 50, Paint()..color = const Color(0xFFdc2626));
      canvas.drawCircle(center, 45, Paint()..color = Colors.white);

      final imageRect = Rect.fromCircle(center: center, radius: imageRadius);
      canvas.save();
      canvas.clipPath(Path()..addOval(imageRect));
      canvas.drawImageRect(
        frame.image,
        Rect.fromLTWH(
          0,
          0,
          frame.image.width.toDouble(),
          frame.image.height.toDouble(),
        ),
        imageRect,
        Paint(),
      );
      canvas.restore();

      final image = await recorder.endRecording().toImage(
        markerSize.toInt(),
        markerSize.toInt(),
      );
      final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (pngBytes == null) {
        return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
      }

      final icon = BitmapDescriptor.fromBytes(pngBytes.buffer.asUint8List());
      _emergencyMarkerCache[photoUrl] = icon;
      return icon;
    } catch (_) {
      return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
    }
  }

  Future<String?> _photoUrlForUser(String uid) async {
    if (_userPhotoCache.containsKey(uid)) {
      return _userPhotoCache[uid];
    }
    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final url = (userDoc.data()?['profilePhotoUrl'] as String?)?.trim();
      final normalized = (url != null && url.isNotEmpty) ? url : null;
      _userPhotoCache[uid] = normalized;
      return normalized;
    } catch (_) {
      _userPhotoCache[uid] = null;
      return null;
    }
  }

  Future<Uint8List?> _downloadImageBytes(String url) async {
    try {
      final uri = Uri.tryParse(url);
      if (uri == null) return null;
      final data = await NetworkAssetBundle(uri).load(uri.toString());
      return data.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  // ── Bottom sheets ────────────────────────────────────────────────────────

  void _showRequestSheet(Map<String, dynamic> d, String docId, String myUid) {
    final service = d['serviceType'] as String? ?? 'Request';
    final description = d['description'] as String? ?? '';
    final username = d['username'] as String? ?? 'Neighbour';
    final ts = d['createdAt'] as Timestamp?;
    final timeStr = ts != null ? _relativeTime(ts.toDate()) : '';

    // For ride service, show pickup location in title
    final title = service == 'Ride Service'
        ? (d['pickup'] as String? ?? 'Ride Request')
        : (description.isNotEmpty ? description : service);
    
    // For ride service, show pickup → drop in subtitle
    final subtitle = service == 'Ride Service'
        ? 'To: ${d['drop'] as String? ?? 'Destination'}'
        : '👤 $username  ·  $timeStr';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MapBottomSheet(
        accentColor: const Color(0xFF2563EB),
        icon: service == 'Ride Service' ? Icons.local_taxi : Icons.handshake_outlined,
        tag: service,
        title: title,
        subtitle: subtitle,
        chips: [
          if (d['urgent'] == true) _Chip(label: 'Urgent', color: Colors.red),
          _Chip(label: service, color: const Color(0xFF2563EB)),
        ],
        primaryLabel: 'Offer Help',
        onPrimary: () async {
          Navigator.pop(context);
          
          // Get current user's name
          final myProfile = await FirebaseFirestore.instance
              .collection('users')
              .doc(myUid)
              .get();
          final myName = myProfile.data()?['username'] as String? ?? 'Helper';
          
          await FirebaseFirestore.instance
              .collection('requests')
              .doc(docId)
              .update({'status': 'accepted', 'acceptedBy': myUid});
          
          // Send notification to requester
          await AskHelpForm.sendRequestAcceptedNotification(
            requesterUid: d['uid'] as String,
            requesterName: d['username'] as String? ?? 'User',
            responderName: myName,
            serviceType: service,
            requestId: docId,
          );
          
          if (mounted) {
            // Navigate to request tracking page
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => RequestTrackingPage(
                  requestId: docId,
                  requestData: d,
                  isRequester: false,
                ),
              ),
            );
          }
        },
      ),
    );
  }

  void _showLostItemSheet(Map<String, dynamic> d, String docId) {
    final category = d['category'] as String? ?? 'Lost Item';
    final description = d['description'] as String? ?? '';
    final username = d['username'] as String? ?? 'Neighbour';
    final ts = d['createdAt'] as Timestamp?;
    final timeStr = ts != null ? _relativeTime(ts.toDate()) : '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MapBottomSheet(
        accentColor: const Color(0xFFd97706),
        icon: Icons.search_rounded,
        tag: category,
        title: description.isNotEmpty ? description : category,
        subtitle: '👤 $username  ·  $timeStr',
        chips: [
          _Chip(label: category, color: const Color(0xFFd97706)),
          if (d['reward'] != null && d['reward'].toString().isNotEmpty)
            _Chip(label: '🎁 ${d['reward']}', color: Colors.green),
        ],
        primaryLabel: 'I Found It',
        onPrimary: () async {
          Navigator.pop(context);
          await FirebaseFirestore.instance
              .collection('lost_items')
              .doc(docId)
              .update({'status': 'found'});
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(const SnackBar(content: Text('Marked as found!')));
          }
        },
      ),
    );
  }

  void _showAcceptedRequestSheet(Map<String, dynamic> d, String docId, String myUid) {
    final service = d['serviceType'] as String? ?? 'Request';
    final description = d['description'] as String? ?? '';
    final responderUid = d['acceptedBy'] as String? ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MapBottomSheet(
        accentColor: const Color(0x22c55e),
        icon: Icons.local_shipping,
        tag: '✓ In Progress',
        title: description.isNotEmpty ? description : service,
        subtitle: 'Your $service is being serviced',
        chips: [
          _Chip(label: '✓ Accepted', color: const Color(0x22c55e)),
          _Chip(label: service, color: const Color(0x22c55e)),
        ],
        primaryLabel: 'Track Responder',
        onPrimary: () async {
          Navigator.pop(context);
          // Navigate to tracking page as requester
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => RequestTrackingPage(
                requestId: docId,
                requestData: d,
                isRequester: true,
              ),
            ),
          );
        },
      ),
    );
  }

  void _showEmergencySheet(Map<String, dynamic> d, String docId) {
    final username = d['username'] as String? ?? 'Someone';
    final ts = d['createdAt'] as Timestamp?;
    final timeStr = ts != null ? _relativeTime(ts.toDate()) : '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MapBottomSheet(
        accentColor: const Color(0xFFdc2626),
        icon: Icons.warning_amber_rounded,
        tag: 'EMERGENCY',
        title: '$username needs help!',
        subtitle: 'Alert raised $timeStr',
        chips: [_Chip(label: '🚨 Active Emergency', color: Colors.red)],
        primaryLabel: 'I\'m Responding',
        onPrimary: () => Navigator.pop(context),
      ),
    );
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Push map controls above the floating navbar (bar ~56px + bottom margin 22px + safe area)
    final navBarHeight = 56.0 + 22.0 + MediaQuery.of(context).padding.bottom;
    return Scaffold(
      body: GoogleMap(
        initialCameraPosition: _defaultPosition,
        onMapCreated: (controller) {
          _controller = controller;
          _goToCurrentLocation();
        },
        markers: _markers,
        myLocationEnabled: true,
        myLocationButtonEnabled: true,
        zoomControlsEnabled: true,
        mapType: MapType.normal,
        compassEnabled: true,
        padding: EdgeInsets.only(bottom: navBarHeight),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.startFloat,
      floatingActionButton: Padding(
        padding: EdgeInsets.only(bottom: navBarHeight),
        child: FloatingActionButton.small(
          heroTag: 'refresh_markers',
          onPressed: () async {
            setState(() => _markers.clear());
            await _goToCurrentLocation();
            if (_myPosition != null) _loadMarkers();
          },
          child: const Icon(Icons.refresh),
        ),
      ),
    );
  }
}

// ── Reusable bottom sheet ─────────────────────────────────────────────────────
class _Chip {
  final String label;
  final Color color;
  const _Chip({required this.label, required this.color});
}

class _MapBottomSheet extends StatelessWidget {
  final Color accentColor;
  final IconData icon;
  final String tag;
  final String title;
  final String subtitle;
  final List<_Chip> chips;
  final String primaryLabel;
  final VoidCallback onPrimary;

  const _MapBottomSheet({
    required this.accentColor,
    required this.icon,
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.chips,
    required this.primaryLabel,
    required this.onPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            // Icon + tag row
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: accentColor, size: 24),
                ),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: accentColor.withOpacity(0.3)),
                  ),
                  child: Text(
                    tag.toUpperCase(),
                    style: TextStyle(
                      color: accentColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Title
            Text(
              title,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1C1C1E),
              ),
            ),
            const SizedBox(height: 6),
            // Subtitle
            Text(
              subtitle,
              style: const TextStyle(fontSize: 13, color: Color(0xFF6B7280)),
            ),
            if (chips.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: chips
                    .map(
                      (c) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: c.color.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: c.color.withOpacity(0.3)),
                        ),
                        child: Text(
                          c.label,
                          style: TextStyle(
                            color: c.color,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 20),
            // Action button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: onPrimary,
                style: ElevatedButton.styleFrom(
                  backgroundColor: accentColor,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  primaryLabel,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
