# Campus map coverage

The team checkout’s seven migrations create the schema. Replaying all three existing drafts in a local database produces 205 room and office records, 18 floor plans and 203 highlight records. The room and highlight rows remain unverified in those drafts as checked in. The local preview adds the newer blueprint transcription. Reconciled by stable ID, it contains 424 rooms and offices, 49 plans and 415 highlights. There are zero unmatched draft-only room IDs after combining the snapshots. Production publication counts require checking the published database.

Every row below currently has **Walking route unavailable** from the checked-in SQL, which contains zero connected entrances or walkway segments. Confirm the actual open access, then trace from it toward a walked campus segment. The connecting junction is unknown until surveyed. Shared entrances below are map estimates at the same point. Verify whether the physical access is shared.

| Destination | Rooms and offices in preview | Available plan floors | Highlights missing | Entrance and field trace |
|---|---:|---|---:|---|
| Administration Building | 22 | 1, 2 | 0 | `admin-entrance-main` · verify the CICT → Administration sketch branch |
| CICT Building | 33 | 1, 2, 3 | 2 | `cict-entrance-main` · trace both zigzag bends in order and the next junction |
| COP Building (College of PESCAR) | 20 | 1, 2 | 0 | `cop-entrance-main` |
| Center for Foreign Languages | 5 | unnumbered | 0 | Locate the entrance and confirm the floor number |
| College of Business and Management | 19 | 1, 2 | 0 | `cbm-entrance-main` |
| College of Communication | 10 | unnumbered | 1 | `coc-entrance-main` · shared estimate with Audio Visual Hall |
| College of Dentistry | 28 | 1, 2 | 0 | `cod-entrance-main` · verify the CICT → Dentistry sketch branch |
| College of Law | 15 | 3, 4 | 5 | Locate the Research Building access serving the law floors |
| College of Medicine (Roxas Hall) | 23 | 1, 2 | 0 | `com-annex2-entrance-main` · shared estimate with College of Medicine (Annex 1), College of Medicine (Annex 3) |
| College of Medicine – Annex 3 | 17 | 1, 2, 3, 4 | 0 | `com-annex3-entrance-main` · shared estimate with College of Medicine (Annex 1), College of Medicine (Roxas Hall) |
| College of Medicine – SDG Rooms | 7 | unnumbered | 0 | Identify the physical building and door serving the SDG rooms |
| College of Nursing | 33 | 1, 2, 3 | 0 | `con-entrance-main` |
| Coop Building (School Canteen) | 28 | 1, 2 | 0 | `coop-entrance-main` |
| Hometel (Student Center) | 27 | 1, 2, 3 | 0 | `hometel-entrance-main` · verify the CICT → Student Center sketch branch |
| New Academic Building | 50 | 1, 2, 3 | 0 | `nab-entrance-main` · shared estimate with College of Education · confirm the COE shared access and the approach into NAB |
| PSFW Building / College of Medicine (Annex 1) | 17 | 1, 2, 3, 4 | 0 | `com-annex1-entrance-main` · shared estimate with College of Medicine (Roxas Hall), College of Medicine (Annex 3) |
| Quezon Hall | 25 | 1, 2 | 0 | `qh-entrance-main` · trace the last bend and approach to the open entrance |
| Research Building 1 | 12 | 1, 2, 3, 4 | 1 | `research-building-1-entrance-main` · verify the separate CICT → RB1 sketch |
| Research Building 2 | 18 | 1, 2, 3, 4 | 0 | `research-building-2-entrance-main` |
| Rizal Hall | 15 | 1, 2 | 0 | `rizal-hall-entrance-main` |
| Supply Office | 0 | — | — | `supply-office-entrance-main` |
| Alumni Office | 0 | — | — | `alumni-entrance-main` |
| CTE | 0 | — | — | `cte-entrance-main` |
| College of Education | 0 | — | — | `coe-entrance-main` · shared estimate with New Academic Building · verify the CICT → COE sketch branch |
| COM Gymnasium | 0 | — | — | `com-gymn-entrance-main` · shared estimate with Mini Forest |
| Mini Forest | 0 | — | — | `minifo-entrance-main` · shared estimate with COM Gymnasium |
| Wellness Park | 0 | — | — | `wellness-park-entrance-main` |
| Parking Lot 2 | 0 | — | — | `parking-lot-2-entrance-main` |
| Parking Lot 1 | 0 | — | — | `parking-lot-1-entrance-main` · shared estimate with Football Field, Grand Stand |
| Football Field | 0 | — | — | `football-field-entrance-main` · shared estimate with Parking Lot 1, Grand Stand |
| Grand Stand | 0 | — | — | `grand-stand-entrance-main` · shared estimate with Parking Lot 1, Football Field |
| Cultural Center | 0 | — | — | `cultural-center-entrance-main` |
| Audio Visual Hall | 0 | — | — | `audio-visual-hall-entrance-main` · shared estimate with College of Communication |
| Library | 0 | — | — | `library-entrance-main` |
| Motorpool | 0 | — | — | `motorpool-entrance-main` |
| Recovery Facility | 0 | — | — | `recovery-facility-entrance-main` · shared estimate with Manufacturing Office |
| Manufacturing Office | 0 | — | — | `manufacturing-office-entrance-main` · shared estimate with Recovery Facility |
| GSO Office | 0 | — | — | `gso-office-entrance-main` |
| Women's Dormitory | 0 | — | — | `womens-dorm-entrance-main` |
| BINHI | 0 | — | — | `binhi-entrance-main` |
| Commercial Building / URGP / Printing Press | 0 | — | — | `commercial-building-entrance-main` |
| Main Gate | 0 | — | — | `gate-main` · start inside the open gate and trace to the first campus junction |
| Scintilla Shed | 0 | — | — | Identify the approach and trace it to a walked segment |
| Second Gate entrance | 0 | — | — | Verify student access and trace to the first campus junction |
| Back Gate entrance | 0 | — | — | Verify student access and trace to the first campus junction |
| Main, Second and Back Gate exits | 0 | — | — | Verify allowed pedestrian access and identify which exit segments can be used in each direction |

## Pilot and room checks

Walk `cict-entrance-main` → `j-cict-zigzag-1` → `j-cict-zigzag-2` → `j-cict-after-zigzag` → `j-qh-approach` → `qh-entrance-main`. All five segments need field verification. In the [field sheet](../data-intake/route-survey-cict-to-quezon-hall.csv), add a row with a unique `point_id` for each new bend or junction and renumber `seq`. Reuse the existing point ID and stored coordinates if the path crosses an already-surveyed junction. Only the endpoints need `building_id` and `entrance_id`.

- **QH 1** opens Floor 1 with a documented highlight (`room-quezon-hall-f1-qh1`).
- **ICT 106** opens Floor 1 with a documented highlight (`room-cict-building-f1-ict106`).
- **ICT 306** opens Floor 3 with a documented highlight (`room-cict-building-f3-ict306`).

## Run the local preview

On web, run `npm run dev` and open `/campus-preview.html#/map` or follow **Open local campus preview** from Campus Map. On Flutter, run `flutter run -t lib/campus_preview.dart` from `mobile`. The regular apps use published live data when Supabase is configured. The local catalog is generated by `node scripts/build-map-catalog.mjs`. The SQL in `supabase/local-preview` sits outside the migration chain.
