import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';

// ─── Constants ───────────────────────────────────────────────────────────────
const _kBg     = Color(0xFFFFF8F2);
const _kCard   = Color(0xFFF5EDE0);
const _kAccent = Color(0xFFf29a36);
const _kAccent2 = Color(0xFFfbbf24);

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  bool _uploading = false;

  // ── Photo upload ─────────────────────────────────────────────────────────
  Future<void> _pickPhoto() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (file == null) return;
    if (!mounted) return;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: _kCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.file(File(file.path), height: 200, width: double.infinity, fit: BoxFit.cover),
          ),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, false),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF1C0F00), side: BorderSide(color: Colors.black.withOpacity(0.1)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _kAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: const Text('Use Photo', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ]),
      ),
    );

    if (confirmed != true) return;
    await _uploadPhoto(File(file.path));
  }

  Future<void> _uploadPhoto(File f) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    setState(() => _uploading = true);
    try {
      final ref = FirebaseStorage.instance
          .ref('profile_photos/$uid/${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putFile(f);
      final url = await ref.getDownloadURL();
      await FirebaseFirestore.instance.collection('users').doc(uid)
          .update({'profilePhotoUrl': url});
      if (mounted) _snack('Photo updated!', isError: false);
    } catch (e) {
      if (mounted) _snack('Upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  // ── Edit sheet ───────────────────────────────────────────────────────────
  void _editSheet(BuildContext ctx, String uid, Map<String, dynamic> data) {
    final nameCtrl    = TextEditingController(text: data['username'] ?? '');
    final phoneCtrl   = TextEditingController(text: data['phone'] ?? '');
    final addressCtrl = TextEditingController(text: data['address'] ?? '');
    bool saving = false;

    showModalBottomSheet(
      context: ctx,
      isScrollControlled: true,
      backgroundColor: _kCard,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSt) => Padding(
          padding: EdgeInsets.only(
            left: 24, right: 24, top: 24,
            bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // Handle
            Center(child: Container(
              width: 40, height: 4,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.1), borderRadius: BorderRadius.circular(2)),
            )),
            const SizedBox(height: 20),
            const Text('Edit Profile', style: TextStyle(color: Color(0xFF1C0F00), fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 20),
            _DarkField(ctrl: nameCtrl,    label: 'Name',    icon: Icons.person_outline),
            const SizedBox(height: 12),
            _DarkField(ctrl: phoneCtrl,   label: 'Phone',   icon: Icons.phone_outlined, keyboardType: TextInputType.phone),
            const SizedBox(height: 12),
            _DarkField(ctrl: addressCtrl, label: 'Address', icon: Icons.location_on_outlined),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: saving ? null : () async {
                setSt(() => saving = true);
                try {
                  await FirebaseFirestore.instance.collection('users').doc(uid).update({
                    'username': nameCtrl.text.trim(),
                    'phone':    phoneCtrl.text.trim(),
                    'address':  addressCtrl.text.trim(),
                    'updated_at': FieldValue.serverTimestamp(),
                  });
                  await FirebaseAuth.instance.currentUser?.updateDisplayName(nameCtrl.text.trim());
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  if (mounted) _snack('Profile updated!', isError: false);
                } catch (e) {
                  setSt(() => saving = false);
                  if (mounted) _snack('Error: $e');
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _kAccent, foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: saving
                  ? const SizedBox(width: 20, height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
            ),
          ]),
        ),
      ),
    );
  }

  void _snack(String msg, {bool isError = true}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const SafeArea(
        child: ColoredBox(color: _kBg,
          child: Center(child: Text('Not logged in', style: TextStyle(color: Color(0xFF1C0F00))))),
      );
    }

    final navPad = 80.0 + MediaQuery.of(context).padding.bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: SizedBox.expand(
        child: SafeArea(
          child: ColoredBox(
            color: _kBg,
            child: StreamBuilder<DocumentSnapshot>(
              stream: FirebaseFirestore.instance.collection('users').doc(user.uid).snapshots(),
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: _kAccent));
                }
                if (!snap.hasData || !snap.data!.exists) {
                  return const Center(child: Text('Profile not found', style: TextStyle(color: Color(0xFF1C0F00))));
                }

                final d          = snap.data!.data() as Map<String, dynamic>;
                final username   = d['username'] as String? ?? 'Neighbour';
                final email      = d['email']    as String? ?? user.email ?? '';
                final phone      = d['phone']    as String? ?? '—';
                final address    = d['address']  as String? ?? '—';
                final photoUrl   = d['profilePhotoUrl'] as String?;
                final karma      = (d['karma_score']  ?? 0.0).toDouble();
                final helped     = (d['times_helped'] ?? 0).toInt();
                final asked      = (d['times_asked']  ?? 0).toInt();
                final createdAt  = d['created_at'] as Timestamp?;
                final memberSince = createdAt != null
                    ? '${_monthName(createdAt.toDate().month)} ${createdAt.toDate().year}'
                    : 'Recently';

                final initials = username.trim().split(' ')
                    .where((e) => e.isNotEmpty).map((e) => e[0]).take(2).join().toUpperCase();

                return LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(20, 16, 20, navPad + 16),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: constraints.maxHeight - navPad - 16),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Hero header ──────────────────────────────────
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFFFEDD5), Color(0xFFFFF3E0)],
                                begin: Alignment.topLeft, end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: _kAccent.withOpacity(0.25)),
                              boxShadow: [BoxShadow(color: _kAccent.withOpacity(0.1), blurRadius: 24, offset: const Offset(0, 8))],
                            ),
                            child: Column(children: [
                              // Avatar
                              GestureDetector(
                                onTap: _uploading ? null : _pickPhoto,
                                child: Stack(alignment: Alignment.bottomRight, children: [
                                  Container(
                                    width: 70, height: 70,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(color: _kAccent.withOpacity(0.6), width: 2.5),
                                      boxShadow: [BoxShadow(color: _kAccent.withOpacity(0.25), blurRadius: 20)],
                                    ),
                                    child: ClipOval(
                                      child: photoUrl != null && photoUrl.isNotEmpty
                                          ? Image.network(photoUrl, fit: BoxFit.cover,
                                              loadingBuilder: (_, child, progress) =>
                                                  progress == null ? child
                                                      : Container(color: _kCard,
                                                          child: const Center(child: CircularProgressIndicator(color: _kAccent, strokeWidth: 2))),
                                            )
                                          : Container(
                                              color: _kAccent.withOpacity(0.2),
                                              child: Center(child: Text(initials,
                                                style: const TextStyle(color: _kAccent, fontSize: 28, fontWeight: FontWeight.w800))),
                                            ),
                                    ),
                                  ),
                                  if (_uploading)
                                    Container(
                                      width: 70, height: 70,
                                      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withOpacity(0.5)),
                                      child: const Center(child: CircularProgressIndicator(color: _kAccent, strokeWidth: 2)),
                                    ),
                                  Container(
                                    width: 28, height: 28,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle, color: _kAccent,
                                      border: Border.all(color: _kBg, width: 2),
                                    ),
                                    child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 14),
                                  ),
                                ]),
                              ),
                              const SizedBox(height: 10),
                              Text(username,
                                style: const TextStyle(color: Color(0xFF1C0F00), fontSize: 19, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 3),
                              Text(email,
                                style: const TextStyle(color: Color(0xFF7A5A30), fontSize: 12)),
                              const SizedBox(height: 3),
                              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                const Icon(Icons.calendar_today_outlined, size: 12, color: Color(0xFF7A5A30)),
                                const SizedBox(width: 4),
                                Text('Member since $memberSince',
                                  style: const TextStyle(color: Color(0xFF7A5A30), fontSize: 12)),
                              ]),
                            ]),
                          ),

                          const SizedBox(height: 14),

                          // ── Karma / stats row ────────────────────────────
                          Row(children: [
                            Expanded(child: _StatCard(
                              label: 'Karma Score',
                              value: karma.toStringAsFixed(1),
                              icon: Icons.star_rounded,
                              color: _kAccent2,
                              sub: _starBar(karma),
                            )),
                            const SizedBox(width: 12),
                            Expanded(child: _StatCard(
                              label: 'Times Helped',
                              value: '$helped',
                              icon: Icons.handshake_outlined,
                              color: const Color(0xFF34d399),
                            )),
                            const SizedBox(width: 12),
                            Expanded(child: _StatCard(
                              label: 'Times Asked',
                              value: '$asked',
                              icon: Icons.help_outline_rounded,
                              color: const Color(0xFF60a5fa),
                            )),
                          ]),

                          const SizedBox(height: 14),

                          // ── Contact info card ────────────────────────────
                          _InfoCard(children: [
                            _InfoRow(icon: Icons.phone_outlined,       label: 'Phone',   value: phone),
                            const _Divider(),
                            _InfoRow(icon: Icons.location_on_outlined, label: 'Address', value: address),
                            const _Divider(),
                            _InfoRow(icon: Icons.email_outlined,       label: 'Email',   value: email),
                          ]),

                          const SizedBox(height: 14),

                          // ── Edit button ──────────────────────────────────
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () => _editSheet(context, user.uid, d),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Edit Profile', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _kCard,
                                foregroundColor: _kAccent,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(color: _kAccent.withOpacity(0.4)),
                                ),
                                elevation: 0,
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // ── Logout button ────────────────────────────────
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton.icon(
                              onPressed: () async {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (_) => AlertDialog(
                                    backgroundColor: _kCard,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                    title: const Text('Log out?',
                                        style: TextStyle(color: Color(0xFF1C0F00), fontWeight: FontWeight.w700)),
                                    content: const Text('Are you sure you want to log out?',
                                        style: TextStyle(color: Color(0xFF7A5A30))),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context, false),
                                        child: const Text('Cancel', style: TextStyle(color: Color(0xFF7A5A30))),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.pop(context, true),
                                        child: const Text('Log out',
                                            style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed == true) {
                                  await FirebaseAuth.instance.signOut();
                                  if (context.mounted) {
                                    Navigator.of(context).pushNamedAndRemoveUntil('/login', (_) => false);
                                  }
                                }
                              },
                              icon: const Icon(Icons.logout_rounded, size: 18),
                              label: const Text('Log Out', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.withOpacity(0.12),
                                foregroundColor: Colors.red,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(color: Colors.red.withOpacity(0.35)),
                                ),
                                elevation: 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _starBar(double score) {
    return Row(mainAxisSize: MainAxisSize.min, children: List.generate(5, (i) {
      if (i < score.floor()) return const Icon(Icons.star_rounded, color: _kAccent2, size: 14);
      if (i < score && (score - i) >= 0.5) return const Icon(Icons.star_half_rounded, color: _kAccent2, size: 14);
      return Icon(Icons.star_outline_rounded, color: _kAccent2.withOpacity(0.3), size: 14);
    }));
  }

  String _monthName(int m) => const [
    '', 'Jan','Feb','Mar','Apr','May','Jun',
    'Jul','Aug','Sep','Oct','Nov','Dec'
  ][m];
}

