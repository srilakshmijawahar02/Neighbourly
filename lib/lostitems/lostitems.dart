import 'dart:io';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

// Helper function to calculate distance
double _lostHaversineKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

class LostItemsPage extends StatelessWidget {
  const LostItemsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: const Color(0xFFF8F9FA), // Clean off-white background
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          elevation: 0, // Flat, modern look
          title: const Text('Lost & Found', style: TextStyle(fontWeight: FontWeight.bold)),
          bottom: const TabBar(
            labelColor: Color(0xFFEA2A33), // Neighbourly Red
            unselectedLabelColor: Colors.black54,
            indicatorColor: Color(0xFFEA2A33),
            indicatorWeight: 3,
            tabs: [
              Tab(text: 'Report Lost', icon: Icon(Icons.report_problem_rounded)),
              Tab(text: 'Nearby Reports', icon: Icon(Icons.location_on_rounded)),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _ReportTab(),
            _NearbyReportsTab(),
          ],
        ),
      ),
    );
  }
}

class _ReportTab extends StatelessWidget {
  const _ReportTab();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'What did you lose?',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          const SizedBox(height: 8),
          const Text(
            'Select a category below to alert your neighbors.',
            style: TextStyle(fontSize: 14, color: Colors.black54),
          ),
          const SizedBox(height: 24),
          _CategoryButton(label: 'Lost Pet', imagePath: 'assets/images/lostpet.png'),
          const SizedBox(height: 16),
          _CategoryButton(label: 'Lost Valuables', imagePath: 'assets/images/lostvaluables.png'),
          const SizedBox(height: 16),
          _CategoryButton(label: 'Lost Person', imagePath: 'assets/images/lostperson.png'),
          const SizedBox(height: 16),
          _CategoryButton(label: 'Other Items', imagePath: 'assets/images/otherr items.png'),
        ],
      ),
    );
  }
}

class _CategoryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final String? imagePath;
  const _CategoryButton({required this.label, this.icon, this.imagePath});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) => DraggableScrollableSheet(
              initialChildSize: 0.85,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              expand: false,
              builder: (_, controller) => _LostItemForm(category: label, controller: controller),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 24),
            child: Row(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                  ),
                  child: imagePath != null
                      ? ClipOval(
                          child: Image.asset(imagePath!, fit: BoxFit.cover),
                        )
                      : Center(
                          child: Icon(icon, size: 28, color: const Color.fromARGB(255, 234, 42, 52)),
                        ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.black87)),
                    ],
                  ),
                ),
                const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.black26),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LostItemForm extends StatefulWidget {
  final String category;
  final ScrollController controller;
  const _LostItemForm({required this.category, required this.controller});

  @override
  State<_LostItemForm> createState() => _LostItemFormState();
}

