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

// 3. Event line parsing
const ev = ctx.parseEventLine(JSON.stringify({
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
assert.equal(ev.kind, "state")
assert.equal(ev.snapshot.connected, true)
assert.equal(ev.snapshot.playbackState, "playing")
assert.equal(ev.snapshot.title, "So What")
assert.equal(ev.snapshot.bookmarked, true)
assert.equal(ctx.providerFromTrack(ev.snapshot), "Spotify")

// 4. Radio playlists & direct stations classification
const radioItems = ctx.parsePlaylists({
  playlists: [
    { id: "p:US/Texas", name: "★ Texas, United States", provider: "radio" },
    { id: "c:2", name: "Radio Paradise", provider: "radio", favoritable: true },
    { id: "f:https://stream.example/live", name: "Fav Station", provider: "radio", favoritable: true }
  ]
}, "radio")
assert.equal(radioItems[0].kind, "playlist")
assert.equal(radioItems[1].kind, "radioStation")
assert.equal(radioItems[2].bookmarked, true)

// 5. Spotify search tracks vs albums
const spItems = ctx.parseTracks({
  tracks: [
    { title: "Kind Of Blue", artist: "Miles Davis", path: "spotify:album:abc", year: 1959, provider_meta: { kind: "album", albumID: "abc" } },
    { title: "Blue in Green", artist: "Miles Davis", path: "spotify:track:xyz", duration_secs: 337 }
  ]
}, "spotify", "")
assert.equal(spItems[0].kind, "album")
assert.equal(spItems[0].id, "abc")
assert.equal(spItems[1].kind, "track")
assert.equal(spItems[1].subtitle, "Miles Davis · 5:37")

// 6. Time and volume conversions
assert.equal(ctx.formatTime(65), "1:05")
assert.equal(ctx.formatTime(3661), "1:01:01")
assert.equal(ctx.sliderToDb(ctx.dbToSlider(-12)), -12)
assert.equal(ctx.sliderToDb(1), 0)
assert.equal(ctx.sliderToDb(0), -40)

console.log("All Model.js tests passed.")
