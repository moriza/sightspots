# SightSpots

**Walk. Shoot. Replay.** SightSpots is a mobile-first web app that tracks your walking route on a map and pins every photo you take to the exact spot where you took it. When the walk ends, you can replay it as a swipeable, map-based story.

I built it to document street art on foot, but it works for any walk worth remembering.

**Live app:** [modomatic.com/sightspot](https://modomatic.com/sightspot)

---

## See it in action

<table>
  <tr>
    <td width="33%"><img src="docs/screenshots/record.gif" alt="Recording a walk: tapping Start Walk, the route growing on the map, photos landing as round pins, then ending and sharing the walk"></td>
    <td width="33%"><img src="docs/screenshots/playback.gif" alt="Playing back a walk: the route draws itself on the map while each photo grows in the strip below, then opens full screen"></td>
    <td width="33%"><img src="docs/screenshots/guide.gif" alt="The street art guide: the animated bar slides away when the map is dragged, and tapping a pin opens that place with its photos"></td>
  </tr>
  <tr>
    <td><b>Record a walk.</b> The route draws as you move, and each photo is pinned where you took it.</td>
    <td><b>Play it back.</b> The route redraws itself and stops at each photo.</td>
    <td><b>Browse the street art guide.</b> Drag the map, tap a pin and see the place.</td>
  </tr>
</table>

<sub>The walks, places, names and artwork in these pictures are made up. The first two recordings are sped up, and the grey circle shows where a finger taps. Maps © <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors.</sub>

## How it works

### Record and share a walk

1. Tap **Start Walk**. The app asks for location permission and starts drawing your route.
2. Tap the **camera button** whenever you see something. Each photo is tagged with your GPS position and appears on the map as a round thumbnail.
3. Tap **End Walk**. You get a summary: time, distance, and photo count. Name the walk if you like, then tap **Save Walk** to save it privately, **Share Walk** to make it public, or **Keep walking** if you are not finished.
4. If you share it, the app says exactly what becomes public. Add your Instagram tag, or leave it empty to stay anonymous.

<table>
  <tr>
    <td width="33%"><img src="docs/screenshots/end-walk.webp" alt="End this walk: a summary with duration, distance and photo count, and buttons for Save Walk, Share Walk and Keep walking"></td>
    <td width="33%"><img src="docs/screenshots/share.webp" alt="Share this walk: what becomes public, with an optional Instagram field"></td>
    <td width="33%"><img src="docs/screenshots/walks.webp" alt="The Walks tab: past walks with a route sketch, date, distance, photo count and a Shared or Private label"></td>
  </tr>
  <tr>
    <td>The summary</td>
    <td>The share step</td>
    <td>Your walks and other people's shared ones</td>
  </tr>
</table>

### Play it back

1. Open one of your walks to see the whole route with every photo pinned in place, then tap **View Story**. A walk someone else shared opens straight in the story.
2. Tap **Play**. The route draws itself on the map and pauses at each photo. You can also swipe the photo strip to move through the walk yourself.
3. Tap **Photo view** to see the photos full screen, and **Map view** to go back.

On a laptop, the map and the photos sit side by side, with a timeline you can drag and three playback speeds.

<table>
  <tr>
    <td width="26%"><img src="docs/screenshots/walk-map.webp" alt="One walk on the map with its photo pins, and buttons for View Story, Stop sharing and Save photos to Camera Roll"></td>
    <td width="74%"><img src="docs/screenshots/desktop-playback.webp" alt="Playback on a laptop: the route on a large map with playback controls, and the photos in a list on the right"></td>
  </tr>
  <tr>
    <td>A walk on the phone</td>
    <td>The same walk playing on a laptop</td>
  </tr>
</table>

### Add a spot to the street art guide

1. Open the **Street art guide** tab and tap **Add Spot**.
2. Choose up to 8 photos of one place. If a photo holds its location, the pin is placed for you. Otherwise, tap the map or use your current location.
3. Add your Instagram name and, if it helps, a note on how to find it. Room, surface, paste time and ladder are optional, and only you and the site owner see them.
4. Tap **Share with everyone**.

<table>
  <tr>
    <td><img width="280" src="docs/screenshots/add-spot.webp" alt="Add Spot: two photos of one place, a map with the pin placed from the photo, and the Instagram field"></td>
    <td><img width="280" src="docs/screenshots/add-spot-details.webp" alt="The rest of Add Spot: location note, room for sticker, paste or spray, surface, paste time, need ladder, and the Share with everyone button"></td>
  </tr>
  <tr>
    <td>Photos and the pin</td>
    <td>Private spot details</td>
  </tr>
</table>

## Features

- **One-button start.** No setup and no account screens. Tap Start Walk and go.
- **Live route tracking.** A blue line grows as you move, with a pulsing dot at your current position and a running timer and distance (km and miles).
- **Geotagged photo pins.** Photos land on the map where you took them.
- **Story replay.** Play a walk back on the map, or swipe through its photos in order.
- **Walk history.** Past walks listed newest first, each with date, duration, distance and photo count.
- **Private by default.** A finished walk is saved to the server, where only you can see it. If there's no connection, it stays on the phone and uploads later.
- **Shared walks.** Anyone who opens the app can browse a shared walk, including its full route and photos. Your identity stays hidden unless you add your Instagram tag. To hide it again, open the walk on the phone that recorded it and tap **Stop sharing**.
- **Street art guide.** Anyone can browse a public map of street art, or add a place with up to 8 photos and their Instagram name. Tap a place for its photos, directions or a way to report it. The site owner can remove a place, put it back or pause new ones from `owner.html`. Needs `database/04-guide.sql` and `05-spot-details.sql`; until that has run, the guide says it isn't open yet.
- **No accounts.** Each browser gets its own private identity, an anonymous Supabase user. Clearing your browser data loses access to your walks.
- **Desktop view.** On a laptop, walks show in a grid and open straight into the story, with the map and photos side by side.

## Built with

| Part | Choice |
|---|---|
| App | Vanilla HTML, CSS and JavaScript, no framework and no build step |
| Map | [Leaflet](https://leafletjs.com/) 1.9.4 with OpenStreetMap tiles |
| Distance | Haversine formula (the standard way to measure distance between two GPS points on a sphere) |
| Local storage | IndexedDB for walks being recorded or waiting to upload, LocalStorage for the private identity and Instagram tag |
| Sharing | [Supabase](https://supabase.com/) (hosted Postgres database and file storage) |
| Fonts | DM Sans and DM Mono |

The whole app is one file, `index.html`, with its CSS and JavaScript inside. Icons and the logo are in `public/`, and the pictures in this README are in `docs/screenshots/`. The owner page is a second file, `owner.html`; its setup is in `database/README.md`.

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
  PHOTO_BUCKET:      'walk-photos'
};
```

To run your own copy, you need a Supabase project with a `walks` table, a `photos` table, anonymous sign-ins turned on, and the rules in [`database/`](database/README.md).

The anon key is meant to be public. The rules in [`database/`](database/README.md) decide what each person can read or change, not the app.

## Data model

A walk that isn't on the server yet, stored in the browser:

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

Its photos, stored in the browser:

```js
{ id, walkId, lat, lng, timestamp, dataUrl }
```

Saving a walk copies it to Supabase, always as private, and then removes the local copy:

- **`walks`**: `id`, `creator_name` (the optional Instagram tag, or a username on older walks), `name`, `description`, `started_at`, `ended_at`, `duration`, `distance`, `photo_count`, `route`, `is_shared`, `uploaded`
- **`photos`**: `id`, `walk_id`, `lat`, `lng`, `taken_at`, `bucket`, `storage_path`

Who owns a walk is kept in a separate table that the app can't read. Photo files are redrawn before upload, which removes GPS position, phone model and other hidden details.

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
- Photos taken at the same spot stack on top of each other on the map.
- Photos are stored as data URLs, so very long walks with many photos use a lot of browser storage.

## Background

SightSpots started as a one-paragraph brief and a single-file build with Claude Code, then grew a Supabase back end so friends could test it on their own phones. It's one of a set of small apps I've designed and built solo, alongside [StreetSeriesMap](https://map.modomatic.com).

## Author

**Mo Riza**, product designer and creative director. [modomatic.com](https://modomatic.com)
