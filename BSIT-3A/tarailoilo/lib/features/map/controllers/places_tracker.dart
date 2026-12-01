import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../app/providers.dart' show PrefKeys;

import '../../../data/iloilo_places.dart';
import '../../../data/places_repository.dart';
import '../../../data/journey_store.dart';

class PassedPlace {
  PassedPlace(this.place, this.at);
  final Place place;
  final DateTime at;
}

class PlacesTracker extends ChangeNotifier {
  PlacesTracker._();
  static final PlacesTracker instance = PlacesTracker._();

  static const geofenceMeters = 75.0;
  static const _exitMargin = 25.0;
  static const _distance = Distance();

  final List<LatLng> path = [];
  final List<PassedPlace> passed = [];
  LatLng? current;
  bool tracking = false;

  Journey? get journey => _journey;
  Journey? _journey;

  /// Called on each new geofence entry (use it for an in-app banner).
  void Function(Place place)? onPlacePassed;

  final Set<String> _inside = {};
  StreamSubscription<Position>? _sub;

  final _notifications = FlutterLocalNotificationsPlugin();
  bool _notifReady = false;

  Future<void> _initNotifications() async {
    if (kIsWeb) return; //DELETE if it is turned to apk
    if (_notifReady) return;
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        // Permission is asked only when the user agrees (see below).
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
    );
    _notifReady = true;
  }

  /// Asks the phone for notification permission. Returns true if allowed.
  /// Called only after the user says yes in the app.
  Future<bool> requestNotificationPermission() async {
    if (kIsWeb) return true; // the browser preview has no notifications
    await _initNotifications();
    final android = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) return await android.requestNotificationsPermission() ?? false;
    final ios = _notifications.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    return await ios?.requestPermissions(alert: true, sound: true) ?? false;
  }

  Future<bool> _ensurePermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return false;
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied)
      p = await Geolocator.requestPermission();
    return p == LocationPermission.whileInUse || p == LocationPermission.always;
  }

  /// Starts a new route. Returns false if permission/services are unavailable.
  Future<bool> start() async {
    if (tracking) return true;
    if (!await _ensurePermission()) return false;
    await _initNotifications();
    await JourneyStore.instance.load();

    path.clear();
    _inside.clear();
    final now = DateTime.now();
    _journey = Journey(
      id: now.millisecondsSinceEpoch.toString(),
      startedAt: now,
    );
    tracking = true;
    notifyListeners();

    _sub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 8, // metres between updates
      ),
    ).listen(_onPosition, onError: (_) => stop());
    return true;
  }

  Future<void> stop() async {
    await _sub?.cancel();
    _sub = null;
    _finishJourney();
    tracking = false;
    notifyListeners();
  }

  void _finishJourney() {
    final j = _journey;
    if (j == null) return;
    j.endedAt = DateTime.now();
    if (j.isMeaningful) {
      JourneyStore.instance.upsert(j, persist: true);
    } else {
      JourneyStore.instance.remove(j.id); // never moved: don't keep it
    }
    _journey = null;
  }

  void _onPosition(Position pos) {
    final here = LatLng(pos.latitude, pos.longitude);
    current = here;
    path.add(here);

    final j = _journey;
    if (j != null) {
      j.points.add(here);
      JourneyStore.instance.upsert(j, persist: j.points.length % 10 == 0);
    }

    for (final place in PlacesRepository.instance.places) {
      final d = _distance.as(LengthUnit.Meter, here, place.position);
      if (d <= geofenceMeters && _inside.add(place.id)) {
        final now = DateTime.now();
        passed.add(PassedPlace(place, now));
        if (j != null) {
          j.places.add(
            JourneyPlace(
              slug: place.slug,
              name: place.name,
              category: place.category,
              at: now,
              position: place.position,
            ),
          );
          JourneyStore.instance.upsert(j, persist: true);
        }
        _notify(place);
        onPlacePassed?.call(place);
      } else if (d > geofenceMeters + _exitMargin) {
        _inside.remove(place.id); // can trigger again on a later visit
      }
    }
    notifyListeners();
  }

  Future<void> _notify(Place place) async {
    if (kIsWeb) return; //DELETE if it is turned to apk
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(PrefKeys.notificationsOn) ?? false)) return;
    await _notifications.show(
      id: place.id.hashCode & 0x7fffffff,
      title: 'You passed ${place.name}',
      body:
          'Tap to learn more about this ${place.category.label.toLowerCase()} spot.',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'places_passed',
          'Places passed',
          channelDescription: 'Alerts when you pass a significant place',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(presentAlert: true, presentSound: true),
      ),
    );
  }
}
