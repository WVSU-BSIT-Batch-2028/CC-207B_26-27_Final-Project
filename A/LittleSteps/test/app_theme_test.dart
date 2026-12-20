import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:littlesteps/theme/app_theme.dart';
import 'package:littlesteps/theme/app_tokens.dart';

void main() {
  group('AppTheme chip contrast', () {
    testWidgets(
      'renders selected ChoiceChip and FilterChip with white text on forest background',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: Column(
                children: [
                  ChoiceChip(
                    label: const Text('Selected Choice'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  FilterChip(
                    label: const Text('Selected Filter'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  ChoiceChip(
                    label: const Text('Unselected Choice'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                ],
              ),
            ),
          ),
        );

        Color? colorOf(String text) {
          final context = tester.element(find.text(text));
          return DefaultTextStyle.of(context).style.color;
        }

        expect(colorOf('Selected Choice'), AppColors.surfaceCard);
        expect(colorOf('Selected Filter'), AppColors.surfaceCard);
        expect(colorOf('Unselected Choice'), AppColors.textPrimary);
      },
    );
  });
}
