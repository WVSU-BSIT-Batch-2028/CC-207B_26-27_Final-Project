import 'package:flutter/foundation.dart';

/// Sidebar page numbers, so nobody has to remember "3 = violations".
class HeadPages {
  HeadPages._();
  static const int overview = 0;
  static const int vehicles = 1;
  static const int parking = 2;
  static const int violations = 3;
  static const int yellowPass = 4;
  static const int outside = 5;
}

/// A request such as "open the Violation page and select incident X".
class HeadNavRequest {
  const HeadNavRequest({
    required this.page,
    required this.serial,
    this.incidentId,
    this.query,
    this.filter,
    this.areaId,
  });

  final int page;
  final int serial;
  final String? incidentId; // violation page: select this incident
  final String? query; // pages with a search bar: type this text
  final String? filter; // pages with card filters: apply this filter
  final String? areaId; // parking page: open this zone
}

/// One global "remote control" for the head-security pages.
/// HeadShell listens to switch the sidebar page; each page listens to
/// apply the extra details (incident, search text, filter).
class HeadNavigator {
  HeadNavigator._();

  static final ValueNotifier<HeadNavRequest?> requests = ValueNotifier(null);
  static int _serial = 0;

  static void go(
    int page, {
    String? incidentId,
    String? query,
    String? filter,
    String? areaId,
  }) {
    requests.value = HeadNavRequest(
      page: page,
      serial: ++_serial,
      incidentId: incidentId,
      query: query,
      filter: filter,
      areaId: areaId,
    );
  }
}
