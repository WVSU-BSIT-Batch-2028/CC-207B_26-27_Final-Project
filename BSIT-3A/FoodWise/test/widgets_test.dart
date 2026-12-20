import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:foodwise/screens/auth/login_screen.dart';
import 'package:foodwise/screens/auth/register_screen.dart';
import 'package:foodwise/screens/auth/forgot_password_screen.dart';
import 'package:foodwise/screens/auth/reset_password_screen.dart';
import 'package:foodwise/models/food_category.dart';
import 'package:foodwise/models/discovery_filter.dart';
import 'package:foodwise/widgets/category_strip.dart';
import 'package:foodwise/widgets/discovery_filter_sheet.dart';
import 'package:foodwise/widgets/feedback_banner.dart';
import 'package:foodwise/widgets/meal_exclusion_panel.dart';
import 'package:foodwise/services/meal_service.dart';
import 'package:foodwise/utils/app_feedback.dart';

import 'helpers/fixtures.dart';

void main() {
  Future<void> mount(WidgetTester tester, Widget child) async {
    await tester.binding.setSurfaceSize(const Size(1000, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: child));
  }

  for (final entry in <String, Widget>{
    'login': const LoginScreen(),
    'registration': const RegisterScreen(),
    'forgot password': const ForgotPasswordScreen(),
    'reset password': const ResetPasswordScreen(),
  }.entries) {
    testWidgets('${entry.key} rejects empty form before contacting backend', (
      tester,
    ) async {
      await mount(tester, entry.value);
      final form = tester.state<FormState>(find.byType(Form));
      expect(form.validate(), isFalse);
      await tester.pump();
      expect(
        find.textContaining(
          entry.key == 'reset password'
              ? 'eight characters'
              : entry.key == 'registration'
              ? 'Please enter your full name'
              : 'valid email',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'login validates entered values and toggles password visibility',
    (tester) async {
      await mount(tester, const LoginScreen());
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'student@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'password123');
      expect(tester.state<FormState>(find.byType(Form)).validate(), isTrue);
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
        isTrue,
      );
      await tester.tap(find.byIcon(Icons.visibility_outlined));
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
        isFalse,
      );
    },
  );
  testWidgets(
    'registration rejects mismatched passwords and accepts optional blank phone',
    (tester) async {
      await mount(tester, const RegisterScreen());
      for (final entry in {
        0: 'Student Name',
        2: 'student@example.com',
        3: 'password123',
        4: 'different123',
      }.entries) {
        await tester.enterText(
          find.byType(TextFormField).at(entry.key),
          entry.value,
        );
      }
      expect(tester.state<FormState>(find.byType(Form)).validate(), isFalse);
      await tester.pump();
      expect(find.text('Passwords do not match'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(4), 'password123');
      expect(tester.state<FormState>(find.byType(Form)).validate(), isTrue);
    },
  );
  testWidgets('forgot password retains supplied email', (tester) async {
    await mount(
      tester,
      const ForgotPasswordScreen(initialEmail: 'student@example.com'),
    );
    expect(find.text('student@example.com'), findsOneWidget);
    expect(tester.state<FormState>(find.byType(Form)).validate(), isTrue);
  });
  testWidgets('category selection and all meals invoke callbacks', (
    tester,
  ) async {
    String? selection = 'Lunch';
    await mount(
      tester,
      Scaffold(
        body: FoodWiseCategoryStrip(
          categories: const [FoodCategory(id: 'l', name: 'Lunch')],
          selectedCategory: selection,
          onSelected: (v) => selection = v,
        ),
      ),
    );
    await tester.tap(find.text('All meals'));
    expect(selection, isNull);
    await tester.tap(find.text('Lunch'));
    expect(selection, 'Lunch');
  });
  testWidgets('filter count updates and reset restores all listings', (
    tester,
  ) async {
    await mount(
      tester,
      Scaffold(
        body: DiscoveryFilterSheet(
          initial: const DiscoveryFilter(),
          foods: [
            food(),
            food(id: 'b', price: 100),
          ],
          savedIds: const {},
          query: '',
        ),
      ),
    );
    expect(find.text('Show 2 meals'), findsOneWidget);
    await tester.tap(find.text('Up to ₱50'));
    await tester.pump();
    expect(find.text('Show 1 meal'), findsOneWidget);
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.text('Show 2 meals'), findsOneWidget);
  });
  testWidgets('feedback actions, dismissal and loading lockout', (
    tester,
  ) async {
    var actions = 0;
    var dismissals = 0;
    final data = AppFeedback.success(
      'Saved',
      'Plan saved',
      actionLabel: 'View',
    );
    await mount(
      tester,
      Scaffold(
        body: FeedbackBanner(
          feedback: data,
          onAction: () => actions++,
          onDismiss: () => dismissals++,
        ),
      ),
    );
    await tester.tap(find.text('View'));
    await tester.tap(find.byTooltip('Dismiss message'));
    expect(actions, 1);
    expect(dismissals, 1);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FeedbackBanner(
            feedback: data,
            onAction: () => actions++,
            actionLoading: true,
          ),
        ),
      ),
    );
    expect(
      tester.widget<TextButton>(find.byType(TextButton)).onPressed,
      isNull,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
  testWidgets('exclusion explanations expand and empty panel stays hidden', (
    tester,
  ) async {
    await mount(
      tester,
      Scaffold(
        body: MealExclusionPanel(
          exclusions: [MealExclusion(meal(), 'Over budget')],
        ),
      ),
    );
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    expect(find.text('Over budget'), findsOneWidget);
    await tester.pumpWidget(
      const MaterialApp(home: MealExclusionPanel(exclusions: [])),
    );
    expect(find.byType(ExpansionTile), findsNothing);
  });
}
