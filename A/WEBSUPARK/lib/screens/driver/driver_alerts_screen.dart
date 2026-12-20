
import 'package:flutter/material.dart';
import 'package:websupark/screens/driver/driver_common.dart';
import 'package:websupark/theme/app_colors.dart';

// ---------------------------------------------------------------------------
// SAMPLE DATA
// TODO: Replace with repository data.
// ---------------------------------------------------------------------------

enum _Category { parking, account }

enum _Filter { all, parking, account }

class _AlertItem {
  const _AlertItem({
    required this.id,
    required this.category,
    required this.icon,
    required this.color,
    this.softColor,
    required this.title,
    required this.message,
    required this.time,
    this.startsUnread = false,
  });

  final String id;
  final _Category category;
  final IconData icon;
  final Color color;
  final Color? softColor;
  final String title;
  final String message;
  final String time;
  final bool startsUnread;
}

// Sample notifications for interface preview.
const List<_AlertItem> _alerts = [
  _AlertItem(
    id: 'n1',
    category: _Category.parking,
    icon: Icons.local_parking,
    color: AppColors.primary,
    title: 'Parking Reminder',
    message:
        'Your vehicle is assigned to Parking Area P-1. Please park only in your designated slot, P-1-01.',
    time: 'Today · 7:30 AM',
    startsUnread: true,
  ),
  _AlertItem(
    id: 'n2',
    category: _Category.parking,
    icon: Icons.local_parking,
    color: AppColors.success,
    softColor: AppColors.successSoft,
    title: 'Parking Availability',
    message: 'Parking Area P-1 currently has 8 available spaces.',
    time: 'Today · 7:15 AM',
    startsUnread: true,
  ),
  _AlertItem(
    id: 'n3',
    category: _Category.parking,
    icon: Icons.warning_amber_rounded,
    color: AppColors.danger,
    softColor: AppColors.dangerSoft,
    title: 'Parking Violation Notice',
    message:
        'Your vehicle with pass number S123 has been reported for parking outside its assigned area.',
    time: 'Yesterday · 2:42 PM',
    startsUnread: true,
  ),
  _AlertItem(
    id: 'n4',
    category: _Category.account,
    icon: Icons.event_outlined,
    color: AppColors.warning,
    softColor: AppColors.warningSoft,
    title: 'Pass Expiration Reminder',
    message:
        'Please check the validity of your Blue Vehicle Pass and coordinate with the appropriate office if renewal is required.',
    time: 'Sept. 16 · 9:00 AM',
  ),
];

// ---------------------------------------------------------------------------
// DRIVER ALERTS SCREEN
// ---------------------------------------------------------------------------

class DriverAlertsScreen extends StatefulWidget {
  const DriverAlertsScreen({super.key});

  @override
  State<DriverAlertsScreen> createState() => _DriverAlertsScreenState();
}

class _DriverAlertsScreenState extends State<DriverAlertsScreen> {
  _Filter _filter = _Filter.all;

  final Set<String> _readIds = {};

  List<_AlertItem> get _visibleAlerts => switch (_filter) {
        _Filter.all => _alerts,
        _Filter.parking =>
          _alerts.where((a) => a.category == _Category.parking).toList(),
        _Filter.account =>
          _alerts.where((a) => a.category == _Category.account).toList(),
      };

  bool _isUnread(_AlertItem alert) =>
      alert.startsUnread && !_readIds.contains(alert.id);

  int get _unreadCount =>
      _alerts.where(_isUnread).length;

  void _markAllAsRead() {
    setState(() {
      _readIds.addAll(_alerts.map((alert) => alert.id));
    });
  }

  void _selectFilter(_Filter filter) {
    setState(() {
      _filter = filter;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DriverPage(
      maxWidth: 850,
      children: [
        const DriverHeader(
          title: 'Notifications',
          subtitle: 'Stay updated with your parking activities',
          icon: Icons.notifications_none_outlined,
        ),
        const SizedBox(height: 22),

        _NotificationSummary(
          unreadCount: _unreadCount,
          totalCount: _alerts.length,
        ),

        const SizedBox(height: 22),

        const DriverSectionHeader(title: 'Notification Categories'),
        const SizedBox(height: 12),

        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _FilterChip(
              label: 'All',
              count: _alerts.length,
              selected: _filter == _Filter.all,
              onTap: () => _selectFilter(_Filter.all),
            ),
            _FilterChip(
              label: 'Parking',
              count: _alerts
                  .where((a) => a.category == _Category.parking)
                  .length,
              selected: _filter == _Filter.parking,
              onTap: () => _selectFilter(_Filter.parking),
            ),
            _FilterChip(
              label: 'Account',
              count: _alerts
                  .where((a) => a.category == _Category.account)
                  .length,
              selected: _filter == _Filter.account,
              onTap: () => _selectFilter(_Filter.account),
            ),
          ],
        ),

        const SizedBox(height: 22),

        DriverSectionHeader(
          title: 'Recent Notifications',
          action: _unreadCount > 0 ? 'Mark all as read' : null,
          onActionTap: _unreadCount > 0 ? _markAllAsRead : null,
        ),

        const SizedBox(height: 12),

        if (_visibleAlerts.isEmpty)
          const _EmptyAlerts()
        else
          for (final alert in _visibleAlerts)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _AlertCard(
                alert: alert,
                isUnread: _isUnread(alert),
                onTap: () {
                  setState(() {
                    _readIds.add(alert.id);
                  });
                },
              ),
            ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// NOTIFICATION SUMMARY
// ---------------------------------------------------------------------------

class _NotificationSummary extends StatelessWidget {
  const _NotificationSummary({
    required this.unreadCount,
    required this.totalCount,
  });

  final int unreadCount;
  final int totalCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.notifications_active_outlined,
              color: Colors.white,
              size: 25,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your Notifications',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$unreadCount unread out of $totalCount notifications',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (unreadCount > 0)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$unreadCount NEW',
                style: const TextStyle(
                  color: AppColors.navy,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            const Icon(
              Icons.check_circle_outline,
              color: Colors.white,
              size: 25,
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// FILTER CHIPS
// ---------------------------------------------------------------------------

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.primary : AppColors.border,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 9,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : AppColors.textMuted,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? Colors.white.withValues(alpha: 0.18)
                      : AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.textMuted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// ALERT CARD
// ---------------------------------------------------------------------------

class _AlertCard extends StatelessWidget {
  const _AlertCard({
    required this.alert,
    required this.isUnread,
    required this.onTap,
  });

  final _AlertItem alert;
  final bool isUnread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: isUnread
                ? const Border(
                    left: BorderSide(
                      color: AppColors.primary,
                      width: 4,
                    ),
                  )
                : null,
          ),
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DriverIconBox(
                icon: alert.icon,
                iconColor: alert.color,
                backgroundColor: alert.softColor,
                size: 44,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            alert.title,
                            style: TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight:
                                  isUnread ? FontWeight.w700 : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isUnread)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text(
                      alert.message,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          Icons.access_time,
                          size: 12,
                          color: AppColors.textMuted,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          alert.time,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          isUnread ? 'UNREAD' : 'READ',
                          style: TextStyle(
                            color: isUnread
                                ? AppColors.primary
                                : AppColors.textMuted,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// EMPTY STATE
// ---------------------------------------------------------------------------

class _EmptyAlerts extends StatelessWidget {
  const _EmptyAlerts();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 20,
          vertical: 38,
        ),
        child: Center(
          child: Column(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.notifications_off_outlined,
                  color: AppColors.textMuted,
                  size: 28,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'No notifications found',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              const Text(
                'There are no notifications in this category.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
