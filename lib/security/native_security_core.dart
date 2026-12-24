import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';

typedef _NbTwoStrNative = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _NbTwoStrDart = Pointer<Utf8> Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _NbOneStrNative = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _NbOneStrDart = Pointer<Utf8> Function(Pointer<Utf8>);
typedef _NbVerifyNative = Int32 Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _NbVerifyDart = int Function(Pointer<Utf8>, Pointer<Utf8>);
typedef _NbCheckEnvNative = Int32 Function();
typedef _NbCheckEnvDart = int Function();
typedef _NbVoidNative = Void Function();
typedef _NbVoidDart = void Function();
typedef _NbFreeNative = Void Function(Pointer<Utf8>);
typedef _NbFreeDart = void Function(Pointer<Utf8>);

/// Native C++17 FFI Security Core with 100% wire-compatible ChaCha20 + HMAC-SHA256 fallback.
class NativeSecurityCore {
  static bool isNativeLoaded = false;
  static _NbTwoStrDart? _encrypt;
  static _NbTwoStrDart? _decrypt;
  static _NbOneStrDart? _hashPin;
  static _NbVerifyDart? _verifyPin;
  static _NbCheckEnvDart? _checkEnv;
  static _NbVoidDart? _zeroize;
  static _NbFreeDart? _freeStr;

  static bool _initialized = false;

  static void _ensureInit() {
    if (_initialized) return;
    _initialized = true;
    try {
      final DynamicLibrary lib = Platform.isAndroid
          ? DynamicLibrary.open('libnotebox_sec.so')
          : DynamicLibrary.process();
      _encrypt = lib.lookupFunction<_NbTwoStrNative, _NbTwoStrDart>('nb_encrypt');
      _decrypt = lib.lookupFunction<_NbTwoStrNative, _NbTwoStrDart>('nb_decrypt');
      _hashPin = lib.lookupFunction<_NbOneStrNative, _NbOneStrDart>('nb_hash_pin');
      _verifyPin = lib.lookupFunction<_NbVerifyNative, _NbVerifyDart>('nb_verify_pin');
      _checkEnv = lib.lookupFunction<_NbCheckEnvNative, _NbCheckEnvDart>('nb_check_environment');
      _zeroize = lib.lookupFunction<_NbVoidNative, _NbVoidDart>('nb_zeroize_session');
      _freeStr = lib.lookupFunction<_NbFreeNative, _NbFreeDart>('nb_free_string');
      isNativeLoaded = true;
    } catch (_) {
      isNativeLoaded = false;
    }
  }

  static String encryptMessage(String plainText, String chatId) {
    _ensureInit();
    if (isNativeLoaded && _encrypt != null && _freeStr != null) {
      final p = plainText.toNativeUtf8();
      final c = chatId.toNativeUtf8();
      final outPtr = _encrypt!(p, c);
      final result = outPtr.toDartString();
      _freeStr!(outPtr);
      malloc.free(p);
      malloc.free(c);
      if (result.isNotEmpty) return result;
    }
    return _DartChaCha20Hmac.encrypt(plainText, chatId);
  }

  static String decryptMessage(String cipherText, String chatId) {
    _ensureInit();
    if (cipherText.isEmpty) return '';
    if (isNativeLoaded && _decrypt != null && _freeStr != null) {
      final ct = cipherText.toNativeUtf8();
      final c = chatId.toNativeUtf8();
      final outPtr = _decrypt!(ct, c);
      final result = outPtr.toDartString();
      _freeStr!(outPtr);
      malloc.free(ct);
      malloc.free(c);
      return result;
    }
    return _DartChaCha20Hmac.decrypt(cipherText, chatId);
  }

  static String hashPin(String pin) {
    _ensureInit();
    if (isNativeLoaded && _hashPin != null && _freeStr != null) {
      final p = pin.toNativeUtf8();
      final outPtr = _hashPin!(p);
      final result = outPtr.toDartString();
      _freeStr!(outPtr);
      malloc.free(p);
      return result;
    }
    return _DartChaCha20Hmac.hashPin(pin);
  }

  static bool verifyPin(String inputPin, String storedHash) {
    _ensureInit();
    if (isNativeLoaded && _verifyPin != null) {
      final p = inputPin.toNativeUtf8();
      final h = storedHash.toNativeUtf8();
      final ok = _verifyPin!(p, h) == 1;
      malloc.free(p);
      malloc.free(h);
      return ok;
    }
    final computed = _DartChaCha20Hmac.hashPin(inputPin);
    return _DartChaCha20Hmac.constantTimeEquals(
      utf8.encode(computed),
      utf8.encode(storedHash),
    );
  }

  static List<String> getEnvironmentWarnings() {
    _ensureInit();
    final warnings = <String>[];
    if (isNativeLoaded && _checkEnv != null) {
      final flags = _checkEnv!();
      if ((flags & 1) != 0) warnings.add('Debugger attached');
      if ((flags & 2) != 0) warnings.add('Root / Jailbreak detected');
      if ((flags & 4) != 0) warnings.add('Frida / Hook instrumentation detected');
    }
    return warnings;
  }

  static void zeroizeSession() {
    _ensureInit();
    if (isNativeLoaded && _zeroize != null) {
      _zeroize!();
    }
  }
}

