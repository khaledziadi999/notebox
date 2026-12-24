import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../security/kill_switch_service.dart';
import '../security/vault_prefs.dart';
import 'decoy_chat_screen.dart';
import 'vault_auth_screen.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _searchCtrl = TextEditingController();
  List<LocalNote> _allNotes = [];
  List<LocalNote> _displayed = [];

  static const _pastels = [
    Color(0xFFEFF6FF),
    Color(0xFFECFDF5),
    Color(0xFFFEFCE8),
    Color(0xFFFFF1F2),
  ];

  @override
  void initState() {
    super.initState();
    KillSwitchService.setSecureScreen(false);
    _allNotes = VaultPrefs.getNotes();
    _displayed = List.from(_allNotes);
  }

  void _onSearchChanged(String raw) {
    final q = raw.trim();
    if (q.length >= 3) {
      if (VaultPrefs.verifySecretPin(q)) {
        _searchCtrl.clear();
        _filter('');
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const VaultAuthScreen()),
        ).then((_) => KillSwitchService.setSecureScreen(false));
        return;
      }
      if (VaultPrefs.verifyPanicPin(q)) {
        _searchCtrl.clear();
        _filter('');
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const DecoyChatScreen()),
        );
        return;
      }
    }
    _filter(q);
  }

  void _filter(String q) {
    setState(() {
      if (q.isEmpty) {
        _displayed = List.from(_allNotes);
      } else {
        _displayed = _allNotes
            .where((n) =>
                n.title.toLowerCase().contains(q.toLowerCase()) ||
                n.body.toLowerCase().contains(q.toLowerCase()))
            .toList();
      }
    });
  }

  Future<void> _showAddNoteDialog() async {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Note'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: titleCtrl, decoration: const InputDecoration(hintText: 'Title')),
            const SizedBox(height: 8),
            TextField(
              controller: bodyCtrl,
              maxLines: 3,
              decoration: const InputDecoration(hintText: 'Write your note...'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final t = titleCtrl.text.trim();
              final b = bodyCtrl.text.trim();
              if (t.isNotEmpty || b.isNotEmpty) {
                final note = LocalNote(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  title: t.isEmpty ? 'Untitled' : t,
                  body: b,
                  date: DateFormat('dd MMM, HH:mm').format(DateTime.now()),
                  colorIndex: _allNotes.length % 4,
                );
                _allNotes.insert(0, note);
                await VaultPrefs.saveNotes(_allNotes);
                _filter(_searchCtrl.text);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteNote(LocalNote note) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note'),
        content: Text("Delete '${note.title}'?"),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok == true) {
      _allNotes.removeWhere((n) => n.id == note.id);
      await VaultPrefs.saveNotes(_allNotes);
      _filter(_searchCtrl.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 14, 18, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('NoteBox', style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  Text('Study & Daily Notes', style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Container(
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 6, offset: Offset(0, 2))],
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: Color(0xFF64748B), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: _onSearchChanged,
                        decoration: const InputDecoration(
                          hintText: 'Search notes...',
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 88),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 0.92,
                ),
                itemCount: _displayed.length,
                itemBuilder: (_, idx) {
                  final note = _displayed[idx];
                  return GestureDetector(
                    onLongPress: () => _deleteNote(note),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: _pastels[note.colorIndex % _pastels.length],
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            note.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(
                              note.body,
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.35),
                            ),
                          ),
                          Text(note.date, style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        onPressed: _showAddNoteDialog,
        child: const Icon(Icons.add),
      ),
    );
  }
}
