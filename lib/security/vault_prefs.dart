import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import 'native_security_core.dart';

class VaultPrefs {
  static late SharedPreferences _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    if (!_prefs.containsKey('secret_pin_hash')) {
      await setSecretPin('2026');
    }
    if (!_prefs.containsKey('panic_pin_hash')) {
      await setPanicPin('0000');
    }
  }

  static Future<void> setSecretPin(String pin) async {
    await _prefs.setString('secret_pin_hash', NativeSecurityCore.hashPin(pin));
  }

  static bool verifySecretPin(String input) {
    final stored = _prefs.getString('secret_pin_hash');
    if (stored == null) return false;
    return NativeSecurityCore.verifyPin(input, stored);
  }

  static Future<void> setPanicPin(String pin) async {
    await _prefs.setString('panic_pin_hash', NativeSecurityCore.hashPin(pin));
  }

  static bool verifyPanicPin(String input) {
    final stored = _prefs.getString('panic_pin_hash');
    if (stored == null) return false;
    return NativeSecurityCore.verifyPin(input, stored);
  }

  static List<LocalNote> getNotes() {
    final raw = _prefs.getString('local_notes');
    if (raw == null) return _defaultNotes();
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => LocalNote.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (_) {
      return _defaultNotes();
    }
  }

  static Future<void> saveNotes(List<LocalNote> notes) async {
    await _prefs.setString('local_notes', jsonEncode(notes.map((e) => e.toJson()).toList()));
  }

  static Future<void> wipeAll() async {
    await _prefs.clear();
  }

  static List<LocalNote> _defaultNotes() => [
        LocalNote(
          id: '1',
          title: 'Study Schedule',
          body: 'Math chapter 4 exercises, Physics formulas revision at 6 PM.',
          date: 'Today, 09:30',
          colorIndex: 0,
        ),
        LocalNote(
          id: '2',
          title: 'Grocery List',
          body: 'Milk, Bread, Coffee, Apples, Olive oil.',
          date: 'Yesterday, 17:15',
          colorIndex: 1,
        ),
        LocalNote(
          id: '3',
          title: 'Exam Reminders',
          body: 'Bring calculator and student ID card for Tuesday test.',
          date: 'Mon, 14:00',
          colorIndex: 2,
        ),
      ];
}
