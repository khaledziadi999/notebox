import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../security/kill_switch_service.dart';
import '../security/native_security_core.dart';
import '../security/panic_sensor.dart';

class ChatRoomScreen extends StatefulWidget {
  final String chatId;
  final String partnerName;

  const ChatRoomScreen({super.key, required this.chatId, required this.partnerName});

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _panicSensor = PanicSensor();
  String _myUid = '';
  String? _replyQuote;

  @override
  void initState() {
    super.initState();
    KillSwitchService.setSecureScreen(true);
    _myUid = FirebaseAuth.instance.currentUser?.uid ?? '';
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

  Future<void> _sendMessage() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();

    final payload = _replyQuote != null ? 'REPLY:$_replyQuote||MSG||$text' : text;
    setState(() => _replyQuote = null);

    final encrypted = NativeSecurityCore.encryptMessage(payload, widget.chatId);
    final now = DateTime.now().millisecondsSinceEpoch;

    final chatRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatId);
    await chatRef.collection('messages').add({
      'senderId': _myUid,
      'textEncrypted': encrypted,
      'timestamp': now,
    });
    await chatRef.update({
      'lastMessageEncrypted': encrypted,
      'updatedAt': now,
    });
  }

  Future<void> _clearAllMessages() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F2C34),
        title: const Text('Clear All Messages?', style: TextStyle(color: Colors.white)),
        content: const Text('Permanently delete all messages for both sides?', style: TextStyle(color: Color(0xFF8696A0))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF4D4F)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete All', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final ref = FirebaseFirestore.instance.collection('chats').doc(widget.chatId).collection('messages');
    final snap = await ref.get();
    final batch = FirebaseFirestore.instance.batch();
    for (final doc in snap.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
    await FirebaseFirestore.instance.collection('chats').doc(widget.chatId).update({'lastMessageEncrypted': ''});
  }

  void _showMsgOptions(ChatMessageModel msg, String cleanText) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1F2C34),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.reply, color: Color(0xFF00A884)),
              title: const Text('Reply', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _replyQuote = cleanText.length > 80 ? cleanText.substring(0, 80) : cleanText);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy, color: Color(0xFFE9EDEF)),
              title: const Text('Copy Message', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                Clipboard.setData(ClipboardData(text: cleanText));
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Color(0xFFFF4D4F)),
              title: const Text('Delete for Everyone', style: TextStyle(color: Color(0xFFFF4D4F))),
              onTap: () async {
                Navigator.pop(ctx);
                await FirebaseFirestore.instance
                    .collection('chats')
                    .doc(widget.chatId)
                    .collection('messages')
                    .doc(msg.id)
                    .delete();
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
    final dayFmt = DateFormat('dd MMM yyyy');
    final todayStr = dayFmt.format(DateTime.now());

    return Scaffold(
      backgroundColor: const Color(0xFF0B141A),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0B141A), Color(0xFF0E1A22), Color(0xFF091116)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Container(
                height: 62,
                color: const Color(0xFF1F2C34),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Color(0xFFE9EDEF)),
                      onPressed: () => Navigator.pop(context),
                    ),
                    Stack(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(colors: [Color(0xFF008069), Color(0xFF00A884)]),
                          ),
                          child: Text(
                            widget.partnerName.isNotEmpty ? widget.partnerName[0].toUpperCase() : 'P',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              color: const Color(0xFF25D366),
                              shape: BoxShape.circle,
                              border: Border.all(color: const Color(0xFF1F2C34), width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.partnerName, style: const TextStyle(color: Color(0xFFE9EDEF), fontSize: 16, fontWeight: FontWeight.bold)),
                          const Row(
                            children: [
                              Icon(Icons.lock, color: Color(0xFF00A884), size: 11),
                              SizedBox(width: 4),
                              Text('Online • C++ ChaCha20', style: TextStyle(color: Color(0xFF00A884), fontSize: 11)),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, color: Color(0xFFEF5350)),
                      onPressed: _clearAllMessages,
                    ),
                    IconButton(
                      icon: const Icon(Icons.power_settings_new, color: Color(0xFFFF4D4F)),
                      onPressed: () => KillSwitchService.confirmAndExecute(context),
                    ),
                  ],
                ),
              ),

              // Encryption Pill
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF182229),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF26353E)),
                  ),
                  child: const Text(
                    'End-to-End Encrypted with ChaCha20-HMAC256 (C++)',
                    style: TextStyle(color: Color(0xFF8696A0), fontSize: 11),
                  ),
                ),
              ),

              // Messages
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('chats')
                      .doc(widget.chatId)
                      .collection('messages')
                      .orderBy('timestamp', descending: false)
                      .snapshots(),
                  builder: (context, snap) {
                    if (!snap.hasData) return const SizedBox();
                    final msgs = snap.data!.docs
                        .map((d) => ChatMessageModel.fromMap(d.id, d.data() as Map<String, dynamic>))
                        .toList();

                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (_scrollCtrl.hasClients) {
                        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
                      }
                    });

                    return ListView.builder(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      itemCount: msgs.length,
                      itemBuilder: (_, idx) {
                        final msg = msgs[idx];
                        final isMe = msg.senderId == _myUid;
                        final decrypted = NativeSecurityCore.decryptMessage(msg.textEncrypted, widget.chatId);
                        final dt = DateTime.fromMillisecondsSinceEpoch(msg.timestamp);
                        final dayStr = dayFmt.format(dt);
                        final prevDayStr = idx > 0
                            ? dayFmt.format(DateTime.fromMillisecondsSinceEpoch(msgs[idx - 1].timestamp))
                            : '';
                        final showDate = idx == 0 || dayStr != prevDayStr;

                        String? quote;
                        String body = decrypted;
                        if (decrypted.startsWith('REPLY:') && decrypted.contains('||MSG||')) {
                          final parts = decrypted.substring(6).split('||MSG||');
                          quote = parts.first;
                          body = parts.sublist(1).join('||MSG||');
                        }

                        return Column(
                          children: [
                            if (showDate)
                              Container(
                                margin: const EdgeInsets.symmetric(vertical: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF182229),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  dayStr == todayStr ? 'Today' : dayStr,
                                  style: const TextStyle(color: Color(0xFF8696A0), fontSize: 11),
                                ),
                              ),
                            Align(
                              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                              child: GestureDetector(
                                onLongPress: () => _showMsgOptions(msg, body),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(vertical: 3),
                                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                                  constraints: const BoxConstraints(maxWidth: 285, minWidth: 92),
                                  decoration: BoxDecoration(
                                    color: isMe ? const Color(0xFF005C4B) : const Color(0xFF202C33),
                                    borderRadius: BorderRadius.only(
                                      topLeft: Radius.circular(isMe ? 18 : 4),
                                      topRight: Radius.circular(isMe ? 4 : 18),
                                      bottomLeft: const Radius.circular(18),
                                      bottomRight: const Radius.circular(18),
                                    ),
                                    border: Border.all(
                                      color: isMe ? const Color(0xFF0A7A65) : const Color(0xFF2C3B44),
                                      width: 0.6,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (quote != null)
                                        Container(
                                          margin: const EdgeInsets.only(bottom: 6),
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: Colors.black26,
                                            borderRadius: BorderRadius.circular(8),
                                            border: const Border(left: BorderSide(color: Color(0xFF00A884), width: 3)),
                                          ),
                                          child: Text(
                                            quote,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: Color(0xFFCBD5E1), fontSize: 12),
                                          ),
                                        ),
                                      Text(body, style: const TextStyle(color: Color(0xFFE9EDEF), fontSize: 15, height: 1.3)),
                                      const SizedBox(height: 3),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(timeFmt.format(dt), style: const TextStyle(color: Color(0xFFA3B3BC), fontSize: 10)),
                                          if (isMe) ...[
                                            const SizedBox(width: 4),
                                            const Text('✓✓', style: TextStyle(color: Color(0xFF53BDEB), fontSize: 11, fontWeight: FontWeight.bold)),
                                          ],
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    );
                  },
                ),
              ),

              // Reply Preview Bar
              if (_replyQuote != null)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF19262E),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF273842)),
                  ),
                  child: Row(
                    children: [
                      Container(width: 4, height: 32, color: const Color(0xFF00A884)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Replying to message', style: TextStyle(color: Color(0xFF00A884), fontSize: 11, fontWeight: FontWeight.bold)),
                            Text(_replyQuote!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF8696A0), fontSize: 13)),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF8696A0), size: 20),
                        onPressed: () => setState(() => _replyQuote = null),
                      ),
                    ],
                  ),
                ),

              // Input Bar
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: const Color(0xFF222F37),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: const Color(0xFF2E3F48)),
                        ),
                        child: TextField(
                          controller: _msgCtrl,
                          maxLines: 4,
                          minLines: 1,
                          style: const TextStyle(color: Color(0xFFE9EDEF), fontSize: 15),
                          decoration: const InputDecoration(
                            hintText: 'Message',
                            hintStyle: TextStyle(color: Color(0xFF8696A0)),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: _sendMessage,
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: [Color(0xFF00A884), Color(0xFF00C49A)]),
                        ),
                        child: const Icon(Icons.send, color: Colors.white, size: 22),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
