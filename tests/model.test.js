import assert from "node:assert/strict"
import fs from "node:fs"
import vm from "node:vm"

// Load Model.js (strip QML `.pragma library` directive for Node execution)
const source = fs
  .readFileSync(new URL("../Model.js", import.meta.url), "utf8")
  .replace(/^\.pragma library\s*\n/, "")

const ctx = vm.createContext({})
vm.runInContext(source, ctx)

// 1. Markup neutralization for shared tooltip sinks
const hostile = '<img src="https://example.invalid/t"> & <b>Track</b>\nLine2'
const safe = ctx.safeTooltip(hostile)
assert.ok(!safe.includes("<"), "tooltip must not contain <")
assert.ok(!safe.includes(">"), "tooltip must not contain >")
assert.ok(!safe.includes("&"), "tooltip must not contain &")
assert.ok(!safe.includes("\n"), "tooltip must be single-line")

// 2. Radio presets parsing and capping
const presets = ctx.parseRadioPresets("Austin, Jazz, jazz, Lofi, Rock, News, A, B, C, D, E", "Top")
assert.equal(presets[0].id, "all")
assert.equal(presets[0].label, "Top")
assert.equal(presets.length, 9, "Top + max 8 unique presets")
assert.equal(presets[1].id, "austin")
assert.equal(presets[1].label, "Austin")

// 3. cliamp v3 state & event parsing
const v3State = {
  revision: 4,
  player: {
    state: "playing",
    position: 42.5,
    duration: 200,
    seekable: true,
    buffering: false
  },
  track: {
    title: "So What",
    artist: "Miles Davis",
    album: "Kind of Blue",
    path: "spotify:track:123",
    duration: 200,
    favorite: true
  },
  queue: {
    revision: 2,
    index: 0,
    length: 5,
    shuffle: true,
    repeat: "one"
  },
  settings: {
    volume: -6,
    muted: false
  }
}

const ev3 = ctx.parseEventLine(JSON.stringify({ version: 3, event: "state", data: v3State }))
assert.equal(ev3.kind, "state")
assert.equal(ev3.snapshot.connected, true)
assert.equal(ev3.snapshot.playbackState, "playing")
assert.equal(ev3.snapshot.title, "So What")
assert.equal(ev3.snapshot.volumeDb, -6)
assert.equal(ev3.snapshot.shuffle, true)
assert.equal(ev3.snapshot.repeat, "One")
assert.equal(ev3.snapshot.total, 5)
assert.equal(ev3.snapshot.bookmarked, true)
assert.equal(ctx.providerFromTrack(ev3.snapshot), "Spotify")

const evQueue = ctx.parseEventLine(JSON.stringify({ version: 3, event: "queue", data: v3State }))
assert.equal(evQueue.kind, "playlist")
assert.equal(evQueue.snapshot.connected, true)

const directState = ctx.parseStateResponse(JSON.stringify(v3State))
assert.equal(directState.connected, true)
assert.equal(directState.repeat, "One")

const wrappedCall = ctx.parseJobPayload(JSON.stringify({ state: v3State }), "")
assert.equal(wrappedCall.ok, true)
assert.equal(wrappedCall.snapshot.playbackState, "playing")

const stderrErr = ctx.parseJobPayload("", JSON.stringify({ code: "invalid_params", message: 'parameter "db" must be from -90 to 6' }))
assert.equal(stderrErr.ok, false)
assert.equal(stderrErr.error, 'parameter "db" must be from -90 to 6')

// 4. Legacy cliamp v2 event line compatibility
const ev2 = ctx.parseEventLine(JSON.stringify({
  event: "runtime.state",
  data: {
    state: "playing",
    seekable: true,
    position: 42.5,
    duration: 200,
    volume: -6,
    shuffle: true,
    repeat: "All",
    track: {
      title: "So What",
      artist: "Miles Davis",
      path: "spotify:track:123",
      bookmark: true
    }
  }
}))
assert.equal(ev2.kind, "state")
assert.equal(ev2.snapshot.connected, true)
assert.equal(ev2.snapshot.repeat, "All")
assert.equal(ev2.snapshot.bookmarked, true)

// 5. Radio playlists & direct stations classification (v3 `items` key)
const radioItems = ctx.parsePlaylists({
  items: [
    { id: "p:US/Texas", name: "★ Texas, United States", provider: "radio" },
    { id: "c:2", name: "Radio Paradise", provider: "radio", favoritable: true },
    { id: "f:https://stream.example/live", name: "Fav Station", provider: "radio", favoritable: true }
  ]
}, "radio")
assert.equal(radioItems[0].kind, "playlist")
assert.equal(radioItems[1].kind, "radioStation")
assert.equal(radioItems[2].bookmarked, true)

// 6. Spotify & Radio tracks (v3 `items`, `duration`, `live`, `favorite`)
const spItems = ctx.parseTracks({
  items: [
    { title: "Kind Of Blue", artist: "Miles Davis", path: "spotify:album:abc", year: 1959, provider_meta: { kind: "album", albumID: "abc" } },
    { title: "Blue in Green", artist: "Miles Davis", path: "spotify:track:xyz", duration: 337, favorite: true }
  ]
}, "spotify", "")
assert.equal(spItems[0].kind, "album")
assert.equal(spItems[0].id, "abc")
assert.equal(spItems[1].kind, "track")
assert.equal(spItems[1].subtitle, "Miles Davis · 5:37")
assert.equal(spItems[1].bookmarked, true)

const qItems = ctx.parseQueue({
  items: [
    { title: "Track 1", artist: "Artist 1", path: "/music/1.flac", duration: 185, favorite: true }
  ],
  index: 0
})
assert.equal(qItems.length, 1)
assert.equal(qItems[0].active, true)
assert.equal(qItems[0].bookmarked, true)
assert.equal(qItems[0].subtitle, "Artist 1 · 3:05")

// 7. Time and volume conversions
assert.equal(ctx.formatTime(65), "1:05")
assert.equal(ctx.formatTime(3661), "1:01:01")
assert.equal(ctx.sliderToDb(ctx.dbToSlider(-12)), -12)
assert.equal(ctx.sliderToDb(1), 0)
assert.equal(ctx.sliderToDb(0), -40)

console.log("All Model.js tests passed.")
