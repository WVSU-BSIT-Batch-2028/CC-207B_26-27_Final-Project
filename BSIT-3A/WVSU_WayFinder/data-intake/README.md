# Campus data intake

Working files for photographing the campus and uploading blueprints. The app does not read these files.
Regenerate them from the live MapTiler dataset with `node scripts/campus-inventory.mjs`. The script
uses your local key and never prints it.

| File | Use |
|---|---|
| `campus-photo-inventory.csv` | One row per map feature: exact map name, category, MapTiler feature ID, `place_id`, linked WayFinder building ID (none are linked yet), proposed ID, room-code prefix, suggested photo filename, and flags. Fill in `photo_taken` and `notes_from_campus_walk` as you go. |
| `blueprint-upload-template.csv` | One row per building **and floor**. Each building starts with floor 1. Copy its row for every other floor, and again (`sheet` 2, 3…) when one floor has several blueprints. Record the image's pixel size. |
| `room-label-template.csv` | One row per legible classroom or office on a blueprint: the label exactly as printed, the search code, building, floor, and position as **fractions (0–1) of that image's width/height** (`rect`: x, y, width, height; `polygon`: points; `marker`: x, y). Use `review_note` for anything unreadable, conflicting or uncertain. |

Rules the app follows: a room-code prefix (e.g. ICT → CICT Building) never confirms a room or its floor.
A college affiliation is never treated as an office location. Room positions only show once they are
`verified` in `floor_plan_rooms` (migration 0007, not yet applied).