class _LostItemFormState extends State<_LostItemForm> {
  File? _image;
  final _picker = ImagePicker();
  final _descController = TextEditingController();
  DateTime? _selectedDate;
  bool _submitting = false;

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final XFile? px = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (px == null) return;
    setState(() => _image = File(px.path));
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFFEA2A33), // Header background color
              onPrimary: Colors.white, // Header text color
              onSurface: Colors.black87, // Body text color
            ),
          ),
          child: child!,
        );
      },
    );
    if (d != null) setState(() => _selectedDate = d);
  }

  Future<void> _submit() async {
    if (_descController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please add a description'), backgroundColor: Colors.black87));
      return;
    }
    setState(() => _submitting = true);
    try {
      final user = FirebaseAuth.instance.currentUser!;
      String? imageUrl;

      if (_image != null) {
        final ref = FirebaseStorage.instance.ref('lost_items/${user.uid}/${DateTime.now().millisecondsSinceEpoch}.jpg');
        await ref.putFile(_image!);
        imageUrl = await ref.getDownloadURL();
      }

      GeoPoint? geoPoint;
      try {
        final perm = await Geolocator.checkPermission();
        if (perm != LocationPermission.denied && perm != LocationPermission.deniedForever) {
          final pos = await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
          geoPoint = GeoPoint(pos.latitude, pos.longitude);
        }
      } catch (_) {}

      final profile = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final username = profile.data()?['username'] as String? ?? 'Neighbor';

      final itemRef = await FirebaseFirestore.instance.collection('lost_items').add({
        'uid': user.uid,
        'username': username,
        'category': widget.category,
        'description': _descController.text.trim(),
        'imageUrl': imageUrl,
        'date': _selectedDate != null
            ? '${_selectedDate!.year}-${_selectedDate!.month.toString().padLeft(2, '0')}-${_selectedDate!.day.toString().padLeft(2, '0')}'
            : null,
        'location': geoPoint,
        'status': 'active',
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Send notification to all users
      _sendNotificationToAllUsers(
        title: 'Lost Item Report!',
        body: '$username reported a lost ${widget.category}',
        type: 'lost_item',
        itemId: itemRef.id,
        requesterName: username,
      );

      if (mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('${widget.category} reported successfully!'),
            backgroundColor: const Color(0xFF4CAF50)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sendNotificationToAllUsers({
    required String title,
    required String body,
    required String type,
    required String itemId,
    required String requesterName,
  }) async {
    try {
      final usersSnapshot = await FirebaseFirestore.instance
          .collection('users')
          .get();

      final allUsers = <String>[];
      for (final userDoc in usersSnapshot.docs) {
        if (userDoc.id == FirebaseAuth.instance.currentUser?.uid) continue;
        final fcmToken = userDoc.data()['fcmToken'] as String?;
        if (fcmToken != null && fcmToken.isNotEmpty) {
          allUsers.add(userDoc.id);
        }
      }

      if (allUsers.isNotEmpty) {
        await FirebaseFirestore.instance.collection('notifications').add({
          'type': type,
          'title': title,
          'body': body,
          'itemId': itemId,
          'requesterName': requesterName,
          'requesterUid': FirebaseAuth.instance.currentUser!.uid,
          'recipients': allUsers,
          'createdAt': FieldValue.serverTimestamp(),
          'status': 'pending',
        });
      }
    } catch (e) {
      print('Error sending notification: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          left: 20,
          right: 20,
          top: 8),
      child: ListView(
        controller: widget.controller,
        shrinkWrap: true,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(10)),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Report ${widget.category}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87)),
              IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.black54)),
            ],
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: _pickImage,
            child: _image == null
                ? Container(
                    height: 180,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey[300]!, width: 2, style: BorderStyle.solid),
                        color: Colors.grey[50]),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.add_a_photo_rounded, size: 40, color: Colors.grey),
                        SizedBox(height: 12),
                        Text('Tap to upload a photo', style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  )
                : ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.file(_image!, height: 180, width: double.infinity, fit: BoxFit.cover)),
          ),
          const SizedBox(height: 20),
          const Text('Description', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87)),
          const SizedBox(height: 8),
          TextField(
            controller: _descController,
            maxLines: 4,
            style: const TextStyle(color: Colors.black87),
            decoration: InputDecoration(
              hintText: 'Provide details like color, size, and where it was last seen...',
              hintStyle: const TextStyle(color: Colors.black38),
              filled: true,
              fillColor: Colors.grey[50],
              contentPadding: const EdgeInsets.all(16),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.grey[300]!)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.grey[300]!)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Color(0xFFEA2A33), width: 2)),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                flex: 1,
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today_rounded, size: 18),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.black87,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    side: BorderSide(color: Colors.grey[300]!),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  label: Text(_selectedDate == null
                      ? 'Date'
                      : '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: const Color(0xFFEA2A33), // Primary App Red
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Post Alert', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NearbyReportsTab extends StatefulWidget {
  const _NearbyReportsTab();

  @override
  State<_NearbyReportsTab> createState() => _NearbyReportsTabState();
}

class _NearbyReportsTabState extends State<_NearbyReportsTab> {
  Position? _myPos;
  bool _loadingPos = true;

  @override
  void initState() {
    super.initState();
    _getPos();
  }

