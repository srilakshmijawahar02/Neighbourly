import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../chat/chat_page.dart';

class EmergencyResponderPage extends StatefulWidget {
  const EmergencyResponderPage({super.key});

  @override
  State<EmergencyResponderPage> createState() => _EmergencyResponderPageState();
}

class _EmergencyResponderPageState extends State<EmergencyResponderPage> {
  Position? _userLocation;
  GoogleMapController? _mapController;
  List<Map<String, dynamic>> _activeAlerts = [];
  Set<Marker> _alertMarkers = {};
  Set<String> _myResponses = {};
  String? _currentResponderName;

  @override
  void initState() {
    super.initState();
    _loadCurrentResponderName();
    _getUserLocation();
    _listenToActiveAlerts();
    _loadMyResponses();
  }

  Future<void> _loadCurrentResponderName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();
        final name = userDoc.data()?['username'] as String? ?? 'Responder';
        if (mounted) {
          setState(() => _currentResponderName = name);
        }
      } catch (_) {
        setState(() => _currentResponderName = 'Responder');
      }
    }
  }

  Future<void> _getUserLocation() async {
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
  }

  void _listenToActiveAlerts() {
    FirebaseFirestore.instance
        .collection('emergency_alerts')
        .where('active', isEqualTo: true)
        .snapshots()
        .listen((snapshot) {
      final alerts = <Map<String, dynamic>>[];
      
      for (final doc in snapshot.docs) {
        final data = doc.data();
        alerts.add({
          'id': doc.id,
          ...data,
        });
      }

      if (mounted) {
        setState(() {
          _activeAlerts = alerts;
          _updateAlertMarkers();
        });
      }
    });
  }

  Future<void> _loadMyResponses() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final docs = await FirebaseFirestore.instance
          .collection('emergency_alerts')
          .where('responders', arrayContains: user.uid)
          .get();

      final responses = <String>{};
      for (final doc in docs.docs) {
        responses.add(doc.id);
      }

      if (mounted) {
        setState(() => _myResponses = responses);
      }
    } catch (_) {}
  }

  void _updateAlertMarkers() {
    _alertMarkers.clear();
    
    for (final alert in _activeAlerts) {
      final location = alert['location'] as GeoPoint?;
      if (location != null) {
        final hasResponded = _myResponses.contains(alert['id']);
        _alertMarkers.add(
          Marker(
            markerId: MarkerId(alert['id']),
            position: LatLng(location.latitude, location.longitude),
            infoWindow: InfoWindow(
              title: '${alert['username']} - Emergency',
              snippet: hasResponded ? 'You responded' : 'Tap to respond',
            ),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              hasResponded ? BitmapDescriptor.hueYellow : BitmapDescriptor.hueRed,
            ),
            onTap: () => _showAlertDetail(alert),
          ),
        );
      }
    }
  }

  void _showAlertDetail(Map<String, dynamic> alert) {
    final hasResponded = _myResponses.contains(alert['id']);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        maxChildSize: 0.95,
        initialChildSize: 0.7,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(24),
          child: !hasResponded
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert['username'] ?? 'User',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Emergency Alert',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                    ),
                    const SizedBox(height: 20),
                    if (alert['profilePhotoUrl'] != null)
                      Center(
                        child: CircleAvatar(
                          radius: 40,
                          backgroundImage: NetworkImage(alert['profilePhotoUrl']),
                        ),
                      ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async => await _respondToEmergency(alert),
                        icon: const Icon(Icons.phone),
                        label: const Text('Respond to Help'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                )
              : Column(
                  children: [
                    // Header with requester info
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundImage: alert['profilePhotoUrl'] != null
                              ? NetworkImage(alert['profilePhotoUrl'])
                              : null,
                          child: alert['profilePhotoUrl'] == null
                              ? const Icon(Icons.person)
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                alert['username'] ?? 'User',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const Text(
                                'Emergency Chat',
                                style: TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Message about going to Chat tab
                    Center(
                      child: Column(
                        children: [
                          Icon(Icons.chat_bubble, size: 48, color: Colors.blue.shade300),
                          const SizedBox(height: 12),
                          const Text(
                            'Chat will open in the Chat tab',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Your messages and conversation will be saved in the Chat tab for easy access',
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Navigate to Chat button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async => await _openChatWithRequester(alert),
                        icon: const Icon(Icons.message),
                        label: const Text('Go to Chat'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.blue,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Withdraw button
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await _withdrawResponse(alert);
                          if (mounted) Navigator.pop(context);
                        },
                        icon: const Icon(Icons.close),
                        label: const Text('Withdraw Response'),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Future<void> _openChatWithRequester(Map<String, dynamic> alert) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      // Generate chat ID (sorted UIDs)
      final requesterUid = alert['uid'] as String;
      final ids = [user.uid, requesterUid];
      ids.sort();
      final chatId = 'dm_${ids[0]}_${ids[1]}';

      // Close the modal first
      if (mounted) Navigator.pop(context);

      // Navigate to chat page
      if (mounted) {
        await Future.delayed(const Duration(milliseconds: 200)); // Small delay for smooth transition
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatPage(
              chatId: chatId,
              otherUserId: requesterUid,
              otherUserName: alert['username'] ?? 'User',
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

  Future<void> _respondToEmergency(Map<String, dynamic> alert) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('emergency_alerts')
          .doc(alert['id'])
          .update({
            'responders': FieldValue.arrayUnion([user.uid]),
          });

      // Update responder location
      final location = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .update({
            'location': GeoPoint(location.latitude, location.longitude),
          });

      // Get responder details for notification
      final responderDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final responderName = responderDoc.data()?['username'] ?? 'Responder';

      // Send notification to the person who raised the alert
      final requesterUid = alert['uid'] as String?;
      if (requesterUid != null) {
        final requesterDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(requesterUid)
            .get();
        final requesterFcmToken = requesterDoc.data()?['fcmToken'] as String?;

        if (requesterFcmToken != null) {
          await FirebaseFirestore.instance
              .collection('notifications')
              .add({
                'type': 'responder_accepted',
                'responderUid': user.uid,
                'responderName': responderName,
                'recipientUid': requesterUid,
                'fcmToken': requesterFcmToken,
                'alertId': alert['id'],
                'title': '✅ Help is on the way!',
                'body': '$responderName is responding to your emergency',
                'createdAt': FieldValue.serverTimestamp(),
                'status': 'pending',
              });
        }
      }

      if (mounted) {
        setState(() => _myResponses.add(alert['id']));
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You responded to the emergency!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  Future<void> _withdrawResponse(Map<String, dynamic> alert) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      await FirebaseFirestore.instance
          .collection('emergency_alerts')
          .doc(alert['id'])
          .update({
            'responders': FieldValue.arrayRemove([user.uid]),
          });

      if (mounted) {
        setState(() => _myResponses.remove(alert['id']));
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Response withdrawn'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  @override
  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_userLocation == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Nearby Emergencies'),
        backgroundColor: Colors.red.shade700,
      ),
      body: GoogleMap(
        initialCameraPosition: CameraPosition(
          target: LatLng(_userLocation!.latitude, _userLocation!.longitude),
          zoom: 15,
        ),
        markers: {
          // Add user location marker
          Marker(
            markerId: const MarkerId('my_location'),
            position: LatLng(_userLocation!.latitude, _userLocation!.longitude),
            infoWindow: const InfoWindow(title: 'Your Location'),
            icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
          ),
          ..._alertMarkers,
        },
        onMapCreated: (controller) => _mapController = controller,
      ),
    );
  }
}
