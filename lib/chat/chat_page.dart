import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

const _kBg      = Color(0xFFFAFAFA);
const _kCard    = Color(0xFFFFFFFF);
const _kAccent  = Color(0xFFf29a36);
const _kMyBubble    = Color(0xFFf29a36);
const _kTheirBubble = Color(0xFFEFEFEF);

class ChatPage extends StatefulWidget {
  final String chatId;
  final String otherUserId;
  final String otherUserName;

  const ChatPage({
    super.key,
    required this.chatId,
    required this.otherUserId,
    required this.otherUserName,
  });

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _ctrl   = TextEditingController();
  final _scroll = ScrollController();
  late final String _myUid;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _ctrl.addListener(() {
      final v = _ctrl.text.isNotEmpty;
      if (v != _hasText) setState(() => _hasText = v);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    _ctrl.clear();

    final batch = FirebaseFirestore.instance.batch();
    final msgRef = FirebaseFirestore.instance
        .collection('chats').doc(widget.chatId)
        .collection('messages').doc();
    batch.set(msgRef, {
      'senderId': _myUid,
      'text': text,
      'timestamp': FieldValue.serverTimestamp(),
    });
    batch.update(
      FirebaseFirestore.instance.collection('chats').doc(widget.chatId),
      {'lastMessage': text, 'lastMessageTime': FieldValue.serverTimestamp()},
    );
    await batch.commit();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final initials = widget.otherUserName.isNotEmpty ? widget.otherUserName[0].toUpperCase() : 'U';
    return Scaffold(
      backgroundColor: _kBg,
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        backgroundColor: _kCard,
        elevation: 0,
        title: Row(children: [
          Container(
            width: 38, height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _kAccent.withOpacity(0.2),
              border: Border.all(color: _kAccent.withOpacity(0.5), width: 1.5),
            ),
            child: Center(child: Text(initials, style: const TextStyle(
              color: _kAccent, fontSize: 16, fontWeight: FontWeight.w700))),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.otherUserName, style: const TextStyle(
              color: Colors.black87, fontSize: 15, fontWeight: FontWeight.w600)),
            Text('Neighbour', style: TextStyle(color: Colors.black.withOpacity(0.45), fontSize: 11)),
          ])),
        ]),
        actions: [IconButton(
          icon: Icon(Icons.more_vert, color: Colors.black.withOpacity(0.5)),
          onPressed: () {},
        )],
      ),
      body: Column(children: [
        Expanded(child: Padding(
          padding: const EdgeInsets.only(top: 16),
          child: StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance.collection('chats').doc(widget.chatId)
                .collection('messages').orderBy('timestamp').snapshots(),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator(color: _kAccent));
            }
            final msgs = snap.data?.docs ?? [];
            if (msgs.isEmpty) {
              return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.waving_hand_rounded, size: 52, color: Colors.black.withOpacity(0.1)),
                const SizedBox(height: 12),
                Text('Say hello to ${widget.otherUserName}!',
                  style: TextStyle(color: Colors.black.withOpacity(0.4), fontSize: 15)),
              ]));
            }
            _scrollToBottom();
            return ListView.builder(
              controller: _scroll,
              padding: EdgeInsets.only(left: 12, right: 12, top: 60, bottom: 12),
              itemCount: msgs.length,
              itemBuilder: (context, i) {
                final d = msgs[i].data() as Map<String, dynamic>;
                final isMe = d['senderId'] == _myUid;
                final text = d['text'] as String? ?? '';
                final ts = d['timestamp'] as Timestamp?;
                final hour = ts?.toDate().hour.toString().padLeft(2,'0') ?? '';
                final min = ts?.toDate().minute.toString().padLeft(2,'0') ?? '';
                bool showTime = i == 0;
                if (!showTime && i > 0) {
                  final prevT = (msgs[i-1].data() as Map<String, dynamic>)['timestamp'] as Timestamp?;
                  if (ts != null && prevT != null) {
                    showTime = ts.toDate().difference(prevT.toDate()).inMinutes > 10;
                  }
                }
                return Column(children: [
                  if (showTime) Padding(padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text('$hour:$min', style: TextStyle(
                        color: Colors.black.withOpacity(0.35), fontSize: 11, fontWeight: FontWeight.w500))),
                  Align(
                    alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: EdgeInsets.only(top: 2, bottom: 2, left: isMe ? 60 : 0, right: isMe ? 0 : 60),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isMe ? _kMyBubble : _kTheirBubble,
                        border: Border.all(color: isMe ? _kAccent.withOpacity(0.2) : Colors.black.withOpacity(0.08), width: 1),
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(18), topRight: const Radius.circular(18),
                          bottomLeft: Radius.circular(isMe ? 18 : 4), bottomRight: Radius.circular(isMe ? 4 : 18),
                        ),
                      ),
                      child: Text(text, style: TextStyle(
                        color: isMe ? Colors.white : Colors.black87, fontSize: 15, height: 1.4)),
                    ),
                  ),
                ]);
              },
            );
          },
        ))),
        Container(
          color: _kCard,
          padding: EdgeInsets.only(left: 8, right: 8, top: 16, bottom: MediaQuery.of(context).padding.bottom + 16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            GestureDetector(onTap: () {}, child: SizedBox(width: 44, height: 44,
              child: Icon(Icons.emoji_emotions_outlined, color: Colors.black.withOpacity(0.55), size: 24))),
            const SizedBox(width: 4),
            Expanded(child: Container(
              constraints: const BoxConstraints(maxHeight: 120),
              decoration: BoxDecoration(
                color: _kBg, borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.black.withOpacity(0.1), width: 1),
              ),
              child: TextField(
                controller: _ctrl, maxLines: null, textCapitalization: TextCapitalization.sentences,
                style: const TextStyle(color: Colors.black87, fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Message', hintStyle: TextStyle(color: Colors.black.withOpacity(0.35)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: InputBorder.none,
                ),
                onSubmitted: (_) => _send(),
              ),
            )),
            const SizedBox(width: 4),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _hasText
                  ? GestureDetector(key: const ValueKey('send'), onTap: _send,
                      child: Container(width: 44, height: 44,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: _kAccent),
                        child: const Icon(Icons.send_rounded, color: Colors.white, size: 20)))
                  : GestureDetector(key: const ValueKey('mic'), onTap: () {},
                      child: SizedBox(width: 44, height: 44,
                        child: Icon(Icons.mic_none_rounded, color: Colors.black.withOpacity(0.55), size: 24))),
            ),
          ]),
        ),
      ]),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }
}