  Future<void> _getPos() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm != LocationPermission.denied && perm != LocationPermission.deniedForever) {
        final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
        if (mounted) setState(() => _myPos = pos);
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingPos = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingPos) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFFEA2A33)));
    }
    if (_myPos == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.location_off_rounded, size: 64, color: Colors.black26),
            SizedBox(height: 16),
            Text('Location permission required', style: TextStyle(color: Colors.black54, fontSize: 16)),
          ],
        ),
      );
    }
    final myLat = _myPos!.latitude;
    final myLon = _myPos!.longitude;

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('lost_items')
          .where('status', isEqualTo: 'active')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: Color(0xFFEA2A33)));
        }
        final all = (snapshot.data?.docs ?? [])
          ..sort((a, b) {
            final aT = (a.data() as Map)['createdAt'] as Timestamp?;
            final bT = (b.data() as Map)['createdAt'] as Timestamp?;
            if (aT == null || bT == null) return 0;
            return bT.compareTo(aT);
          });
        final nearby = all.where((doc) {
          final d = doc.data() as Map<String, dynamic>;
          final geo = d['location'] as GeoPoint?;
          if (geo == null) return false;
          return _lostHaversineKm(myLat, myLon, geo.latitude, geo.longitude) <= 5.0; // 5km radius
        }).toList();

        if (nearby.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                Icon(Icons.check_circle_outline_rounded, size: 64, color: Colors.black26),
                SizedBox(height: 16),
                Text('No lost item reports nearby', style: TextStyle(color: Colors.black54, fontSize: 16)),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: nearby.length,
          itemBuilder: (context, index) {
            final d = nearby[index].data() as Map<String, dynamic>;
            final docId = nearby[index].id;
            final geo = d['location'] as GeoPoint?;
            final distance = geo != null 
                ? _lostHaversineKm(myLat, myLon, geo.latitude, geo.longitude)
                : 0.0;
            
            return GestureDetector(
              onTap: () => _showLostItemDetailsModal(context, d, docId, distance),
              child: Card(
                margin: const EdgeInsets.only(bottom: 16),
                color: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: Colors.grey[200]!, width: 1)),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      d['imageUrl'] != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.network(d['imageUrl'] as String,
                                  width: 80, height: 80, fit: BoxFit.cover))
                          : Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                  color: Colors.grey[100],
                                  borderRadius: BorderRadius.circular(12)),
                              child: const Icon(Icons.image_not_supported_rounded, color: Colors.black26),
                            ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(d['category'] as String? ?? 'Alert',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16,
                                        color: Color(0xFFEA2A33))),
                                if (d['date'] != null)
                                  Text(d["date"],
                                      style: const TextStyle(fontSize: 12, color: Colors.black38)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(d['description'] as String? ?? '',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.black87, fontSize: 14)),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    const Icon(Icons.person_rounded, size: 14, color: Colors.black38),
                                    const SizedBox(width: 4),
                                    Text('${d["username"] ?? "Neighbor"}',
                                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
                                  ],
                                ),
                                Row(
                                  children: [
                                    const Icon(Icons.location_on_rounded, size: 14, color: Colors.black38),
                                    const SizedBox(width: 4),
                                    Text('${distance.toStringAsFixed(1)} km',
                                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showLostItemDetailsModal(
    BuildContext context,
    Map<String, dynamic> d,
    String docId,
    double distance,
  ) async {
    final reportedAt = d['createdAt'] as Timestamp?;
    final dateStr = reportedAt != null
        ? '${reportedAt.toDate().day}/${reportedAt.toDate().month}/${reportedAt.toDate().year}'
        : 'Unknown date';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(24),
              topRight: Radius.circular(24),
            ),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Close handle
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 12, bottom: 16),
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey[300],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Full photo of lost item
                if (d['imageUrl'] != null)
                  ClipRRect(
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(24),
                      topRight: Radius.circular(24),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 300,
                      child: Image.network(
                        d['imageUrl'] as String,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          color: Colors.grey[100],
                          child: const Icon(Icons.image_not_supported_rounded, 
                            size: 64, color: Colors.black26),
                        ),
                      ),
                    ),
                  ),
                
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Category & Date header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEA2A33).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              d['category'] as String? ?? 'Lost Item',
                              style: const TextStyle(
                                color: Color(0xFFEA2A33),
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Text(
                            dateStr,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Description
                      const Text(
                        'Description',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        d['description'] as String? ?? 'No description provided',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Colors.black54,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Reported by
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEA2A33).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: const Icon(
                              Icons.person_rounded,
                              color: Color(0xFFEA2A33),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Reported by',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.black54,
                                ),
                              ),
                              Text(
                                d['username'] as String? ?? 'Neighbor',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // Distance & Reward
                      Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.grey[100],
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Distance',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${distance.toStringAsFixed(1)} km away',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.green.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Reward',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    d['reward'] != null 
                                      ? '🎁 ${d['reward']}'
                                      : 'Not specified',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),

                      // "I Found It" button
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            Navigator.pop(context);
                            await _markAsFound(docId, d);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFEA2A33),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.check_circle_rounded),
                          label: const Text(
                            'I Found It!',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // View on Map button
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            // TODO: Navigate to map centered on this location
                          },
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(
                              color: Color(0xFFEA2A33),
                              width: 2,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(
                            Icons.location_on_rounded,
                            color: Color(0xFFEA2A33),
                          ),
                          label: const Text(
                            'View on Map',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFEA2A33),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _markAsFound(String docId, Map<String, dynamic> d) async {
    try {
      await FirebaseFirestore.instance
          .collection('lost_items')
          .doc(docId)
          .update({'status': 'found'});

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✓ Marked as found! Notifying reporter...'),
            backgroundColor: Colors.green,
          ),
        );
      }

      // TODO: Send notification to reporter that item was found
      // _sendFoundNotification(d['uid'], d['username'], d['category']);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}


