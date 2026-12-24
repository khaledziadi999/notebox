import 'dart:async';
import 'dart:math';
import 'package:sensors_plus/sensors_plus.dart';
import 'native_security_core.dart';

class PanicSensor {
  StreamSubscription<AccelerometerEvent>? _sub;
  int _lastTriggerMs = 0;

  void start(void Function() onPanic) {
    _sub?.cancel();
    _sub = accelerometerEventStream().listen((event) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _lastTriggerMs < 1500) return;

      // 1. Face-down flip detection
      if (event.z < -8.5) {
        _lastTriggerMs = now;
        NativeSecurityCore.zeroizeSession();
        onPanic();
        return;
      }

      // 2. Strong shake detection
      final gForce = sqrt(event.x * event.x + event.y * event.y + event.z * event.z) / 9.81;
      if (gForce > 2.6) {
        _lastTriggerMs = now;
        NativeSecurityCore.zeroizeSession();
        onPanic();
      }
    });
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }
}
