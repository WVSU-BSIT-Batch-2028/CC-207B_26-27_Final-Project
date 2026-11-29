# Live AI Guide

React and Flutter Live builds send questions to the existing `ai-guide` Supabase Edge Function. Both default to Automatic and allow English, Filipino, or Hiligaynon as an override. Demo keeps its scripted answers and has no Edge client. The function uses Gemini 3.1 Flash-Lite (`gemini-3.1-flash-lite`). [Model](https://aistudio.google.com/docs/models/gemini-3.1-flash-lite) · [Pricing](https://aistudio.google.com/docs/pricing#gemini-3.1-flash-lite) · [Rate limits](https://aistudio.google.com/docs/rate-limits)

## Data and grounding

- The Edge Function reads `places`, `faculty_directory`, `processes`, `process_requirements`, and `process_steps` with the project's public key. Queries explicitly filter verified places and faculty and published, verified processes. Related offices and colleges come from the verified place records. The query selects public fields and excludes faculty contact and verification metadata.
- Ranking uses exact room codes, normalized public names, short names, abbreviations, contextual qualifiers, and one-edit spelling matches for longer words. Unrelated words cannot match solely because they occur in a process description. Ambiguous names return verified distinctions and a clarifying question. Unknown room codes skip Gemini and return insufficient evidence.
- Generic library queries prefer an explicitly central library or an unqualified library building. The Phase 1 scorer rewarded the word “library” in names equally, so alphabetic order could put a specialist library first. The repository includes verified specialist room seeds. In Live, if the verified snapshot has specialist rows and no central match, the answer says it could not verify the main location and presents the known options. A production inventory can be confirmed with the read-only query below.
- Stage A gives Gemini conversational passages made from verified fields and optional supporting passages. It returns parallel `refs` and `answer` arrays. The server accepts text only when it matches a complete passage for that exact reference, optionally followed by the same source’s supporting passage. The server supplies all citation labels, IDs, and types. New claims and even valid paraphrases outside those passages fail validation and trigger a database-only answer.
- Local language detection looks for distinctive question words and particles, favors Filipino or Hiligaynon signals in a code-switched question, and defaults to English for unclear inputs. A manual language code takes precedence. Short or regionally mixed queries can be misclassified. Official names, titles, and process instructions appear as recorded. Links open known map destinations, faculty profiles, and the mapped transcript guide. Other citations appear by title.
- Source reads are paginated in batches of 250, with a cap of 2,000 places, 2,000 faculty records, and 250 processes. A successful snapshot is cached for up to 30 seconds per warm isolate. A source outage returns a service error. Process excerpts are bounded, so a long procedure can omit some details. The guide has no schedule, route-planning, or conversational memory context.
- The browser and app send only the question and selected language. The UI asks users to leave out private details, and the function rejects questions containing email addresses. Other personal information typed as part of a question can still be sent to Gemini. Google says free-tier content may be used to improve its products. [Google pricing and data use](https://aistudio.google.com/docs/pricing)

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

4. Build and release the Live clients after the function smoke test. Phase 1 clients can continue using the updated function. Stage A clients add automatic language selection and the answer source and retry indicators. Verify a cited room link and the scripted Demo path before releasing. [Client build commands](demo-live-modes.md#production-builds)

To roll back the function, redeploy the saved Phase 1 artifact with the same deployment command. Manual language selection still works on the Stage A clients. In Automatic, a rolled-back Phase 1 function answers in English.
