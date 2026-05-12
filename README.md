# Kaanika

Internal AI-powered business operating system for a 4-person company.

**Stack:** Flutter (iOS + Android + Web) · Supabase (Postgres + Auth + Realtime + Storage + Edge Functions) · Groq (Llama 3.3 70B for chat) · Gemini (embeddings) · pgvector

**Cost:** ₹0/month. Fits inside every free tier.

---

## Repo layout

```
.
├── app/                   Flutter app (iOS, Android, Web)
├── supabase/              Backend (schema + Edge Functions)
│   ├── migrations/        SQL migrations
│   └── functions/         AI Edge Functions (Deno + TypeScript)
├── .github/workflows/     CI/CD
├── BLUEPRINT_REVIEW.md    Plan & rating
└── SETUP.md               One-time setup instructions
```

## Getting started

See [SETUP.md](SETUP.md) for the full one-time setup. TL;DR:

```bash
# 1. Install tools
brew install --cask flutter
brew install supabase/tap/supabase

# 2. Set up Supabase project + keys (see SETUP.md)
cp .env.example .env  # fill in keys

# 3. Run the app
cd app && flutter pub get && flutter run
```

## Features

1. **Projects** with hierarchical AI-generated **breakdowns** (the headline feature)
2. **Tasks** with real-time sync across all members' devices
3. **Segregation:** client contacts, supplier contacts, raw material catalog, our catalog, gifts
4. **AI** over the entire database — search, summarize, generate
5. **Auth:** Google SSO, all 4 members are equal peers (no admin)

See [BLUEPRINT_REVIEW.md](BLUEPRINT_REVIEW.md) for the full design.
