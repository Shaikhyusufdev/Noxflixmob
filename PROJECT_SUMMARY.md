# NoxFlix Mobile — Full Project Summary & Folder Structure

**Project:** `noxflix` (NoxFlix Short Films & ANI OTT App)  
**Version:** `1.0.7+8` (Dart SDK `^3.13.2`)  
**Workspace:** `d:\NOXFILXMOBLIE`  
**Counts:** `54` `.dart` files in `lib/` · `26` files in `backend/`

---

## 1. App Overview

NoxFlix ek Flutter OTT streaming app hai (dark theme + neon cyan/pink + liquid-glass elements) jo Android phones aur TV companion mode ke liye bana hai.

- **Startup Flow:** `main.dart` → `SplashScreen` → `DeepLinkGate` (`noxflix://video/<id>`) → `MainShell`
- **Main Bottom Tabs (`MainShell`):**
  1. **Home** (`HomeScreen`) — Hero slider + Liquid Glass Cato bar, Continue Watching, Trending, Top 10, Categories
  2. **Search** (`SearchScreen`) — Films & series search
  3. **Downloads** (`DownloadsScreen`) — Private offline storage (`background_downloader` + HLS segmented offline `.m3u8`)
  4. **ANI** (`AniHomeScreen`) — TMDB-based movies/series, embed servers, native player, cast & details
  5. **Settings** (`SettingsScreen`) — App settings, TV QR pairing & remote

---

## 2. All New Changes Implemented

### A. Backend & Admin Panel (`backend/calude/`)

