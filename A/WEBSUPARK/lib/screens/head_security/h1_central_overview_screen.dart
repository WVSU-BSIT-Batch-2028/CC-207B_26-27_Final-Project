import 'dart:async';

import 'package:flutter/material.dart';
import 'package:websupark/repositories/firestore_parking_repository.dart';
import 'package:websupark/screens/head_security/head_data.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_sample_data.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/screens/head_security/live_guard_feed.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';

String _timeGreeting(DateTime time) {
  if (time.hour < 12) return 'Good Morning';
  if (time.hour < 18) return 'Good Afternoon';
  return 'Good Evening';
}

class CentralOverviewScreen extends StatefulWidget {
  const CentralOverviewScreen({super.key});

  @override
  State<CentralOverviewScreen> createState() => _CentralOverviewScreenState();
}

class _CentralOverviewScreenState extends State<CentralOverviewScreen> {
  // Each live source is listened to ONCE here and the latest value is kept
  // in a field. (Several widgets listening to the same Firestore stream
  // later on would miss its first value and stay on "…".)
  final List<StreamSubscription<dynamic>> _subs = [];
  List<ParkingSlot>? _slots;
  List<HeadVehicle>? _vehicles;
  List<HeadViolation>? _violations;
  List<OutsideRecord>? _outside;
  Object? _error;

  @override
  void initState() {
    super.initState();
    HeadClock.ensureStarted();
    _subs.addAll([
      AppServices.parking.watchAllSlots().listen(
        (v) => setState(() => _slots = v),
        onError: (e) => setState(() => _error = e),
      ),
      HeadData.watchVehicles().listen(
        (v) => setState(() => _vehicles = v),
        onError: (e) => setState(() => _error = e),
      ),
      HeadData.watchViolations().listen(
        (v) => setState(() => _violations = v),
        onError: (e) => setState(() => _error = e),
      ),
      HeadData.watchOutside().listen(
        (v) => setState(() => _outside = v),
        onError: (e) => setState(() => _error = e),
      ),
    ]);
    // Re-count when the clock passes midnight ("today" changes).
    HeadClock.now.addListener(_onTick);
  }

