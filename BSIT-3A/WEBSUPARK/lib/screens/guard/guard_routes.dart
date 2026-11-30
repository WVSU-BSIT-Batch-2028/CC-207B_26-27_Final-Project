import 'package:flutter/widgets.dart';
import 'package:websupark/routes/app_routes.dart';
import 'package:websupark/screens/guard/data/sample_guard_data.dart';
import 'package:websupark/screens/guard/guard_shell.dart';
import 'package:websupark/screens/guard/guard_vehicle.dart';
import 'package:websupark/screens/guard/models/guard_case.dart';
import 'package:websupark/screens/guard/patrol_home_screen.dart';
import 'package:websupark/screens/guard/recent_checks_screen.dart';
import 'package:websupark/screens/guard/report_submitted_screen.dart';
import 'package:websupark/screens/guard/report_violation_screen.dart';
import 'package:websupark/screens/guard/scan_vehicle_pass_screen.dart';
import 'package:websupark/screens/guard/vehicle_record_screen.dart';
import 'package:websupark/screens/guard/verify_parking_screen.dart';

/// Route name of the Recent Checks page.
const String guardRecentChecksRoute = 'guard-recent-checks';

/// Reads the arguments given to Navigator.pushNamed, if they have type T.
T? _args<T>(BuildContext context) {
  final a = ModalRoute.of(context)?.settings.arguments;
  return a is T ? a : null;
}

/// Falls back to sample data if a screen is opened without arguments.
GuardCase _guardCase(BuildContext context) =>
    _args<GuardCase>(context) ??
    GuardCase(record: sampleVehicleRecord, check: sampleParkingCheck);

/// The app-level route table exposes the GuardShell only.
final Map<String, WidgetBuilder> guardRoutes = {
  AppRoutes.guardConsole: (_) => const GuardShell(),
};

/// Routes opened by the Navigator inside GuardShell.
final Map<String, WidgetBuilder> guardPageRoutes = {
  AppRoutes.guardConsole: (_) => const PatrolHomeScreen(),
  AppRoutes.guardScan: (_) => const ScanVehiclePassScreen(),
  guardRecentChecksRoute: (_) => const RecentChecksScreen(embedded: true),
  AppRoutes.guardVehicleRecord: (context) => VehicleRecordScreen(
    record: _args<GuardVehicle>(context) ?? sampleVehicleRecord,
  ),
  AppRoutes.guardVerifyParking: (context) =>
      VerifyParkingScreen(guardCase: _guardCase(context)),
  AppRoutes.guardReportViolation: (context) =>
      ReportViolationScreen(guardCase: _guardCase(context)),
  AppRoutes.guardReportSubmitted: (context) =>
      ReportSubmittedScreen(guardCase: _guardCase(context)),
};