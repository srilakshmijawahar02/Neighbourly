import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../chat/chat_page.dart';

// â”€â”€ Helpers â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

double _haversineKm(double lat1, double lon1, double lat2, double lon2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * pi / 180;
  final dLon = (lon2 - lon1) * pi / 180;
  final a =
      sin(dLat / 2) * sin(dLat / 2) +
      cos(lat1 * pi / 180) *
          cos(lat2 * pi / 180) *
          sin(dLon / 2) *
          sin(dLon / 2);
  return r * 2 * atan2(sqrt(a), sqrt(1 - a));
}

Future<Position?> _getPosition() async {
  if (!await Geolocator.isLocationServiceEnabled()) return null;
  var perm = await Geolocator.checkPermission();
  if (perm == LocationPermission.denied) {
    perm = await Geolocator.requestPermission();
  }
  if (perm == LocationPermission.deniedForever) return null;
  return Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
  );
}

String _chatId(String a, String b) =>
    a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

// â”€â”€ ServicesPage â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class _SvcItem {
  final String name;
  final String subtitle;
  final String imagePath;
  final Color color;
  const _SvcItem({
    required this.name,
    required this.subtitle,
    required this.imagePath,
    required this.color,
  });
}

class ServicesPage extends StatelessWidget {
  const ServicesPage({super.key});

  static const _kBg = Color(0xFFFFF8F2);

  static const List<_SvcItem> _services = [
    _SvcItem(
      name: 'Grocery',
      subtitle: 'Get groceries delivered nearby',
      imagePath: 'assets/services/groceries.png',
      color: Color(0xFF29B6F6),
    ),
    _SvcItem(
      name: 'Medicine',
      subtitle: 'Urgent medicine runs from neighbours',
      imagePath: 'assets/services/medicine.png',
      color: Color(0xFFEF5350),
    ),
    _SvcItem(
      name: 'Ride Service',
      subtitle: 'Need a lift? Ask a neighbour',
      imagePath: 'assets/services/ride_service.png',
      color: Color.fromARGB(255, 214, 197, 177),
    ),
    _SvcItem(
      name: 'Lend a Hand',
      subtitle: 'Any help, big or small',
      imagePath: 'assets/services/lend_hand.png',
      color: Color(0xFF43A047),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Services',
          style: TextStyle(
            color: Color(0xFF1C0F00),
            fontWeight: FontWeight.bold,
          ),
        ),
        iconTheme: const IconThemeData(color: Color(0xFF1C0F00)),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 32 + bottomPad),
        children: [
          const Text(
            'What do you need?',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1C0F00),
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tap a service to request or offer help',
            style: TextStyle(fontSize: 13, color: Color(0xFF7A5A30)),
          ),
          const SizedBox(height: 24),
          ..._services.map(
            (svc) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _ServiceCard(
                item: svc,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ServiceActionPage(serviceName: svc.name),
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

// ── _ServiceCard ──────────────────────────────────────────────────────────────

class _ServiceCard extends StatelessWidget {
  final _SvcItem item;
  final VoidCallback onTap;
  const _ServiceCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 120,
        decoration: BoxDecoration(
          color: item.color,
          borderRadius: BorderRadius.circular(18),
        ),
        clipBehavior: Clip.hardEdge,
        child: Row(
          children: [
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.subtitle,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            Image.asset(
              item.imagePath,
              width: 120,
              height: 100,
              fit: BoxFit.contain,
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
    );
  }
}

class ServiceActionPage extends StatefulWidget {
  final String serviceName;
  const ServiceActionPage({super.key, required this.serviceName});

  @override
  State<ServiceActionPage> createState() => _ServiceActionPageState();
}

class _ServiceActionPageState extends State<ServiceActionPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFF8F2),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          widget.serviceName,
          style: const TextStyle(color: Color(0xFF1C0F00)),
        ),
        iconTheme: const IconThemeData(color: Color(0xFF1C0F00)),
        bottom: TabBar(
          controller: _tab,
          labelColor: const Color(0xFF1C0F00),
          unselectedLabelColor: Colors.black38,
          indicatorColor: const Color(0xFFEA2A33),
          tabs: const [
            Tab(text: 'Help Others'),
            Tab(text: 'My Requests'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _HelpTab(serviceType: widget.serviceName),
          _MyRequestsList(serviceType: widget.serviceName),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF1C0F00),
        icon: const Icon(Icons.campaign, color: Color(0xFF1C0F00)),
        label: const Text(
          'Ask Help',
          style: TextStyle(
            color: Color(0xFF1C0F00),
            fontWeight: FontWeight.bold,
          ),
        ),
        onPressed: () => showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => AskHelpForm(serviceName: widget.serviceName),
        ),
      ),
    );
  }
}

