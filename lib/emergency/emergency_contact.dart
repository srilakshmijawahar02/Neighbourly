import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class EmergencyContactPage extends StatefulWidget {
  final String alertId;
  final String responderId;

  const EmergencyContactPage({
    super.key,
    required this.alertId,
    required this.responderId,
  });

  @override
  State<EmergencyContactPage> createState() => _EmergencyContactPageState();
}

class _EmergencyContactPageState extends State<EmergencyContactPage> {
  late TextEditingController _messageController;
  Map<String, dynamic>? _responderData;
  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _messageController = TextEditingController();
    _loadResponderData();
    _listenToMessages();
  }

  Future<void> _loadResponderData() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.responderId)
          .get();

      if (mounted) {
        setState(() => _responderData = doc.data());
      }
    } catch (_) {}
  }

  void _listenToMessages() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    FirebaseFirestore.instance
        .collection('emergency_alerts')
        .doc(widget.alertId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots()
        .listen((snapshot) {
      final messages = <Map<String, dynamic>>[];
      
      for (final doc in snapshot.docs) {
        messages.add({
          'id': doc.id,
          ...doc.data(),
        });
      }

      if (mounted) {
        setState(() => _messages = messages);
      }
    });
  }

  Future<void> _sendMessage(String text) async {
    if (text.trim().isEmpty) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      // Get user document to fetch username (not displayName)
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final currentUserName = userDoc.data()?['username'] as String? ?? 'User';

      // Get responder data to get their FCM token
      final responderDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.responderId)
          .get();
      final responderFcmToken = responderDoc.data()?['fcmToken'] as String?;

      // Add message to emergency alert
      await FirebaseFirestore.instance
          .collection('emergency_alerts')
          .doc(widget.alertId)
          .collection('messages')
          .add({
            'senderId': user.uid,
            'senderName': currentUserName,
            'text': text,
            'timestamp': FieldValue.serverTimestamp(),
          });

      // Also send as direct DM to responder with FCM notification
      if (responderFcmToken != null) {
        // Create or get DM chat between user and responder
        final dmChatId = _generateDmChatId(user.uid, widget.responderId);
        
        // Save DM message
        await FirebaseFirestore.instance
            .collection('chats')
            .doc(dmChatId)
            .collection('messages')
            .add({
              'senderId': user.uid,
              'senderName': currentUserName,
              'text': '[EMERGENCY] $text',
              'timestamp': FieldValue.serverTimestamp(),
              'isEmergency': true,
              'alertId': widget.alertId,
            });

        // Update chat metadata
        await FirebaseFirestore.instance
            .collection('chats')
            .doc(dmChatId)
            .set({
              'participants': [user.uid, widget.responderId],
              'lastMessage': '[EMERGENCY] $text',
              'lastMessageTime': FieldValue.serverTimestamp(),
              'isEmergencyChat': true,
            }, SetOptions(merge: true));

        // Send FCM notification to responder
        await FirebaseFirestore.instance
            .collection('notifications')
            .add({
              'type': 'emergency_message',
              'senderId': user.uid,
              'senderName': currentUserName,
              'recipientUid': widget.responderId,
              'fcmToken': responderFcmToken,
              'message': text,
              'alertId': widget.alertId,
              'title': '🚨 Emergency Message from $currentUserName',
              'body': text.length > 100 ? '${text.substring(0, 97)}...' : text,
              'createdAt': FieldValue.serverTimestamp(),
              'status': 'pending',
            });
      }

      _messageController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error sending message: $e')),
        );
      }
    }
  }

  String _generateDmChatId(String userId1, String userId2) {
    final ids = [userId1, userId2];
    ids.sort();
    return 'dm_${ids[0]}_${ids[1]}';
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_responderData?['username'] ?? 'Responder'),
        backgroundColor: Colors.red.shade700,
      ),
      body: Column(
        children: [
          // Responder info header
          if (_responderData != null)
            Container(
              color: Colors.red.shade50,
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundImage: _responderData!['profilePhotoUrl'] != null
                        ? NetworkImage(_responderData!['profilePhotoUrl'])
                        : null,
                    child: _responderData!['profilePhotoUrl'] == null
                        ? const Icon(Icons.person)
                        : null,
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _responderData!['username'] ?? 'User',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          'Responding to emergency',
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Connected',
                      style: TextStyle(
                        color: Colors.green,
                        fontWeight: FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          
          // Messages list
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 48,
                          color: Colors.grey,
                        ),
                        SizedBox(height: 16),
                        Text('No messages yet'),
                      ],
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    itemCount: _messages.length,
                    itemBuilder: (context, idx) {
                      final msg = _messages[_messages.length - 1 - idx];
                      final isMe = msg['senderId'] == FirebaseAuth.instance.currentUser?.uid;
                      final timestamp = msg['timestamp'] as Timestamp?;
                      final time = timestamp != null
                          ? DateFormat('HH:mm').format(timestamp.toDate())
                          : '';

                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisAlignment:
                              isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                          children: [
                            if (!isMe)
                              CircleAvatar(
                                radius: 16,
                                backgroundImage: _responderData?['profilePhotoUrl'] != null
                                    ? NetworkImage(_responderData!['profilePhotoUrl'])
                                    : null,
                                child: _responderData?['profilePhotoUrl'] == null
                                    ? const Icon(Icons.person, size: 16)
                                    : null,
                              ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Column(
                                crossAxisAlignment: isMe
                                    ? CrossAxisAlignment.end
                                    : CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isMe ? Colors.blue.shade400 : Colors.grey.shade200,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      msg['text'] ?? '',
                                      style: TextStyle(
                                        color: isMe ? Colors.white : Colors.black,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    time,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          // Message input
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    decoration: InputDecoration(
                      hintText: 'Type a message...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                    maxLines: null,
                  ),
                ),
                const SizedBox(width: 8),
                FloatingActionButton(
                  mini: true,
                  backgroundColor: Colors.blue,
                  onPressed: () => _sendMessage(_messageController.text),
                  child: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
