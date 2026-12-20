import 'package:flutter/material.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';
import 'package:websupark/screens/guard/models/vehicle_check.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_sample_data.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';

/// "Real-time field feed": today's guard checks and gate events only.
/// The card has a fixed height and scrolls inside, so many entries never
/// make the page longer. Every line is clickable.
class GuardActivityFeed extends StatefulWidget {
  const GuardActivityFeed({super.key});

  @override
  State<GuardActivityFeed> createState() => _GuardActivityFeedState();
}

class _GuardActivityFeedState extends State<GuardActivityFeed> {
  late DateTime _day = startOfDay(DateTime.now());
  late Stream<List<VehicleCheck>> _checks;
  late Stream<List<ParkingActivity>> _events;

  @override
  void initState() {
    super.initState();
    HeadClock.ensureStarted();
    _openStreams();
    HeadClock.now.addListener(_onTick);
  }

  @override
  void dispose() {
    HeadClock.now.removeListener(_onTick);
    super.dispose();
  }

  void _openStreams() {
    _checks = AppServices.vehicleChecks.watchSince(_day);
    _events = AppServices.parking.watchActivitySince(_day);
  }

  /// When midnight passes, the feed starts a fresh "today".
  void _onTick() {
    final today = startOfDay(DateTime.now());
    if (today != _day) {
      setState(() {
        _day = today;
        _openStreams();
      });
    }
  }

  // ---------- Row builders ----------

  SampleActivity _checkRow(VehicleCheck check) {
    final detail = [
      check.plate,
      check.location,
      if (check.driverName != null) check.driverName!,
      if (check.incidentRef != null) check.incidentRef!,
    ].join(' · ');

    return switch (check.status) {
      CheckStatus.cleared => SampleActivity(
        check.time,
        'Vehicle location verified',
        detail,
        ActivityKind.verified,
        'CLEARED',
      ),
      CheckStatus.mismatch => SampleActivity(
        check.time,
        'Parking mismatch found',
        detail,
        ActivityKind.mismatch,
        'MISMATCH',
      ),
      CheckStatus.reported => SampleActivity(
        check.time,
        'Parking violation reported',
        detail,
        ActivityKind.mismatch,
        'REPORTED',
      ),
      CheckStatus.noEntry => SampleActivity(
        check.time,
        'No active gate entry',
        detail,
        ActivityKind.mismatch,
        'NO ENTRY',
      ),
    };
  }

  SampleActivity _eventRow(ParkingActivity event) {
    final isEntry = event.type == 'entry';
    final location = [
      if (event.areaId != null) event.areaId!,
      if (event.slotId != null) 'Slot ${event.slotId}',
    ].join(' · ');
    final detail = [
      event.plate,
      'Pass ${event.passNumber}',
      if (location.isNotEmpty) location,
    ].join(' · ');

    return SampleActivity(
      event.timeLabel,
      isEntry ? 'Gate entry recorded' : 'Gate exit recorded',
      detail,
      isEntry ? ActivityKind.entry : ActivityKind.exit,
      isEntry ? 'ENTRY' : 'EXIT',
    );
  }

  // ---------- Where each line leads ----------

  void _openCheck(VehicleCheck check) {
    switch (check.status) {
      case CheckStatus.reported:
        if (check.incidentRef != null) {
          HeadNavigator.go(HeadPages.violations, incidentId: check.incidentRef);
        } else {
          HeadNavigator.go(HeadPages.violations);
        }
      case CheckStatus.mismatch:
        HeadNavigator.go(HeadPages.parking);
      case CheckStatus.cleared || CheckStatus.noEntry:
        HeadNavigator.go(HeadPages.vehicles, query: check.plate);
    }
  }

  void _openEvent(ParkingActivity event) {
    // Yellow-pass vehicles have no parking area, so they go to their page.
    if (event.areaId == null) {
      HeadNavigator.go(HeadPages.yellowPass, query: event.plate);
    } else {
      HeadNavigator.go(HeadPages.parking, areaId: event.areaId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ParkingActivity>>(
      stream: _events,
      builder: (context, eventSnap) {
        return StreamBuilder<List<VehicleCheck>>(
          stream: _checks,
          builder: (context, checkSnap) {
            if (eventSnap.hasError || checkSnap.hasError) {
              return Text(
                'Could not load field activity: ${eventSnap.error ?? checkSnap.error}',
                style: const TextStyle(color: AppColors.danger),
              );
            }
            if (!eventSnap.hasData || !checkSnap.hasData) {
              return const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator()),
              );
            }

            final checks = checkSnap.data!;
            final events = eventSnap.data!;

            if (checks.isEmpty && events.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No field activity yet today.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              );
            }

            // Fixed-height, scrollable list.
            return SizedBox(
              height: 420,
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  if (checks.isNotEmpty) ...[
                    const DayHeader('Vehicle checks'),
                    for (final check in checks)
                      ActivityTile(
                        _checkRow(check),
                        onTap: () => _openCheck(check),
                      ),
                  ],
                  if (events.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const DayHeader('Gate activity'),
                    for (final event in events)
                      ActivityTile(
                        _eventRow(event),
                        onTap: () => _openEvent(event),
                      ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}
