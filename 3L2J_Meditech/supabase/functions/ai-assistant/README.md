# ai-assistant

Customer chat uses the **Gemini API**. The key is **not** in Flutter `env/prod.json` — only in Supabase.

## Production

1. [Google AI Studio](https://aistudio.google.com/apikey) → create an **API key** (not OAuth).
2. Supabase Dashboard → **Project Settings** → **Edge Functions** → **Secrets**:
   - Name: `GEMINI_API_KEY`
   - Value: your key
3. Deploy the function (CLI or linked project):
   ```bash
   supabase functions deploy ai-assistant
   ```
4. Apply DB migration `20261115092729_ai_daily_limit.sql` if `consume_ai_message` is missing.
5. Optional secret `GEMINI_MODELS` (comma-separated), e.g. `gemini-3.8-flash,gemini-3.5-flash-lite`. `gemini-2.5-flash` is closed to new keys, and `gemini-3.6-flash` often returns “high demand.”

**"Recommend a pharmacy for …"** is answered from live inventory when possible — no Gemini call required.

Each Gemini request stops after 20 seconds and the function tries the next model. If every model fails, the function returns HTTP 503 and tells the customer to use Search and My Reservations. The Flutter client stops waiting after 75 seconds and shows the same kind of fallback. Replies in the chat are labeled "Medipal · AI-generated". Diagnosis, dosing, and off-topic questions are refused before any model call. A reply that invents a reservation reference or pickup code is replaced with a MediTech-only sentence.

## Local

```bash
supabase secrets set GEMINI_API_KEY=your-key-here
supabase functions serve ai-assistant
```

## Test

- Sign in as a **customer** (admin accounts get 403).
- Ask something in the app Assistant screen, or POST to the function with the user's JWT.