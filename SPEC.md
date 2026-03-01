# SightSpots — Product Requirements Document
**Version 2.0 — Updated February 2026**

---

## Overview

SightSpots is a mobile-first progressive web app (PWA) for documenting walks with GPS tracking and geotagged photos. It runs entirely in the browser with no backend — all data is stored locally in the browser. It is deployed as a single `index.html` file.

**Live URL:** https://intoet.design/sightspots/index.html
**Tech stack:** Vanilla HTML, CSS, JavaScript — no frameworks
**External dependencies (CDN only):**
- Leaflet.js 1.9.4 (maps)
- OpenStreetMap tiles
- Google Identity Services (GIS) — for optional Google Photos upload
- Google Fonts: DM Sans + DM Mono

---

## Configuration

At the top of the `<script>` block:

```js
const CONFIG = {
  GOOGLE_CLIENT_ID: "YOUR_CLIENT_ID_HERE",
  GOOGLE_SCOPE: "https://www.googleapis.com/auth/photoslibrary.appendonly"
};
```

Replace `YOUR_CLIENT_ID_HERE` with a real Google OAuth client ID to enable the Google Photos upload feature. All other features work without it.

---

## Architecture

### Layout

- Single `index.html` — all CSS and JS embedded inline
- Mobile-first, max-width 480px, centered on desktop with a subtle drop shadow
- Three screens managed by CSS class toggling (`display: none` / `display: flex`)
- **Critical layout constraint:** `#app` has `height: 100vh` and `position: relative`. All `.screen` elements use `position: absolute; inset: 0` so they always have a real computed pixel height — this is required for Leaflet maps to render correctly
- Screen switches use `showScreen(id)` which adds/removes `.active` class and calls `map.invalidateSize()` via `requestAnimationFrame` for any active Leaflet instance
- All Leaflet map initialisation is deferred inside `requestAnimationFrame()` to ensure the container has a painted pixel size before Leaflet reads `offsetHeight`

### Data Storage

| Store | Technology | Key | Contents |
|---|---|---|---|
| Walk records | LocalStorage | `sightspots_walks` | JSON array of walk objects |
| Photos | IndexedDB | `SightSpotsDB` → `photos` store | Photo records with dataUrl |
| OAuth token | sessionStorage | `goog_token` | Google access token string |

### Walk Object Schema (LocalStorage)

```json
{
  "id": "uuid-string",
  "startTime": "ISO-8601",
  "endTime": "ISO-8601",
  "route": [
    { "lat": 40.7128, "lng": -74.0060, "timestamp": "ISO-8601" }
  ],
  "photoIds": ["uuid-1", "uuid-2"],
  "uploaded": false
}
```

### Photo Object Schema (IndexedDB)

```json
{
  "id": "uuid-string",
  "walkId": "parent-walk-uuid",
  "lat": 40.7128,
  "lng": -74.0060,
  "timestamp": "ISO-8601",
  "dataUrl": "data:image/jpeg;base64,..."
}
```

---

## Design System

| Token | Value |
|---|---|
| Primary blue | `#3B82F6` |
| Dark blue | `#2563EB` |
| Light blue | `#EFF6FF` |
| Success green | `#10B981` |
| Light green | `#D1FAE5` |
| Error red | `#EF4444` |
| Text primary | `#1F2937` |
| Text medium | `#4B5563` |
| Text light | `#9CA3AF` |
| Background | `#FFFFFF` |
| Background soft | `#F9FAFB` |
| Border | `#E5E7EB` |
| App background | `#F1F5F9` |
| Header background | `#0F172A` |

**Typography:** DM Sans (UI text) + DM Mono (stats, coordinates, timestamps)
**Border radius:** 12px on cards, 50% on camera button
**Tap targets:** minimum 48×48px
**Card shadow:** `0 1px 3px rgba(0,0,0,0.10), 0 1px 2px rgba(0,0,0,0.06)`

---

## Screen 1 — History (Default)

### Header
- Dark navy background (`#0F172A`) with subtle noise texture overlay
- SightSpots logo: blue rounded-square icon + wordmark ("Sight" white, "Spots" blue)

### Start Walk Button
- Full width, blue (`#3B82F6`), blue glow box-shadow
- Minimum height 52px
- Triggers geolocation permission request, then navigates to Active Walk screen

### Walk List
- Scrollable, newest first
- **Empty state:** map-pin icon + "No walks yet. Tap Start Walk to begin."
- **Walk card** contains:
  - Date formatted as "Thursday, Feb 19, 2026"
  - Duration (e.g. "23m 14s" or "1h 4m")
  - Distance in km and miles (DM Mono font)
  - Photo count chip with camera icon
  - Green "Uploaded ✓" badge if `walk.uploaded === true`
- Cards animate in with staggered `animation-delay` on render
- Tapping a card opens Walk Detail screen

---

## Screen 2 — Active Walk