// â”€â”€ _HelpTab â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class _HelpTab extends StatefulWidget {
  final String serviceType;
  const _HelpTab({required this.serviceType});

  @override
  State<_HelpTab> createState() => _HelpTabState();
}

class _HelpTabState extends State<_HelpTab> {
  Position? _pos;

  @override
  void initState() {
    super.initState();
    _getPosition().then((p) => setState(() => _pos = p));
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // Currently Helping section
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('requests')
              .where('acceptedBy', isEqualTo: uid)
              .where('serviceType', isEqualTo: widget.serviceType)
              .where('status', isEqualTo: 'accepted')
              .snapshots(),
          builder: (context, snap) {
            final docs = snap.data?.docs ?? [];
            if (docs.isEmpty) return const SizedBox.shrink();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Currently Helping',
                    style: TextStyle(
                      color: Colors.greenAccent,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
                ...docs.map(
                  (doc) => _AcceptedByMeCard(doc: doc, currentUid: uid),
                ),
                const Divider(color: Colors.black12, height: 24),
              ],
            );
          },
        ),

        // Nearby pending requests section
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text(
            'Nearby Requests',
            style: TextStyle(
              color: Color(0xFF2E7D32),
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ),
        StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('requests')
              .where('serviceType', isEqualTo: widget.serviceType)
              .where('status', isEqualTo: 'pending')
              .snapshots(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final docs =
                (snap.data?.docs ?? []).where((doc) {
                  final d = doc.data() as Map<String, dynamic>;
                  if (d['uid'] == uid) return false;
                  if (_pos == null) return true;
                  final geo = d['location'] as GeoPoint?;
                  if (geo == null) return true;
                  return _haversineKm(
                        _pos!.latitude,
                        _pos!.longitude,
                        geo.latitude,
                        geo.longitude,
                      ) <=
                      5.0;
                }).toList()..sort((a, b) {
                  final aT = (a.data() as Map)['createdAt'] as Timestamp?;
                  final bT = (b.data() as Map)['createdAt'] as Timestamp?;
                  if (aT == null || bT == null) return 0;
                  return bT.compareTo(aT);
                });

            if (docs.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'No nearby requests within 5 km',
                    style: TextStyle(color: Color(0xFF7A5A30)),
                  ),
                ),
              );
            }
            return Column(
              children: docs
                  .map((doc) => _RequestCard(doc: doc, currentUid: uid))
                  .toList(),
            );
          },
        ),
      ],
    );
  }
}

