.pragma library

var MAX_ITEMS = 120
var MAX_STRING = 180
var MAX_PRESETS = 8
var VOL_MIN_DB = -40
var VOL_MAX_DB = 0

function cleanText(raw, maxLen) {
  var limit = maxLen || MAX_STRING
  var s = String(raw === undefined || raw === null ? "" : raw)
    .replace(/[\r\n\t]+/g, " ")
    .trim()
  if (s.length > limit) s = s.slice(0, limit - 1) + "…"
  return s
}

// Neutralizes HTML/rich-text markup before passing text to shared tooltip sinks.
function safeTooltip(raw) {
  return cleanText(raw, 120)
    .replace(/&/g, "and")
    .replace(/</g, "(")
    .replace(/>/g, ")")
}

function parseRadioPresets(raw, topLabel) {
  var out = [{ id: "all", label: cleanText(topLabel || "Top", 24) }]
  var seen = { "all": true }
  var parts = String(raw || "").split(",")
  for (var i = 0; i < parts.length && out.length < MAX_PRESETS + 1; i++) {
    var label = cleanText(parts[i], 28)
    if (!label) continue
    var key = label.toLowerCase()
    if (seen[key]) continue
    seen[key] = true
    out.push({ id: key, label: label })
  }
  return out
}

function defaultSnapshot() {
  return {
    connected: false,
    playbackState: "stopped",
    title: "",
    artist: "",
    album: "",
    path: "",
    isStream: false,
    realtime: false,
    seekable: false,
    bookmarked: false,
    position: 0,
    duration: 0,
    volumeDb: 0,
    shuffle: false,
    repeat: "Off",
    index: -1,
    total: 0,
    playlist: "",
    streamError: "",
    rawTrack: null
  }
}

function parseSnapshotObject(snap) {
  var out = defaultSnapshot()
  if (!snap || typeof snap !== "object") return out
  out.connected = true
  out.playbackState = String(snap.state || "stopped")
  out.seekable = snap.seekable === true
  out.position = isFinite(Number(snap.position)) ? Math.max(0, Number(snap.position)) : 0
  out.duration = isFinite(Number(snap.duration)) ? Math.max(0, Number(snap.duration)) : 0
  out.volumeDb = isFinite(Number(snap.volume)) ? Number(snap.volume) : 0
  out.shuffle = snap.shuffle === true
  out.repeat = String(snap.repeat || "Off")
  out.index = isFinite(Number(snap.index)) ? Number(snap.index) : -1
  out.total = isFinite(Number(snap.total)) ? Number(snap.total) : 0
  out.playlist = cleanText(snap.playlist || "", 80)
  out.streamError = cleanText(snap.stream_error || "", 140)

  var track = snap.track || snap.logical_track
  if (track && typeof track === "object") {
    out.rawTrack = track
    out.title = cleanText(track.title || "", 120)
    out.artist = cleanText(track.artist || "", 100)
    out.album = cleanText(track.album || "", 100)
    out.path = String(track.path || "")
    out.isStream = track.stream === true
    out.realtime = track.realtime === true
    out.bookmarked = track.bookmark === true
    if (out.duration <= 0 && isFinite(Number(track.duration_secs))) {
      out.duration = Math.max(0, Number(track.duration_secs))
    }
    if (!out.artist && track.provider_meta && track.provider_meta["radio.name"]) {
      out.artist = cleanText(track.provider_meta["radio.name"], 100)
    }
  }
  return out
}

function parseStateResponse(raw) {
  try {
    var obj = JSON.parse(String(raw || ""))
    if (!obj || obj.ok !== true) return null
    if (obj.snapshot) return parseSnapshotObject(obj.snapshot)
    if (obj.job && obj.job.snapshot) return parseSnapshotObject(obj.job.snapshot)
    if (obj.data && typeof obj.data === "object") return parseSnapshotObject(obj.data)
  } catch (e) {}
  return null
}

function parseEventLine(line) {
  try {
    var obj = JSON.parse(String(line || ""))
    if (!obj || typeof obj !== "object") return null
    if (obj.event === "runtime.state" && obj.data) {
      return { kind: "state", snapshot: parseSnapshotObject(obj.data) }
    }
    if (obj.event === "runtime.playlist") {
      return { kind: "playlist" }
    }
  } catch (e) {}
  return null
}

function parseJobPayload(raw) {
  try {
    var obj = JSON.parse(String(raw || ""))
    if (!obj || typeof obj !== "object") return { ok: false, error: "Invalid response" }
    if (obj.ok === false) {
      var topErr = obj.error && obj.error.message ? obj.error.message : "Request failed"
      return { ok: false, error: cleanText(topErr, 140) }
    }
    var job = obj.job || {}
    if (job.state === "failed") {
      var jobErr = job.error && job.error.message ? job.error.message : "Operation failed"
      return { ok: false, error: cleanText(jobErr, 140) }
    }
    return {
      ok: true,
      result: job.result || {},
      snapshot: job.snapshot ? parseSnapshotObject(job.snapshot) : null
    }
  } catch (e) {
    return { ok: false, error: "Could not parse cliamp response" }
  }
}

function radioEntryKind(id) {
  var s = String(id || "")
  if (s.indexOf("p:") === 0 || s.indexOf("l:") === 0) return "collection"
  return "station"
}

