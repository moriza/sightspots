# SightSpots

**Walk. Shoot. Replay.** SightSpots is a mobile-first web app that tracks your walking route on a map and pins every photo you take to the exact spot where you took it. When the walk ends, you can replay it as a swipeable, map-based story.

I built it to document street art on foot, but it works for any walk worth remembering.

**Live app:** [modomatic.com/sightspot](https://modomatic.com/sightspot)

---

## How it works

1. Tap **Start Walk**. The app asks for location permission and starts drawing your route.
2. Tap the **camera button** whenever you see something. Each photo is tagged with your GPS position and appears on the map as a round thumbnail.
3. Tap **End Walk**. You get a summary: time, distance, and photo count. Tap **Done** to keep the walk on your device, or **Share Walk** to upload it.
4. Open a shared walk from your history and **swipe through the story**. Tap the map icon to see the whole route with every photo pinned in place.

## Features

- **One-button start.** No setup, no account screens. Start Walk is the whole interface.
- **Live route tracking.** A blue line grows as you move, with a pulsing dot at your current position and a running timer and distance (km and miles).
- **Geotagged photo pins.** Photos land on the map where you took them.
- **Story replay.** Swipe through a walk's photos in order, then jump to the route map.
- **Walk history.** Past walks listed newest first, each with date, duration, distance and photo count.
- **Local until shared.** New walks and photos stay in your browser until you tap Share Walk.
- **Shared walks.** A shared walk, including its route and photos, appears in the history of everyone who opens the app. You can turn sharing off again from the walk's detail screen on the phone that recorded it.
- **No accounts.** Each browser gets its own device ID, which is how the app knows which walks are yours.
- **Desktop view.** On a laptop, walks show in a grid and open straight into the story.

## Built with

| Part | Choice |
|---|---|
| App | Vanilla HTML, CSS and JavaScript, no framework and no build step |
| Map | [Leaflet](https://leafletjs.com/) 1.9.4 with OpenStreetMap tiles |
| Distance | Haversine formula (the standard way to measure distance between two GPS points on a sphere) |
| Local storage | IndexedDB for unshared walks and photos, LocalStorage for the device ID and display name |
| Sharing | [Supabase](https://supabase.com/) (hosted Postgres database and file storage) |
| Fonts | DM Sans and DM Mono |

The whole app is one file, `index.html`, with its CSS and JavaScript inside. Icons and the logo are in `public/`.

## Run it locally

No install step. The app is static files.

```bash
git clone https://github.com/moriza/sightspots.git
cd sightspots
python3 -m http.server 8000
```

Then open `http://localhost:8000` in your browser.

Two things to know:

- **Location needs HTTPS or localhost.** Browsers block GPS on plain `http://` sites. `localhost` is allowed, so local testing works. To test on your phone, deploy to an HTTPS host or use a tunnel such as `ngrok`.
- **Opening `index.html` by double-clicking won't work well.** Run a local server as above.

## Configuration

Supabase connection details live in the config object at the top of the script:

```js
const CONFIG = {
  SUPABASE_URL:      'https://YOUR-PROJECT.supabase.co',
  SUPABASE_ANON_KEY: 'YOUR_ANON_KEY',
  STORAGE_BUCKET:    'sightspots-photos'
};
```

To run your own copy, you need a Supabase project with a `walks` table, a `photos` table, and a public storage bucket with the name above.

The anon key is meant to be public. The app only asks for your own walks and shared walks, but that is a filter in the browser, not a lock. Use row-level security (database rules that limit which rows each request can read or change) to enforce it.

## Data model

An unshared walk, stored in the browser:

```js
{
  id, name, startTime, endTime,
  duration,      // seconds
  distance,      // km
  photo_count,
  photoIds: ["uuid", ...],
  route: [{ lat, lng, timestamp }, ...]
}
```

An unshared photo, stored in the browser:

```js
{ id, walkId, lat, lng, timestamp, dataUrl }
```

Sharing a walk copies it to Supabase and removes the local copy:

- **`walks`**: `id`, `device_id`, `creator_name`, `name`, `description`, `started_at`, `ended_at`, `duration`, `distance`, `photo_count`, `route`, `is_shared`, `uploaded`
- **`photos`**: `id`, `walk_id`, `lat`, `lng`, `taken_at`, `storage_path`, `url`

## Testing checklist

I test with friends using this list.

**Core flow:** start a walk, take 2–3 photos, end it, check the summary, find it in history, swipe the story, open the route map.

**Stress tests:**
- Photos taken close together
- GPS turned off (should fail gracefully with a clear message)
- App sent to the background mid-walk
- Page reloaded mid-walk (route, photos and timer should carry on)
- Weak or no network while sharing a walk (should show an error and let you try again)

**Multi-device:** two people on the same URL each see their own walks plus shared ones. An unshared walk never shows up for the other person, on phone or desktop.

**Edge cases:** a walk with zero photos; a long walk (20+ minutes).

**When reporting a bug,** include a screenshot of the browser console if you can.

## Known limits

- Mobile browsers may pause GPS when the screen locks or the tab is in the background. Keep the app open in the foreground for the most accurate route.
- Reloading the page mid-walk picks the walk up again, but the time the page was closed shows as a straight line. After six hours the walk is closed instead.
- Story replay only works for shared walks.
- Deleting only works for shared walks. An unshared walk stays in the browser.
- Photos taken at the same spot stack on top of each other on the map.
- Photos are stored as data URLs, so very long walks with many photos use a lot of browser storage.

## Background

SightSpots started as a one-paragraph brief and a single-file build with Claude Code, then grew a Supabase back end so friends could test it on their own phones. It's one of a set of small apps I've designed and built solo, alongside [StreetSeriesMap](https://map.modomatic.com).

## Author

**Mo Riza**, product designer and creative director. [modomatic.com](https://modomatic.com)
