import 'package:flutter/material.dart';

class DecoyChatScreen extends StatelessWidget {
  const DecoyChatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFECE5DD),
      appBar: AppBar(
        backgroundColor: const Color(0xFF075E54),
        foregroundColor: Colors.white,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Study Group - Math & Physics', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text('Sara, Amina, You', style: TextStyle(fontSize: 11, color: Color(0xFFD1FAE5))),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _bubble('Sara: Did you finish Chapter 4 exercises? The teacher said we have a quiz tomorrow morning.', false),
          _bubble('Yes almost done! I am reviewing the summary notes right now.', true),
          _bubble('Amina: Great, please send the PDF when you finish. Good luck everyone!', false),
        ],
      ),
    );
  }

  Widget _bubble(String text, bool isMe) {
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 280),
        decoration: BoxDecoration(
          color: isMe ? const Color(0xFFD9FDD3) : Colors.white,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(text, style: const TextStyle(color: Color(0xFF111827), fontSize: 14)),
      ),
    );
  }
}
