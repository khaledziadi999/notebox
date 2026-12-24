import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../security/kill_switch_service.dart';
import '../security/native_security_core.dart';
import '../security/panic_sensor.dart';
import 'chat_list_screen.dart';

class VaultAuthScreen extends StatefulWidget {
  const VaultAuthScreen({super.key});

  @override
  State<VaultAuthScreen> createState() => _VaultAuthScreenState();
}

class _VaultAuthScreenState extends State<VaultAuthScreen> {
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _nickCtrl = TextEditingController();
  final _panicSensor = PanicSensor();
  bool _isRegister = false;
  bool _loading = false;
  bool _obscure = true;

  @override
  void initState() {
    super.initState();
    KillSwitchService.setSecureScreen(true);
    if (FirebaseAuth.instance.currentUser != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _goToChats());
      return;
    }
    _panicSensor.start(() {
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    });
  }

  @override
  void dispose() {
    _panicSensor.stop();
    super.dispose();
  }

  void _goToChats() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const ChatListScreen()),
    );
  }

  String _genPairingCode() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
  }

  Future<void> _submit() async {
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text.trim();
    if (email.isEmpty || pass.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid email & password (6+ chars)')),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      if (!_isRegister) {
        await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: pass);
      } else {
        final nick = _nickCtrl.text.trim().isEmpty ? 'User' : _nickCtrl.text.trim();
        final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email, password: pass);
        final uid = cred.user!.uid;
        await FirebaseFirestore.instance.collection('users').doc(uid).set({
          'uid': uid,
          'nickname': nick,
          'pairingCode': _genPairingCode(),
        });
      }
      if (mounted) _goToChats();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final warnings = NativeSecurityCore.getEnvironmentWarnings();
    final clean = warnings.isEmpty;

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
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: const Color(0xFF132A26),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFF1F4D44)),
                    ),
                    child: const Icon(Icons.verified_user, color: Color(0xFF00A884), size: 36),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Private Vault',
                    style: TextStyle(color: Color(0xFFE9EDEF), fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF132A26),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: clean ? const Color(0xFF00A884) : const Color(0xFFFFA726)),
                    ),
                    child: Text(
                      clean
                          ? 'Native C++17 E2EE • Environment Clean'
                          : 'Alert: ${warnings.join(", ")}',
                      style: TextStyle(
                        color: clean ? const Color(0xFF00A884) : const Color(0xFFFFA726),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFF162127),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: const Color(0xFF24343D)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          height: 44,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0E181F),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _isRegister = false),
                                  child: Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: !_isRegister ? const Color(0xFF00A884) : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'Sign In',
                                      style: TextStyle(
                                        color: !_isRegister ? const Color(0xFF0B141A) : const Color(0xFF8696A0),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _isRegister = true),
                                  child: Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _isRegister ? const Color(0xFF00A884) : Colors.transparent,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      'Create Account',
                                      style: TextStyle(
                                        color: _isRegister ? const Color(0xFF0B141A) : const Color(0xFF8696A0),
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (_isRegister) ...[
                          _darkField(_nickCtrl, 'Display Nickname', Icons.person_outline),
                          const SizedBox(height: 12),
                        ],
                        _darkField(_emailCtrl, 'Secret Email', Icons.email_outlined, type: TextInputType.emailAddress),
                        const SizedBox(height: 12),
                        _darkField(
                          _passCtrl,
                          'Password (6+ chars)',
                          Icons.lock_outline,
                          obscure: _obscure,
                          suffix: IconButton(
                            icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility, color: const Color(0xFF8696A0)),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF00A884),
                              foregroundColor: const Color(0xFF0B141A),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                            ),
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                                : Text(
                                    _isRegister ? 'Create Secret Account' : 'Unlock Vault',
                                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Shake or flip phone face-down anytime to hide',
                    style: TextStyle(color: Color(0xFF8696A0), fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _darkField(
    TextEditingController ctrl,
    String hint,
    IconData icon, {
    bool obscure = false,
    TextInputType? type,
    Widget? suffix,
  }) {
    return TextField(
      controller: ctrl,
      obscureText: obscure,
      keyboardType: type,
      style: const TextStyle(color: Color(0xFFE9EDEF)),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF8696A0)),
        prefixIcon: Icon(icon, color: const Color(0xFF00A884), size: 20),
        suffixIcon: suffix,
        filled: true,
        fillColor: const Color(0xFF222F37),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
