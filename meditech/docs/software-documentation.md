# MediTech: A Mobile-Based Cross-Pharmacy Medicine Search and Reservation Platform

**Final Project Document**

CC 207B – Applications Development and Emerging Technologies

Prepared by:

John Kim D. Alunan  
Luisa Rose D. Brillantes  
Hannah Leigh F. Fernandez  
Lyka R. Lamparero  
John Emmanuel L. Pieza

November 2026

---

## I. Overview and Introduction

### 1.1 App Name

“MediTech: A Mobile-Based Cross-Pharmacy Medicine Search and Reservation Platform”

### 1.2 Purpose and Target Users or Client

Access to medicine depends on both its availability and whether patients can find reliable information about where it is sold and how much it costs before travelling. Without that information, patients and caregivers may need to contact or visit several pharmacies to find a prescribed medicine [1, 2]. A 2019 study of medicine outlets across six Philippine regions found that the average availability of lowest-priced generic medicines was 25.0% in public outlets and 35.4% in private outlets [3]. These figures provide national background, they are not current estimates for Iloilo City or for independent pharmacies. Research in the Philippines has also identified supply-chain and information-system challenges that can contribute to medicine shortages [4].

MediTech addresses the information gap by allowing users to search participating pharmacies for reported medicine availability and prices, view pharmacy locations, and request reservations for pickup. The platform aims to help users check information before travelling. It does not eliminate medicine shortages or guarantee that reported stock is current. Its effect on travel costs and pharmacy workload must be evaluated rather than assumed.

MediTech is intended for Philippine communities, including Iloilo City, where residents rely on neighborhood pharmacies as well as chain drugstores. Its primary users are patients seeking prescribed medicines and participating community pharmacies that maintain inventory and process reservations. Older adults and people taking long-term medicines may benefit from clear, readable search results and pickup instructions. Pharmacy personnel need tools to update inventory, review reservations, verify prescriptions when required, and confirm pickups.

Family caregivers and pabili or delivery riders may help patients coordinate or collect medicines. In the MVP, they use their own patient accounts; dedicated permissions for acting on another person’s account are planned for future work. A platform administrator supports pharmacy verification and catalogue management. Caregivers’ and riders’ access is therefore limited to what their own account and the current system allow.

National studies and policy discussions support the importance of medicine availability information, but do not establish local outcomes for MediTech. For example, a 2026 report described a proposed Cebu City ordinance on publicly accessible pharmacy inventory information; it was a proposal, not an enacted requirement, and focused on branches under common ownership [5]. National health-spending figures likewise do not measure local medicine-search or transportation costs [6]. MediTech’s evaluation should focus on observable search, reservation, and pharmacy workflows.

| App entry point | Device | Primary users |
| --- | --- | --- |
| `lib/main_customer.dart` | Android phone | Patients and guests |
| `lib/main_pharmacy.dart` | Android tablet/computer | Owners, pharmacists, pharmacy staff |
| `lib/main_admin.dart` | Android tablet/computer | Platform administrator |

`lib/main_gallery.dart` opens the shared design kit for review. It is not a fourth user app.

### 1.3 Technology Stack

| Area | Technology |
| --- | --- |
| Application | Flutter 3.47.7 and Dart 3.13.5 (`sdk: ^3.13.5`). Flutter 3.47.7 is the version pinned in `.github/workflows/db-tests.yml`. |
| State and routing | flutter_riverpod 3.5.0; go_router 18.1.4 |
| Backend | Supabase: PostgreSQL, Auth, Storage, Edge Functions (Deno), scheduled jobs. Supabase CLI 3.1.0 in GitHub Actions. Client SDK `supabase_flutter` 2.18.3. |
| Maps and directions | flutter_map 8.3.2, latlong2 0.10.1, OpenStreetMap tiles, OpenRouteService API v2 through the `route-proxy` Edge Function |
| External pharmacy listings | OpenStreetMap Overpass API, cached in the database by the `osm-sync` Edge Function |
| AI assistant | Google Gemini through the `ai-assistant` Edge Function. Model order: `gemini-3.1-flash-lite`, then `gemini-3.8-flash`, then `gemini-flash-latest`. |
| Testing and CI | flutter_test, mocktail 1.0.5, pgTAP, GitHub Actions (`db-tests.yml` runs database tests, `flutter analyze`, and `flutter test`; `supabase-deploy.yml` deploys on `main`) |

