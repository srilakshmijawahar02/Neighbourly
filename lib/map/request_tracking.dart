import 'dart:math' as math;
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Request Tracking Page - Live tracking of responder's location (Mini Rapido style)
class RequestTrackingPage extends StatefulWidget {
  final String requestId;
  final Map<String, dynamic> requestData;
  final bool isRequester; // true if user is the one who made the request

  const RequestTrackingPage({
    super.key,
    required this.requestId,
    required this.requestData,
    required this.isRequester,
  });

  @override
  State<RequestTrackingPage> createState() => _RequestTrackingPageState();
}

class _RequestTrackingPageState extends State<RequestTrackingPage> {
  GoogleMapController? _mapController;
  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};
  
  Position? _myPosition;
  Position? _responderPosition;
  Map<String, dynamic>? _responderData;
  
  StreamSubscription? _locationSubscription;
  StreamSubscription? _responderLocationSubscription;
  
  late Timer _locationUpdateTimer;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    // Get current location
    await _goToCurrentLocation();
    
    // Start tracking responder location
    if (widget.isRequester) {
      _trackResponder();
    } else {
      // If responder, start sharing location updates
      _startLocationSharing();
    }

    // Load initial markers
    if (_myPosition != null) {
      _updateMarkers();
    }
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
    
    if (mounted) {
      setState(() => _myPosition = position);

      _mapController?.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: LatLng(position.latitude, position.longitude),
            zoom: 15,
          ),
        ),
      );
    }
  }

  void _startLocationSharing() {
    // Update location every 10 seconds
    _locationUpdateTimer = Timer.periodic(const Duration(seconds: 10), (_) async {
      try {
        Position position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
        );

        if (mounted) {
          setState(() => _myPosition = position);

          // Update request document with responder's current location
          await FirebaseFirestore.instance
              .collection('requests')
              .doc(widget.requestId)
              .update({
            'responderLocation': GeoPoint(position.latitude, position.longitude),
            'lastLocationUpdate': FieldValue.serverTimestamp(),
          });

          _updateMarkers();
        }
      } catch (e) {
        print('Error updating location: $e');
      }
    });
  }

  void _trackResponder() {
    // Listen to responder location updates in real-time
    _responderLocationSubscription = FirebaseFirestore.instance
        .collection('requests')
        .doc(widget.requestId)
        .snapshots()
        .listen((docSnap) {
      if (!docSnap.exists) return;

      final data = docSnap.data() ?? {};
      final responderLocation = data['responderLocation'] as GeoPoint?;

      if (responderLocation != null) {
        if (mounted) {
          setState(() {
            _responderPosition = Position(
              latitude: responderLocation.latitude,
              longitude: responderLocation.longitude,
              timestamp: DateTime.now(),
              accuracy: 0,
              altitude: 0,
              altitudeAccuracy: 0,
              heading: 0,
              headingAccuracy: 0,
              speed: 0,
              speedAccuracy: 0,
            );
          });

          _updateMarkers();
        }
      }
    });
  }

  Future<void> _updateMarkers() async {
    _markers.clear();
    _polylines.clear();

    final requesterLocation = widget.requestData['location'] as GeoPoint?;

    // Requester marker (destination/request location - red pin)
    if (requesterLocation != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('requester'),
          position: LatLng(requesterLocation.latitude, requesterLocation.longitude),
          infoWindow: const InfoWindow(title: 'Request Location'),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
        ),
      );
    }

    // My current position
    if (_myPosition != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('my_location'),
          position: LatLng(_myPosition!.latitude, _myPosition!.longitude),
          infoWindow: InfoWindow(
            title: widget.isRequester ? 'Your Location' : 'Your Location (Responder)',
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
        ),
      );
    }

    // Responder position (if requester viewing)
    if (widget.isRequester && _responderPosition != null) {
      _markers.add(
        Marker(
          markerId: const MarkerId('responder'),
          position: LatLng(_responderPosition!.latitude, _responderPosition!.longitude),
          infoWindow: const InfoWindow(title: 'Responder Location'),
          icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
        ),
      );

      // Draw polyline from responder to request location
      if (requesterLocation != null) {
        _polylines.add(
          Polyline(
            polylineId: const PolylineId('route'),
            points: [
              LatLng(_responderPosition!.latitude, _responderPosition!.longitude),
              LatLng(requesterLocation.latitude, requesterLocation.longitude),
            ],
            color: Colors.green.shade400,
            width: 3,
          ),
        );
      }
    }

    if (mounted) {
      setState(() {});
    }
  }

  /// Calculate distance between two coordinates in km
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

  String _formatDistance(double distanceKm) {
    if (distanceKm < 1) {
      return '${(distanceKm * 1000).toStringAsFixed(0)}m away';
    }
    return '${distanceKm.toStringAsFixed(1)} km away';
  }

  String _getETA(double distanceKm) {
    // Assume average speed of 25 km/h for local ride sharing
    double minutesETA = (distanceKm / 25) * 60;
    int minutes = minutesETA.toInt();
    if (minutes < 1) return '< 1 min';
    if (minutes < 60) return '$minutes min';
    int hours = minutes ~/ 60;
    int remainingMinutes = minutes % 60;
    return '$hours h ${remainingMinutes}m';
  }

  @override
  void dispose() {
    _mapController?.dispose();
    _locationSubscription?.cancel();
    _responderLocationSubscription?.cancel();
    _locationUpdateTimer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final requesterData = widget.requestData;
    final requesterName = requesterData['username'] as String? ?? 'Neighbour';
    final serviceType = requesterData['serviceType'] as String? ?? 'Request';
    final description = requesterData['description'] as String? ?? '';

    // Calculate distance and ETA for requester view
    double? distanceKm;
    String? eta;
    if (widget.isRequester && _responderPosition != null) {
      final requesterLocation = requesterData['location'] as GeoPoint?;
      if (requesterLocation != null) {
        distanceKm = _calculateDistance(
          _responderPosition!.latitude,
          _responderPosition!.longitude,
          requesterLocation.latitude,
          requesterLocation.longitude,
        );
        eta = _getETA(distanceKm);
      }
    }

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              serviceType,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(
              widget.isRequester ? 'Responder on the way' : 'Heading to request',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          // Map
          GoogleMap(
            onMapCreated: (controller) => _mapController = controller,
            initialCameraPosition: const CameraPosition(
              target: LatLng(1.3521, 103.8198),
              zoom: 14,
            ),
            markers: _markers,
            polylines: _polylines,
            myLocationEnabled: false,
            compassEnabled: true,
            zoomControlsEnabled: true,
          ),

          // Bottom card with details
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: GestureDetector(
              onVerticalDragUpdate: (details) {
                // Allow dragging to expand/collapse
              },
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 20,
                      offset: const Offset(0, -5),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Drag handle
                        Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Requester info (show during ride)
                        if (widget.isRequester && distanceKm != null)
                          Column(
                            children: [
                              // Distance and ETA
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _formatDistance(distanceKm!),
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.green,
                                        ),
                                      ),
                                      const Text(
                                        'Estimated arrival',
                                        style:
                                            TextStyle(color: Colors.grey, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.green.shade50,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: Colors.green.shade200,
                                      ),
                                    ),
                                    child: Text(
                                      eta ?? '--',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.green.shade700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Divider(height: 24),
                            ],
                          ),

                        // Service details
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (serviceType == 'Ride Service') ...[
                              // Show pickup and drop locations for rides
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Column(
                                    children: [
                                      Icon(Icons.location_on, color: Colors.green, size: 20),
                                      Padding(
                                        padding: EdgeInsets.symmetric(vertical: 8),
                                        child: SizedBox(
                                          height: 30,
                                          child: VerticalDivider(
                                            width: 2,
                                            color: Colors.grey,
                                          ),
                                        ),
                                      ),
                                      Icon(Icons.location_off, color: Colors.red, size: 20),
                                    ],
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          requesterData['pickup'] as String? ?? 'Pickup location',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 28),
                                        Text(
                                          requesterData['drop'] as String? ?? 'Drop location',
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ] else ...[
                              // Show description for other services
                              Text(
                                description.isNotEmpty ? description : serviceType,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Text(
                              '👤 $requesterName',
                              style: const TextStyle(
                                fontSize: 13,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Status indicators
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.blue.shade100),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  color: Colors.green,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  widget.isRequester
                                      ? 'Responder is on the way'
                                      : 'Heading to destination',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.blue,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Action buttons
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  // TODO: Open chat with responder
                                },
                                child: const Text('Message'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () {
                                  // TODO: Call responder
                                },
                                child: const Text('Call'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton(
                            onPressed: () async {
                              // Mark request as completed
                              await FirebaseFirestore.instance
                                  .collection('requests')
                                  .doc(widget.requestId)
                                  .update({'status': 'completed'});

                              if (mounted) {
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Request completed!')),
                                );
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            child: const Text(
                              'Mark as Completed',
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
