# Setup — One-time Instructions

Follow these steps **in order**. Total time: ~30 minutes.

---

## 1. Install developer tools

```bash
# Flutter SDK (for iOS + Android + Web)
brew install --cask flutter
flutter doctor                              # follow prompts for any missing components

# Supabase CLI (for migrations + Edge Functions)
brew install supabase/tap/supabase

# Already installed: node, git, gh
```

For iOS builds you also need Xcode (App Store). For Android, Android Studio.

---

## 2. Create free accounts & get API keys

### Supabase (database + auth + storage + functions)
1. Sign up at https://supabase.com (free, no card)
2. Create a new project — pick a region near you (e.g., `ap-south-1` for India)
3. Wait ~2 minutes for provisioning
4. Go to **Project Settings → API** and copy:
   - `Project URL` → goes into `SUPABASE_URL`
   - `anon public` key → goes into `SUPABASE_ANON_KEY`
   - `service_role` key → goes into `SUPABASE_SERVICE_ROLE_KEY` (server-side only!)

### Groq Cloud (AI chat — Llama 3.3 70B)
1. Sign up at https://console.groq.com (free)
2. **API Keys → Create API Key**
3. Copy the `gsk_...` token → `GROQ_API_KEY`

### Google AI Studio (embeddings)
1. Visit https://aistudio.google.com/apikey (free, Google account)
2. **Create API key**
3. Copy → `GEMINI_API_KEY`

### Google OAuth (for SSO login)
1. https://console.cloud.google.com → create project "Kaanika"
2. **APIs & Services → OAuth consent screen** → External → fill basics
3. **Credentials → Create Credentials → OAuth client ID**
   - Type: **Web application** (Supabase requires this even for mobile)
   - Authorized redirect URIs: `https://YOUR_PROJECT.supabase.co/auth/v1/callback`
4. Copy **Client ID** and **Client secret**
5. In Supabase: **Authentication → Providers → Google** → paste them → enable

---

## 3. Configure environment

```bash
cp .env.example .env
# Edit .env and paste the real values from step 2
```

---

## 4. Initialize Supabase

```bash
cd supabase
supabase login                              # opens browser
supabase link --project-ref YOUR_PROJECT_REF  # ref is the subdomain of SUPABASE_URL

# Push the schema (creates tables, RLS, triggers)
supabase db push

# Deploy Edge Functions
supabase functions deploy ai-generate-breakdown
supabase functions deploy ai-search
supabase functions deploy ai-summarize

# Set Edge Function secrets
supabase secrets set GROQ_API_KEY=gsk_...
supabase secrets set GEMINI_API_KEY=AI...
```

---

## 5. Initialize Flutter platform folders

The `app/lib/` source code is already written. We just need Flutter to scaffold the
platform-specific folders (`ios/`, `android/`, `web/`).

```bash
cd app
flutter create . --org com.kaanika --project-name kaanika --platforms=ios,android,web
flutter pub get
```

This will NOT overwrite the `lib/` folder we've already set up. It only adds the
platform-specific scaffolding.

---

## 6. Wire env vars into Flutter

Flutter reads env values via `--dart-define` flags. Create a run script:

```bash
# app/run.sh — already in the repo
cd app
flutter run \
  --dart-define=SUPABASE_URL=$SUPABASE_URL \
  --dart-define=SUPABASE_ANON_KEY=$SUPABASE_ANON_KEY
```

Or for production builds:
```bash
flutter build apk --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
```

---

## 7. First run

```bash
# Make sure a simulator/emulator/browser is ready
cd app
source ../.env && ./run.sh
```

You should see the Google sign-in screen. Sign in with one of your 4 members'
Google accounts. A member row is auto-created on first login.

---

## 8. Onboard the other 3 members

Share the app with the other 3 by:
- **iOS:** TestFlight invite (you need an Apple Developer account — $99/year if you want this; otherwise direct install via Xcode for now)
- **Android:** Send them the `.apk` (free)
- **Web:** Deploy `flutter build web` output to Cloudflare Pages (free)

Each member signs in with Google → automatically added to the `members` table.

---

## Troubleshooting

- **"Project ref not found":** the ref is the part before `.supabase.co` in your project URL.
- **Google sign-in loops:** ensure the redirect URI in Google Cloud exactly matches the one Supabase shows.
- **Edge Function 500:** check secrets are set with `supabase secrets list`.
- **pgvector errors:** the migration enables the extension; if it fails, enable manually in **Database → Extensions** in the Supabase dashboard.

---

## What's next

Once everything runs, follow the 6-month plan in `BLUEPRINT_REVIEW.md`. Each month
has a clear deliverable. Build feature by feature.
