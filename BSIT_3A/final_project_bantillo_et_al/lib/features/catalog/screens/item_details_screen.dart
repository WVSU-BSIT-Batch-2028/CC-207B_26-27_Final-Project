// Item details, Figma "Item View":
//   * full-width swipeable photo carousel with a black back button on it
//   * name with the favorites heart, red price "/ 3-day rental", type,
//     description, the size chip, a cream "Included with your rental" box,
//     then the availability calendar (kept: tapping a date reserves it)
//   * a sticky bottom bar: "Add to Favorites" (the same toggle as the
//     heart; guests are asked to sign in) and a maroon "Book Now"
//
// Book Now:
//   * guests go to Login and come back here afterwards (?from=...)
//   * signed-in customers get the Reserve sheet to pick the event date,
//     then the checkout opens: /reserve/:itemId/checkout?date=yyyy-MM-dd
//     (route defined in reservation_routes.dart; opened by path only)
//
// Guests reach Login with push, so Back returns here (H3).
//
// OWNER: Member 1.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:orange150_rental/core/router/route_names.dart';
import 'package:orange150_rental/core/services/session_controller.dart';
import 'package:orange150_rental/core/theme/app_colors.dart';
import 'package:orange150_rental/core/utils/error_messages.dart';
import 'package:orange150_rental/core/utils/formatters.dart';
import 'package:orange150_rental/core/widgets/error_view.dart';
import 'package:orange150_rental/core/widgets/loading_view.dart';
import 'package:orange150_rental/core/widgets/sticky_action_bar.dart';
import 'package:orange150_rental/features/catalog/services/catalog_service.dart';
import 'package:orange150_rental/features/catalog/widgets/availability_calendar.dart';
import 'package:orange150_rental/features/catalog/widgets/favorite_button.dart';
import 'package:orange150_rental/features/catalog/services/favorites_controller.dart';
import 'package:orange150_rental/features/catalog/widgets/photo_carousel.dart';
import 'package:orange150_rental/features/catalog/widgets/reserve_date_sheet.dart';
import 'package:orange150_rental/core/utils/event_date_rules.dart';
import 'package:orange150_rental/shared/models/item.dart';
import 'package:orange150_rental/core/theme/customer_colors.dart';
import 'package:orange150_rental/core/widgets/back_or_home_button.dart';

/// The item plus its booked days for the availability calendar.
class _DetailsData {
  const _DetailsData(this.item, this.blockedDays);

  final Item item;
  final Set<DateTime> blockedDays;
}

/// Displays the photos and information of one rentable item.
class ItemDetailsScreen extends StatefulWidget {
  /// Creates the screen for [itemId].
  const ItemDetailsScreen({super.key, required this.itemId});

  /// Path parameter from the route.
  final String itemId;

  @override
  State<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

/// State for [ItemDetailsScreen]: loads the item and its booked dates.
class _ItemDetailsScreenState extends State<ItemDetailsScreen> {
  final CatalogService _service = CatalogService();
  late Future<_DetailsData> _future;

  /// Booking window offered: from tomorrow, for one year.
  final DateTime _earliest = EventDateRules.earliestEventDate();
  late final DateTime _latest = DateTime(
    _earliest.year + 1,
    _earliest.month,
    _earliest.day,
  );

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  /// Loads the item and its booked dates; dates that fail to load count as none blocked.
  Future<_DetailsData> _load() async {
    final item = await _service.getItem(widget.itemId);
    Set<DateTime> blocked;
    try {
      blocked = (await _service.getBlockedDates(
        itemId: widget.itemId,
        from: _earliest.subtract(const Duration(days: 1)),
        to: _latest.add(const Duration(days: 1)),
      )).toSet();
    } catch (_) {
      blocked = {}; // the date is checked again at checkout
    }
    return _DetailsData(item, blocked);
  }

