# NextUp

A native macOS app and widget that answers one question: **what should I watch next?**

TV Time shut down. This replaces it — for one person, on one Mac, with no accounts, no
backend, and no subscription. It shows the upcoming episodes of the shows you follow, in a
list and in a home-screen widget.

It is deliberately **not** a general TV tracker. No marking episodes watched, no movies,
no social features, no discovery.

> ### ⚠️ Read this first
>
> **NextUp does not let you search for and add shows.** It gets your show list by importing
> an export from **Showly**, and only Showly's JSON structure is supported — no other
> export format has been tested. If you don't use Showly, this app has nothing to display.
>
> - Showly for Android — [Google Play](https://play.google.com/store/apps/details?id=com.michaldrabik.showly2&hl=en)
> - Showly for iOS — [App Store](https://apps.apple.com/us/app/track-shows-movies-showly/id6739016219)
>
> Support for other formats is welcome — see [Import format](#where-the-data-comes-from)
> for how to request one. Adding shows directly in NextUp is [planned](#whats-planned).
>
> Also: **read [Setup](#setup) before building.** The build fails at code signing until you
> create two local config files — that failure is expected and means you skipped a step.

---

## A note on how this was built

I'm a web developer with close to ten years of experience. I don't write Swift.

**All of the Swift in this repository was written by AI**, and I'd rather say so plainly
than have you guess. What I brought is the part that doesn't change between languages:
deciding what the thing should do, where the boundaries go, what state lives where, what
happens when the network fails, and what's worth testing. Every non-obvious decision here
is one I made and can defend.

A codebase isn't good because of who typed it. It's good because it's structured, the
boundaries hold, and someone can extend it six months later without breaking things. Here
that means a real module boundary (the widget is a separate process, so shared logic lives
in a package that imports no UI framework), 112 tests on the logic actually worth testing,
an end-to-end script that drives the real app, regression tests named after the bugs that
caused them, and comments that explain *why* rather than *what*.

If you want to judge the engineering rather than the typing, those are the places to look.

---

## What it does

- **Upcoming episodes**, grouped by day (Yesterday / Today / Tomorrow / weekday / date),
  with posters, season/episode numbers, network, a countdown, and the local air time.
- **Correct air times in your timezone.** An HBO show airing Sunday 9pm New York is
  Monday 4am in Beirut, and it's grouped under Monday — not Sunday. Each episode uses its
  own broadcast time when it differs from the show's usual slot (a special, a schedule
  move), rather than one time per show.
- **Opens on today, with a year of history above it.** Scroll up to reach any episode from
  the past year. A **Jump to Today** button (⌘T) brings you back. Dates more than about six
  months away show their year.
- **Episode details on click.** Clicking an episode opens a sheet modelled on Plex's
  episode page: the episode still, synopsis, runtime, content rating, director and writer,
  and the cast and guest stars as round portraits.
  - Click a portrait to open that person's IMDb page.
  - Click the episode's rating to open the episode on IMDb.
- **Show ratings** in the same sheet: IMDb and Rotten Tomatoes (critics and audience) for
  most shows, IMDb and MyAnimeList for anime. Each opens its page on that site. These need
  a free [MDBList](#ratings-optional) key and are hidden without one.
- **A widget** in three sizes that keeps itself current. It refreshes on its own about
  once an hour, so it stays right on days you never open the app, and its Today / Tomorrow
  labels turn over at midnight. It can't scroll, so it allocates its limited rows by
  usefulness — today first, then tomorrow, then yesterday — rather than just showing the
  chronologically-first items.
- **Works offline, and fast.** Every show caches its last-known data, so the list paints
  instantly on launch and a failed refresh degrades to stale data instead of a blank
  screen. Episode details, ratings and artwork are downloaded in the background for the
  episodes around today and kept on disk, so a sheet opens complete, even offline, and
  nothing is downloaded twice.
- **Fits any window.** The sheet scales with the window and always stays inside it. The
  list keeps its place while you resize. The window stops shrinking at the point where
  everything still fits.
- **Imports your tracked shows** from a [Showly](https://github.com/michaldrabik/showly-2-0)
  export, either from a file or automatically from Google Drive.

### Where the data comes from

- **[TMDB](https://www.themoviedb.org)** for all schedule data, posters, and the cast,
  crew and IMDb ids behind the episode sheet. Free, one static API key, no login. Its
  show endpoint names only the most recent episode, so the year of history comes from its
  season lists instead. Those are downloaded once and kept on disk; only a show's current
  season is fetched again, after a new episode airs.
- **[TVmaze](https://www.tvmaze.com/api)** for one thing TMDB doesn't expose: what *time*
  a show airs, and in which timezone. Free, no API key, no account. Shows are matched by
  TVDB id rather than by name, because a name search matches the wrong show often enough
  to put episodes on the wrong day. A show's usual slot is cached, and episodes in the
  coming days are checked for their own time.
- **[MDBList](https://mdblist.com)** *(optional)* for show ratings. It collects IMDb, Rotten
  Tomatoes and MyAnimeList scores behind one free key, looked up by TMDB id. Ratings are
  cached for three days, which keeps a typical library to a few dozen requests a day
  against the free tier's 1,000.
- **A local SwiftData store** for the list of shows you track. There's no free write-sync
  API to any tracker, so this list is the app's own source of truth.
- **Showly exports** to seed that list. Showly is an Android Trakt client that can export
  your shows as JSON.

This project originally used Trakt. Trakt now requires a paid subscription to register any
API application, so it was dropped entirely.

> **Import only understands Showly's export format.** It reads the "My Shows" array at
> `shows.cH`, taking `tmId` (the TMDB id) and `t` (the title) from each entry — everything
> else in the file is ignored:
>
> ```json
> { "shows": { "cH": [ { "tmId": 125988, "t": "Silo" } ] } }
> ```
>
> If Showly changes this structure, or you have an export from another app you'd like
> supported, **open an issue and paste the JSON structure** (redact anything personal —
> one or two entries is plenty). I'll add handling for it.

---

## Requirements

- macOS 15 or later
- Xcode 16 or later
- An **Apple ID** — a free one is fine. You don't need a paid developer account to build
  and run this locally, but you do need *some* team for code signing, because the widget
  requires an App Group.
- A free **TMDB** account for an API token.
- *(Optional)* A free **MDBList** account, only if you want ratings.
- *(Optional)* A Google account, only if you want Drive sync.

---

## Setup

Two files hold your personal values. Both are gitignored; both have a committed `.example`
you copy from.

### 1. Clone

```bash
git clone https://github.com/taporian/NextUp.git
cd NextUp
```

### 2. Build config — team ID and App Group

```bash
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Open it and set:

- **`DEVELOPMENT_TEAM`** — your Apple Developer Team ID. Find it in Xcode under
  **Settings → Accounts**: select your Apple ID, and the Team ID is in the team list. Or
  sign in at [developer.apple.com/account](https://developer.apple.com/account) and look
  under Membership Details.
- **`APP_GROUP_ID`** — change the reverse-DNS part to something of your own, e.g.
  `$(DEVELOPMENT_TEAM).group.com.yourname.NextUp.shared`. Leave the `$(DEVELOPMENT_TEAM)`
  prefix in place: on macOS an App Group **must** start with your team ID, or the sandbox
  silently denies access and the widget renders empty.

### 3. Secrets — TMDB token

```bash
cp NextUp/Helpers/Secrets.swift.example NextUp/Helpers/Secrets.swift
```

Get a free TMDB token: sign up at [themoviedb.org](https://www.themoviedb.org) →
**Settings → API** → request an API key → copy the **API Read Access Token** (the long JWT,
not the short v3 key). Put it in `tmdbAPIReadAccessToken`.

Leave the MDBList and Google values as placeholders unless you want
[ratings](#ratings-optional) or [Drive sync](#google-drive-sync-optional).

### 4. Build

```bash
./Scripts/build-and-install.sh
```

That builds Release, installs to `/Applications/NextUp.app`, and re-registers it so
Launchpad and Spotlight pick it up. Open the app, then **Settings → Import Shows…** to load
a Showly export.

To add the widget: right-click the desktop → **Edit Widgets** → search "NextUp".

### Tests

Unit tests cover the shared logic in `NextUpKit`:

```bash
cd NextUpKit
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

`DEVELOPER_DIR` is required — without it the command-line toolchain can't load the SwiftData
macro plugin and the build fails.

End-to-end checks run against the app installed in `/Applications`:

```bash
./Scripts/e2e.sh
```

It drives the real app through the macOS Accessibility API. It presses buttons, resizes
the window, opens and closes sheets, and quits with a sheet open. Every check reads real
on-screen positions: "the sheet fits in the window" is measured, not assumed. It saves a
screenshot of the window at each step. The terminal running it needs Accessibility access
(**System Settings → Privacy & Security → Accessibility**), and it moves the NextUp window
and the pointer while it runs, so leave the machine alone for the minute or two it takes.

---

## Ratings (optional)

The episode sheet can show IMDb, Rotten Tomatoes and MyAnimeList ratings through
[MDBList](https://mdblist.com), which is free. Skip this and the ratings row is simply
hidden; everything else works.

1. Go to [mdblist.com](https://mdblist.com) and click **Login** to sign in.
2. Open [mdblist.com/preferences/#api](https://mdblist.com/preferences/#api) and create an
   API key in the **API** section.
3. Put it in `mdblistAPIKey` in `NextUp/Helpers/Secrets.swift`, then rebuild.

These are ratings for the **whole show**: none of these sites rate individual episodes
reliably. The sheet labels them "Show ratings" to keep them apart from the episode's own
rating, which comes from TMDB.

---

## Google Drive sync (optional)

Skip this entirely if you just want to import a file by hand.

The idea: your Android phone backs up a Showly export to a Drive folder; NextUp reads the
newest one on launch (at most once a day) so your show list stays current without you doing
anything. **NextUp only ever reads** — it never uploads app data. Its only write is moving
exports beyond the newest five into Drive's Trash so the folder doesn't grow forever.

You need your own Google credentials — mine are not in this repo.

### 1. Create a Google Cloud project

Go to [console.cloud.google.com](https://console.cloud.google.com) → project dropdown →
**New Project** → name it anything → **Create**.

### 2. Enable the Drive API

**APIs & Services → Library** → search "Google Drive API" → **Enable**.

### 3. Configure the consent screen

**APIs & Services → OAuth consent screen**:

- User type: **External** → Create
- Fill in app name and your email; skip the scopes step
- Leave it in **Testing** mode — do *not* publish it
- Under **Test users** (or **Audience**), add your own Google address

Testing mode avoids Google's verification review, which is what you want for a personal
app. You'll see an "unverified app" warning when signing in — click **Advanced → Go to
(app name)**. That's expected.

> **Why the broad scope:** NextUp requests the full `drive` scope rather than the narrower
> `drive.file`. The export files are created by the Showly Android app, not by NextUp, and
> the narrow scope only grants access to files the requesting app created — so it can't
> see, read, or tidy up your exports. Since the consent screen stays in Testing mode and
> only your own account ever authorises it, this stays between you and your own Drive.

### 4. Create an OAuth client

**APIs & Services → Credentials → Create Credentials → OAuth client ID**:

- Application type: **iOS** (this is correct for a macOS app using PKCE — it yields a
  client ID with no client secret, which is what you want in a distributed binary)
- Bundle ID: whatever `PRODUCT_BUNDLE_IDENTIFIER` is set to in the Xcode project (see
  the app target's Build Settings) — `com.example.NextUp` unless you changed it

You'll get a client ID like `123456789-abcdef.apps.googleusercontent.com`.

### 5. Put it in both config files

- `NextUp/Helpers/Secrets.swift` → `googleOAuthClientId` = the full client ID
- `Config/Local.xcconfig` → `GOOGLE_REVERSED_CLIENT_ID` = the same id, reversed:
  `com.googleusercontent.apps.123456789-abcdef`

Rebuild. Then in the app: **Settings → Connect Google Account**, and paste your Drive
**folder ID** — the part of the folder's URL between `/folders/` and any `?`:

```
https://drive.google.com/drive/folders/1a2B3cD4EfGhIjKlmNoPqrsTuVwxyz00?usp=drive_link
                                       └────────── folder ID ──────────┘
```

Only files whose name contains `showly_export` are ever read or trashed, so unrelated files
in that folder are left alone.

---

## Architecture

Three targets:

| Target | What it is |
| --- | --- |
| `NextUp` | The macOS app — SwiftUI, MVVM, SwiftData |
| `NextUpWidget` | WidgetKit extension. Never touches the database; refreshes from TMDB and TVmaze on its own |
| `NextUpKit` | Local Swift package with all shared, testable logic. Imports no UI framework |

The app and widget are separate processes, so they can't share a database. Instead the app
writes two things into shared App Group storage: a snapshot to render (episodes plus poster
bytes), and a plain copy of every tracked show. When the snapshot is over an hour old, the
widget rebuilds unsaved copies of the shows and runs the app's own refresh code on them,
then writes a new snapshot. The two can't disagree about what airs when, because they share
the code that decides it. One refresh downloads about 0.3 MB, and ended or cancelled shows
are skipped.

Built with Swift 6 strict concurrency, async/await, and SwiftData. The only third-party
dependency is [Kingfisher](https://github.com/onevcat/Kingfisher) for image caching.

---

## Known limitations

Being honest about what isn't finished:

- **Only Showly's export format is supported.** Nothing else has been tested — see
  [Import format](#where-the-data-comes-from).
- **You can't add or remove shows in the app yet.** The list comes entirely from an import.
- **Air times are only known for shows with a real broadcast slot.** TMDB provides dates
  only, so times come from TVmaze — which has them for broadcast networks but not for
  streaming services, who drop a batch at once. Those episodes show no time and sort to
  the front of their day rather than being given an invented one.
- **Only one upcoming episode per show** is available from TMDB's show endpoint, so the
  list shows each show's next episode rather than its whole upcoming schedule. The past
  reaches back a year, from season lists.
- **Ratings are for the whole show,** not the episode, and need an MDBList key. A very new
  or obscure show MDBList doesn't know yet has no ratings row. A show counts as anime only
  if MDBList lists a MyAnimeList entry for it.
- **The episode's own rating is TMDB's,** often from only a handful of votes. It's hidden
  below three votes. Clicking it opens the episode's IMDb page, but IMDb's own score for
  the episode isn't shown.
- No accessibility pass yet, and the UI has only really been exercised in dark mode.

---

## What's planned

Roughly in order. Each is meant to ship on its own.

- **Show status badges** — mark ended and cancelled shows in the list. TMDB already returns
  this; it just isn't displayed yet.
- **Export your tracked list** — write the list back out as JSON. Today the local database
  is the only copy.
- **Add and remove shows in the app** — search TMDB and manage the list directly, so an
  import isn't the only way in.
- **Two-way sync.** Once shows can be added on the Mac, the export becomes a real
  round-trip: NextUp writes an updated export back to Google Drive, and Showly (or another
  client) imports it — so a show added on either side reaches the other. This depends on
  the target app's JSON format being handled, which is why the
  [format request](#where-the-data-comes-from) matters.
- **Air-day notifications** — be told an episode is out without opening the app.
- **Show detail view** — the episode sheet exists; a show-level page with its seasons and
  recent episodes doesn't yet.
- **Menu bar item** — the next episode at a glance, without opening the window.
- **Search and filter** the list.
- **Calendar month view** — worth noting this stays low priority: TMDB exposes only one
  upcoming episode per show, so a month grid would look sparse without a much heavier data
  layer.
- **A downloadable build — no compiling.** The goal: grab a `.dmg` from Releases, drag it
  to Applications, done. No Xcode, no team ID, no config files. This needs a paid Apple
  Developer account so the app can be signed and notarised (otherwise macOS quarantines it),
  and it needs the TMDB token to move out of the binary and into a field in Settings, so
  each person supplies their own. Until then, building from source is the way.

No timeline on any of it — this is a personal app built in spare time. Issues and pull
requests are welcome.

---

## License

MIT — see [LICENSE](LICENSE).
