import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'native_security_core.dart';
import 'vault_prefs.dart';

class KillSwitchService {
  static const _channel = MethodChannel('com.notebox.securty/system');

  static Future<void> setSecureScreen(bool enable) async {
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod('setSecureFlag', {'enable': enable});
      } catch (_) {}
    }
  }

  static Future<void> confirmAndExecute(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1F2C34),
        title: const Text(
          'EMERGENCY KILL SWITCH',
          style: TextStyle(color: Color(0xFFFF4D4F), fontWeight: FontWeight.bold),
        ),
        content: Text(
          Platform.isAndroid
              ? 'This will zeroize C++ RAM, sign out, wipe all local data, and launch Android uninstall immediately.'
              : 'This will zeroize C++ RAM, sign out, wipe all local data, and lock back to empty Notes (iOS prevents silent self-uninstall).',
          style: const TextStyle(color: Color(0xFFE9EDEF)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Color(0xFF8696A0))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFFF4D4F)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('DESTROY NOW', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // 1. Wipe C++ RAM
    NativeSecurityCore.zeroizeSession();

    // 2. Sign out Firebase
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {}

    // 3. Wipe local storage
    await VaultPrefs.wipeAll();

    // 4. Trigger Android uninstall or pop to root on iOS
    if (Platform.isAndroid) {
      try {
        await _channel.invokeMethod('uninstallSelf');
      } catch (_) {}
    }
    if (context.mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }
}