1. **Download Servers API ([dl_servers.php](file:///d:/NOXFILXMOBLIE/backend/calude/api/dl_servers.php))**
   - Naya endpoint jo `dl_servers` MySQL table auto-create karta hai.
   - Har server ke liye `server_key`, `name`, `source_type` (`api` | `hls` | `mp4` | `web`), `movie_template`, `tv_template`, `enabled`, `download_allowed`, aur `sort_order` support karta hai.
   - Public `GET` sirf `enabled = 1` aur `download_allowed = 1` servers return karta hai; Admin `POST/PUT/PATCH/DELETE` full CRUD aur reorder handle karta hai.

2. **Cast & Full TMDB Details API ([credits.php](file:///d:/NOXFILXMOBLIE/backend/calude/api/credits.php))**
   - `credits.php?tmdb_id=...&type=movie|tv` endpoint jo server-side `TMDB_KEY` (`api/config.php`) use karke `overview`, `tagline`, `rating`, `runtime`, `genres`, aur top 15 `cast` members (actor/actress `name`, `character`, `photo`) return karta hai.
   - Agar `TMDB_KEY` set na ho to crash kiye bina cleanly empty lists return karta hai.

3. **Titles Schema Fix ([titles.php](file:///d:/NOXFILXMOBLIE/backend/calude/api/titles.php))**
   - `ensure_schema()` ke turant baad `ani_titles_col()` call kiya gaya hai taaki `titles.ok_id` column missing hone par auto-add ho jaye.

4. **Admin UI & JS (`v26`) ([superadmin.html](file:///d:/NOXFILXMOBLIE/backend/calude/superadmin.html), [admin.html](file:///d:/NOXFILXMOBLIE/backend/calude/admin.html), [admin.js](file:///d:/NOXFILXMOBLIE/backend/calude/admin.js))**
   - **⬇ Download Servers** tab (`vDlServers`) add kiya gaya (VidVault jaisi URL templates add/edit/toggle/reorder karne ke liye).
   - `showView()` me null-safe element check add kiya (`vDlServers` / `vDlservers` aur `admin.html` compatibility ke liye).
   - **📋 Table** tab me **🎭 Sync Cast & Details (All)** button (`#syncCastAll`) add kiya jo saare existing titles me ek-ek karke TMDB ID aur full overview sync karta hai.

---

### B. Flutter App (`lib/`)

1. **ANI API Models & Endpoints ([ani_api.dart](file:///d:/NOXFILXMOBLIE/lib/ani/ani_api.dart))**
   - `AniDownloadServer` + `AniApi.downloadServers()` (`dl_servers.php` ke liye).
   - `AniCastMember`, `AniDetails`, + `AniApi.details()` (`credits.php` ke liye).

2. **Multi-Source Offline Download Support ([download_service.dart](file:///d:/NOXFILXMOBLIE/lib/services/download_service.dart))**
   - Existing `OkResolver` / `ok.ru` flow ko untouched rakhte hue naye methods add kiye:
     - `probeUrlSize()` — direct MP4 file size check
     - `resolveApiOptions()` — JSON API servers se quality/size/URLs parse
     - `parseHlsVariants()` — `.m3u8` master playlist se stream qualities extract
     - `startDirectUrl()` — direct MP4 downloads (`background_downloader`)
     - `startHlsDownload()` — `.m3u8` segments download karke private app storage me local `index.m3u8` save karta hai

3. **ANI Player Upgrades ([ani_player_screen.dart](file:///d:/NOXFILXMOBLIE/lib/ani/ani_player_screen.dart))**
   - **Download Button Always Visible:** `if (_okId != null)` restriction hata di gayi.
   - **Bordered Download Servers Picker + `ok.ru` Top Option:** Agar title/episode par `ok_id` hai to **`Direct Server (ok.ru)`** sabse upar dikhta hai (qualities poochta hai), aur neeche Admin-configured Download Servers separate bordered cards (`_dlServerCard`) me dikhte hain.
   - **In-App WebView Download Interception (`_openWebDownload`):** External browser open karne ki jagah WebView ke andar hi `.mp4` / `.mkv` / `.m3u8` / `<a download>` links ko `NoxDl` JS channel aur `NavigationDelegate` se intercept karke WebView ke `User-Agent`, `Referer`, aur `Cookie` headers ke saath app ki private storage me download karta hai (`403 Forbidden` fix + in-app playback only).
   - **Single-Server Auto-Play (`openAni`):** Jab kisi title ke liye sirf `1` server selected/enabled ho (`list.length == 1`), to "Select Server" popup pooche bina seedha play hota hai.
   - **Detailed Description & Cast Section:** Rating (`★`), runtime, genres pills, tagline, expandable full overview, aur horizontal **Cast** row (actor/actress photo + name + character).

4. **Server Picker Bordered Cards ([ani_widgets.dart](file:///d:/NOXFILXMOBLIE/lib/ani/ani_widgets.dart))**
   - `aniPickServer()` ko separate bordered server cards ke saath redesign kiya gaya.

5. **Home AppBar Overflow Fix & Liquid Glass Cato Bar ([home_screen.dart](file:///d:/NOXFILXMOBLIE/lib/screens/home_screen.dart), [ani_home_screen.dart](file:///d:/NOXFILXMOBLIE/lib/ani/ani_home_screen.dart))**
   - Top AppBar ka `8.6px` overflow fix kiya (`Flexible` + `FittedBox` aur compact action icons).
   - Hero cover ke upar `BackdropFilter` + translucent glass gradient + border wala **Liquid Glass Cato Bar** add kiya jo Admin Panel se managed categories dikhata hai.

6. **Telegram Join Dialog Alignment ([telegram_join_dialog.dart](file:///d:/NOXFILXMOBLIE/lib/widgets/telegram_join_dialog.dart))**
   - `"I'm already a member & agree"` button text ko 1 centered line par adjust kiya (`FittedBox` + `textAlign: TextAlign.center`) aur `_Terms` text ko center-align kiya.

---

## 3. Updated Folder Structure

```text
NOXFILXMOBLIE/
├── lib/                                  # Flutter source code (54 .dart files)
│   ├── main.dart                         # App entry point (Splash -> DeepLinkGate -> MainShell)
│   ├── ani/                              # ANI module
│   │   ├── ani_api.dart                  # AniMedia, AniServer, AniDownloadServer, AniDetails, AniApi
│   │   ├── ani_home_screen.dart          # ANI home + Liquid Glass Cato bar over Hero
│   │   ├── ani_player_screen.dart        # ANI player, auto-play, DL picker, WebView DL, Cast & Details
│   │   ├── ani_progress.dart             # ANI continue watching storage
│   │   └── ani_widgets.dart              # aniToFilm(), bordered aniPickServer(), aniPickSeason()
│   ├── logo/                             # App logo assets (ANIMATION.svg, logonox.png)
│   ├── models/                           # ShortFilm, SeriesModel
│   ├── screens/                          # App screens
│   │   ├── categories_screen.dart
│   │   ├── cato_films_screen.dart
│   │   ├── cato_screen.dart
│   │   ├── downloads_screen.dart         # Offline downloads list & playback
│   │   ├── film_details_screen.dart
│   │   ├── home_screen.dart              # Main Home (fixed AppBar + Liquid Glass Cato bar over Hero)
│   │   ├── login_screen.dart
│   │   ├── main_shell.dart               # 5-tab bottom navigation shell
│   │   ├── player_screen.dart            # Main ok.ru/media_kit player
│   │   ├── profile_screen.dart
│   │   ├── promo_player_screen.dart
│   │   ├── search_screen.dart
│   │   ├── series_screen.dart
│   │   ├── settings_screen.dart
│   │   ├── splash_screen.dart
│   │   ├── tv_remote_screen.dart
│   │   └── tv_scan_screen.dart
│   ├── services/                         # API, cache, resolvers & background services
│   │   ├── api_service.dart
│   │   ├── app_cache.dart
│   │   ├── cato_service.dart
│   │   ├── download_service.dart         # ok.ru + Direct MP4 + HLS (.m3u8) + JSON API downloads
│   │   ├── net_service.dart
│   │   ├── ok_resolver.dart
│   │   ├── push_service.dart
│   │   ├── tv_link_service.dart
│   │   └── watch_history.dart
│   ├── theme/
│   │   └── app_theme.dart
│   └── widgets/                          # Reusable UI widgets (incl. telegram_join_dialog.dart, glass_card.dart, etc.)
├── backend/                              # Backend files (26 files total)
│   ├── api.php                           # Legacy PHP endpoint
│   ├── videos.json                       # Legacy JSON data
│   ├── admin/                            # Legacy Node/HTML admin (index.html, server.js)
│   └── calude/                           # Live Admin Panel & API (InfinityFree / ptest/calude)
│       ├── admin.html                    # Manager panel
│       ├── superadmin.html               # Full Admin panel (with Download Servers & Sync Cast)
│       ├── admin.js                      # Admin JS (v26)
│       ├── app.js, index.html, styles.css
│       └── api/
│           ├── auth.php, cats.php, common.php, episodes.php, hero.php
│           ├── logout.php, migrate.php, mkhash.php, promo.php, providers.php
│           ├── titles.php                # Auto-checks ok_id column
│           ├── dl_servers.php            # Download Servers CRUD API
│           └── credits.php               # TMDB Cast & Details API
├── assets/                               # Fonts (Grenze-ExtraBold.ttf), logo, splash (intro.mp4)
├── reference app/                        # UI design reference screenshots
├── test/widget_test.dart                 # App smoke test
├── android/, ios/, web/, windows/, linux/, macos/
├── pubspec.yaml
├── PROJECT_STRUCTURE.txt
└── PROJECT_SUMMARY.md                    # This summary document
```

---

## 4. Server Setup Checklist (`https://apknox.online/ptest/calude/`)

1. Upload/update on server (keep your existing `api/config.php`):
   - `superadmin.html` (`admin.js?v=26`)
   - `admin.js` (`VER='v26'`)
   - `api/titles.php`
   - `api/dl_servers.php`
   - `api/credits.php`
2. Add your TMDB key in `api/config.php` for Cast & Details:
   ```php
   define('TMDB_KEY', 'YOUR_TMDB_API_KEY_HERE');
   ```
3. Hard-refresh `superadmin.html` (`Ctrl+F5`), add your servers in **⬇ Download Servers**, and run **🎭 Sync Cast & Details (All)** in **📋 Table** to update existing titles.