---

## II. Functional Requirements

### 2.1 Libraries and packages used and the purpose of each

The Flutter code is divided by purpose. App and bootstrap files start the customer, pharmacy, and admin apps. Configuration and route files manage settings and navigation. Screens display information and collect input, while reusable widgets provide shared controls. Models define data, providers manage feature state, and services communicate with Supabase. Utilities contain shared validation and formatting logic, and assets store images and fonts.

The `supabase/` folder contains database migrations, server-side Edge Functions, database tests, and sample data. Flutter tests follow the app’s code structure and check screen and feature behavior.

Data follows this path: Screen → provider → service → Supabase. A screen sends a user action to a provider, which manages loading and results. The provider calls a service to access Supabase, then displays the response. Screens do not access Supabase directly. Changes that affect multiple records are handled by permission-checked database functions, so related updates succeed or fail together.

| Folder | Responsibility |
| --- | --- |
| `lib/app`, `lib/config`, `lib/routes` | Startup (`bootstrap`), environment configuration (`Env`), and customer, pharmacy, and admin navigation |
| `lib/screens`, `lib/widgets` | Feature screens and shared phone and tablet UI |
| `lib/models`, `lib/providers` | Data shapes and Riverpod state for each feature area |
| `lib/services`, `lib/utils` | Backend access, validation (`Validators`), formatting, and shared failures (`AppFailure`) |
| `supabase/migrations`, `supabase/functions`, `supabase/tests` | Database schema and policies, server-side functions, database tests |

| Package | Use | Version |
| --- | --- | --- |
| flutter_riverpod | Feature state using `Notifier` and `AsyncNotifier` | 3.5.0 |
| go_router | Navigation and role-aware app routes | 18.1.4 |
| supabase_flutter | Authentication, database, storage, and Edge Function calls | 2.18.3 |
| http | HTTP requests where needed | 1.6.0 |
| http_parser | Multipart file uploads sent with `http` | 4.1.2 |
| file_picker | Prescription, license, storefront, and CSV/Excel file selection | 13.4.0 |
| geolocator | Current location for nearby results and directions | 14.1.2 |
| intl | Dates, PHP currency, and Philippine-time display | 0.20.3 |
| flutter_map; latlong2 | OpenStreetMap map display and route lines | 8.3.2; 0.10.1 |
| url_launcher | Open the official FDA verification portal | 6.3.3 |
| web | Web-only staff avatar storage | 1.1.2 |
| mocktail | Fake services in Flutter tests | 1.0.5 |

Edge Functions in `supabase/functions/`: `sign-in`, `forgot-password`, `submit-application`, `staff-accounts`, `ai-assistant`, `route-proxy`, `osm-sync`, `import-parse`, and `audit-export`.

### 2.2 Low- and High-Fidelity Prototypes

The MediTech interface is based on the team’s low- and high-fidelity prototypes. On phones, the customer app provides bottom navigation for Home, Search, Reservations, and Profile (`CustomerBottomChrome` in `lib/widgets/common/basket_bar.dart`). Notifications open from the Home header. A basket bar on Search opens the cart when the customer is signed in. The assistant is a button above the navigation bar and opens `/assistant`.

On tablets, the pharmacy and admin apps use a fixed side menu and a list-and-detail layout, with additional information shown in a details panel (`TabletFrame`, `PharmacyFrame`, `AdminFrame`). Shared components keep colors, spacing, status badges, and dialogs consistent across the apps (`AppColors`, `AppSpacing`, `AppTheme`, `StatusBadge`).

