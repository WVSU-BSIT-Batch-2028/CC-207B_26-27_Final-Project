// My Bookings as order tabs (customer redesign, Phase 1):
//   To Pay | To Pick Up | Rented | Completed | Cancelled
// (grouping rules in shared/models/customer_booking_tab.dart). The tab can
// be chosen by link, e.g. /my-bookings?tab=to-pay, which is how the
// Profile shortcut icons open the right tab.
//
// All bookings are loaded once; each tab shows its share. Pull to refresh
// on every tab; loading, empty (per tab) and error with Retry states.
//
// OWNER: Member 2.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/widgets/brand_app_bar.dart';
import 'package:orange150_rental/core/widgets/empty_view.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/features/my_bookings/models/my_booking.dart';
import 'package:orange150_rental/features/my_bookings/services/my_bookings_service.dart';
import 'package:orange150_rental/features/my_bookings/widgets/booking_card.dart';
import 'package:orange150_rental/shared/models/customer_booking_tab.dart';
import 'package:orange150_rental/core/theme/customer_colors.dart';

/// The customer's bookings, split into tabs (To Pay, Reserved, and so on).
class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({
    super.key,
    this.initialTab = CustomerBookingTab.toPay,
  });

  /// Tab to open first (from ?tab=).
  final CustomerBookingTab initialTab;

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

/// State for [MyBookingsScreen]: the tab controller and the bookings load.
class _MyBookingsScreenState extends State<MyBookingsScreen>
    with SingleTickerProviderStateMixin {
  final _service = MyBookingsService();
  late Future<List<MyBooking>> _future;
  late final TabController _tabs = TabController(
    length: CustomerBookingTab.values.length,
    vsync: this,
    initialIndex: widget.initialTab.index,
  );

  /// How many bookings each tab has (the count badges, as on Profile).
  Map<CustomerBookingTab, int> _counts = const {};

  @override
  void initState() {
    super.initState();
    _future = _track(_service.listMyBookings());
  }

  /// Keeps [_counts] in step with the loaded bookings (same count as the
  /// Profile shortcuts: CustomerBookingTab.countAll).
  Future<List<MyBooking>> _track(Future<List<MyBooking>> future) {
    future.then((all) {
      if (!mounted) return;
      setState(
        () => _counts = CustomerBookingTab.countAll(all.map((b) => b.booking)),
      );
    }, onError: (_) {});
    return future;
  }

  @override
  void didUpdateWidget(MyBookingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new ?tab= link (e.g. from Profile) switches the tab.
    if (widget.initialTab != oldWidget.initialTab) {
      _tabs.animateTo(widget.initialTab.index);
    }
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  /// Reloads the bookings (pull to refresh).
  Future<void> _reload() async {
    final next = _track(_service.listMyBookings());
    setState(() => _future = next);
    try {
      await next;
    } catch (_) {
      // The FutureBuilder shows the error state.
    }
  }

  /// Opens [booking] and reloads when coming back.
  Future<void> _openDetails(MyBooking booking) async {
    await context.pushNamed(
      RouteNames.customerBookingDetails,
      pathParameters: {'bookingId': booking.booking.id},
    );
    if (mounted) _reload(); // refresh in case it was cancelled
  }

  /// "Book again" on the Cancelled tab opens the item page.
  void _bookAgain(MyBooking booking) {
    if (booking.items.isEmpty) {
      _openDetails(booking);
      return;
    }
    context.go('${RoutePaths.browse}/item/${booking.items.first.id}');
  }

  static const Map<CustomerBookingTab, String> _emptyText = {
    CustomerBookingTab.toPay:
        'Nothing to pay. Reserve a gown or suit to start.',
    CustomerBookingTab.toPickUp: 'No reservations waiting for pick-up.',
    CustomerBookingTab.rented: 'You have nothing rented right now.',
    CustomerBookingTab.completed: 'Completed rentals will appear here.',
    CustomerBookingTab.cancelled: 'No cancelled or expired requests.',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F0F0),
      // Customer redesign 2: shared header with the Orange 150 mark (H4).
      appBar: BrandAppBar(
        backgroundColor: CustomerColors.header,
        showLogo: false,
        titleTextStyle: CustomerColors.headerTitle,
        title: 'My Bookings',
        // Figma: the tabs sit on a white band under the red header; the
        // selected tab is bold with a red underline (not color alone).
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(kTextTabBarHeight),
          child: ColoredBox(
            color: Colors.white,
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: const Color(0xFF191718),
              unselectedLabelColor: const Color(0xFF4D4445),
              labelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
              ),
              unselectedLabelStyle: const TextStyle(fontSize: 13),
              indicatorColor: CustomerColors.brand,
              dividerColor: CustomerColors.border,
              tabs: [
                for (final tab in CustomerBookingTab.values)
                  (_counts[tab] ?? 0) > 0
                      // A small pink count badge next to the label, on
                      // every tab that has bookings (hidden at 0).
                      ? Tab(
                          child: Semantics(
                            label: '${tab.label}, ${_counts[tab]}',
                            excludeSemantics: true,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(tab.label),
                                const SizedBox(width: 6),
                                Container(
                                  constraints: const BoxConstraints(
                                    minWidth: 20,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF4E3E6),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    '${_counts[tab]}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: CustomerColors.brand,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Tab(text: tab.label),
              ],
            ),
          ),
        ),
      ),
      body: FutureBuilder<List<MyBooking>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const LoadingView(message: 'Loading your bookings...');
          }
          if (snap.hasError) {
            return ErrorView(
              message: 'Could not load your bookings. Please try again.',
              onRetry: _reload,
            );
          }
          final all = snap.data!;
          return TabBarView(
            controller: _tabs,
            children: [
              for (final tab in CustomerBookingTab.values)
                _tabList(
                  tab,
                  all
                      .where((b) => CustomerBookingTab.of(b.booking) == tab)
                      .toList(),
                ),
            ],
          );
        },
      ),
    );
  }

  /// The bookings for one tab, or an empty message.
  Widget _tabList(CustomerBookingTab tab, List<MyBooking> bookings) {
    return RefreshIndicator(
      onRefresh: _reload,
      child: bookings.isEmpty
          // Scrollable so pull to refresh still works when empty.
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                const SizedBox(height: 80),
                EmptyView(
                  icon: Icons.receipt_long_outlined,
                  message: _emptyText[tab]!,
                  actionLabel: tab == CustomerBookingTab.toPay
                      ? 'Browse gowns and suits'
                      : null,
                  onAction: tab == CustomerBookingTab.toPay
                      ? () => context.goNamed(RouteNames.browse)
                      : null,
                ),
              ],
            )
          : ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: bookings.length,
              itemBuilder: (context, i) => BookingCard(
                myBooking: bookings[i],
                onTap: () => _openDetails(bookings[i]),
                onAction: tab == CustomerBookingTab.cancelled
                    ? () => _bookAgain(bookings[i])
                    : null,
              ),
            ),
    );
  }
}
