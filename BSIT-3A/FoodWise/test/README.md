# FoodWise Flutter tests

Run from the FoodWise project directory:

```sh
flutter pub get
flutter test --coverage
flutter analyze
```

The suite uses only existing dependencies. HTTP responses and device preferences
are mocked; no real accounts, email messages, catalog mutations, or credentials
are needed. Coverage is written to `coverage/lcov.info`.

## Coverage areas

- `models_test.dart`: food/category parsing, invalid prices and identities,
  image URL handling, discovery filters and sorting, saved snapshot validation.
- `recommendations_test.dart`: English/Filipino requests, exclusions, allergy
  confirmation, hybrid suggestion limits, dietary eligibility and ranking.
- `planner_test.dart`: exact centavo budgets, distinct listings, meal-time/type
  constraints, priorities, locked choices, and exhaustive enumeration comparison.
- `saved_plan_service_test.dart`: persistence, duplicate/replace/delete behavior,
  account isolation, concurrent writes, session changes and corrupt storage.
- `catalog_service_test.dart`: pagination, deduplication, language encoding,
  invalid records, categories and HTTP/response failures.
- `account_services_test.dart`: authentication request contracts, password
  reauthentication, profile updates, avatar input validation, favorites,
  dietary persistence, signed-out guards and the student food controller.
- `app_feedback_test.dart`: user-facing error translation and private-detail hiding.
- `widgets_test.dart`: auth form validation, password visibility, category
  selection, discovery reset/counts, feedback callbacks and exclusion details.
- `meal_planner_screen_test.dart`: generation, invalid budgets, empty catalogs
  and invalidating results when inputs change.