Pharmacy side menu: Dashboard, Reservations, Inventory, Stock Alerts, Employees.  
Admin side menu: Overview, Not on MediTech, Pharmacies, Medicine Catalogue, Audit Records. Medicine requests are at `/requests`.

Low-fidelity prototypes:

Customer/patients

Customer

Admin

High-fidelity prototypes:

Customer/patient: https://www.figma.com/proto/gQPHCJGw2WJDTqutNDMUA8/Meditech?node-id=1308-1354&p=f&t=ceaoJxBqJJr8unr7-1&scaling=scale-down&content-scaling=fixed&page-id=770%3A982&starting-point-node-id=770%3A984

Pharmacy: https://www.figma.com/proto/gQPHCJGw2WJDTqutNDMUA8/Meditech?node-id=1775-1414&t=toITb7wpOYKmSF3R-1&scaling=scale-down&content-scaling=fixed&page-id=731%3A362&starting-point-node-id=1756%3A904&show-proto-sidebar=1

Admin: https://www.figma.com/proto/gQPHCJGw2WJDTqutNDMUA8/Meditech?node-id=2136-20667&p=f&t=eBIAFnPEVUj3heiL-1&scaling=scale-down&content-scaling=fixed&page-id=2127%3A749&starting-point-node-id=2164%3A2420

### 2.3 Implemented Core Features with Screenshots

**1. Medicine search and pharmacy locator**

A patient or guest enters a generic or brand name, applies strength, dosage-form, or location filters, then sorts by relevance, price, or distance. Results group offers by catalogue medicine and show reported price, stock label, and last update. If location is denied, the customer can type a location. OpenStreetMap listings outside MediTech provide directions but do not claim MediTech stock or pricing.

Screens: `HomeScreen`, `SearchScreen`, `MedicineDetailsScreen`, `PharmacyMapScreen`, `PharmacyDetailsScreen`, `DirectionsScreen`, `OsmListingDetailsScreen`. Services: `SearchService`, `MapService`, `RouteService`.

Owner: Hannah | Evidence: [INSERT final-build screenshot]

**2. Medicine reservation and tracking**

A registered patient adds medicine to a single-pharmacy cart, sets quantity, uploads prescription files when required, and submits. The system returns a reservation reference (`RM-MMDDYY-0001`) and shows status history, the pickup code after confirmation, and a reorder action. Server-side validation checks stock. Submitted prices, and whether the item requires a prescription, are stored as a snapshot. The patient can cancel while the reservation is still Pending (`customer_cancel_reservation`). Reservations expire 7 days after submission.

Screens: `CartScreen`, `ReservationSubmittedScreen`, `MyReservationsScreen`, `ReservationDetailsScreen`. Services: `CartService`, `ReservationService`.

Owner: Hannah | Evidence: [INSERT final-build screenshot]

**3. Reservation processing and pickup**

Pharmacy staff review reservations, record rejection reasons, mark confirmed orders ready, and complete pickup after code verification. Confirmation holds stock. Completion deducts stock. Confirm, reject, and prescription release require a verified PRC license that has not expired. Five wrong pickup codes in 15 minutes lock that code. Each transition creates status history and related notifications and activity records.

Screens: `ReservationsScreen`, `ReservationDetailsDrawer`.

Owner: Kim (engine and database); Emman (screens) | Evidence: [INSERT final-build screenshot]

**4. Inventory management**

Authorized pharmacy users add or edit catalogue-linked stock and prices, manage out-of-stock status, perform bulk actions, and import CSV/XLSX files through a review step. Import validation reports row errors and publishing is all-or-nothing. Held units cannot be reduced below the reserved amount. Only an explicit stock confirmation resets the 7-day Unconfirmed timer.

Screens: `InventoryScreen`, `EditInventoryDrawer`, `InventoryImportUploadScreen`, `InventoryImportReviewScreen`. The `import-parse` function reads the uploaded file before review.

Owner: Emman | Evidence: [INSERT final-build screenshot]

**5. Pharmacy verification**