/// 100% wire-compatible pure Dart implementation of the C++ ChaCha20 + HMAC-SHA256 protocol
/// so Android Kotlin v4, Android Flutter, and iOS Flutter always interoperate seamlessly.
class _DartChaCha20Hmac {
  static final _pepper = Uint8List.fromList([
    0x4e, 0x42, 0x5f, 0x56, 0x32, 0x5f, 0x39, 0x39,
    0x21, 0x73, 0x65, 0x63, 0x5f, 0x4b, 0x37, 0x23
  ]);
  static final _pinSalt = Uint8List.fromList([
    0x91, 0x3a, 0x77, 0x2f, 0x55, 0x6e, 0x6f, 0x74,
    0x65, 0x62, 0x6f, 0x78, 0x70, 0x69, 0x6e, 0x21
  ]);

  static Uint8List _hmacSha256(List<int> key, List<int> msg) {
    final h = Hmac(sha256, key);
    return Uint8List.fromList(h.convert(msg).bytes);
  }

  static (Uint8List, Uint8List) _deriveKeys(String chatId) {
    final seed = Uint8List.fromList([..._pepper, ...utf8.encode(chatId)]);
    final encKey = _hmacSha256(seed, utf8.encode('ENC_KEY_CHACHA20'));
    final macKey = _hmacSha256(seed, utf8.encode('MAC_KEY_HMAC256'));
    return (encKey, macKey);
  }

  static int _rotl32(int v, int c) => ((v << c) & 0xffffffff) | ((v & 0xffffffff) >> (32 - c));

  static void _qr(List<int> x, int a, int b, int c, int d) {
    x[a] = (x[a] + x[b]) & 0xffffffff; x[d] ^= x[a]; x[d] = _rotl32(x[d], 16);
    x[c] = (x[c] + x[d]) & 0xffffffff; x[b] ^= x[c]; x[b] = _rotl32(x[b], 12);
    x[a] = (x[a] + x[b]) & 0xffffffff; x[d] ^= x[a]; x[d] = _rotl32(x[d], 8);
    x[c] = (x[c] + x[d]) & 0xffffffff; x[b] ^= x[c]; x[b] = _rotl32(x[b], 7);
  }

  static int _loadLe32(Uint8List b, int off) =>
      b[off] | (b[off + 1] << 8) | (b[off + 2] << 16) | (b[off + 3] << 24);

  static Uint8List _chacha20Xor(Uint8List key, Uint8List nonce, Uint8List input) {
    final out = Uint8List(input.length);
    var counter = 1;
    var offset = 0;
    while (offset < input.length) {
      final state = <int>[
        0x61707865, 0x3320646e, 0x79622d32, 0x6b206574,
        for (int i = 0; i < 8; i++) _loadLe32(key, i * 4),
        counter++,
        for (int i = 0; i < 3; i++) _loadLe32(nonce, i * 4),
      ];
      final w = List<int>.from(state);
      for (int i = 0; i < 10; i++) {
        _qr(w, 0, 4, 8, 12); _qr(w, 1, 5, 9, 13); _qr(w, 2, 6, 10, 14); _qr(w, 3, 7, 11, 15);
        _qr(w, 0, 5, 10, 15); _qr(w, 1, 6, 11, 12); _qr(w, 2, 7, 8, 13); _qr(w, 3, 4, 9, 14);
      }
      final ks = Uint8List(64);
      for (int i = 0; i < 16; i++) {
        final v = (w[i] + state[i]) & 0xffffffff;
        ks[i * 4 + 0] = v & 0xff;
        ks[i * 4 + 1] = (v >> 8) & 0xff;
        ks[i * 4 + 2] = (v >> 16) & 0xff;
        ks[i * 4 + 3] = (v >> 24) & 0xff;
      }
      final chunk = (input.length - offset < 64) ? (input.length - offset) : 64;
      for (int i = 0; i < chunk; i++) {
        out[offset + i] = input[offset + i] ^ ks[i];
      }
      offset += chunk;
    }
    return out;
  }

  static bool constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (int i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static String encrypt(String plain, String chatId) {
    final (encKey, macKey) = _deriveKeys(chatId);
    final rng = Random.secure();
    final nonce = Uint8List.fromList(List.generate(12, (_) => rng.nextInt(256)));
    final pt = Uint8List.fromList(utf8.encode(plain));
    final ct = _chacha20Xor(encKey, nonce, pt);
    final body = Uint8List.fromList([...nonce, ...ct]);
    final mac = _hmacSha256(macKey, body);
    final payload = Uint8List.fromList([...body, ...mac]);
    return 'V2:${base64Encode(payload)}';
  }

  static String decrypt(String cipher, String chatId) {
    if (!cipher.startsWith('V2:')) return cipher;
    try {
      final payload = base64Decode(cipher.substring(3));
      if (payload.length < 44) return '[Encrypted Message]';
      final (encKey, macKey) = _deriveKeys(chatId);
      final nonce = Uint8List.sublistView(payload, 0, 12);
      final ct = Uint8List.sublistView(payload, 12, payload.length - 32);
      final mac = Uint8List.sublistView(payload, payload.length - 32);
      final expected = _hmacSha256(macKey, Uint8List.sublistView(payload, 0, payload.length - 32));
      if (!constantTimeEquals(mac, expected)) return '[Integrity Check Failed]';
      final pt = _chacha20Xor(encKey, nonce, ct);
      return utf8.decode(pt);
    } catch (_) {
      return '[Encrypted Message]';
    }
  }

  static String hashPin(String pin) {
    var out = _hmacSha256(_pinSalt, utf8.encode(pin));
    for (int i = 0; i < 1000; i++) {
      out = _hmacSha256(_pinSalt, out);
    }
    return base64Encode(out);
  }
}
