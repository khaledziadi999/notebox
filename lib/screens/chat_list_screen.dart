import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../security/kill_switch_service.dart';
import '../security/native_security_core.dart';
import '../security/panic_sensor.dart';
import '../security/vault_prefs.dart';
import 'chat_room_screen.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final _searchCtrl = TextEditingController();
  final _panicSensor = PanicSensor();
  String _myUid = '';
  String _myNickname = 'Me';
  String _myCode = '...';
  bool _recentOnly = false;

  @override
  void initState() {
    super.initState();
    KillSwitchService.setSecureScreen(true);
    _myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _loadProfile();
    _panicSensor.start(() {
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    });
  }

  @override
  void dispose() {
    _panicSensor.stop();
    NativeSecurityCore.zeroizeSession();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    if (_myUid.isEmpty) return;
    final doc = await FirebaseFirestore.instance.collection('users').doc(_myUid).get();
    if (doc.exists && mounted) {
      setState(() {
        _myCode = (doc.data()?['pairingCode'] ?? 'N/A').toString();
        _myNickname = (doc.data()?['nickname'] ?? 'Me').toString();
      });
    }
  }

  Future<void> _pairPartnerDialog() async {
    final codeCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F2C34),
        title: const Text('Connect Private Partner', style: TextStyle(color: Color(0xFFE9EDEF))),
        content: TextField(
          controller: codeCtrl,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(color: Color(0xFFE9EDEF)),
          decoration: const InputDecoration(
            hintText: 'Enter 6-character Partner Code',
            hintStyle: TextStyle(color: Color(0xFF8696A0)),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00A884)),
            onPressed: () async {
              final code = codeCtrl.text.trim().toUpperCase();
              if (code.isEmpty) return;
              final snap = await FirebaseFirestore.instance
                  .collection('users')
                  .where('pairingCode', isEqualTo: code)
                  .get();
              if (snap.docs.isEmpty) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code not found')));
                }
                return;
              }
              final partnerDoc = snap.docs.first;
              final partnerUid = partnerDoc.id;
              if (partnerUid == _myUid) return;
              final partnerNick = (partnerDoc.data()['nickname'] ?? 'Partner').toString();
              final chatId = (_myUid.compareTo(partnerUid) < 0)
                  ? '${_myUid}_$partnerUid'
                  : '${partnerUid}_$_myUid';
              await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
                'participants': [_myUid, partnerUid],
                'participantNames': {_myUid: _myNickname, partnerUid: partnerNick},
                'lastMessageEncrypted': '',
                'updatedAt': DateTime.now().millisecondsSinceEpoch,
              });
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Connect', style: TextStyle(color: Color(0xFF0B141A))),
          ),
        ],
      ),
    );
  }

  void _showSecurityAudit() {
    final warnings = NativeSecurityCore.getEnvironmentWarnings();
    final engine = NativeSecurityCore.isNativeLoaded ? 'C++17 Native FFI (ACTIVE)' : 'ChaCha20-HMAC256 Engine';
    final msg = warnings.isEmpty
        ? 'Engine: $engine\nEncryption: ChaCha20 + HMAC-SHA256\nRAM Zeroization: ENABLED\nDevice Status: CLEAN (No Root/Jailbreak/Frida)'
        : 'Engine: $engine\nWarnings:\n- ${warnings.join("\n- ")}';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F2C34),
        title: const Text('Security Audit', style: TextStyle(color: Color(0xFF00A884))),
        content: Text(msg, style: const TextStyle(color: Color(0xFFE9EDEF))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK')),
        ],
      ),
    );
  }

  Future<void> _changePinDialog({required bool isPanic}) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F2C34),
        title: Text(isPanic ? 'Change Panic Code' : 'Change Secret Code', style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(hintText: 'Minimum 3 characters', hintStyle: TextStyle(color: Colors.grey)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF00A884)),
            onPressed: () async {
              final pin = ctrl.text.trim();
              if (pin.length >= 3) {
                if (isPanic) {
                  await VaultPrefs.setPanicPin(pin);
                } else {
                  await VaultPrefs.setSecretPin(pin);
                }
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Code updated & hashed')));
                }
              }
            },
            child: const Text('Save', style: TextStyle(color: Color(0xFF0B141A))),
          ),
        ],
      ),
    );
  }

  void _showSettingsSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F2C34),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.key, color: Color(0xFF00A884)),
              title: const Text('Change Secret Entry Code', style: TextStyle(color: Colors.white)),
              onTap: () { Navigator.pop(ctx); _changePinDialog(isPanic: false); },
            ),
            ListTile(
              leading: const Icon(Icons.shield_outlined, color: Color(0xFFFFA726)),
              title: const Text('Change Panic Decoy Code', style: TextStyle(color: Colors.white)),
              onTap: () { Navigator.pop(ctx); _changePinDialog(isPanic: true); },
            ),
            ListTile(
              leading: const Icon(Icons.power_settings_new, color: Color(0xFFFF4D4F)),
              title: const Text('EMERGENCY KILL SWITCH', style: TextStyle(color: Color(0xFFFF4D4F), fontWeight: FontWeight.bold)),
              onTap: () { Navigator.pop(ctx); KillSwitchService.confirmAndExecute(context); },
            ),
            ListTile(
              leading: const Icon(Icons.logout, color: Color(0xFF8696A0)),
              title: const Text('Sign Out of Vault', style: TextStyle(color: Color(0xFFE9EDEF))),
              onTap: () async {
                Navigator.pop(ctx);
                NativeSecurityCore.zeroizeSession();
                await FirebaseAuth.instance.signOut();
                if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timeFmt = DateFormat('HH:mm');
    final query = _searchCtrl.text.trim().toLowerCase();
    final oneDayAgo = DateTime.now().millisecondsSinceEpoch - 86400000;

    return Scaffold(
      backgroundColor: const Color(0xFF0B141A),
      body: SafeArea(
        child: Column(
          children: [
            // Top Bar
            Container(
              height: 60,
              color: const Color(0xFF1F2C34),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Private Space', style: TextStyle(color: Color(0xFFE9EDEF), fontSize: 22, fontWeight: FontWeight.bold)),
                  ),
                  GestureDetector(
                    onTap: () => KillSwitchService.confirmAndExecute(context),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF331A1D),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: const Color(0xFFFF4D4F)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.power_settings_new, color: Color(0xFFFF4D4F), size: 15),
                          SizedBox(width: 4),
                          Text('KILL', style: TextStyle(color: Color(0xFFFF4D4F), fontSize: 11, fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    icon: const Icon(Icons.settings, color: Color(0xFFE9EDEF)),
                    onPressed: _showSettingsSheet,
                  ),
                ],
              ),
            ),

            // Search Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFF162127),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFF22313A)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Color(0xFF8696A0), size: 19),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(color: Color(0xFFE9EDEF), fontSize: 14),
                        decoration: const InputDecoration(
                          hintText: 'Search private chats...',
                          hintStyle: TextStyle(color: Color(0xFF8696A0)),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Filter Chips + Pairing Code Pill
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  _chip('All', !_recentOnly, () => setState(() => _recentOnly = false)),
                  const SizedBox(width: 8),
                  _chip('Recent', _recentOnly, () => setState(() => _recentOnly = true)),
                  const Spacer(),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: _myCode));
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Code copied: $_myCode')));
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF132A26),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF1F4D44)),
                      ),
                      child: Row(
                        children: [
                          Text('CODE: $_myCode', style: const TextStyle(color: Color(0xFF00A884), fontSize: 12, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 5),
                          const Icon(Icons.copy, color: Color(0xFF00A884), size: 14),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Chat List Stream
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('chats')
                    .where('participants', arrayContains: _myUid)
                    .snapshots(),
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return const Center(child: CircularProgressIndicator(color: Color(0xFF00A884)));
                  }
                  final rooms = snap.data!.docs
                      .map((d) => ChatRoomModel.fromMap(d.id, d.data() as Map<String, dynamic>))
                      .where((r) {
                        if (_recentOnly && r.updatedAt < oneDayAgo) return false;
                        final name = r.participantNames.entries
                            .firstWhere((e) => e.key != _myUid, orElse: () => const MapEntry('', 'Partner'))
                            .value;
                        return query.isEmpty || name.toLowerCase().contains(query);
                      })
                      .toList()
                    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

                  if (rooms.isEmpty) {
                    return const Center(
                      child: Text(
                        'No private chats yet.\nTap + to connect with your partner.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF8696A0)),
                      ),
                    );
                  }

                  return ListView.separated(
                    itemCount: rooms.length,
                    separatorBuilder: (_, __) => const Divider(color: Color(0xFF1D282F), height: 1, indent: 80),
                    itemBuilder: (_, i) {
                      final room = rooms[i];
                      final partnerName = room.participantNames.entries
                          .firstWhere((e) => e.key != _myUid, orElse: () => const MapEntry('', 'Partner'))
                          .value;
                      var preview = room.lastMessageEncrypted.isEmpty
                          ? 'Tap to start encrypted chat...'
                          : NativeSecurityCore.decryptMessage(room.lastMessageEncrypted, room.id);
                      if (preview.contains('||MSG||')) {
                        preview = preview.split('||MSG||').last;
                      }
                      final timeText = room.updatedAt > 0
                          ? timeFmt.format(DateTime.fromMillisecondsSinceEpoch(room.updatedAt))
                          : '';
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        leading: Stack(
                          children: [
                            Container(
                              width: 50,
                              height: 50,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(colors: [Color(0xFF008069), Color(0xFF00A884)]),
                              ),
                              child: Text(
                                partnerName.isNotEmpty ? partnerName[0].toUpperCase() : 'P',
                                style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                              ),
                            ),
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                width: 13,
                                height: 13,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF25D366),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: const Color(0xFF0B141A), width: 2),
                                ),
                              ),
                            ),
                          ],
                        ),
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(partnerName, style: const TextStyle(color: Color(0xFFE9EDEF), fontWeight: FontWeight.bold)),
                            ),
                            Text(timeText, style: const TextStyle(color: Color(0xFF00A884), fontSize: 11)),
                          ],
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF8696A0))),
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => ChatRoomScreen(chatId: room.id, partnerName: partnerName)),
                        ),
                      );
                    },
                  );
                },
              ),
            ),

            // Bottom Navigation Bar
            Container(
              height: 58,
              color: const Color(0xFF1F2C34),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _navItem(Icons.chat_bubble, 'Chats', true, () {}),
                  _navItem(Icons.verified_user_outlined, 'C++ Audit', false, _showSecurityAudit),
                  _navItem(Icons.lock_outline, 'Hide Now', false, () {
                    NativeSecurityCore.zeroizeSession();
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 58),
        child: FloatingActionButton(
          backgroundColor: const Color(0xFF00A884),
          foregroundColor: const Color(0xFF0B141A),
          onPressed: _pairPartnerDialog,
          child: const Icon(Icons.add),
        ),
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF0A332C) : const Color(0xFF1D2A32),
          borderRadius: BorderRadius.circular(18),
          border: selected ? Border.all(color: const Color(0xFF00A884)) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? const Color(0xFF00A884) : const Color(0xFF8696A0),
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, bool active, VoidCallback onTap) {
    final c = active ? const Color(0xFF00A884) : const Color(0xFF8696A0);
    return InkWell(
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: c, fontSize: 11, fontWeight: active ? FontWeight.bold : FontWeight.normal)),
        ],
      ),
    );
  }
}