An administrator reviews a pharmacy application and FDA License to Operate information, checks potential duplicate listings within 100 m of an OpenStreetMap entry, and approves, rejects with a reason, or deactivates the pharmacy. Approval requires a recorded manual match and a non-expired license. The stored wording is “Manually checked against FDA records on [date]”. Owners can submit an LTO renewal for admin review.

Screens: `RegistrationScreen` (pharmacy, four steps), `PharmaciesScreen`, `VerificationPanel`, `RenewalReviewBox`, `LtoRenewalScreen`, `OsmListingsScreen`.

Owner: Lyka | Evidence: [INSERT final-build screenshot]

**6. MediTech AI assistant**

A signed-in patient asks a question in plain language. The `ai-assistant` function loads matching catalogue rows, public offers, and that patient’s own reservations, then asks Gemini to answer from those facts. Questions about how to use the app, medical advice, and medicines that are not listed are answered with fixed text and do not call the model. The assistant does not diagnose, prescribe, advise on dosage, or invent stock, pricing, or reservation facts. Replies are text in `AssistantScreen`.

Owner: Luisa | Evidence: [INSERT final-build screenshot]

Supporting flows that are not counted as core features: sign-up and sign-in (email, mobile, or username, with a 5-attempt / 15-minute lockout), forgot password, guest browsing, profile, saved addresses, in-app notifications, the pharmacy dashboard and stock alerts, employee management, the medicine catalogue and medicine requests, audit records, the pharmacy activity log, and a 10-minute idle sign-out on the pharmacy tablet.

### 2.4 Topic Coverage Matrix

| Course topic | Where applied (file and widget/class) | Brief description |
| --- | --- | --- |
| Layout widgets | `lib/screens/customer/home/home_screen.dart` — `HomeScreen`; `lib/screens/customer/search/search_screen.dart` — `SearchScreen`; `lib/widgets/tablet/tablet_frame.dart` — `TabletFrame`; `lib/widgets/tablet/pharmacy_frame.dart` — `PharmacyFrame`; `lib/widgets/tablet/admin_frame.dart` — `AdminFrame` | Phone layouts use `Column`, `Row`, and scrolling lists. Tablet screens use side navigation and a list/detail panel. |
| Value widgets | `lib/widgets/common/status_badge.dart` — `StatusBadge`; `lib/widgets/common/medicine_card.dart` — `MedicineCard`; `lib/widgets/common/pharmacy_card.dart` — `PharmacyCard` | Shows stock labels, prescription markers, reservation status, and price. |
| Interaction widgets | `lib/widgets/dialogs/confirm_dialog.dart` — `showConfirmDialog`; `lib/widgets/dialogs/reason_dialog.dart` — reason dialog; `lib/screens/customer/cart/cart_screen.dart` — `_CartItemCard` quantity buttons | Confirmation and reason dialogs, buttons, switches, and quantity controls collect the user’s action. |
| Navigation and routing | `lib/routes/customer_routes.dart` — `customerRouterProvider`; `lib/routes/pharmacy_routes.dart`; `lib/routes/admin_routes.dart`; `lib/widgets/common/basket_bar.dart` — `CustomerBottomChrome` | `go_router` routes by app and account state. Guests who open Reservations, Profile, or the assistant are asked to sign in and stay on that flow afterward. |
| Forms and validation | `lib/utils/validators.dart` — `Validators`; `lib/widgets/common/app_text_field.dart` — `AppTextField`, `AppPasswordField`; `lib/screens/customer/sign_up/sign_up_screen.dart` — `SignUpScreen`; `lib/screens/pharmacy/registration/registration_screen.dart` — `RegistrationScreen` | Validates names (2–50 letters), Philippine mobile numbers (`09` and 9 more digits), email, password (8+ characters with a letter and a number), and matching confirmation, with a message on the field. The server checks the same rules again. |
| Asynchronous operations / API calls | `lib/services/search_service.dart` — `SearchService`; `lib/services/route_service.dart` — `RouteService`; `lib/services/assistant_service.dart` — `SupabaseAssistantService`; `lib/widgets/common/async_view.dart` — `AsyncView`, `StateMessage`, `OfflineBanner`; `supabase/functions/route-proxy/`; `supabase/functions/ai-assistant/` | Calls Supabase and external services asynchronously and presents loading, empty, error, or offline states. |
| Data persistence | `supabase/migrations/20261113072037_identity.sql`; `20261113074701_catalogue_inventory.sql`; `20261113075150_cart_reservations.sql`; `20261117100000_prescriptions_storage.sql`; `lib/services/cart_service.dart`; `lib/services/reservation_service.dart`; `lib/services/inventory_service.dart` | Persists accounts, inventory, carts, reservations, and private uploaded files under row-level security. |
| State management | `lib/providers/session_providers.dart` — `SessionNotifier`; `lib/providers/cart_providers.dart` — `CartNotifier`; `lib/providers/assistant_providers.dart` — `assistantServiceProvider` | Riverpod `Notifier` and `AsyncNotifier` manage feature state and async results. `bootstrap` wraps each app in `ProviderScope`. |
| AI-powered feature | `supabase/functions/ai-assistant/index.ts`; `supabase/functions/ai-assistant/guard.ts`; `lib/screens/customer/assistant/assistant_screen.dart` — `AssistantScreen`; `lib/services/assistant_service.dart` — `SupabaseAssistantService` | The Edge Function loads facts and asks Gemini to answer from them. Fixed replies cover refusals, app help, and medicines that are not listed. See section 2.5. |

