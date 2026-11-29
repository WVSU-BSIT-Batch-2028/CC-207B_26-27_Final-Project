import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:websupark/screens/head_security/head_data.dart';
import 'package:websupark/screens/head_security/head_models.dart';
import 'package:websupark/screens/head_security/head_navigation.dart';
import 'package:websupark/screens/head_security/head_sample_data.dart';
import 'package:websupark/screens/head_security/head_widgets.dart';
import 'package:websupark/theme/app_colors.dart';

/// One notification = one reported violation.
class HeadNotification {
  const HeadNotification({required this.violation, required this.read});

  final HeadViolation violation;
  final bool read;

  String get id => violation.id;
  DateTime get time => violation.time;
  String get title => 'New violation reported';
  String get detail =>
      '${violation.plate} · ${violation.type} · ${violation.detectedAreaId}';
}

/// Keeps the notification list live for the whole head-security session.
/// It listens to the violations collection (guards create them) and to a
/// small per-user document that remembers which ones were already read.
class HeadNotifications extends ChangeNotifier {
  HeadNotifications._();
  static final HeadNotifications instance = HeadNotifications._();

  StreamSubscription<List<HeadViolation>>? _violationSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _readSub;

  List<HeadViolation> _violations = const [];
  Set<String> _readIds = {};

  List<HeadViolation> get violations => _violations;

  /// Violations that are not resolved yet (used by the sidebar badge).
  int get openViolationCount =>
      _violations.where((v) => v.status != ViolationStatus.resolved).length;

  DocumentReference<Map<String, dynamic>>? get _stateDoc {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return null;
    return FirebaseFirestore.instance
        .collection('head_notification_state')
        .doc(uid);
  }

  void start() {
    if (_violationSub != null) return;

    _violationSub = HeadData.watchViolations().listen((list) {
      _violations = list;
      notifyListeners();
    }, onError: (_) {});

    _readSub = _stateDoc?.snapshots().listen((doc) {
      final ids = doc.data()?['readIds'];
      _readIds = ids is List ? ids.whereType<String>().toSet() : {};
      notifyListeners();
    }, onError: (_) {});
  }

  void stop() {
    _violationSub?.cancel();
    _readSub?.cancel();
    _violationSub = null;
    _readSub = null;
    _violations = const [];
    _readIds = {};
    notifyListeners();
  }

  /// Only the last 14 days can be "unread". Older reports are history.
  bool _isRead(HeadViolation v) =>
      _readIds.contains(v.id) || v.time.isBefore(historyStart());

  List<HeadNotification> get items => [
    for (final v in _violations)
      HeadNotification(violation: v, read: _isRead(v)),
  ]..sort((a, b) => b.time.compareTo(a.time));

  int get unreadCount => items.where((n) => !n.read).length;

  Future<void> markRead(String id) async {
    _readIds = {..._readIds, id};
    notifyListeners();
    try {
      await _stateDoc?.set({
        'readIds': FieldValue.arrayUnion([id]),
      }, SetOptions(merge: true));
    } catch (_) {
      // Offline or no permission: the local copy still works this session.
    }
  }

  Future<void> markAllRead() async {
    final ids = items.where((n) => !n.read).map((n) => n.id).toList();
    if (ids.isEmpty) return;
    _readIds = {..._readIds, ...ids};
    notifyListeners();
    try {
      await _stateDoc?.set({
        'readIds': FieldValue.arrayUnion(ids),
      }, SetOptions(merge: true));
    } catch (_) {}
  }
}

/// "5m ago", "2h ago", "Yesterday at 3:30 PM", "Nov 21 at 10:42 AM".
String timeAgo(DateTime time) {
  final now = DateTime.now();
  final diff = now.difference(time);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
  if (isSameDay(time, now)) return '${diff.inHours}h ago';
  final yesterday = startOfDay(now).subtract(const Duration(days: 1));
  if (isSameDay(time, yesterday)) return 'Yesterday at ${formatTime(time)}';
  return '${formatDate(time).replaceAll(', ${time.year}', '')} at ${formatTime(time)}';
}