  /// Reserve Now (or tapping a free date on the calendar).
  Future<void> _reserve(_DetailsData data, {DateTime? date}) async {
    // Guests sign in first and come back to this item.
    if (!SessionController.instance.isSignedIn) {
      final here = GoRouterState.of(context).uri.toString();
      // push (not go), so Back from Login returns to this item without
      // reserving (H3). The reason makes Login say why (H2).
      context.pushNamed(
        RouteNames.login,
        queryParameters: {
          'from': here,
          LoginReasons.param: LoginReasons.reserve,
        },
      );
      return;
    }
    final chosen = await showReserveDateSheet(
      context,
      item: data.item,
      blockedDays: data.blockedDays,
      earliest: _earliest,
      latest: _latest,
      initial: date,
    );
    if (chosen == null || !mounted) return;
    // Checkout route of the reservation feature (by path, no import).
    context.push(
      '${RoutePaths.reservePrefix}/${data.item.id}/checkout'
      '?date=${Formatters.isoDate(chosen)}',
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_DetailsData>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        final body = switch (snapshot.connectionState) {
          ConnectionState.done when snapshot.hasError => ErrorView(
            message: friendlyErrorMessage(
              snapshot.error!,
              fallback:
                  'This item could not be loaded. It may no longer be '
                  'available.',
            ),
            onRetry: () => setState(() => _future = _load()),
          ),
          ConnectionState.done => _details(data!),
          _ => const LoadingView(message: 'Loading item...'),
        };
        return Scaffold(
          backgroundColor: Colors.white,
          // Figma Item View: no app bar; a black back button sits on the
          // photo (always shown, also while loading or on errors).
          body: Stack(
            children: [
              body,
              Positioned(
                top: 0,
                left: 0,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Material(
                      // Figma: rounded, see-through dark square.
                      color: const Color(0x80000000),
                      borderRadius: BorderRadius.circular(6),
                      child: BackButton(
                        color: Colors.white,
                        onPressed: () => goBackOr(context, RoutePaths.browse),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Sticky Chat Now / Book Now bar once the item is loaded.
          bottomNavigationBar: data == null
              ? null
              : StickyActionBar(
                  // Figma: "Add to Favorites" (outlined) and "Book Now".
                  leading: SizedBox(
                    width: (MediaQuery.sizeOf(context).width - 44) / 2,
                    child: ListenableBuilder(
                      listenable: FavoritesController.instance,
                      builder: (context, _) {
                        final saved = FavoritesController.instance.isFavorite(
                          widget.itemId,
                        );
                        return OutlinedButton(
                          onPressed: () =>
                              toggleFavorite(context, widget.itemId),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: CustomerColors.brand,
                            side: const BorderSide(color: CustomerColors.brand),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: Text(
                            saved ? 'Saved to Favorite' : 'Add to Favorite',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
                    ),
                  ),
                  action: FilledButton(
                    onPressed: () => _reserve(data),
                    style: FilledButton.styleFrom(
                      backgroundColor: _bookColor,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(11),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: const Text('Book Now'),
                  ),
                ),
        );
      },
    );
  }

  /// The item facts (size, colour, price and so on) under the photos.
  Widget _details(_DetailsData data) {
    final item = data.item;
    const label = TextStyle(
      color: _labelColor,
      fontSize: 12,
      fontWeight: FontWeight.w700,
    );
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        PhotoCarousel(urls: item.photoUrls, label: item.name),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 12, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Name with the favorites heart on the right.
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.name,
                      style: const TextStyle(
                        color: Color(0xFF173432),
                        fontSize: 23,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  FavoriteButton(itemId: widget.itemId, itemName: item.name),
                ],
              ),
              const SizedBox(height: 8),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: Formatters.peso(item.price),
                      style: const TextStyle(
                        color: CustomerColors.brand,
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const TextSpan(
                      text: '  / 3-day rental',
                      style: TextStyle(color: Color(0xFF857B7D), fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${item.type.label} · ${item.ageGroup.label}',
                style: const TextStyle(color: _mutedColor, fontSize: 13),
              ),
              if (item.description.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Description', style: label),
                const SizedBox(height: 4),
                Text(
                  item.description,
                  style: const TextStyle(
                    color: _mutedColor,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              // Each item is one size; shown like the selected size chip.
              const Text('Available Sizes', style: label),
              const SizedBox(height: 10),
              Container(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E1E1E),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  item.size.isEmpty ? 'One size' : item.size,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _inclusions(item, label),
              const SizedBox(height: 24),
              const Text('Availability', style: label),
              const SizedBox(height: 4),
              const Text(
                'Tap a free date to reserve it as your event date.',
                style: TextStyle(color: _mutedColor, fontSize: 13),
              ),
              const SizedBox(height: 8),
              AvailabilityCalendar(
                blockedDays: data.blockedDays,
                earliest: _earliest,
                latest: _latest,
                onSelect: (date) => _reserve(data, date: date),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Cream "Included with your rental" box with a check per accessory.
  Widget _inclusions(Item item, TextStyle label) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF8F3),
        border: Border.all(color: Colors.black),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Included with your rental', style: label),
          const SizedBox(height: 12),
          if (item.inclusions.isEmpty)
            const Text(
              'No accessories are included with this item.',
              style: TextStyle(color: _inkColor, fontSize: 12),
            )
          else
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                for (final inclusion in item.inclusions)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.check_box_outlined,
                        size: 16,
                        color: AppColors.warningOrange,
                      ),
                      const SizedBox(width: 7),
                      Text(
                        inclusion,
                        style: const TextStyle(color: _inkColor, fontSize: 12),
                      ),
                    ],
                  ),
              ],
            ),
          const SizedBox(height: 12),
          const Text(
            'Accessories come free with the item. Damaged accessories will '
            'be charged.',
            style: TextStyle(color: _mutedColor, fontSize: 11),
          ),
        ],
      ),
    );
  }
}

// Figma Item View colors.
const Color _bookColor = Color(0xFF751C2D);
const Color _labelColor = Color(0xFF4D4445);
const Color _mutedColor = Color(0xFF746B6C);
const Color _inkColor = Color(0xFF263130);