### 2.5 AI Feature Specification

| Item | Implementation |
| --- | --- |
| Provider | Google Gemini (Generative Language API) |
| Models (fallback order) | `gemini-3.1-flash-lite` → `gemini-3.8-flash` → `gemini-flash-latest` |
| Generation settings | temperature: 0.2, maxOutputTokens: 500 |
| Provider secret | `GEMINI_API_KEY` (Supabase Edge secret only) |
| Edge runtime | Deno (`Deno.serve`) |
| Edge HTTP to Gemini | Deno built-in `fetch` → `https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent` with header `x-goog-api-key` |
| Edge dependencies | `npm:@supabase/supabase-js@2` (locked 2.119.0 in `deno.lock`); import map also references `jsr:@supabase/functions-js@^2`, `npm:@supabase/server@^1` |
| Flutter client | `SupabaseAssistantService` → `functions.invoke('ai-assistant', body: {'message': ...})` |
| Function config | `verify_jwt = true` in `supabase/config.toml` under `[functions.ai-assistant]` |

The customer-facing MediTech Assistant is implemented as the Supabase Edge Function `ai-assistant`. The Flutter app calls it with `SupabaseClient.functions.invoke` (`supabase_flutter`). Provider API keys remain in Supabase Edge Function secrets and are not stored in the Flutter app.

The assistant helps customers describe medicine searches in their own words, understand pharmacy offers and their own reservation details, and learn how to use the customer app. It answers from a facts object assembled by the Edge Function. PostgreSQL remains the source of truth for inventory, prices, and reservation data.

The function accepts POST requests with a validated Authorization JWT. Only accounts with `account_type = customer` may use it; pharmacy and admin accounts receive HTTP 403. Guests are asked to sign in on `AssistantScreen` before the app sends a request.

The request body contains one field: `message`. The function trims the message and limits it to 500 characters. It uses the validated user ID to apply rate limits and, when needed, restrict reservation data to that customer.

The Edge Function loads relevant data through `loadFacts()` and includes the results as JSON in the system instruction. This is server-side data preparation; the model does not call database tools directly. Read paths use the service role and are filtered in code. `loadFacts()` keeps up to 5 active medicines, up to 10 public offers, and, when the question mentions a reservation, pickup, or reference number, up to 5 of that customer’s reservations.

Some requests receive fixed responses without calling Gemini:

- `refuseReason(message)` returns a refusal for medical-advice or off-topic requests.
- `isAppHelp(message)` routes questions about app procedures to `appHelpAnswer()`.
- A medicine search with no database matches returns `medicineNotListedAnswer()`.