### Map
- Full-screen Leaflet map, OpenStreetMap tiles
- Initialised inside `requestAnimationFrame()` after screen paint
- Default view: world overview (`[20, 0]`, zoom 2) while waiting for GPS
- Blue polyline (`#3B82F6`, weight 4) grows as route accumulates
- Map auto-pans to current location, minimum zoom 16

### Location Dot
- Leaflet DivIcon with two-layer CSS animation:
  - Inner dot: 14px blue circle with white border
  - Outer ring: expanding sonar pulse (`@keyframes sonar`), 2s loop, fades to transparent at 3.5× scale

### Stats Bar (fixed top)
- Frosted glass: `rgba(255,255,255,0.95)` with `backdrop-filter: blur(12px)`
- Three columns: **Duration** (HH:MM:SS live counter) | **km** | **miles**
- **End Walk** button (right): red tinted, triggers end-walk flow

### GPS Tracking
- `navigator.geolocation.watchPosition` with `enableHighAccuracy: true`
- Route points recorded every 3 seconds minimum (`MIN_INTERVAL = 3000ms`)
- Each point: `{ lat, lng, timestamp }`
- Distance calculated with Haversine formula, displayed live

### Camera Button
- Circular blue button, fixed bottom-center, 64×64px
- Contains hidden `<input type="file" accept="image/*" capture="environment">`
- On photo selected:
  1. Read file as dataUrl via `FileReader`
  2. Capture current GPS coords from last route point
  3. Save photo record to IndexedDB: `{ id, walkId, lat, lng, timestamp, dataUrl }`
  4. Add circular thumbnail pin to map at GPS location (Leaflet DivIcon)
  5. Reset input value so same file can be reselected

### Photo Pins
- 44×44px circular thumbnail, white border, drop shadow
- Tapping opens Lightbox overlay

### Geolocation Error State
- Full-screen overlay (replaces map) if permission denied or unavailable
- Friendly message + "Try Again" button (restarts full walk session)

### End Walk
- Stops `watchPosition` and timer
- Saves walk to LocalStorage with `endTime`, full `route`, `photoIds`, `uploaded: false`
- Shows End-of-Walk Modal

---

## End-of-Walk Modal

Bottom sheet with spring animation (`cubic-bezier(0.32, 0.72, 0, 1)`).

**Content:**
- Title: "Walk Complete!"
- Subtitle: "Here's a summary of your walk"
- Stats grid: Duration | Distance | Photos

**Three action buttons:**
1. **Upload to Google Photos** (primary blue) — triggers OAuth + upload flow
2. **Save to Camera Roll** (secondary outlined) — triggers `savePhotosToCameraRoll()`
3. **Save Locally** (secondary outlined) — dismisses modal, navigates to History

---

## Photo Export — Save to Camera Roll

Function: `savePhotosToCameraRoll(walk)`

Loads all photos for the walk from IndexedDB and exports them one at a time.

### Filename format
GPS coordinates and timestamp are baked into the filename since EXIF metadata cannot be written from a browser:
```
sightspots_2026-02-20_14-32-05_40.862232_-73.989373.jpg
```

### iOS Safari (primary path)
- Uses **Web Share API** (`navigator.share()` with `File` objects)
- Checks `navigator.canShare({ files: [file] })` before proceeding
- Presents native iOS share sheet — user taps **"Save Image"** → photo goes to Photos app / Camera Roll
- Photos shared one at a time with 600ms delay between each (iOS share sheet limitation)
- `AbortError` (user cancelled) is silently ignored; other errors are logged

### Desktop / Android (fallback)
- Creates a `Blob URL` via `URL.createObjectURL(blob)`
- Triggers `<a download>` click — file saves to Downloads folder
- Blob URL revoked after 1 second
- 800ms delay between each file download

### Known limitation
Browser security prevents writing GPS data into JPEG EXIF tags. The coordinates appear in the filename only. To get proper EXIF GPS tagging, use the Google Photos upload flow instead.

---

## Google Photos Upload Flow

Available from: End-of-Walk Modal and Walk Detail screen (for non-uploaded walks).

### OAuth
- Google Identity Services (GIS) library via CDN
- `google.accounts.oauth2.initTokenClient()` with `CONFIG.GOOGLE_CLIENT_ID`
- Scope: `https://www.googleapis.com/auth/photoslibrary.appendonly`
- Token stored in `sessionStorage` key `goog_token`
- On 401 response: token cleared from sessionStorage, OAuth re-triggered automatically

### Upload sequence
1. **Create album** — `POST https://photoslibrary.googleapis.com/v1/albums`
   - Title: `"SightSpots YYYY-MM-DD"` using walk's `startTime` date
2. **Upload each photo** — `POST https://uploadphotos.googleapis.com/v1/uploads`
   - Headers: `Authorization: Bearer <token>`, `Content-Type: application/octet-stream`, `X-Goog-Upload-Protocol: raw`
   - Body: photo blob (converted from dataUrl via `fetch(dataUrl).then(r => r.blob())`)
   - Saves returned upload token