// â”€â”€ _RequestCard â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class _RequestCard extends StatelessWidget {
  final QueryDocumentSnapshot doc;
  final String currentUid;
  const _RequestCard({required this.doc, required this.currentUid});

  Future<void> _accept(BuildContext context) async {
    final d = doc.data() as Map<String, dynamic>;
    final myProfile = await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUid)
        .get();
    final myName = myProfile.data()?['username'] as String? ?? 'Helper';

    await FirebaseFirestore.instance.collection('requests').doc(doc.id).update({
      'status': 'accepted',
      'acceptedBy': currentUid,
      'acceptedByUsername': myName,
    });

    // Send notification to requester
    await AskHelpForm.sendRequestAcceptedNotification(
      requesterUid: d['uid'] as String,
      requesterName: d['username'] as String? ?? 'User',
      responderName: myName,
      serviceType: d['serviceType'] as String? ?? 'Service',
      requestId: doc.id,
    );

    final chatId = _chatId(currentUid, d['uid'] as String);
    await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
      'participants': [currentUid, d['uid']],
      'participantNames': {
        currentUid: myName,
        d['uid']: d['username'] ?? 'User',
      },
      'requestId': doc.id,
      'lastMessage': 'Request accepted â€“ say hello!',
      'lastMessageTime': FieldValue.serverTimestamp(),
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(
            chatId: chatId,
            otherUserId: d['uid'] as String,
            otherUserName: d['username'] as String? ?? 'User',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = doc.data() as Map<String, dynamic>;
    final urgency = d['urgency'] as String? ?? 'Medium';
    final urgencyColor = urgency == 'High'
        ? Colors.redAccent
        : urgency == 'Medium'
        ? Colors.orange
        : Colors.green;
    return Card(
      color: const Color(0xFFF5EDE0),
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  d['username'] as String? ?? 'User',
                  style: const TextStyle(
                    color: Color(0xFF1C0F00),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                _UrgencyBadge(urgency: urgency, color: urgencyColor),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              d['description'] as String? ?? '',
              style: const TextStyle(color: Color(0xFF7A5A30)),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: () => _accept(context),
                icon: const Icon(Icons.check, size: 16),
                label: const Text('Accept'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// â”€â”€ _AcceptedByMeCard â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class _AcceptedByMeCard extends StatelessWidget {
  final QueryDocumentSnapshot doc;
  final String currentUid;
  const _AcceptedByMeCard({required this.doc, required this.currentUid});

  @override
  Widget build(BuildContext context) {
    final d = doc.data() as Map<String, dynamic>;
    final requesterUid = d['uid'] as String;
    final chatId = _chatId(currentUid, requesterUid);
    return Card(
      color: const Color(0xFFE8F5E9),
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Helping: ${d['username'] ?? 'User'}',
              style: const TextStyle(
                color: Colors.greenAccent,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              d['description'] as String? ?? '',
              style: const TextStyle(color: Color(0xFF7A5A30)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatPage(
                      chatId: chatId,
                      otherUserId: requesterUid,
                      otherUserName: d['username'] as String? ?? 'User',
                    ),
                  ),
                ),
                icon: const Icon(
                  Icons.chat,
                  size: 16,
                  color: Color(0xFF1C0F00),
                ),
                label: const Text(
                  'Chat',
                  style: TextStyle(color: Color(0xFF1C0F00)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// â”€â”€ _MyRequestsList â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class _MyRequestsList extends StatelessWidget {
  final String serviceType;
  const _MyRequestsList({required this.serviceType});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('requests')
          .where('uid', isEqualTo: uid)
          .where('serviceType', isEqualTo: serviceType)
          .snapshots(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs = (snap.data?.docs ?? [])
          ..sort((a, b) {
            final aT = (a.data() as Map)['createdAt'] as Timestamp?;
            final bT = (b.data() as Map)['createdAt'] as Timestamp?;
            if (aT == null || bT == null) return 0;
            return bT.compareTo(aT);
          });
        if (docs.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.inbox_outlined, size: 64, color: Colors.black26),
                SizedBox(height: 12),
                Text(
                  'No requests yet',
                  style: TextStyle(color: Color(0xFF7A5A30)),
                ),
              ],
            ),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: docs.length,
          itemBuilder: (_, i) => _MyRequestCard(doc: docs[i], currentUid: uid),
        );
      },
    );
  }
}

// â”€â”€ _MyRequestCard â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class _MyRequestCard extends StatelessWidget {
  final QueryDocumentSnapshot doc;
  final String currentUid;
  const _MyRequestCard({required this.doc, required this.currentUid});

  Future<void> _markComplete(BuildContext context) async {
    final d = doc.data() as Map<String, dynamic>;
    final helperId = d['acceptedBy'] as String?;

    await FirebaseFirestore.instance.collection('requests').doc(doc.id).update({
      'status': 'completed',
      'completedAt': FieldValue.serverTimestamp(),
    });

    if (helperId != null && helperId.isNotEmpty) {
      await _deleteChatForRequest(_chatId(currentUid, helperId));
    }

    if (context.mounted) _showRatingDialog(context);
  }

  Future<void> _deleteChatForRequest(String chatId) async {
    final db = FirebaseFirestore.instance;
    final chatRef = db.collection('chats').doc(chatId);

    while (true) {
      final messages = await chatRef.collection('messages').limit(400).get();
      if (messages.docs.isEmpty) break;

      final batch = db.batch();
      for (final m in messages.docs) {
        batch.delete(m.reference);
      }
      await batch.commit();
    }

    await chatRef.delete();
  }

  void _showRatingDialog(BuildContext ctx) {
    final d = doc.data() as Map<String, dynamic>;
    final helperId = d['acceptedBy'] as String?;
    if (helperId == null) return;
    double rating = 3;
    showDialog(
      context: ctx,
      barrierDismissible: false,
      builder: (_) => StatefulBuilder(
        builder: (dialogCtx, setS) => AlertDialog(
          title: const Text('Rate Your Helper'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('How was ${d['acceptedByUsername'] ?? 'your helper'}?'),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  5,
                  (i) => IconButton(
                    icon: Icon(
                      i < rating ? Icons.star : Icons.star_border,
                      color: Colors.amber,
                    ),
                    onPressed: () => setS(() => rating = (i + 1).toDouble()),
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Skip'),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(dialogCtx);
                await _submitKarma(helperId, rating);
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitKarma(String helperUid, double rating) async {
    final ref = FirebaseFirestore.instance.collection('users').doc(helperUid);
    final snap = await ref.get();
    final data = snap.data() ?? {};
    final currentKarma = (data['karma_score'] ?? 3.0).toDouble();
    final timesHelped = (data['times_helped'] ?? 0).toInt();
    final newCount = timesHelped + 1;
    final newKarma = ((currentKarma * timesHelped) + rating) / newCount;
    await ref.update({
      'karma_score': newKarma.clamp(0.0, 5.0),
      'times_helped': newCount,
    });
    await FirebaseFirestore.instance.collection('users').doc(currentUid).update(
      {'times_asked': FieldValue.increment(1)},
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = doc.data() as Map<String, dynamic>;
    final status = d['status'] as String? ?? 'pending';
    final statusColor = status == 'completed'
        ? Colors.grey
        : status == 'accepted'
        ? Colors.green
        : Colors.orange;
    final chatId = d['acceptedBy'] != null
        ? _chatId(currentUid, d['acceptedBy'] as String)
        : null;

    return Card(
      color: const Color(0xFFF5EDE0),
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  d['serviceType'] as String? ?? '',
                  style: const TextStyle(
                    color: Color(0xFF1C0F00),
                    fontWeight: FontWeight.bold,
                  ),
                ),
                _UrgencyBadge(
                  urgency: status.toUpperCase(),
                  color: statusColor,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              d['description'] as String? ?? '',
              style: const TextStyle(color: Color(0xFF7A5A30)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            if (d['acceptedByUsername'] != null) ...[
              const SizedBox(height: 4),
              Text(
                'Helper: ${d['acceptedByUsername']}',
                style: const TextStyle(color: Color(0xFF2E7D32), fontSize: 12),
              ),
            ],
            if (status == 'accepted') ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (chatId != null)
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatPage(
                            chatId: chatId,
                            otherUserId: d['acceptedBy'] as String,
                            otherUserName:
                                d['acceptedByUsername'] as String? ?? 'Helper',
                          ),
                        ),
                      ),
                      icon: const Icon(
                        Icons.chat,
                        size: 16,
                        color: Color(0xFF1C0F00),
                      ),
                      label: const Text(
                        'Chat',
                        style: TextStyle(color: Color(0xFF1C0F00)),
                      ),
                    ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () => _markComplete(context),
                    icon: const Icon(Icons.done_all, size: 16),
                    label: const Text('Done'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blueAccent,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// -- _UrgencyBadge

class _UrgencyBadge extends StatelessWidget {
  final String urgency;
  final Color color;
  const _UrgencyBadge({required this.urgency, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(40),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color),
      ),
      child: Text(urgency, style: TextStyle(color: color, fontSize: 11)),
    );
  }
}

// -- AskHelpForm

class AskHelpForm extends StatefulWidget {
  final String serviceName;
  const AskHelpForm({super.key, required this.serviceName});

  @override
  State<AskHelpForm> createState() => _AskHelpFormState();

  /// Send notification to requester when their request is accepted
  static Future<void> sendRequestAcceptedNotification({
    required String requesterUid,
    required String requesterName,
    required String responderName,
    required String serviceType,
    required String requestId,
  }) async {
    try {
      await FirebaseFirestore.instance.collection('notifications').add({
        'type': 'request_accepted',
        'title': 'Request Accepted! ✓',
        'body': '$responderName accepted your $serviceType request',
        'requestId': requestId,
        'requesterName': requesterName,
        'responderName': responderName,
        'serviceType': serviceType,
        'requesterUid': requesterUid,
        'recipients': [requesterUid],
        'createdAt': FieldValue.serverTimestamp(),
        'status': 'pending',
      });
    } catch (e) {
      print('Error sending request accepted notification: $e');
    }
  }
}

class _AskHelpFormState extends State<AskHelpForm> {
  final _descController = TextEditingController();
  final _pickupController = TextEditingController();
  final _dropController = TextEditingController();
  String _urgency = 'Medium';
  bool _submitting = false;

  @override
  void dispose() {
    _descController.dispose();
    _pickupController.dispose();
    _dropController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Validation
    if (widget.serviceName == 'Ride Service') {
      if (_pickupController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter pickup location')),
        );
        return;
      }
      if (_dropController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter drop location')),
        );
        return;
      }
    } else {
      if (_descController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please describe what you need')),
        );
        return;
      }
    }
    
    setState(() => _submitting = true);
    try {
      final user = FirebaseAuth.instance.currentUser!;
      final profile = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final username = profile.data()?['username'] as String? ?? 'User';
      final pos = await _getPosition();
      final geoPoint = pos != null
          ? GeoPoint(pos.latitude, pos.longitude)
          : null;

      // Build request data
      final requestData = {
        'uid': user.uid,
        'username': username,
        'serviceType': widget.serviceName,
        'urgency': _urgency,
        'status': 'pending',
        'location': geoPoint,
        'createdAt': FieldValue.serverTimestamp(),
        'acceptedBy': null,
        'acceptedByUsername': null,
      };

      // Add service-specific fields
      if (widget.serviceName == 'Ride Service') {
        requestData['pickup'] = _pickupController.text.trim();
        requestData['drop'] = _dropController.text.trim();
        requestData['description'] = 'Ride from ${_pickupController.text.trim()} to ${_dropController.text.trim()}';
      } else {
        requestData['description'] = _descController.text.trim();
      }

      final requestRef = await FirebaseFirestore.instance.collection('requests').add(requestData);

      // Send notification to all users
      String notificationBody = '$username needs help with ${widget.serviceName}';
      if (widget.serviceName == 'Ride Service') {
        notificationBody = '$username needs a ride from ${_pickupController.text.trim()}';
      }
      _sendNotificationToAllUsers(
        title: 'New Service Request!',
        body: notificationBody,
        type: 'service_request',
        requestId: requestRef.id,
        requesterName: username,
      );

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Request posted! Priority: $_urgency'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _sendNotificationToAllUsers({
    required String title,
    required String body,
    required String type,
    required String requestId,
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
          'requestId': requestId,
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
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: SingleChildScrollView(
        child: Container(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            top: 24,
            left: 24,
            right: 24,
          ),
          decoration: const BoxDecoration(
            color: Color(0xFF2C2020),
            borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.serviceName == 'Ride Service'
                    ? 'Request a Ride'
                    : 'Ask for ${widget.serviceName} Help',
                style: const TextStyle(
                  color: Color(0xFF1C0F00),
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              if (widget.serviceName == 'Ride Service') ...
                [
                  // Pickup location
                  TextField(
                    controller: _pickupController,
                    style: const TextStyle(color: Color(0xFF1C0F00)),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.location_on, color: Color(0xFF2C2020)),
                      hintText: 'Pickup location',
                      hintStyle: const TextStyle(color: Colors.black38),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Drop location
                  TextField(
                    controller: _dropController,
                    style: const TextStyle(color: Color(0xFF1C0F00)),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.location_off, color: Color(0xFF2C2020)),
                      hintText: 'Drop location',
                      hintStyle: const TextStyle(color: Colors.black38),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ] else ...
                [
                  // Description for other services
                  TextField(
                    controller: _descController,
                    maxLines: 3,
                    style: const TextStyle(color: Color(0xFF1C0F00)),
                    decoration: InputDecoration(
                      hintText: 'Describe what you need',
                      hintStyle: const TextStyle(color: Colors.black38),
                      filled: true,
                      fillColor: Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              const SizedBox(height: 12),
              const Text(
                'Urgency',
                style: TextStyle(
                  color: Color(0xFF1C0F00),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Builder(
                builder: (_) {
                  const urgencies = ['Low', 'Medium', 'High'];
                  return ToggleButtons(
                    isSelected: urgencies.map((e) => e == _urgency).toList(),
                    onPressed: (i) => setState(() => _urgency = urgencies[i]),
                    borderRadius: BorderRadius.circular(8),
                    selectedColor: Colors.white,
                    color: Colors.black54,
                    fillColor: const Color(0xFFEA2A33),
                    children: urgencies
                        .map(
                          (e) => Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            child: Text(e),
                          ),
                        )
                        .toList(),
                  );
                },
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEA2A33),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation(Colors.white),
                          ),
                        )
                      : const Text(
                          'Post Request',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}