  @override
  void dispose() {
    HeadClock.now.removeListener(_onTick);
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  void _onTick() => setState(() {});

  Widget _summaryRow(String label, int value, int page) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => HeadNavigator.go(page),
      child: DetailRow(label, '$value'),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return const Center(child: Text('Unable to load live overview data.'));
    }
    if (_slots == null ||
        _vehicles == null ||
        _violations == null ||
        _outside == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final total = sampleAreas.fold<int>(0, (sum, area) => sum + area.capacity);
    final occupied = _slots!
        .where((s) => s.countsTowardCapacity && s.status != 'available')
        .length;
    final pct = total == 0 ? 0.0 : occupied / total;

    // "Inside" = every vehicle scanned inside the campus: registered
    // vehicles that are parked or hold a Yellow pass, PLUS outside
    // (temporary) vehicles that are on site. Same rule as Vehicle Lists.
    final parkedIds = parkedVehicleIds(_slots!);
    final registered = _vehicles!.length;
    final registeredInside = _vehicles!
        .where((v) => isVehicleInside(v, parkedIds))
        .length;
    final outsideOnSite = _outside!.where((r) => r.onSite).length;
    final inside = registeredInside + outsideOnSite;
    final outsideRegistered = registered - registeredInside;
    final yellowInside = _vehicles!
        .where((v) => v.isYellow && isVehicleInside(v, parkedIds))
        .length;

    final today = DateTime.now();
    final violationsToday = _violations!
        .where((v) => isSameDay(v.time, today))
        .length;
    final open = _violations!
        .where((v) => v.status != ViolationStatus.resolved)
        .toList();

    return HeadPage(
      title: 'Central Overview',
      children: [
        const _CommandWelcomeBanner(),
        const SizedBox(height: 16),
        StatRow(
          cards: [
            StatCard(
              icon: Icons.local_parking,
              label: 'TOTAL SPACES',
              value: '$total',
              note: '${sampleAreas.length} areas',
              onTap: () => HeadNavigator.go(HeadPages.parking),
            ),
            StatCard(
              icon: Icons.directions_car_outlined,
              label: 'OCCUPIED',
              value: '$occupied',
              note: '${(pct * 100).toStringAsFixed(1)}%',
              noteColor: AppColors.action,
              onTap: () => HeadNavigator.go(HeadPages.parking),
            ),
            StatCard(
              icon: Icons.check_circle_outline,
              iconColor: AppColors.success,
              label: 'AVAILABLE',
              value: '${total - occupied}',
              note: '${((1 - pct) * 100).toStringAsFixed(1)}%',
              noteColor: AppColors.success,
              onTap: () => HeadNavigator.go(HeadPages.parking),
            ),
            StatCard(
              icon: Icons.login,
              label: 'VEHICLES INSIDE',
              value: '$inside',
              note: 'on campus',
              onTap: () =>
                  HeadNavigator.go(HeadPages.vehicles, filter: 'inside'),
            ),
            StatCard(
              icon: Icons.logout,
              iconColor: AppColors.textMuted,
              label: 'VEHICLES OUTSIDE',
              value: '$outsideRegistered',
              note: 'registered',
              onTap: () =>
                  HeadNavigator.go(HeadPages.vehicles, filter: 'outside'),
            ),
            StatCard(
              icon: Icons.warning_amber_rounded,
              iconColor: AppColors.danger,
              label: 'VIOLATIONS',
              value: '$violationsToday',
              note: 'today',
              noteColor: AppColors.danger,
              onTap: () => HeadNavigator.go(HeadPages.violations),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final leftColumn = Column(
              children: [
                Panel(
                  title: 'Parking-area occupancy',
                  caption: '$occupied / $total spaces',
                  onTap: () => HeadNavigator.go(HeadPages.parking),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.sidebar,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Text(
                              '${(pct * 100).toStringAsFixed(1)}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  UsageBar(
                                    ratio: pct,
                                    color: AppColors.action,
                                    background: Colors.white24,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '$occupied occupied · ${total - occupied} available',
                                    style: const TextStyle(
                                      color: Colors.white70,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            'View all parking areas',
                            style: TextStyle(
                              color: AppColors.action,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward,
                            size: 16,
                            color: AppColors.action,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Panel(
                  title: 'Real-time field feed',
                  caption: 'Today · guard activity',
                  child: GuardActivityFeed(),
                ),
              ],
            );

            final rightColumn = Column(
              children: [
                Panel(
                  title: 'Urgent violations',
                  caption: '${open.length} require action',
                  child: open.isEmpty
                      ? const Text('No open violations.')
                      : Column(
                          children: [
                            for (final v in open.take(3))
                              _UrgentViolationCard(violation: v),
                          ],
                        ),
                ),
                const SizedBox(height: 16),
                Panel(
                  title: 'Monitoring summary',
                  child: Column(
                    children: [
                      _summaryRow(
                        'Yellow pass vehicles inside',
                        yellowInside,
                        HeadPages.yellowPass,
                      ),
                      _summaryRow(
                        'Outside vehicles on site',
                        outsideOnSite,
                        HeadPages.outside,
                      ),
                      _summaryRow(
                        'Open violations',
                        open.length,
                        HeadPages.violations,
                      ),
                      _summaryRow(
                        'Vehicles currently inside',
                        inside,
                        HeadPages.vehicles,
                      ),
                    ],
                  ),
                ),
              ],
            );

            if (constraints.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  leftColumn,
                  const SizedBox(height: 16),
                  rightColumn,
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: leftColumn),
                const SizedBox(width: 16),
                Expanded(flex: 2, child: rightColumn),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CommandWelcomeBanner extends StatelessWidget {
  const _CommandWelcomeBanner();

  @override
  Widget build(BuildContext context) {
    final fullName = AppServices.auth.currentUser?.fullName.trim();
    final displayName = (fullName == null || fullName.isEmpty)
        ? 'Alfaro'
        : fullName
              .replaceFirst(
                RegExp(
                  r'^(?:Chief Security Officer|Chief)\s+',
                  caseSensitive: false,
                ),
                '',
              )
              .trim();
    final name = 'Chief ${displayName.isEmpty ? 'Alfaro' : displayName}';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF174F70), Color(0xFF2586AD)],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'CHIEF SECURITY COMMAND CENTER',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  '${_timeGreeting(HeadClock.now.value)}, $name!',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Monitor campus parking, vehicles, and security activity.',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const Icon(Icons.shield_outlined, color: Colors.white70, size: 54),
        ],
      ),
    );
  }
}

/// One clickable urgent violation. Opens it in Violation Management.
class _UrgentViolationCard extends StatelessWidget {
  const _UrgentViolationCard({required this.violation});

  final HeadViolation violation;

  @override
  Widget build(BuildContext context) {
    final color = violationColor(violation.status);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => HeadNavigator.go(
          HeadPages.violations,
          incidentId: violation.id,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(violation.plate, style: monoStyle)),
                  StatusPill(
                    label: violationLabel(violation.status),
                    color: color,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                violation.type,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              Text(
                'Assigned ${violation.assignedAreaId} '
                '→ detected ${violation.detectedAreaId} · '
                '${formatStamp(violation.reportedAt)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
