# Kaanika — Production Deployment

A 4-person internal tool. The goal: each teammate opens a URL on their phone or laptop and uses Kaanika — no terminal, no Flutter, no setup.

What's already in production (you don't need to do anything for these):

| | Status |
|---|---|
| **Database** (Supabase Postgres) | ✅ Live at `nykznxxnabghkehiqqkx.supabase.co` |
| **Auth** (Google OAuth via Supabase) | ✅ Live |
| **File storage** (Supabase `attachments` bucket) | ✅ Live |
| **Edge Functions** (4 AI endpoints) | ✅ Live |
| **Realtime** (live sync across devices) | ✅ Live |

What's left to put live:

| | Why |
|---|---|
| **Web frontend hosting** | Your team needs a URL like `kaanika.vercel.app` to open from any device |
| **iOS / Android app distribution** | Only if the team wants the native app — web works on phones too |
| **Key rotation** | The keys you shared in chat should be rotated before this URL is shared with anyone |

---

## Step 1 — Rotate the shared keys (5 min, do this first)

The Groq and Supabase `service_role` keys appeared in our chat. They give full backend access. Rotate them before going live.

See [rotate-keys.md](rotate-keys.md) for the exact clicks.

---

## Step 2 — Deploy the web app (5 min, free, Netlify)

Netlify is the fastest free path. CLI is already installed on your machine.

### One command

```bash
cd /Users/rohithsiddanathi/Desktop/pros/Kaanika && ./release-web.sh
```

This script does:
1. Builds a fresh production web bundle with your real Supabase keys baked in
2. Drops a `_redirects` file so client-side routing (go_router) works
3. Calls `netlify deploy --prod` to push it
4. Prints the production URL

First run only: Netlify will ask you to log in (browser) and create/link a site. Pick **"Create & configure a new site"**, then name it `kaanika` (or anything you like).

### After the URL is printed

You need to add it to two places (this is a one-time setup):

**Supabase Auth redirects:**
- Open https://supabase.com/dashboard/project/nykznxxnabghkehiqqkx/auth/url-configuration
- **Site URL** → `https://kaanika.vercel.app` (replace with your actual URL)
- **Redirect URLs** → add `https://kaanika.vercel.app/**`

**Google OAuth allowed origins:**
- Open https://console.cloud.google.com/apis/credentials → click your OAuth client
- **Authorized JavaScript origins** → add `https://kaanika.vercel.app`
- (Authorized redirect URIs already has the Supabase callback — leave it)

Done. Your team can now open the URL on any phone or laptop, sign in with Google, and use the app.

---

## Step 3 — Mobile apps (optional)

The web app works perfectly on iPhone/Android browsers — your team can use Kaanika just by opening the URL. Skip this section unless you want a "real" app icon on the home screen.

### Option A — Add to Home Screen (free, instant, works for everyone)
On iPhone Safari or Android Chrome:
- Open the production URL
- Tap **Share** → **Add to Home Screen**
- Now it has its own icon and opens full-screen

This is genuinely as good as a native app for most uses.

### Option B — Android APK (free, sideload)
```bash
cd /Users/rohithsiddanathi/Desktop/pros/Kaanika && ./release-android.sh
```
Outputs `app/build/app/outputs/flutter-apk/app-release.apk`. Send via WhatsApp/Drive, teammate taps it, enables "Install unknown apps" for their browser, done.

Prerequisite: complete the Android cmdline-tools install per `flutter doctor`.

### Option C — iOS via TestFlight (~₹8000/yr Apple Developer fee)
Worth it only if you want a polished iOS-only install. Otherwise stick with Add to Home Screen.

Path:
1. Pay $99/year at https://developer.apple.com/programs/
2. In Xcode, sign the app with your team
3. Archive → Distribute → upload to TestFlight
4. Invite your 4 teammates via email

---

## Step 4 — Auto-deploy on every code change (optional, recommended)

Right now you deploy by running `./release-web.sh` manually. If you push your code to GitHub, every git push to `main` can auto-build and deploy.

```bash
cd /Users/rohithsiddanathi/Desktop/pros/Kaanika
gh repo create kaanika --private --source=. --remote=origin --push
```

Then in Vercel dashboard, link the GitHub repo. Vercel auto-detects every push and deploys.

The existing `.github/workflows/` already runs `flutter analyze` and builds web/APK on push — your code stays green on every change.

---

## Cost summary

| What | Cost |
|---|---|
| Supabase (free tier) | ₹0 |
| Vercel (free tier — Hobby plan) | ₹0 |
| Groq (free tier) | ₹0 |
| Gemini API (free tier) | ₹0 |
| Apple Developer (optional, iOS App Store/TestFlight) | ~₹8000/yr |
| Android sideload | ₹0 |
| Custom domain (optional, e.g. `kaanika.app`) | ~₹1500/yr |
| **Minimum to ship to 4 users** | **₹0/yr** |

---

## Daily ops — once you're live

| Task | Command |
|---|---|
| Push a new web release | `./release-web.sh` |
| Push a new schema migration | `./deploy.sh` |
| Push a new Android APK | `./release-android.sh` |
| Roll back the web | Vercel dashboard → previous deployment → "Promote to Production" |
| Roll back a migration | Write a new migration that undoes it. Don't edit applied migrations. |