For other requests, the system instruction limits the assistant to the MediTech customer app and the supplied facts. It directs the model to keep answers brief and friendly, prefer “Available” over “Low Stock,” and not recommend items marked “Unavailable” or “Unconfirmed.” It also prohibits medical advice and invented prices, stock information, reservation statuses, reference numbers, or pickup codes.

The empty chat shows: “MediTech AI helps you find medicines and track reservations. It does not give medical advice.” Suggested questions send immediately: “Where can I find paracetamol 500mg?”, “How do I place a reservation?”, and “Recommend a pharmacy for Biogesic”.

| Example user message | Expected behavior |
| --- | --- |
| “Where can I find paracetamol 500 mg?” | If keywords match active medicines, loads offers from `public_availability`; Gemini answers from facts. If no match and the question is classified as a medicine lookup, the function returns the “not listed on MediTech” message and suggests Search. The reply is text only. |
| “What is the status of my reservation?” | Loads up to 5 of the signed-in customer’s reservations, and pickup codes when present. Gemini explains from those facts. A guest sees the sign-in sheet. The function returns 401 if the request has no session. |
| “I have a headache. What should I take?” | No model call. `refuseReason` declines diagnosis and dosing and offers MediTech search and reservation help. |
| “How do I place a reservation?” | No model call. `appHelpAnswer` returns the fixed cart and reservation steps. |

**Illustrative transcript**

User: Where can I find paracetamol 500 mg?  
Assistant: Based on MediTech listings, [medicine] appears at [pharmacy] for PHP [price] (Available). Open Search or the medicine details screen to compare other offers and add to cart.

User: How do I place a reservation?  
Assistant: Search for a medicine, choose an offer, and add it to your cart. Upload a prescription if required, then submit your reservation. You can track it in My Reservations. The pharmacy will provide a pickup code after confirming your request.

User: I have a headache. What should I take?  
Assistant: I can’t help with diagnosis or medicine dosage. Please ask a pharmacist or doctor. I can help you search for medicine or explain how reservations work.

Replace the example with a sanitized transcript from the final build if one is available. Add a screenshot of `AssistantScreen` showing the disclaimer and a representative exchange.

**Safety and failure handling**

The function checks messages before sending them to the model. Pattern-based refusals cover questions about diagnosis, dosage, pregnancy, treatment, prescribing, and topics unrelated to MediTech.

After generation, `hasInventedFact()` checks the reply against the loaded facts. If it detects an unsupported price, reservation reference (`RM-`), or pickup code, the function returns: “I can only tell you what is saved in MediTech. Please ask again with a medicine or reservation.” Pickup codes may appear only when present in database facts. The model is instructed not to create them.

Each customer may ask up to 20 questions per Philippine calendar day. The `consume_ai_message` function enforces this limit using `public.app_today()` and `public.ai_daily_usage`. When the limit is reached, the function returns HTTP 429 with “You have reached today's limit of 20 questions.”

If `GEMINI_API_KEY` is missing, all model fallbacks fail, or the rate-limit call returns an error, the function responds that the assistant is unavailable. The code does not set a custom timeout. A failed Gemini request or an empty candidate tries the next model and may return HTTP 503. In Flutter, a `FunctionException` is shown in a chat bubble. Generic failures display “The assistant is unavailable.” A status of 0 displays “Could not reach Supabase.” While it waits, the screen shows “Assistant is typing.” The app does not automatically navigate to Search or My Reservations. Response copy may point users to those screens, which use the same database without AI.

Observed failure cases and test results: [Add cases confirmed during testing.]

**Privacy**

The provider receives the user’s message and a system instruction containing sanitized facts, such as medicine names and strengths, offer summaries, and, when relevant, the signed-in customer’s reservation metadata. The function does not send prescriptions, full profile details, or other users’ reservations. Reservation queries are scoped to `customer_id = userId`.

