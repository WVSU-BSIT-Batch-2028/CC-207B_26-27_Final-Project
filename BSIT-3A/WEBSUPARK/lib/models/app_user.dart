enum UserRole { driver, guard, headSecurity }

/// A signed-in account.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    this.driverId,
    this.assignedUnit,
    this.dutyStart,
    this.dutyEnd,
  });

  final String id;
  final String email;
  final String fullName;
  final UserRole role;

  final String? driverId;

  // Guard profile (set by the administrator on the users/{uid} document).
  final String? assignedUnit; // e.g. "Unit 12"
  final String? dutyStart; // 24-hour text, e.g. "07:00"
  final String? dutyEnd; // e.g. "15:00"
}
