// "Help Desk" page (Figma "Customer Help"), opened from Profile ->
// Help & Support (/profile/help):
//   * Help & Support card: intro, shop contact and location, how a rental
//     works
//   * FAQs card: grouped questions in pink tiles that expand to the answer
//   * "Shop Contact Details" button: the shared Contact the shop dialog
// Text only: no database reads.
//
// OWNER: Member 2.

import 'package:flutter/material.dart';

import 'package:orange150_rental/core/config/shop_contact.dart';
import 'package:orange150_rental/core/theme/customer_colors.dart';
import 'package:orange150_rental/core/widgets/brand_app_bar.dart';
import 'package:orange150_rental/core/widgets/contact_shop.dart';
import 'package:orange150_rental/features/profile/models/help_content.dart';

/// The Help Desk page.
class HelpScreen extends StatelessWidget {
  /// Creates the page.
  const HelpScreen({super.key});

  /// FAQ tile fill and outline (Figma).
  static const Color _faqFill = Color(0xFFFDEDED);
  static const Color _faqBorder = Color(0xFFF2C4C4);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final body = theme.textTheme.bodyMedium;
    final bold = body?.copyWith(fontWeight: FontWeight.w600);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: const BrandAppBar(
        backgroundColor: CustomerColors.header,
        showLogo: false,
        titleTextStyle: CustomerColors.headerTitle,
        title: 'Help Desk',
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          _card(
            children: [
              Semantics(
                header: true,
                child: Text('Help & Support', style: heading),
              ),
              const SizedBox(height: 8),
              Text(HelpContent.intro, style: body),
              const SizedBox(height: 8),
              Text('Shop Contact & Location', style: bold),
              _bullet('Shop Name: ${ShopContact.name}', body),
              _bullet('Address: ${ShopContact.address}', body),
              _bullet('Contact Numbers: ${ShopContact.phonesText}', body),
              _bullet('GCash Number: ${ShopContact.gcash}', body),
              const SizedBox(height: 12),
              Text('How a Rental Works', style: bold),
              for (var i = 0; i < HelpContent.steps.length; i++)
                _bullet(
                  '${HelpContent.steps[i].$1}: ${HelpContent.steps[i].$2}',
                  body,
                  marker: '${i + 1}.',
                ),
            ],
          ),
          const SizedBox(height: 12),
          _card(
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Frequently Asked Questions (FAQs)',
                  style: heading,
                ),
              ),
              for (final (group, questions) in HelpContent.faqs) ...[
                const SizedBox(height: 12),
                Text(group, style: bold),
                for (final faq in questions) _FaqTile(faq: faq),
              ],
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: Colors.black87,
              side: const BorderSide(color: CustomerColors.navInactive),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => showContactShopDialog(context),
            child: const Text('Shop Contact Details'),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  /// An outlined white card around [children].
  Widget _card({required List<Widget> children}) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: CustomerColors.border),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  /// One list line with a [marker] in front.
  Widget _bullet(String text, TextStyle? style, {String marker = '•'}) =>
      Padding(
        padding: const EdgeInsets.only(left: 8, top: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 20, child: Text(marker, style: style)),
            Expanded(child: Text(text, style: style)),
          ],
        ),
      );
}

/// A pink question tile that opens to show its answer.
class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.faq});

  final Faq faq;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      side: const BorderSide(color: HelpScreen._faqBorder),
      borderRadius: BorderRadius.circular(8),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ExpansionTile(
        shape: shape,
        collapsedShape: shape,
        backgroundColor: HelpScreen._faqFill,
        collapsedBackgroundColor: HelpScreen._faqFill,
        iconColor: Colors.black87,
        collapsedIconColor: Colors.black87,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12),
        childrenPadding: EdgeInsets.zero,
        title: Text(faq.question),
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(1, 0, 1, 1),
            padding: const EdgeInsets.all(12),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(8)),
            ),
            child: Text(faq.answer),
          ),
        ],
      ),
    );
  }
}
