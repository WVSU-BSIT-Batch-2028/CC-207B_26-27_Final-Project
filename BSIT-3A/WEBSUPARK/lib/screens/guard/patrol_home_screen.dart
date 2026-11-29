import 'dart:async';

import 'package:flutter/material.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/guard/data/guard_session.dart';
import 'package:websupark/screens/guard/recent_checks_screen.dart';
import 'package:websupark/screens/guard/widgets/guard_widgets.dart';
import 'package:websupark/screens/guard/widgets/recent_check_tile.dart';
import 'package:websupark/services/app_services.dart';
import 'package:websupark/theme/app_colors.dart';
import 'package:websupark/widgets/phone_frame.dart';
import 'package:websupark/widgets/status_chip.dart';

/// Asks "Sign out?" and, if confirmed, stops the live listeners, signs out
/// and returns to the login screen.
Future<void> confirmGuardSignOut(BuildContext context) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.logout, color: AppColors.danger, size: 32),
      title: const Text('Sign out?'),
      content: const Text(
        'You will return to the login screen. Unsent report drafts stay '
        'saved on this device.',
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Stay signed in'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Sign out'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;

  GuardSession.instance.stop();
  await AppServices.auth.signOut();
  navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
  messenger.showSnackBar(
    const SnackBar(content: Text('You have been signed out.')),
  );
}

class PatrolHomeScreen extends StatefulWidget {
  const PatrolHomeScreen({super.key});

  @override
  State<PatrolHomeScreen> createState() => _PatrolHomeScreenState();
}

class _PatrolHomeScreenState extends State<PatrolHomeScreen> {
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    GuardSession.instance.start();
    // Refreshes "3h 42m left" and the patrol status every 30 seconds.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: GuardAppBar(
        title: 'Patrol Console',
        subtitle: 'WVSU MAIN CAMPUS',
        showBack: false,
        actions: [
          SquareIconButton(
            icon: Icons.logout,
            onTap: () => confirmGuardSignOut(context),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          child: ListenableBuilder(
            listenable: GuardSession.instance,
            builder: (context, _) {
              final session = GuardSession.instance;
              final now = DateTime.now();
              final recent = session.checksThisShift(now).take(3).toList();

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ShiftCard(session: session, now: now),
                  const SizedBox(height: 20),
                  _VerifyCard(
                    onScan: () =>
                        Navigator.pushNamed(context, AppRoutes.guardScan),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'RECENT CHECKS',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const PhoneFrame(child: RecentChecksScreen()),
                          ),
                        ),
                        child: const Text(
                          'View all',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.action,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (recent.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'No checks yet this shift.',
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    )
                  else
                    for (final check in recent) ...[
                      RecentCheckTile(check: check),
                      const SizedBox(height: 10),
                    ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Officer name, unit, duty schedule, patrol status and shift counters.
class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.session, required this.now});

  final GuardSession session;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final shift = session.shiftAt(now);
    final status = shift.statusAt(now);
    final reported = session.reportedThisShift(now);
    final checked = session.checksThisShift(now).length;

    final (label, kind) = switch (status) {
      PatrolStatus.onPatrol => ('ON PATROL', StatusKind.success),
      PatrolStatus.beforeShift => ('OFF DUTY', StatusKind.warning),
      PatrolStatus.shiftEnded => ('SHIFT ENDED', StatusKind.neutral),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.officerName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Duty ${shift.scheduleLabel} · ${session.unitLabel}',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              StatusChip(label: label, kind: kind),
            ],
          ),
          const SizedBox(height: 14),
          Container(height: 1, color: Colors.white12),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _Stat(value: '$reported', label: 'violations reported'),
              _Stat(value: '$checked', label: 'vehicles checked'),
              _Stat(
                value: shift.progressLabel(now),
                label: 'shift',
                wide: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label, this.wide = false});

  final String value;
  final String label;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: wide
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            color: Colors.white,
            fontSize: wide ? 14 : 20,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(color: Colors.white60, fontSize: 11),
        ),
      ],
    );
  }
}

/// Quick access to vehicle verification.
class _VerifyCard extends StatelessWidget {
  final VoidCallback onScan;
  const _VerifyCard({required this.onScan});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.action.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.center_focus_strong_outlined,
                    color: AppColors.action,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Verify a parked vehicle',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Scan the windshield pass or enter its number.',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: onScan,
              icon: const Icon(Icons.crop_free, size: 20),
              label: const Text(
                'Scan Vehicle Pass',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              ),
              style: ElevatedButton.styleFrom(
                minimumSize: const Size.fromHeight(56),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
