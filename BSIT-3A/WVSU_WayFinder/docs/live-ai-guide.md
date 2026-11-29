# Live AI Guide

React and Flutter Live builds send a question and language to the existing `ai-guide` Supabase Edge Function. Demo keeps its scripted answers and has no Edge client. The function uses Gemini 3.1 Flash-Lite (`gemini-3.1-flash-lite`), a stable model with free-tier text input and output and support for structured results. Project limits are visible in Google AI Studio. [Model](https://aistudio.google.com/docs/models/gemini-3.1-flash-lite) · [Pricing](https://aistudio.google.com/docs/pricing#gemini-3.1-flash-lite) · [Rate limits](https://aistudio.google.com/docs/rate-limits)

## Data and grounding

- The Edge Function reads `places`, `faculty_directory`, `processes`, `process_requirements`, and `process_steps` with the project's public key. Queries explicitly filter verified places and faculty and published, verified processes. Related offices and colleges come from the verified place records. The query selects public fields and excludes faculty contact and verification metadata.
- Lookup uses normalized keywords, exact room codes, and public name fields. It sends up to six matching records. Exact code queries with an unknown code produce an insufficient-evidence result. The model selects up to three references, and the server validates every reference before composing the response from public records. The model supplies no user-visible claims or links.
- The answer framing and structured field labels are available in English, Filipino, and Hiligaynon. Official process instructions, job titles, and names appear as recorded. Links open known campus map destinations, faculty profiles, and the transcript guide when its record ID is recognized. Other citations appear by title.
- Source reads are paginated in batches of 250, with a cap of 2,000 places, 2,000 faculty records, and 250 processes. A successful snapshot is cached for up to 30 seconds per warm isolate. A source outage returns a service error. Process excerpts are bounded, so a long procedure can omit some details. The guide has no schedule, route-planning, or conversational memory context.
- The browser and app send only the question and selected language. The UI asks users to leave out private details, and the function rejects questions containing email addresses. Other personal information typed as part of a question can still be sent to Gemini. Google says free-tier content may be used to improve its products. [Google pricing and data use](https://aistudio.google.com/docs/pricing)

## Request and quota controls

The function accepts JSON POST requests with the project public key and an optional language code (`en`, `tl`, or `hil`). The public key identifies the project and is available to client applications. Each warm isolate accepts up to 20 requests per minute, starts up to six Gemini calls per minute and 60 per rolling day, and allows two Gemini calls at once. A Gemini 429 sets an isolate-level cooldown and returns `Retry-After`. Clients delay their retry action and never retry automatically. Questions without evidence skip Gemini.

The body is limited to 4 KiB, the trimmed question to 500 characters, and Gemini output to 128 tokens. The model uses `MINIMAL`, its lowest thinking level. Quota counters reset when an isolate restarts and are independent across instances and regions. They do not establish a project-wide budget or identify individual callers. Check the live Google project tier and its quotas before rollout. [Gemini thinking levels](https://aistudio.google.com/docs/thinking#thinking-levels)

## Timeouts and diagnostics

Body reads, source retrieval, and Gemini calls have 3, 4.5, and 30 second deadlines respectively. React and Flutter wait up to 45 seconds, leaving 7.5 seconds beyond the combined backend I/O budget for processing and network overhead. The backend budget is within Supabase's hosted request idle timeout. A Gemini deadline still returns HTTP 504 with `provider_timeout`, which the apps display as a retryable timeout. [Supabase Edge Function limits](https://supabase.com/docs/guides/functions/limits)

In the Edge Function logs, filter for `ai_guide_timing`. Each event records the outcome, `source_retrieval_ms` (which may reflect a warm cache hit), and total `gemini_ms` (null when Gemini is skipped). A Gemini attempt adds `diagnostics_revision: "gemini-phases-v1"`, the Edge region and Deno version when available, and the following fields. [Supabase regional invocation](https://supabase.com/docs/guides/functions/regional-invocation)

| Fields | How to read them |
| --- | --- |
| `gemini_config` | The model, endpoint, method, redirect policy, deadline, thinking level, output token cap, response format, and reference limit used by this invocation. Expect `gemini-3.1-flash-lite`, `POST /v1beta/models/gemini-3.1-flash-lite:generateContent`, `MINIMAL`, 128 tokens, JSON with up to three refs, and 30,000 ms. |
| `candidate_record_count`, `gemini_request_bytes` | The number of campus records selected for Gemini and the UTF-8 request size. |
| `gemini_headers_ms`, `upstream_http_status` | Time from fetch start to response headers, including any connection and upstream processing time. Both are null if headers did not arrive. |
| `gemini_body_ms` | Time reading the response body, including elapsed time on a stalled read. Null when no body read was attempted. |
| `gemini_stage`, `gemini_deadline_expired`, `gemini_transport_error` | The furthest phase reached, whether the 30-second signal fired, and an allowlisted error type from fetch or the body read. A timeout in `headers` yielded no status. A timeout in `body` arrived after a status. `response_json` and `selection_json` distinguish the two parsing steps. |
| `provider_error_code`, `finish_reason` | Allowlisted Google error status and candidate finish reason, when available. Error body inspection is limited to 250 ms and 8 KiB. An upstream 429 starts cooldown immediately and keeps its existing client response and `Retry-After`. |

The log excludes credentials, request headers, questions, source records, answer text, and provider error messages. Review the revision and `gemini_config` in the hosted logs to confirm the deployed code and settings.

### Direct REST comparison

From the repository root, run the following in PowerShell and enter the same Gemini key at the masked prompt. The script uses only fixed synthetic records and outputs a summary containing request size, total elapsed time, HTTP status, finish reason, and whether ref `1` was selected. Use `-Case One` or `-Case Six` to request a single case.

```powershell
.\scripts\probe-gemini.ps1 -Case Both | Format-List
```

If your PowerShell session blocks `.ps1` files, review the script and run it in the interactive session without changing the execution policy.

```powershell
$probe = [scriptblock]::Create((Get-Content -LiteralPath '.\scripts\probe-gemini.ps1' -Raw))
& $probe -Case Both | Format-List
```

The one-record payload repeats the successful Registrar probe. The six-record payload keeps the question, system instructions, and model settings fixed, adds five synthetic records, and extends the allowed refs to match. Compare its payload size and result with the deployed Edge log. Direct PowerShell time measures the whole HTTP response. The Edge log shows which phase used the budget.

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

3. Smoke-test the function with the target project's **public** key. Use a known verified room or office from that project. A successful current response includes `evidenceVersion: 1`. For an unknown room, expect `grounded: false` and no citations. Repeat with `tl` and `hil`.

   ```powershell
   $env:WAYFINDER_PUBLIC_KEY = '<project-publishable-or-anon-key>'
   Invoke-RestMethod -Method Post -Uri "https://$($env:WAYFINDER_PROJECT_REF).supabase.co/functions/v1/ai-guide" `
     -Headers @{ apikey = $env:WAYFINDER_PUBLIC_KEY } -ContentType 'application/json' `
     -Body (@{ q = 'Where is the Registrar?'; lang = 'en' } | ConvertTo-Json -Compress)
   ```

4. Build and release the Live clients after the function smoke test. Active clients reject responses from the previous API contract. Try a cited room link, one unavailable-source or quota response, and the scripted Demo path. [Client build commands](demo-live-modes.md#production-builds)

To roll back, redeploy the previously working function from its saved release artifact with the same deployment command and roll back the corresponding Live clients. Retain any provider secret that the previous release needs.

For this diagnostics-only update, use the function deployment command in step 2, run the grounded smoke test in step 3, and confirm the revision and phases in the function logs. The diagnostic revision can be rolled back by redeploying the prior Edge Function artifact alone.
