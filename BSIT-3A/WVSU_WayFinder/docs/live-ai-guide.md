# Live AI Guide

React and Flutter Live builds send questions to the existing `ai-guide` Supabase Edge Function. Both default to Automatic and allow English, Filipino, or Hiligaynon as an override. Demo keeps its scripted answers and has no Edge client. The function uses Gemini 3.1 Flash-Lite (`gemini-3.1-flash-lite`). [Model](https://aistudio.google.com/docs/models/gemini-3.1-flash-lite) · [Pricing](https://aistudio.google.com/docs/pricing#gemini-3.1-flash-lite) · [Rate limits](https://aistudio.google.com/docs/rate-limits)

## Data and grounding

- The Edge Function reads `places`, `faculty_directory`, `processes`, `process_requirements`, and `process_steps` with the project's public key. Queries explicitly filter verified places and faculty and published, verified processes. Related offices and colleges come from the verified place records. The query selects public fields and excludes faculty contact and verification metadata.
- Ranking uses exact room codes, normalized public names, short names, abbreviations, contextual qualifiers, and one-edit spelling matches for longer words. Unrelated words cannot match solely because they occur in a process description. Ambiguous names return verified distinctions and a clarifying question. Unknown room codes skip Gemini and return insufficient evidence.
- Explicit entity words distinguish physical buildings, academic colleges, rooms, offices, faculty, and processes. Numeric room lookups can match a verified code, room label, or name. A recent verified building can resolve equally plausible child rooms or offices through their parent IDs. An explicit location or exact room code takes priority, and remaining ties ask for clarification. Academic affiliations do not establish a faculty office, and academic ranks do not establish administrative roles.
- Generic library queries prefer an explicitly central library or an unqualified library building. The Phase 1 scorer rewarded the word “library” in names equally, so alphabetic order could put a specialist library first. The repository includes verified specialist room seeds. In Live, if the verified snapshot has specialist rows and no central match, the answer says it could not verify the main location and presents the known options. A production inventory can be confirmed with the read-only query below.
- Stage A gives Gemini conversational passages made from verified fields and optional supporting passages. It returns parallel `refs` and `answer` arrays. The server accepts text only when it matches a complete passage for that exact reference, optionally followed by the same source’s supporting passage. The server supplies all citation labels, IDs, and types. New claims and even valid paraphrases outside those passages fail validation and trigger a database-only answer.
- Local language detection looks for distinctive question words and particles, favors Filipino or Hiligaynon signals in a code-switched question, and defaults to English for unclear inputs. A manual language code takes precedence. Short or regionally mixed queries can be misclassified. Official names, titles, and process instructions appear as recorded. Links open known map destinations, faculty profiles, and the mapped transcript guide. Other citations appear by title.
- Source reads are paginated in batches of 250, with a cap of 2,000 places, 2,000 faculty records, and 250 processes. A successful snapshot is cached for up to 30 seconds per warm isolate. A source outage returns a service error. Process excerpts are bounded, so a long procedure can omit some details. Navigation turns use public campus location references as described below.
- The browser and app send the current question, an optional language override, and optional public record references. The UI asks users to leave out private details. The function rejects questions containing email addresses or decimal coordinate pairs. Other personal information typed as part of a question can still be sent to Gemini. Google says free-tier content may be used to improve its products. [Google pricing and data use](https://aistudio.google.com/docs/pricing)

```sql
select id, kind, name, short_name, parent_id
from public.places
where status = 'verified'
  and concat_ws(' ', name, short_name) ~* 'library|learning resource'
order by name, id;
```

## Request and quota controls

The function accepts JSON POST requests with the project public key and an optional language code (`en`, `tl`, or `hil`). Omit `lang` for automatic detection. Each warm isolate accepts up to 20 requests per minute, starts up to six Gemini calls per minute and 60 per rolling day, and allows two Gemini calls at once. Exact location lookups with recorded location details, recognized room codes, clarification prompts, and insufficient-evidence responses typically skip Gemini.

The body is limited to 4 KiB and the trimmed question to 500 characters. Gemini uses `MINIMAL` thinking and a 384-token cap to accommodate conversational text. Quota counters reset when an isolate restarts and are independent across instances and regions. They cannot enforce a project-wide budget or identify individual callers. [Gemini thinking levels](https://aistudio.google.com/docs/thinking#thinking-levels)

## Database-only answers and compatibility

The response still carries `answer`, `lang`, `grounded`, `citations`, and `evidenceVersion: 1`. Phase 1 clients continue to display those fields. Stage A clients use optional `answerMode` (`ai` or `records`) and `fallbackReason` to identify how the answer was produced.

A provider timeout, unavailable response, rejected output, or quota limit returns an HTTP 200 database-only answer when verified records support it. A provider 429 starts cooldown immediately. Local Gemini limits and upstream cooldown include `Retry-After` on the fallback, and clients delay the explicit AI retry while allowing a different question. The outer request limit still returns HTTP 429 and a source outage still returns HTTP 503. The clients never retry automatically. Direct database answers and clarification prompts have no fallback reason. There is no scripted Live fallback.

## Live conversations

The Live Guide keeps the transcript in app memory so users can open a map action and return to the conversation. Each new question uses the most recent completed answer’s optional `context`. This contains the lookup intent, whether the answer asked for clarification, and up to three public record IDs and types. New conversation clears the transcript and reference context. Retry replaces only that turn’s answer and resends its original question, language choice, and context.

The Edge Function checks the shape and size of context and resolves every reference against its current verified snapshot. Invalid, duplicate, missing, or unpublished references are discarded as a group. Context is a public lookup hint and carries no proof of previous session history. The function never uses client-supplied answer text as evidence. Follow-ups use explicit patterns for location, floor, building, procedure and requirements questions, plus ordinal or exact label and qualifier replies to clarification. Independent questions use normal retrieval. More distant turns and free-form references may require the user to repeat the subject.

For an explicit reply such as “ang sa admin building”, the pending choices take priority. The guide checks verified parent names and short names and allows a prefix abbreviation in that qualifier. A clearly independent question can still switch subjects. Updated clients add the last answer’s language as an optional request hint. Automatic mode uses that hint only when a recognized follow-up lacks a clear language signal. A clear switch or a request such as “in English” can change the language, and the manual selector takes precedence. The navigation context is additive. Earlier clients can still display the answer and citations.

Gemini receives the current question and the same bounded verified answer options as before. Previous questions, answers, and context objects are never included in the prompt. Direct answers and clarification can stay on the database-only path. Phase 1 and Stage A clients can ignore the additive context field. Stage B clients also accept answers that omit it.

The Live chat keeps the composer separate from the scrollable transcript. Its answer labels distinguish AI-assisted answers, verified records, and insufficient evidence. Citation cards show an optional recorded location and floor when supplied by the Edge Function. Cards use existing app routes when available, and other verified sources remain readable cards. Responses from earlier versions still render with the source title.

## Navigation actions

The response keeps `evidenceVersion: 1` and the original `context` keys. It can include `navigation.version: 1`, which updated clients use to add navigation references to a follow-up request. Its destination and any named origin use a public place ID or an allowlisted map ID. Origins can also ask the client to use a previously selected start or request a one-time device location. The response may include the containing building, indoor place type, room code, and floor. The supported actions are `details`, `choose_start`, `directions`, `current_location`, `floor_plan`, and `change_start`. Each client checks the campus IDs against its map catalog and opens a fixed app route.

Recognized navigation questions resolve deterministically in English, Filipino, Hiligaynon, and common combinations of those languages. Verified aliases and room codes resolve to the corresponding place. Indoor destinations retain their place IDs and use the recorded parent building for the outdoor route. Map-only gates use map references and appear without a verified record citation. Follow-ups revalidate the previous destination and named origin against the available data. GPS fixes and selected pin coordinates stay on the device.

Ambiguous navigation turns can include `clarification.version: 1` with an origin or destination target and up to three named campus references. Origin clarifications retain the destination and destination clarifications retain a resolved origin. Users can reply by name or tap an option. The Edge Function rechecks the candidates before interpreting a choice and resolves it without Gemini. Origin records that share a recorded physical building produce a single outdoor start.

The clients use the Live graph for verified routes and calculate distance and estimated walking time locally. When verified coverage is missing, the red-line map may provide an estimated preview. Known blocked and directional walkways prevent fallback when the estimate cannot be cleared against those restrictions. A disconnected verified graph reports the lack of a connection. Estimated access points require field confirmation and can be about 43.5 metres from an entrance.

## Timeouts and diagnostics

Body reads, source retrieval, and Gemini calls have 3, 4.5, and 30 second deadlines respectively. React and Flutter wait up to 45 seconds. A Gemini deadline yields a database-only answer with `fallbackReason: "provider_timeout"`. The intermittent hosted provider latency is still under investigation. [Supabase Edge Function limits](https://supabase.com/docs/guides/functions/limits)

In the Edge Function logs, filter for `ai_guide_timing`. Each event records the outcome, `source_retrieval_ms` (which may reflect a warm cache hit), and total `gemini_ms` (null when Gemini is skipped). A Gemini attempt adds `diagnostics_revision: "gemini-phases-v1"`, the Edge region and Deno version when available, and the following fields. [Supabase regional invocation](https://supabase.com/docs/guides/functions/regional-invocation)

| Fields | How to read them |
| --- | --- |
| `gemini_config` | The effective request settings. Expect `gemini-3.1-flash-lite`, `POST /v1beta/models/gemini-3.1-flash-lite:generateContent`, `MINIMAL`, 384 tokens, `refs_and_answer`, up to three refs, and 30,000 ms. |
| `candidate_record_count`, `gemini_request_bytes` | The number of campus records selected for Gemini and the UTF-8 request size. |
| `gemini_headers_ms`, `upstream_http_status` | Time from fetch start to response headers, including any connection and upstream processing time. Both are null if headers did not arrive. |
| `gemini_body_ms` | Time reading the response body, including elapsed time on a stalled read. Null when no body read was attempted. |
| `gemini_stage`, `gemini_deadline_expired`, `gemini_transport_error` | The furthest phase reached, whether the 30-second signal fired, and an allowlisted error type from fetch or the body read. A timeout in `headers` yielded no status. A timeout in `body` arrived after a status. `response_json` and `selection_json` distinguish the two parsing steps. |
| `provider_error_code`, `finish_reason` | Allowlisted Google error status and candidate finish reason, when available. Error body inspection is limited to 250 ms and 8 KiB. |
| `answer_mode`, `fallback_reason` | How the client answer was produced and why a provider fallback was used. The existing `outcome` field retains outcomes such as `provider_timeout`, including when the client received a successful fallback response. |

The log excludes credentials, request headers, questions, source records, answer text, and provider error messages. Review the revision and `gemini_config` in the hosted logs to confirm the deployed code and settings.

### Phase 1 direct REST baseline

From the repository root, run the following in PowerShell and enter the same Gemini key at the masked prompt. The script uses only fixed synthetic records and outputs a summary containing request size, total elapsed time, HTTP status, finish reason, and whether ref `1` was selected. Use `-Case One` or `-Case Six` to request a single case.

```powershell
.\scripts\probe-gemini.ps1 -Case Both | Format-List
```

If your PowerShell session blocks `.ps1` files, review the script and run it in the interactive session without changing the execution policy.

```powershell
$probe = [scriptblock]::Create((Get-Content -LiteralPath '.\scripts\probe-gemini.ps1' -Raw))
& $probe -Case Both | Format-List
```

The probe retains the original refs-only payload so a new run can reproduce the known-good workstation baseline. It does not exercise the Stage A answer schema. To test that schema on the Edge, use a specific question that takes the Gemini path, such as a verified transcript procedure. Direct PowerShell time measures the whole HTTP response. The Edge log shows which phase used the budget.

- If both direct requests are quick and the hosted call stalls in `headers`, repeat the same grounded Edge request in a second supported region via `x-region`. Compare `edge_region` and the `x-sb-edge-region` response header. A pre-header stall can involve DNS, connection establishment, TLS, request upload, or Google processing before it sends headers.
- If headers arrive but the body stalls, focus on the response stream and its abort behavior. If the body completes and parsing fails, use `gemini_stage` and `finish_reason` to identify the failing layer.
- If the direct six-record case is slow, compare its `RequestBytes` and record count with the deployed values. This makes request context a plausible factor. The two synthetic probes cannot establish how Gemini behaves for particular live records.
- If the hosted result is still ambiguous, an approved server-only diagnostic on the same Edge runtime could send the fixed one-record payload through the existing quota guard. The phase diagnostics do not add a separate Gemini call or expose a public probe.

## Deployment after approval

1. Confirm that `GEMINI_API_KEY` exists in the target project's **Edge Function Secrets** and the Google project can use `gemini-3.1-flash-lite`. The Supabase runtime supplies `SUPABASE_URL` and a public key. Use the dashboard to update the Gemini secret if needed. Keep it out of client environment files, deployment logs, and Git.
2. From the repository root, deploy only the function. The active apps call it anonymously with the project key in the `apikey` header. [Supabase deployment](https://supabase.com/docs/guides/functions/deploy) · [Supabase authorization headers](https://supabase.com/docs/guides/functions/auth-headers)

   ```powershell
   $env:WAYFINDER_PROJECT_REF = '<target-project-ref>'
   supabase functions deploy ai-guide --project-ref "$env:WAYFINDER_PROJECT_REF" --no-verify-jwt
   ```

3. Smoke-test the function with the target project's **public** key. Try a verified transcript procedure to check the Gemini path and a known exact room or office to check a direct database answer. Confirm `evidenceVersion: 1`, citations, and `answerMode`. For an unknown room, expect `grounded: false` and no citations. Try a mixed-language query with no `lang` and repeat it with an explicit language override. Check the existing timing event for a provider-bound request.

   ```powershell
   $env:WAYFINDER_PUBLIC_KEY = '<project-publishable-or-anon-key>'
   Invoke-RestMethod -Method Post -Uri "https://$($env:WAYFINDER_PROJECT_REF).supabase.co/functions/v1/ai-guide" `
     -Headers @{ apikey = $env:WAYFINDER_PUBLIC_KEY } -ContentType 'application/json' `
     -Body (@{ q = 'Paano ako makapangayo sang transcript?' } | ConvertTo-Json -Compress)
   ```

4. Build and release the Live clients after the function smoke test. Verify a cited room link, a location follow-up such as “What floor is it on?”, an unrelated new question, a retry, and New conversation on React and Flutter. Verify the scripted Demo path. Process follow-ups require published verified process records, which may be absent in the target database. [Client build commands](demo-live-modes.md#production-builds)

To roll back Stage B, redeploy the saved Stage A function artifact with the same command. Stage B clients still display their in-memory transcript and single-turn answers. Contextual follow-ups resume when the Stage B function is restored.
