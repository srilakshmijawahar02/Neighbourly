import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../chat/chat_page.dart';

class EmergencyPage extends StatefulWidget {
  const EmergencyPage({super.key});

  @override
  State<EmergencyPage> createState() => _EmergencyPageState();
}

class _EmergencyPageState extends State<EmergencyPage> {
  Timer? _beepTimer;
  Timer? _showStopTimer;
  bool _isActive = false;
  bool _showStop = false;
  String? _alertDocId;
  Position? _userLocation;
  GoogleMapController? _mapController;
  Set<Marker> _responderMarkers = {};
  List<Map<String, dynamic>> _responders = [];
  String? _currentUserName;
  static const double _nearbyRadiusKm = 2.0;

  @override
  void initState() {
    super.initState();
    _loadCurrentUserName();
    _startBuzzer();
  }

  Future<void> _loadCurrentUserName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        final name = userDoc.data()?['username'] as String? ?? 'User';
        if (mounted) {
          setState(() => _currentUserName = name);
        }
      } catch (_) {
        setState(() => _currentUserName = 'User');
      }
    }
  }

  Future<void> _startBuzzer() async {
    if (_isActive) return;
    
    // Get user location first
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.denied &&
          perm != LocationPermission.deniedForever) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        );
        setState(() => _userLocation = pos);
      }
    } catch (_) {}

    setState(() {
      _isActive = true;
      _showStop = false;
    });

    // Save emergency alert to Firestore
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null && _userLocation != null) {
        final geoPoint = GeoPoint(_userLocation!.latitude, _userLocation!.longitude);
        final profile = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        final username = profile.data()?['username'] as String? ?? 'User';
        final profilePhotoUrl = profile.data()?['profilePhotoUrl'] as String?;
        final ref = await FirebaseFirestore.instance.collection('emergency_alerts').add({
          'uid': user.uid,
          'username': username,
          'profilePhotoUrl': profilePhotoUrl,
          'location': geoPoint,
          'createdAt': FieldValue.serverTimestamp(),
          'active': true,
          'responders': [],
          'selectedResponder': null,
        });
        if (mounted) setState(() => _alertDocId = ref.id);
        
        // Send FCM notifications to nearby users
        _notifyNearbyUsers(geoPoint, username);
        
        // Listen for responders
        _listenForResponders();
      }
    } catch (_) {}

    // Play a short system alert repeatedly
    _beepTimer = Timer.periodic(const Duration(milliseconds: 700), (_) {
      SystemSound.play(SystemSoundType.alert);
    });

    // After 15 seconds, reveal the stop button
    _showStopTimer = Timer(const Duration(seconds: 15), () {
      if (mounted) setState(() => _showStop = true);
    });
  }

  Future<void> _notifyNearbyUsers(GeoPoint alertLocation, String requesterName) async {
    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) return;
      
      // Get ALL users with FCM tokens
      final usersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .get();
      
      // Collect all users (not just nearby)
      final allUsers = <Map<String, dynamic>>[];
      
      for (final userDoc in usersSnapshot.docs) {
        if (userDoc.id == currentUser.uid) continue; // Skip self
        
        final userData = userDoc.data();
        final fcmToken = userData['fcmToken'] as String?;
        
        // Only include users with FCM tokens
        if (fcmToken != null && fcmToken.isNotEmpty) {
          allUsers.add({
            'uid': userDoc.id,
            'fcmToken': fcmToken,
            'username': userData['username'],
          });
        }
      }
      
      // Send notifications to ALL users via Cloud Function
      if (allUsers.isNotEmpty) {
        await FirebaseFirestore.instance.collection('notifications').add({
          'type': 'emergency_alert',
          'alertId': _alertDocId,
          'requesterUid': currentUser.uid,
          'requesterName': requesterName,
          'location': alertLocation,
          'recipients': allUsers.map((u) => u['uid']).toList(),
          'createdAt': FieldValue.serverTimestamp(),
          'status': 'pending',
        });
        print('Emergency notification sent to ${allUsers.length} users');
      }
    } catch (e) {
      print('Error notifying users: $e');
    }
  }

  double _calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0;
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  double _toRad(double degree) => degree * math.pi / 180.0;

  void _listenForResponders() {
    if (_alertDocId == null) return;
    
    FirebaseFirestore.instance
        .collection('emergency_alerts')
        .doc(_alertDocId)
        .snapshots()
        .listen((doc) {
      if (!mounted) return;
      final data = doc.data() as Map<String, dynamic>?;
      final responders = data?['responders'] as List? ?? [];
      
      _fetchResponderDetails(responders);
    });
  }

  Future<void> _fetchResponderDetails(List responderIds) async {
    if (_userLocation == null) return;
    
    final details = <Map<String, dynamic>>[];
    
    for (final responderId in responderIds) {
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(responderId)
            .get();
        
        final userData = userDoc.data() as Map<String, dynamic>?;
        if (userData != null) {
          // Filter to only nearby users (2km radius)
          final responderLocation = userData['location'] as GeoPoint?;
          if (responderLocation != null) {
            final distance = _calculateDistance(
              _userLocation!.latitude,
              _userLocation!.longitude,
              responderLocation.latitude,
              responderLocation.longitude,
            );
            
            if (distance <= _nearbyRadiusKm) {
              details.add({
                'uid': responderId,
                'username': userData['username'] ?? 'User',
                'profilePhotoUrl': userData['profilePhotoUrl'],
                'location': responderLocation,
                'distance': distance,
              });
            }
          }
        }
      } catch (_) {}
    }
    
    // Sort by distance
    details.sort((a, b) => (a['distance'] as double).compareTo(b['distance'] as double));
    
    if (mounted) {
      setState(() {
        _responders = details;
        _updateResponderMarkers();
      });
    }
  }

  void _updateResponderMarkers() {
    _responderMarkers.clear();
    // Responders are shown in the list below, not on the map
    // (we don't track responder locations in real-time)
  }

  void _selectResponder(Map<String, dynamic> responder) {
    if (_alertDocId == null) return;
    
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    // Update Firestore with selected responder
    FirebaseFirestore.instance
        .collection('emergency_alerts')
        .doc(_alertDocId)
        .update({'selectedResponder': responder['uid']})
        .catchError((_) {});
    
    // Create/open chat with responder
    _openChatWithResponder(responder, user.uid);
  }

  Future<void> _openChatWithResponder(Map<String, dynamic> responder, String currentUserId) async {
    try {
      // Generate chat ID
      final ids = [currentUserId, responder['uid']];
      ids.sort();
      final chatId = 'dm_${ids[0]}_${ids[1]}';
      
      // Navigate to chat page using MaterialPageRoute
      if (mounted) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatPage(
              chatId: chatId,
              otherUserId: responder['uid'],
              otherUserName: responder['username'] ?? 'Responder',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening chat: $e')),
        );
      }
    }
  }

  void _stopBuzzer() {
    _beepTimer?.cancel();
    _showStopTimer?.cancel();
    _beepTimer = null;
    _showStopTimer = null;
    
    // Update Firestore to mark the alert as inactive
    if (_alertDocId != null) {
      FirebaseFirestore.instance
          .collection('emergency_alerts')
          .doc(_alertDocId)
          .update({'active': false})
          .catchError((_) {});
    }
    
    if (mounted) {
      setState(() {
        _isActive = false;
        _showStop = false;
        _alertDocId = null;
      });
      // Pop the emergency screen and return to dashboard
      Navigator.pop(context);
    }
  }

  @override
  void dispose() {
    _beepTimer?.cancel();
    _showStopTimer?.cancel();
    
    // Update Firestore to mark alert as inactive when disposing
    if (_alertDocId != null) {
      FirebaseFirestore.instance
          .collection('emergency_alerts')
          .doc(_alertDocId)
          .update({'active': false})
          .catchError((_) {});
    }
    
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isActive && _userLocation != null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Emergency - Nearby Users'),
          backgroundColor: Colors.red.shade700,
        ),
        body: Column(
          children: [
            // Map showing user location
            Expanded(
              flex: 3,
              child: GoogleMap(
                initialCameraPosition: CameraPosition(
                  target: LatLng(_userLocation!.latitude, _userLocation!.longitude),
                  zoom: 15,
                ),
                markers: {
                  // Add user location marker
                  Marker(
                    markerId: const MarkerId('user_location'),
                    position: LatLng(_userLocation!.latitude, _userLocation!.longitude),
                    infoWindow: const InfoWindow(title: 'Your Location'),
                    icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
                  ),
                  ..._responderMarkers,
                },
                onMapCreated: (controller) => _mapController = controller,
              ),
            ),
            // Nearby responders list
            Expanded(
              flex: 2,
              child: _responders.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.people_outline, size: 48, color: Colors.grey),
                          const SizedBox(height: 16),
                          const Text('No nearby responders within 2km'),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: _stopBuzzer,
                            icon: const Icon(Icons.close),
                            label: const Text('Cancel Alert'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red.shade700,
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_responders.length} nearby responder${_responders.length != 1 ? 's' : ''} (within 2km)',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Tap a responder to message them',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: ListView.builder(
                            itemCount: _responders.length,
                            itemBuilder: (context, idx) {
                              final responder = _responders[idx];
                              return GestureDetector(
                                onTap: () => _selectResponder(responder),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    border: Border.all(color: Colors.blue.shade200),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      CircleAvatar(
                                        radius: 24,
                                        backgroundImage: responder['profilePhotoUrl'] != null
                                            ? NetworkImage(responder['profilePhotoUrl'])
                                            : null,
                                        child: responder['profilePhotoUrl'] == null
                                            ? const Icon(Icons.person)
                                            : null,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              responder['username'],
                                              style: const TextStyle(fontWeight: FontWeight.bold),
                                            ),
                                            Text(
                                              '${(responder['distance'] as double).toStringAsFixed(2)}km away',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Colors.grey.shade600,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const Icon(Icons.message, color: Colors.blue),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: _stopBuzzer,
                              icon: const Icon(Icons.close),
                              label: const Text('End Alert'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      );
    }

    // Original buzzer screen
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency'),
        backgroundColor: Colors.red.shade700,
      ),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          children: [
            const SizedBox(height: 8),
            const Text(
              'Emergency Buzzer',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),

            // Center the buzzer in the available space
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () => _startBuzzer(),
                      child: Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          color: _isActive ? Colors.redAccent : Colors.red,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withAlpha((0.4 * 255).round()),
                              blurRadius: 20,
                              spreadRadius: 4,
                            ),
                          ],
                        ),
                        child: Center(
                          child: Text(
                            _isActive ? 'BUZZING' : 'BUZZER',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (_isActive) const Text('Buzzer active...'),
                    if (!_isActive)
                      const Text('Tap the buzzer to start an emergency alert.'),
                    const SizedBox(height: 12),
                    if (_isActive && _showStop)
                      ElevatedButton.icon(
                        onPressed: _stopBuzzer,
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop Buzzer'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.black87,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
