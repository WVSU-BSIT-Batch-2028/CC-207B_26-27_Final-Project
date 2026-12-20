import 'package:flutter/material.dart';
import '../../../data/account_content.dart';
import '../../../app/theme.dart';
import '../widgets/account_widgets.dart';

/* ------------------------------------------------------ Help and Support */

/// Three large cards, built from [kHelpOptions]; each opens its page on [kInfoSite].
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(
      route: AccountRoute.help,
      onBack: onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < kHelpOptions.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            PressTile(
              large: true,
              title: kHelpOptions[i].title,
              description: kHelpOptions[i].description,
              onTap: () => openInfoSite(kHelpOptions[i].sitePath),
            ),
          ],
        ],
      ),
    );
  }
}

/* ---------------------------------------------------------------------- FAQ */

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key, required this.onBack, required this.onNavigate, required this.onLoginRequired});
  final VoidCallback onBack;

  /// Where an FAQ navigation card sends the user (decided by the Dashboard).
  final ValueChanged<AppDestination> onNavigate;

  /// A guest tapped a locked card and chose Log in.
  final VoidCallback onLoginRequired;

  @override
  Widget build(BuildContext context) {
    return AccountScaffold(
      route: AccountRoute.faq,
      onBack: onBack,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Text(kFaqHeading, style: jost(size: 28, weight: FontWeight.w700, color: AppColors.deep)),
          ),
          const SizedBox(height: 22),
          for (var i = 0; i < kFaqItems.length; i++) ...[
            if (i > 0) ...[
              const SizedBox(height: 18),
              Divider(height: 1, color: rgba(205, 123, 180, .35)),
              const SizedBox(height: 18),
            ],
            _FaqEntry(number: i + 1, item: kFaqItems[i], onNavigate: onNavigate, onLoginRequired: onLoginRequired),
          ],
        ],
      ),
    );
  }
}

class _FaqEntry extends StatelessWidget {
  const _FaqEntry({
    required this.number,
    required this.item,
    required this.onNavigate,
    required this.onLoginRequired,
  });
  final int number;
  final FaqItem item;
  final ValueChanged<AppDestination> onNavigate;
  final VoidCallback onLoginRequired;

  @override
  Widget build(BuildContext context) {
    final action = item.action;
    final type = AccountScope.of(context).type;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.only(right: 12, top: 1),
              decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.pur),
              child: Center(
                child: Text('$number', style: jost(size: 14, weight: FontWeight.w700, color: Colors.white)),
              ),
            ),
            Expanded(
              child: Text(
                item.question,
                style: jost(size: 17.5, weight: FontWeight.w700, height: 1.3, color: AppColors.deep),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(left: 40),
          child: Text(item.answer, style: jost(size: 15.2, height: 1.6, color: AppColors.ink)),
        ),
        if (action != null) ...[
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(left: 40),
            child: PressTile(
              title: action.label,
              // e.g. TARA Lens is unavailable to guests
              disabled: !canOpenDestination(type, action.destination),
              onLockedTap: () async {
                final login = await showLoginRequiredDialog(
                  context,
                  feature: kDestinationNames[action.destination] ?? 'This feature',
                );
                if (login) onLoginRequired();
              },
              onTap: () => onNavigate(action.destination),
            ),
          ),
        ],
      ],
    );
  }
}