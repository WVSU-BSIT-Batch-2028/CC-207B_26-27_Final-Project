# Route survey: Main Gate → Quezon Hall

Fill `route-survey-main-gate-to-quezon-hall.csv` in **walking order**, one row per point. Add or delete
junction rows as needed. Then run `python3 -I scripts/route_survey_to_sql.py data-intake/route-survey-main-gate-to-quezon-hall.csv`
to produce reviewable SQL (nothing is written live).

| Column | What to write |
|---|---|
| `seq` | 1, 2, 3… in the order you walk |
| `point_id` | Short ID, lower-case with dashes. **Reuse the same ID** when another route passes the same junction (e.g. `j-main-road-quezon`), so walkways are shared, not duplicated. |
| `role` | `start` (first row: the Main Gate, just inside), `junction` (every place the walkway turns, splits or meets another walkway), `entrance` (last row: the Quezon Hall door students use) |
| `name` | Only for start and entrance (e.g. "Quezon Hall main entrance") |
| `lat`, `lng` | Decimal degrees, 6 decimals, e.g. `10.713130`, `122.562676` |
| `gps_accuracy_m` | The accuracy your phone shows. Must be **10 m or better**; wait for it to settle. |
| `readings` | How many readings you averaged (3 recommended) |
| `photo_filename` | Optional photo of the spot, e.g. `route-qh-j2.jpg` |
| `surveyed_by`, `surveyed_on` | Name and date (YYYY-MM-DD) |
| `notes` | Anything a reviewer should know (stairs, ramp, gate closes at night) |

**How to record a point:** stand on the walkway centre (for the entrance: just outside the door), open
the phone's map app, drop a pin on your location, wait until accuracy is ≤ 10 m, copy lat/lng. Repeat 3
times a few seconds apart and write the average. Points along a straight path need no junction; add
one wherever the path bends more than ~20° or is more than ~60 m from the previous point.
