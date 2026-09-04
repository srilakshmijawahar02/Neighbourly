import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../chat/chat_page.dart';

const _kPrimary = Color(0xFFf29a36);
const _kCard = Color(0xFFFFFFFF);
const _kBorder = Color(0xFFE0E0E0);

String _chatIdBuy(String a, String b) =>
    a.compareTo(b) < 0 ? '${a}_$b' : '${b}_$a';

class BuyPage extends StatelessWidget {
  const BuyPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: _BrowseItemsView()),
    );
  }
}

class _BrowseItemsView extends StatefulWidget {
  const _BrowseItemsView();

  @override
  State<_BrowseItemsView> createState() => _BrowseItemsViewState();
}

class _BrowseItemsViewState extends State<_BrowseItemsView> {
  String _selectedCategory = 'All';
  late Stream<QuerySnapshot> _stream;

  // Single where clause — no composite index needed.
  // Category filter + sorting are done client-side.
  Stream<QuerySnapshot> _buildStream() {
    return FirebaseFirestore.instance
        .collection('marketplace')
        .where('status', isEqualTo: 'active')
        .snapshots();
  }

  @override
  void initState() {
    super.initState();
    _stream = _buildStream();
  }

  final List<Map<String, dynamic>> _categories = [
    {'label': 'All', 'icon': null},
    {'label': 'Electronics', 'icon': Icons.devices_outlined},
    {'label': 'Furniture', 'icon': Icons.chair_outlined},
    {'label': 'Clothing', 'icon': Icons.checkroom_outlined},
    {'label': 'Books', 'icon': Icons.menu_book_outlined},
    {'label': 'Sports', 'icon': Icons.sports_basketball_outlined},
    {'label': 'Other', 'icon': Icons.category_outlined},
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Category filter chips
        SizedBox(
          height: 58,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            itemCount: _categories.length,
            itemBuilder: (context, index) {
              final cat = _categories[index];
              final label = cat['label'] as String;
              final icon = cat['icon'] as IconData?;
              final isSelected = label == _selectedCategory;
              return GestureDetector(
                onTap: () => setState(() {
                  _selectedCategory = label;
                  _stream = _buildStream();
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 0),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? _kPrimary
                        : _kPrimary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isSelected
                          ? _kPrimary
                          : _kPrimary.withOpacity(0.08),
                    ),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: _kPrimary.withOpacity(0.2),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            )
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(
                          icon,
                          size: 15,
                          color: isSelected
                              ? Colors.white
                              : Colors.grey[700],
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isSelected ? Colors.white : Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // Feed
        Expanded(
          child: StreamBuilder<QuerySnapshot>(
            stream: _stream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Error loading items',
                    style: TextStyle(
                        color: Colors.grey[600], fontSize: 16),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                    child: CircularProgressIndicator(color: _kPrimary));
              }
              // Filter by category client-side, then sort by createdAt descending.
              var docs = snapshot.data?.docs ?? [];
              if (_selectedCategory != 'All') {
                docs = docs.where((d) {
                  final data = d.data() as Map<String, dynamic>;
                  return data['category'] == _selectedCategory;
                }).toList();
              }
              docs.sort((a, b) {
                final aTime = (a.data() as Map<String, dynamic>)['createdAt'];
                final bTime = (b.data() as Map<String, dynamic>)['createdAt'];
                if (aTime == null && bTime == null) return 0;
                if (aTime == null) return 1;
                if (bTime == null) return -1;
                return (bTime as Timestamp).compareTo(aTime as Timestamp);
              });
              if (docs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.shopping_bag_outlined,
                          size: 64,
                          color: _kPrimary.withOpacity(0.4)),
                      const SizedBox(height: 16),
                      Text(
                        'No items found',
                        style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 16),
                      ),
                    ],
                  ),
                );
              }
              return ListView.builder(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: docs.length,
                itemBuilder: (context, index) {
                  final doc = docs[index];
                  final d = doc.data() as Map<String, dynamic>;
                  final myUid =
                      FirebaseAuth.instance.currentUser?.uid ?? '';
                  final sellerUid = d['uid'] as String? ?? '';
                  final isMine = sellerUid == myUid;
                  return _ItemCard(
                    data: d,
                    isMine: isMine,
                    myUid: myUid,
                    sellerUid: sellerUid,
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ItemCard extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool isMine;
  final String myUid;
  final String sellerUid;

  const _ItemCard({
    required this.data,
    required this.isMine,
    required this.myUid,
    required this.sellerUid,
  });

  @override
  Widget build(BuildContext context) {
    final name = data['name'] as String? ?? 'Item';
    final description = data['description'] as String? ?? '';
    final category = data['category'] as String? ?? '';
    final price = data['price'];
    final username = data['username'] as String? ?? '';
    final imageUrl = data['imageUrl'] as String?;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.15),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image with badges
          if (imageUrl != null)
            Stack(
              children: [
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _placeholder(),
                  ),
                ),
                // Karma badge top-left
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Color(0xFFEEEEEE),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: Colors.grey.withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.star_rounded,
                            size: 14, color: _kPrimary),
                        const SizedBox(width: 4),
                        Text(
                          '₹$price',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          else
            _placeholder(aspectRatio: true),

          // Content
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title + category tag
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (category.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _kPrimary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: _kPrimary.withOpacity(0.25)),
                        ),
                        child: Text(
                          category,
                          style: const TextStyle(
                            color: _kPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey[600],
                      height: 1.4,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 12),
                // Seller row + action button
                Row(
                  children: [
                    // Avatar circle
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _kPrimary.withOpacity(0.15),
                        border: Border.all(
                            color: _kPrimary.withOpacity(0.3),
                            width: 1.5),
                      ),
                      child: Center(
                        child: Text(
                          username.isNotEmpty
                              ? username[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: _kPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      username,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey[600],
                      ),
                    ),
                    const Spacer(),
                    if (!isMine)
                      GestureDetector(
                        onTap: () => _contactSeller(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 20, vertical: 9),
                          decoration: BoxDecoration(
                            color: _kPrimary,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(
                                color: _kPrimary.withOpacity(0.2),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: const Text(
                            'Contact Seller',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder({bool aspectRatio = false}) {
    final child = Container(
      color: _kPrimary.withOpacity(0.05),
      child: Center(
        child: Icon(Icons.image_outlined,
            size: 48, color: _kPrimary.withOpacity(0.25)),
      ),
    );
    return aspectRatio
        ? AspectRatio(aspectRatio: 16 / 9, child: child)
        : child;
  }

  Future<void> _contactSeller(BuildContext context) async {
    final chatId = _chatIdBuy(myUid, sellerUid);
    final chatRef =
        FirebaseFirestore.instance.collection('chats').doc(chatId);
    final snap = await chatRef.get();
    if (!snap.exists) {
      final myProfile = await FirebaseFirestore.instance
          .collection('users')
          .doc(myUid)
          .get();
      final myName =
          myProfile.data()?['username'] as String? ?? 'User';
      await chatRef.set({
        'participants': [myUid, sellerUid],
        'participantNames': {
          myUid: myName,
          sellerUid: data['username'] ?? 'Seller',
        },
        'lastMessage': '',
        'lastMessageTime': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    if (context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(
            chatId: chatId,
            otherUserId: sellerUid,
            otherUserName: data['username'] as String? ?? 'Seller',
          ),
        ),
      );
    }
  }
}



