# SightSpots

**Walk. Shoot. Replay.** SightSpots is a mobile-first web app that tracks your walking route on a map and pins every photo you take to the exact spot where you took it. When the walk ends, you can replay it as a swipeable, map-based story.

I built it to document street art on foot, but it works for any walk worth remembering.

**Live app:** [modomatic.com/sightspot](https://modomatic.com/sightspot)

---

## How it works

1. Tap **Start Walk**. The app asks for location permission and starts drawing your route.
2. Tap the **camera button** whenever you see something. Each photo is tagged with your GPS position and appears on the map as a round thumbnail.
3. Tap **End Walk**. You get a summary: time, distance, and photo count.
4. Open the walk from your history and **swipe through the story**. Tap the map icon to see the whole route with every photo pinned in place.

## Features

- **One-button start.** No setup, no account screens. Start Walk is the whole interface.
- **Live route tracking.** A blue line grows as you move, with a pulsing dot at your current position and a running timer and distance (km and miles).
- **Geotagged photo pins.** Photos land on the map where you took them. Photos taken close together are spread apart slightly so pins don't stack on top of each other.
- **Story replay.** Swipe through a walk's photos in order, then jump to the route map.
- **Walk history.** Past walks listed newest first, each with date, duration, distance and photo count.
- **Per-device walks.** Each browser gets its own device ID, so several people can use the same URL and see only their own walks.
- **Desktop view.** On a laptop, walks show in a grid and open straight into the story.
<!-- VERIFY: is the Google Photos upload from the original spec still in the shipped app? If yes, add:
- **Google Photos backup (optional).** Send a walk's photos to a new Google Photos album named "SightSpots YYYY-MM-DD".
-->

## Built with

| Part | Choice |
|---|---|
| App | Vanilla HTML, CSS and JavaScript, no framework and no build step |
| Map | [Leaflet](https://leafletjs.com/) 1.9.4 with OpenStreetMap tiles |
| Distance | Haversine formula (the standard way to measure distance between two GPS points on a sphere) |
| Local storage | LocalStorage for walk data, IndexedDB for photos |
| Sync and multi-device | [Supabase](https://supabase.com/) (hosted Postgres database and file storage) |
| Font | Inter |

<!-- VERIFY: confirm the file layout. The original build was a single index.html with embedded CSS and JS. -->

## Run it locally

No install step. The app is static files.

```bash
git clone https://github.com/moriza/sightspot.git
cd sightspot
python3 -m http.server 8000
```

Then open `http://localhost:8000` in your browser.

Two things to know:

- **Location needs HTTPS or localhost.** Browsers block GPS on plain `http://` sites. `localhost` is allowed, so local testing works. To test on your phone, deploy to an HTTPS host or use a tunnel such as `ngrok`.
- **Opening `index.html` by double-clicking won't work well.** Run a local server as above.

## Configuration

<!-- VERIFY: replace with the real config names and Supabase table/bucket names from the code. -->

Supabase connection details live in the config object at the top of the script:

```js
const CONFIG = {
  SUPABASE_URL: "https://YOUR-PROJECT.supabase.co",
  SUPABASE_ANON_KEY: "YOUR_ANON_KEY"
};
```

The anon key is meant to be public, but your Supabase tables should use row-level security (rules that limit each row to its owner) so one device can't read another device's walks.

## Data model

Each walk is stored as:

```js
{
  id: "uuid",
  startTime: "ISO date",
  endTime: "ISO date",
  route: [{ lat, lng, timestamp }, ...],
  photoIds: ["uuid", ...]
}
```

Each photo is stored as:

```js
{ id, walkId, lat, lng, timestamp, dataUrl }
```

## Testing checklist

I test with friends using this list.

**Core flow:** start a walk, take 2–3 photos, end it, check the summary, find it in history, swipe the story, open the route map.

**Stress tests:**
- Photos taken close together (pins should spread, not stack)
- GPS turned off (should fail gracefully with a clear message)
- App sent to the background mid-walk (should resume)
- Weak or no network (photo upload should retry)
- Page reloaded mid-walk (active walk should survive)

**Multi-device:** two people on the same URL each see only their own walks; deleting one doesn't affect the other.

**Edge cases:** a walk with zero photos; a long walk (20+ minutes).

**When reporting a bug,** include a screenshot of the browser console if you can.

## Known limits

- Mobile browsers may pause GPS when the screen locks or the tab is in the background. Keep the app open in the foreground for the most accurate route.
- Photos are stored as data URLs, so very long walks with many photos use a lot of browser storage.

## Background

SightSpots started as a one-paragraph brief and a single-file build with Claude Code, then grew a Supabase back end so friends could test it on their own phones. It's one of a set of small apps I've designed and built solo, alongside [StreetSeriesMap](https://map.modomatic.com).

## Author

**Mo Riza**, product designer and creative director. [modomatic.com](https://modomatic.com)
