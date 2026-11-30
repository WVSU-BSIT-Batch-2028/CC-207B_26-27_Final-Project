import 'dart:async';
import 'dart:js_interop';

import '../../data/class_notifications.dart';

@JS('wayfinderReminders.supported')
external bool get _supported;
@JS('wayfinderReminders.granted')
external bool get _granted;
@JS('wayfinderReminders.request')
external JSPromise<JSBoolean> _request();
@JS('wayfinderReminders.show')
external JSPromise<JSAny?> _show(String title, String body, String tag);

ClassNotificationBackend liveReminderBackend() => _BrowserReminders();

class _BrowserReminders implements ClassNotificationBackend {
  final _alarms = <int, Timer>{};
  final _payloads = <int, String>{};

  @override
  bool get supported => _supported;
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> isEnabled() async => _granted;
  @override
  Future<bool> requestPermission() async => (await _request().toDart).toDart;
  @override
  Future<bool> exactAlarmsAllowed({bool request = false}) async => false;
  @override
  Future<Map<int, String?>> pending() async => Map.of(_payloads);
  @override
  Future<void> cancel(int id) async {
    _alarms.remove(id)?.cancel();
    _payloads.remove(id);
  }

  @override
  Future<void> schedule(ClassReminder reminder, {required bool exact}) async {
    await cancel(reminder.id);
    _payloads[reminder.id] = reminder.payload;
    void arm(DateTime at) {
      _alarms[reminder.id] = Timer(at.difference(DateTime.now()), () {
        final now = DateTime.now();
        if (_granted && now.difference(at) < const Duration(minutes: 1)) {
          unawaited(_show(reminder.title, reminder.body, reminder.payload).toDart.then<void>((_) {}, onError: (Object _) {}));
        }
        var next = at.add(const Duration(days: 7));
        while (!next.isAfter(now)) {
          next = next.add(const Duration(days: 7));
        }
        arm(next);
      });
    }
    arm(reminder.at);
  }
}