The Gemini API key and Supabase service role key are stored in Edge Function secrets, not in Flutter code or Git. The app reads `SUPABASE_URL` and the publishable key from `--dart-define-from-file` through `lib/config/env.dart`, and it refuses to start if those values are missing. During sign-up, users agree to the Privacy Notice and its RA 10173 wording through `PrivacyNoticeScreen` and the sign-up checkbox.

Why this uses AI: patients name medicines by brand, generic name, strength, or partial spelling. The function maps the words to catalogue rows, and Gemini explains those rows in plain language. How-to answers skip the model. Prices, stock, and statuses still come from PostgreSQL.

---

## III. Future Enhancements and Roadmap

### 3.1 Known Limitations

- Availability and prices can be stale because pharmacies update stock manually or through CSV/Excel imports. There is no point-of-sale integration.
- Reordering fills the cart. It does not automatically create a new reservation.
- The AI assistant depends on Gemini and a limit of 20 questions per customer per day. It does not provide medical advice. Replies are text and do not open a medicine or reservation screen.
- “Not on MediTech” pharmacy listings depend on OpenStreetMap data and may be out of date. Directions depend on OpenRouteService.
- FDA and PRC license checks are manual.
- This build targets Android. Web and iOS versions are outside the current course implementation.
- Reservation notifications are in-app only. Push, SMS, and email delivery are not included.
- Remaining defects and gaps at submission: [FILL IN from final issue list].

### 3.2 Planned Features and Improvements

- POS integration for automatic stock updates.
- Demand forecasting and purchase suggestions after sufficient sales history becomes available.
- Sales analytics for fast- and slow-moving medicines and unfulfilled demand.
- Push notifications and SMS reminders. Online payment and delivery options.
- iOS and web applications.
- Automated FDA and PRC verification if official APIs become available.
- Expanded AI support, including Filipino-language responses and possible prescription image reading, subject to privacy and safety review.
- Dedicated permissions so a caregiver or rider can act on another person’s account.

---

## VI. References

[1] D. Mureyi, S. D. Gwatidzo, and C. M. Matyanga, “Consumers’ access to information about medicine prices and availability as an enabler of last mile medicine access: A scoping review,” *J. Med. Access*, vol. 6, Art. no. 27550834221098598, 2022, doi: 10.1177/27550834221098598.

[2] M. T. Wondmagegn, E. Nabaasa, E. A. Melesse, and E. A. Kassaw, “A framework for locating prescribed medication at pharmacies,” *Integr. Pharm. Res. Pract.*, vol. 12, pp. 127–136, Jun. 2023, doi: 10.2147/IPRP.S415674.

[3] K. Lambojon et al., “Prices, availability and affordability of medicines with value-added tax exemption: A cross-sectional survey in the Philippines,” *Int. J. Environ. Res. Public Health*, vol. 17, no. 14, Art. no. 5242, Jul. 2020, doi: 10.3390/ijerph17145242.

[4] EpiMetrics, Inc., “A situational analysis on the drug shortages and stock-outs in the Philippines: Causes, frequency, impact and management strategies,” 2022. Accessed: Nov. 6, 2026. [Online]. Available: https://epimetrics.com.ph/a-situational-analysis-on-the-drug-shortages-and-stock-outs-in-the-philippines-causes-frequency-impact-and-management-strategies/

[5] P. Piquero, “Medicine in stock? Find out yourself, if city OKs this ordinance,” *Cebu Daily News*, Jun. 6, 2026. Accessed: Nov. 6, 2026. [Online]. Available: https://cebudailynews.inquirer.net/734873/medicine-in-stock-find-out-yourself-if-city-oks-this-ordinance

[6] Philippine Statistics Authority, “Government shares 44.7 percent of the country’s health spending in 2024; Primary health care expenditure registered PhP 748.80 billion,” Jul. 24, 2025. Accessed: Nov. 6, 2026. [Online]. Available: https://psa.gov.ph/content/government-shares-447-percent-countrys-health-spending-2024-primary-health-care-expenditure