// ---------- Bell button + dropdown panel ----------

class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: HeadNotifications.instance,
      builder: (context, _) {
        final unread = HeadNotifications.instance.unreadCount;
        return Tooltip(
          message: 'Notifications',
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => showDialog<void>(
              context: context,
              barrierColor: Colors.black26,
              builder: (_) => const _NotificationPanel(),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Badge(
                isLabelVisible: unread > 0,
                label: Text(unread > 99 ? '99+' : '$unread'),
                child: Icon(
                  unread > 0
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_none,
                  size: 20,
                  color: unread > 0 ? AppColors.action : AppColors.textMuted,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NotificationPanel extends StatefulWidget {
  const _NotificationPanel();

  @override
  State<_NotificationPanel> createState() => _NotificationPanelState();
}

class _NotificationPanelState extends State<_NotificationPanel> {
  bool _unreadOnly = false;

  String _groupOf(DateTime t) {
    final now = DateTime.now();
    if (isSameDay(t, now)) return 'Today';
    if (isSameDay(t, startOfDay(now).subtract(const Duration(days: 1)))) {
      return 'Yesterday';
    }
    return 'Earlier';
  }

  void _open(HeadNotification n) {
    HeadNotifications.instance.markRead(n.id);
    Navigator.of(context).pop();
    HeadNavigator.go(HeadPages.violations, incidentId: n.id);
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.only(top: 64, right: 24, left: 12),
        child: Material(
          color: AppColors.surface,
          elevation: 8,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400, maxHeight: 560),
            child: ListenableBuilder(
              listenable: HeadNotifications.instance,
              builder: (context, _) {
                final all = HeadNotifications.instance.items;
                final shown = _unreadOnly
                    ? all.where((n) => !n.read).toList()
                    : all;

                // Build "Today / Yesterday / Earlier" sections, newest first.
                final children = <Widget>[];
                String? lastGroup;
                for (final n in shown) {
                  final group = _groupOf(n.time);
                  if (group != lastGroup) {
                    children.add(
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        child: Text(
                          group,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    );
                    lastGroup = group;
                  }
                  children.add(_tile(n));
                }

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 4),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Notifications',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed:
                                HeadNotifications.instance.unreadCount == 0
                                ? null
                                : HeadNotifications.instance.markAllRead,
                            child: const Text('Mark all as read'),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('All'),
                            selected: !_unreadOnly,
                            onSelected: (_) =>
                                setState(() => _unreadOnly = false),
                          ),
                          ChoiceChip(
                            label: const Text('Unread'),
                            selected: _unreadOnly,
                            onSelected: (_) =>
                                setState(() => _unreadOnly = true),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Flexible(
                      child: shown.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(32),
                              child: Center(
                                child: Text(
                                  'No notifications yet.',
                                  style: TextStyle(color: AppColors.textMuted),
                                ),
                              ),
                            )
                          : ListView(
                              shrinkWrap: true,
                              padding: const EdgeInsets.only(bottom: 8),
                              children: children,
                            ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(HeadNotification n) {
    final color = violationColor(n.violation.status);
    return InkWell(
      onTap: () => _open(n),
      child: Container(
        color: n.read ? null : AppColors.action.withValues(alpha: 0.06),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(icon: Icons.warning_amber_rounded, color: color, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: n.read ? FontWeight.w500 : FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    n.detail,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    timeAgo(n.time),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: n.read ? FontWeight.w400 : FontWeight.w600,
                      color: n.read ? AppColors.textMuted : AppColors.action,
                    ),
                  ),
                ],
              ),
            ),
            if (!n.read)
              const Padding(
                padding: EdgeInsets.only(top: 14, left: 8),
                child: Icon(Icons.circle, size: 10, color: AppColors.action),
              ),
          ],
        ),
      ),
    );
  }
}
