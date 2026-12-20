// This file used to hold fake (sample) vehicles, violations, yellow passes
// and outside vehicles. All of that is now loaded live from Firestore.
// Only the small shared types below are kept, because many head-security
// widgets still use them.
import 'package:websupark/data/sample_parking_areas.dart';

/// One parking area with its fixed capacity and a live occupied count.
class SampleArea {
  final String id;
  final String name;
  final int capacity;
  final int occupied;
  const SampleArea(this.id, this.name, this.capacity, this.occupied);

  int get available => capacity - occupied;
  double get ratio => capacity == 0 ? 0 : occupied / capacity;
}

/// The 18 official areas (fixed facts, not fake data). Occupied = 0 here;
/// screens replace it with the live count from Firestore.
final sampleAreas = <SampleArea>[
  for (final area in sampleParkingAreas)
    SampleArea(area.id, area.name, area.capacity, 0),
];

enum ViolationStatus { pending, inReview, resolved }

enum ActivityKind { mismatch, entry, exit, verified, scan }

/// One line of an activity feed (used by ActivityTile).
class SampleActivity {
  final String time;
  final String title;
  final String detail;
  final ActivityKind kind;
  final String tag;
  const SampleActivity(this.time, this.title, this.detail, this.kind, this.tag);
}
