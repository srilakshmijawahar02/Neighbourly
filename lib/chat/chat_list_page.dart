import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'chat_page.dart';

const _kBg     = Color(0xFFFAFAFA);
const _kAccent = Color(0xFFf29a36);

class ChatListPage extends StatelessWidget {
  const ChatListPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid    = FirebaseAuth.instance.currentUser?.uid ?? '';
    final navPad = 80.0 + MediaQuery.of(context).padding.bottom;

    return ColoredBox(
      color: _kBg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: const Text(
                'Messages',
                style: TextStyle(
                  color: Colors.black87,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),
          Divider(height: 1, thickness: 1, color: Colors.black.withOpacity(0.08)),

          // ── List ──────────────────────────────────────────────
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('chats')
                  .where('participants', arrayContains: uid)
                  .orderBy('lastMessageTime', descending: true)
                  .snapshots(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: _kAccent));
                }
                final docs = snap.data?.docs ?? [];
                if (docs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded,
                            size: 72,
                            color: Colors.black.withOpacity(0.12)),
                        const SizedBox(height: 18),
                        Text(
                          'No conversations yet',
                          style: TextStyle(
                            color: Colors.black.withOpacity(0.65),
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Accept a help request to start chatting.',
                          style: TextStyle(
                            color: Colors.black.withOpacity(0.35),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return ListView.separated(
                  padding: EdgeInsets.only(top: 24, bottom: navPad),
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    thickness: 1,
                    color: Colors.black.withOpacity(0.05),
                    indent: 82,
                  ),
                  itemBuilder: (context, i) {
                    final d = docs[i].data() as Map<String, dynamic>;
                    final names =
                        d['participantNames'] as Map<String, dynamic>? ?? {};
                    final participants =
                        (d['participants'] as List).cast<String>();
                    final otherUid = participants.firstWhere(
                      (id) => id != uid,
                      orElse: () => '',
                    );
                    final otherName = names[otherUid] as String? ?? 'User';
                    final lastMsg   = d['lastMessage'] as String? ?? '';
                    final ts        = d['lastMessageTime'] as Timestamp?;
                    final timeStr   =
                        ts != null ? _formatTime(ts.toDate()) : '';
                    final initials  = otherName.isNotEmpty
                        ? otherName[0].toUpperCase()
                        : 'U';
                    final avatarColor = _avatarColor(otherUid);

                    return InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ChatPage(
                            chatId: docs[i].id,
                            otherUserId: otherUid,
                            otherUserName: otherName,
                          ),
                        ),
                      ),
                      splashColor: _kAccent.withOpacity(0.08),
                      highlightColor: Colors.black.withOpacity(0.04),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // ── Avatar ──
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: avatarColor.withOpacity(0.18),
                                border: Border.all(
                                    color: avatarColor.withOpacity(0.45),
                                    width: 1.5),
                              ),
                              child: Center(
                                child: Text(
                                  initials,
                                  style: TextStyle(
                                    color: avatarColor,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                            // ── Name + preview ──
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          otherName,
                                          style: const TextStyle(
                                            color: Colors.black87,
                                            fontWeight: FontWeight.w600,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        timeStr,
                                        style: TextStyle(
                                          color: Colors.black.withOpacity(0.4),
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    lastMsg,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: Colors.black.withOpacity(0.45),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
        ),
    );
  }

  String _formatTime(DateTime dt) {
    final now  = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inDays == 0) {
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m';
    } else if (diff.inDays == 1) {
      return 'Yesterday';
    } else if (diff.inDays < 7) {
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return days[dt.weekday - 1];
    } else {
      return '${dt.day}/${dt.month}/${dt.year.toString().substring(2)}';
    }
  }

  Color _avatarColor(String uid) {
    final colors = [
      const Color(0xFF4F8EF7),
      const Color(0xFF34d399),
      _kAccent,
      const Color(0xFFf87171),
      const Color(0xFFa78bfa),
      const Color(0xFF38bdf8),
    ];
    return colors[uid.hashCode.abs() % colors.length];
  }
}