// ─── Reusable sub-widgets ───────────────────────────────────────────────────

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Widget? sub;
  const _StatCard({required this.label, required this.value, required this.icon, required this.color, this.sub});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.2)),
        boxShadow: [BoxShadow(color: color.withOpacity(0.1), blurRadius: 12)],
      ),
      child: Column(children: [
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color.withOpacity(0.15)),
          child: Icon(icon, color: color, size: 18),
        ),
        const SizedBox(height: 6),
        Text(value, style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 1),
        if (sub != null) sub!,
        const SizedBox(height: 1),
        Text(label, textAlign: TextAlign.center,
          style: const TextStyle(color: Color(0xFF7A5A30), fontSize: 9, fontWeight: FontWeight.w500)),
      ]),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final List<Widget> children;
  const _InfoCard({required this.children});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: _kCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.black.withOpacity(0.06)),
      ),
      child: Column(children: children),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  const _InfoRow({required this.icon, required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
            color: _kAccent.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: _kAccent, size: 18),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Color(0xFF7A5A30), fontSize: 11, fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(color: Color(0xFF1C0F00), fontSize: 14, fontWeight: FontWeight.w500)),
        ])),
      ]),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, indent: 18, endIndent: 18, color: Colors.black.withOpacity(0.06));
}

class _DarkField extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final IconData icon;
  final TextInputType? keyboardType;
  const _DarkField({required this.ctrl, required this.label, required this.icon, this.keyboardType});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: ctrl,
      keyboardType: keyboardType,
      style: const TextStyle(color: Color(0xFF1C0F00), fontSize: 15),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Color(0xFF7A5A30)),
        prefixIcon: Icon(icon, color: _kAccent, size: 20),
        filled: true,
        fillColor: _kBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.black.withOpacity(0.1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.black.withOpacity(0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _kAccent, width: 1.5),
        ),
      ),
    );
  }
}