function parsePlaylists(result, providerKey) {
  var src = (result && Array.isArray(result.playlists)) ? result.playlists : []
  var items = []
  var count = Math.min(src.length, MAX_ITEMS)
  for (var i = 0; i < count; i++) {
    var p = src[i]
    if (!p || !p.id) continue
    var id = String(p.id)
    var isRadio = providerKey === "radio"
    var isDirectStation = isRadio && radioEntryKind(id) === "station"
    var trackCount = isFinite(Number(p.track_count)) ? Number(p.track_count) : -1
    var section = cleanText(p.section || "", 40)
    items.push({
      kind: isDirectStation ? "radioStation" : "playlist",
      id: id,
      provider: providerKey,
      title: cleanText(p.name || id, 120),
      subtitle: section,
      trackCount: trackCount,
      favoritable: p.favoritable === true,
      bookmarked: id.indexOf("f:") === 0,
      index: i
    })
  }
  return items
}

function trackSubtitle(t, providerKey) {
  if (!t || typeof t !== "object") return ""
  if (providerKey === "radio") {
    var parts = []
    var meta = t.provider_meta || {}
    if (meta["radio.bitrate"] && Number(meta["radio.bitrate"]) > 0) parts.push(String(meta["radio.bitrate"]) + "k")
    if (meta["radio.codec"]) parts.push(cleanText(meta["radio.codec"], 16))
    if (meta["radio.state"]) parts.push(cleanText(meta["radio.state"], 30))
    else if (meta["radio.country"]) parts.push(cleanText(meta["radio.country"], 30))
    else if (t.genre) parts.push(cleanText(t.genre, 45))
    return parts.join(" · ")
  }
  var pieces = []
  if (t.artist) pieces.push(cleanText(t.artist, 60))
  if (t.provider_meta && t.provider_meta.kind === "album") {
    if (t.year && Number(t.year) > 0) pieces.push(String(t.year))
  } else if (t.duration_secs && Number(t.duration_secs) > 0) {
    pieces.push(formatTime(Number(t.duration_secs)))
  } else if (t.realtime === true) {
    pieces.push("LIVE")
  }
  return pieces.join(" · ")
}

function parseTracks(result, providerKey, playlistId) {
  var src = (result && Array.isArray(result.tracks)) ? result.tracks : []
  var items = []
  var count = Math.min(src.length, MAX_ITEMS)
  for (var i = 0; i < count; i++) {
    var t = src[i]
    if (!t || typeof t !== "object") continue
    var meta = t.provider_meta || {}
    var isAlbum = providerKey === "spotify" && meta.kind === "album" && meta.albumID
    items.push({
      kind: isAlbum ? "album" : "track",
      id: isAlbum ? String(meta.albumID) : String(t.path || i),
      provider: providerKey,
      playlistId: playlistId || "",
      title: cleanText(t.title || t.path || "Untitled", 120),
      subtitle: trackSubtitle(t, providerKey),
      index: i,
      bookmarked: t.bookmark === true,
      isStream: t.stream === true,
      rawTrack: t
    })
  }
  return items
}

function parseQueue(result) {
  var src = (result && Array.isArray(result.tracks)) ? result.tracks : []
  var activeIdx = isFinite(Number(result && result.index)) ? Number(result.index) : -1
  var items = []
  var count = Math.min(src.length, MAX_ITEMS)
  for (var i = 0; i < count; i++) {
    var t = src[i]
    if (!t || typeof t !== "object") continue
    var sub = cleanText(t.artist || "", 70)
    if (!sub && t.provider_meta && t.provider_meta["radio.state"]) {
      sub = cleanText(t.provider_meta["radio.state"], 40)
    }
    if (t.duration_secs && Number(t.duration_secs) > 0) {
      sub = sub ? (sub + " · " + formatTime(Number(t.duration_secs))) : formatTime(Number(t.duration_secs))
    }
    items.push({
      kind: "queueTrack",
      id: String(t.path || i),
      title: cleanText(t.title || t.path || "Untitled", 120),
      subtitle: sub,
      index: i,
      active: i === activeIdx,
      bookmarked: t.bookmark === true
    })
  }
  return items
}

function formatTime(sec) {
  var total = Math.max(0, Math.floor(Number(sec) || 0))
  var h = Math.floor(total / 3600)
  var m = Math.floor((total % 3600) / 60)
  var s = total % 60
  var ss = s < 10 ? "0" + s : String(s)
  if (h > 0) {
    var mm = m < 10 ? "0" + m : String(m)
    return h + ":" + mm + ":" + ss
  }
  return m + ":" + ss
}

function dbToSlider(db) {
  var clamped = Math.max(VOL_MIN_DB, Math.min(VOL_MAX_DB, Number(db) || 0))
  return (clamped - VOL_MIN_DB) / (VOL_MAX_DB - VOL_MIN_DB)
}

function sliderToDb(val) {
  var clamped = Math.max(0, Math.min(1, Number(val) || 0))
  return Math.round(VOL_MIN_DB + clamped * (VOL_MAX_DB - VOL_MIN_DB))
}

function providerFromTrack(snap) {
  if (!snap || !snap.path) return ""
  var p = String(snap.path)
  if (p.indexOf("spotify:") === 0) return "Spotify"
  if (p.indexOf("youtube.com") >= 0 || p.indexOf("youtu.be") >= 0 || p.indexOf("music.youtube.com") >= 0) return "YT Music"
  if (snap.isStream || p.indexOf("http://") === 0 || p.indexOf("https://") === 0) return "Radio"
  return ""
}