3. **Batch add to album** — `POST https://photoslibrary.googleapis.com/v1/mediaItems:batchCreate`
   - Body: `{ albumId, newMediaItems: [{ simpleMediaItem: { uploadToken } }] }`

### Progress UI
- Replaces action buttons in-place with progress bar + status message
- Messages: "Connecting to Google..." → "Creating album..." → "Uploading photo N of M..." → "Adding to album..."
- On success: green "All photos uploaded to Google Photos!" message, then auto-navigate to History after 2 seconds, `walk.uploaded` set to `true` in LocalStorage
- On error: red error message with **Retry** and **Skip for Now** buttons
  - "Skip for Now" from modal → dismisses modal, goes to History (walk not marked uploaded)
  - "Skip for Now" from detail screen → restores the upload button in place (stays on detail screen)

---

## Screen 3 — Walk Detail

### Header (frosted glass, fixed top)
- Back button (←) → History screen (destroys detail map)
- Walk date as title
- Trash icon button → triggers delete confirm dialog

### Map
- Full-screen Leaflet map with saved route as blue polyline
- All photo pins as circular thumbnails at their GPS coordinates
- Map fits to route bounds with 60px padding; single-point walks set view to zoom 16
- Initialised inside `requestAnimationFrame()` after screen paint

### Footer (frosted glass, fixed bottom)
- Stats row: Duration | km | miles | Photos (all DM Mono)
- **Upload area** (dynamic):
  - If `walk.uploaded === false`: "Upload to Google Photos" button
  - If `walk.uploaded === true`: green "Uploaded to Google Photos ✓" badge
- **Camera Roll area:** "Save N photos to Camera Roll" button (shown when `photoIds.length > 0`)

### Delete Walk
- Confirm dialog (modal): "Delete Walk?" with Cancel / Delete buttons
- On confirm: deletes photos from IndexedDB, walk from LocalStorage, navigates to History

### Lightbox (shared with Active Walk)
- Full-screen dark overlay (`rgba(0,0,0,0.92)`)
- Photo displayed with scale-in spring animation
- Shows timestamp (DM Mono) and GPS coordinates (`lat, lng` to 6 decimal places)
- Close via × button or tapping outside the photo

---

## Utilities

### Distance
Haversine formula implementation, returns km. Miles = km × 0.621371.

### Duration formatting
- Live counter: `HH:MM:SS` (zero-padded)
- Summary: `"23m 14s"` or `"1h 4m"` (hours shown only when ≥ 1)

### Date formatting
- Card/header title: `"Thursday, Feb 19, 2026"` (via `toLocaleDateString`)
- Lightbox timestamp: `"Feb 19, 2026, 2:32 PM"` (via `toLocaleString`)

### ID generation
`crypto.randomUUID()` for all walk and photo IDs.

---

## Browser & Platform Requirements

| Feature | Requirement |
|---|---|
| Maps | Internet connection (OpenStreetMap tiles) |
| GPS tracking | `navigator.geolocation` permission |
| Camera | `<input capture="environment">` — works on mobile browsers |
| Photo storage | IndexedDB support |
| Walk storage | LocalStorage support |
| Save to Camera Roll (iOS) | Web Share API with file sharing (`navigator.canShare`) — Safari 15.1+ |
| Save to Camera Roll (Desktop) | Blob URL download — all modern browsers |
| Google Photos upload | HTTPS required; valid Google OAuth client ID |
| HTTPS | Required for geolocation and camera on non-localhost |

### PWA / Home Screen
- Adding to iPhone home screen via Safari → Share → "Add to Home Screen" launches full-screen without browser chrome
- No service worker or manifest currently implemented (offline support is a future enhancement)

---

## Known Limitations

1. **No EXIF GPS data** — Browser security prevents writing GPS coordinates into JPEG EXIF tags. Coordinates appear in filenames and in the app's lightbox only.
2. **Photos saved to iCloud Downloads (not Camera Roll) when using `<a download>`** — Fixed by using Web Share API on iOS. Desktop/Android still use the download fallback.
3. **IndexedDB storage limit** — Varies by browser/device (typically 50% of available disk). Large numbers of high-resolution photos may hit limits.
4. **No offline map tiles** — Maps require an internet connection. GPS tracking continues to work offline; tiles will be blank.
5. **Google Photos upload requires OAuth setup** — A Google Cloud project with the Photos Library API enabled and an authorised OAuth client ID is required.
6. **Session-only OAuth token** — Google token is stored in `sessionStorage` and is lost when the browser tab is closed. Re-authentication required each session.

---

## Future Enhancements (Not Yet Implemented)

- Service Worker + Web App Manifest for full PWA / offline support
- Offline map tile caching
- Walk sharing (shareable link with route + photos)
- Export walk as GPX file
- Statistics screen (total walks, total distance, total photos)
- Walk tagging / naming
- EXIF GPS injection via a lightweight server-side proxy
