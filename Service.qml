import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

Item {
  id: root

  property bool panelOpen: false
  property string cliampBin: "cliamp"

  readonly property string resolvedBin: String(cliampBin || "").trim().length > 0 ? String(cliampBin).trim() : "cliamp"

  // Runtime playback state (updated live via `cliamp remote events`)
  property var snapshot: Model.defaultSnapshot()
  readonly property bool daemonConnected: snapshot.connected === true
  readonly property string playbackState: snapshot.playbackState
  readonly property bool isPlaying: playbackState === "playing"
  readonly property bool isPaused: playbackState === "paused"
  readonly property bool hasTrack: daemonConnected && (snapshot.title.length > 0 || snapshot.artist.length > 0)
  readonly property string title: snapshot.title
  readonly property string artist: snapshot.artist
  readonly property string album: snapshot.album
  readonly property string trackPath: snapshot.path
  readonly property bool isStream: snapshot.isStream === true || snapshot.realtime === true
  readonly property bool seekable: snapshot.seekable === true && durationSec > 0 && !snapshot.realtime
  readonly property bool bookmarked: snapshot.bookmarked === true
  readonly property real durationSec: snapshot.duration
  readonly property real volumeDb: snapshot.volumeDb
  readonly property bool shuffle: snapshot.shuffle === true
  readonly property string repeatMode: snapshot.repeat
  readonly property string providerBadge: Model.providerFromTrack(snapshot)

  property real positionSec: 0
  property string errorMessage: ""

  // Browse state
  property string activeTab: "radio"       // "radio" | "spotify" | "ytmusic" | "queue"
  property string searchQuery: ""
  property string activeRadioPreset: "all"
  property bool inSearchMode: false
  property string drillPlaylistId: ""
  property string drillPlaylistName: ""
  property bool busyLoading: false
  property var browseItems: []
  property var queueItems: []

  // Session caches for fast tab switching
  property var _rootCache: ({})
  property int _browseSeq: 0
  property string _pendingBrowseKind: ""
  property string _pendingBrowseProvider: ""
  property string _pendingBrowsePlaylistId: ""

  // ---- Live event subscription (zero polling while connected) ----
  Process {
    id: eventProc
    command: [root.resolvedBin, "remote", "events", "state", "queue"]
    running: true
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        var ev = Model.parseEventLine(line)
        if (!ev) return
        if (ev.snapshot) {
          root.applySnapshot(ev.snapshot)
        }
        if (ev.kind === "playlist" && root.panelOpen && root.activeTab === "queue") {
          root.loadQueue()
        }
      }
    }
    onExited: {
      var snap = Model.defaultSnapshot()
      snap.connected = false
      root.snapshot = snap
      reconnectTimer.restart()
    }
  }

  Timer {
    id: reconnectTimer
    interval: 4000
    repeat: false
    onTriggered: {
      if (!eventProc.running) eventProc.running = true
    }
  }

  // Smooth local position ticker only when the dropdown is open and playing a seekable track
  Timer {
    id: tickTimer
    interval: 1000
    repeat: true
    running: root.panelOpen && root.isPlaying && root.durationSec > 0
    onTriggered: {
      if (root.positionSec < root.durationSec) {
        root.positionSec = Math.min(root.durationSec, root.positionSec + 1)
      }
    }
  }

  onPanelOpenChanged: {
    if (!panelOpen) return
    fetchState()
    if (activeTab === "queue") {
      loadQueue()
    } else if (browseItems.length === 0 && !busyLoading) {
      loadCurrentTab(false)
    }
  }

  function applySnapshot(snap) {
    if (!snap) return
    snapshot = snap
    positionSec = snap.position
    if (snap.streamError && snap.streamError.length > 0) {
      errorMessage = snap.streamError
    } else if (snap.connected) {
      errorMessage = ""
    }
  }

  // ---- One-shot state fetch ----
  Process {
    id: stateProc
    command: [root.resolvedBin, "remote", "state"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var snap = Model.parseStateResponse(text)
        if (snap) root.applySnapshot(snap)
      }
    }
  }

  function fetchState() {
    if (!stateProc.running) stateProc.running = true
  }

  // ---- Start daemon helper ----
  Process {
    id: daemonStartProc
    command: ["systemctl", "--user", "start", "cliamp-daemon.service"]
    onExited: reconnectTimer.restart()
  }

  function startDaemon() {
    errorMessage = ""
    if (!daemonStartProc.running) daemonStartProc.running = true
  }

  // ---- Transport / Action calls ----
  property var _actionQueue: []

  Process {
    id: actionProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (String(text || "").trim().length === 0) return
        var res = Model.parseJobPayload(text, "")
        if (res.ok) {
          if (res.snapshot) root.applySnapshot(res.snapshot)
          root.errorMessage = ""
        } else if (res.error) {
          root.errorMessage = res.error
        }
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var msg = Model.parseErrorText(text)
        if (msg.length > 0) root.errorMessage = msg
      }
    }
    onExited: {
      if (root._actionQueue.length > 0) {
        var next = root._actionQueue.shift()
        actionProc.command = next
        actionProc.running = true
      } else if (root.panelOpen) {
        root.fetchState()
      }
    }
  }

  function runOp(op, params) {
    var cmd = [root.resolvedBin, "remote", "call", String(op)]
    if (params !== undefined && params !== null) {
      cmd.push("--params")
      cmd.push(JSON.stringify(params))
    }
    if (actionProc.running) {
      if (_actionQueue.length >= 2) _actionQueue.pop()
      _actionQueue.push(cmd)
    } else {
      actionProc.command = cmd
      actionProc.running = true
    }
  }

  function togglePlayPause() { runOp("player.toggle", null) }
  function nextTrack() { runOp("player.next", null) }
  function prevTrack() { runOp("player.prev", null) }
  function stopPlayback() { runOp("player.stop", null) }
  function toggleShuffle() { runOp("queue.shuffle", null) }
  function cycleRepeat() { runOp("queue.repeat", null) }

  function setVolumeDb(db) {
    var clamped = Math.max(Model.VOL_MIN_DB, Math.min(Model.VOL_MAX_DB, Math.round(Number(db) || 0)))
    runOp("player.volume", { db: clamped })
  }

  function seekAbsolute(sec) {
    if (!seekable) return
    var target = Math.max(0, Math.min(durationSec, Number(sec) || 0))
    positionSec = target
    runOp("player.seek", { position: target })
  }

  function toggleCurrentFavorite() {
    if (!snapshot.rawTrack) return
    runOp("track.favorite", null)
  }

  function toggleItemFavorite(item) {
    if (!item) return
    if (item.kind === "radioStation" && item.id) {
      runOp("provider.favorite", { provider: "radio", playlist: item.id })
      var copy = Object.assign({}, _rootCache)
      delete copy["radio"]
      _rootCache = copy
      return
    }
    if (item.rawTrack) {
      runOp("track.favorite", { track: item.rawTrack })
      var next = browseItems.slice()
      for (var i = 0; i < next.length; i++) {
        if (next[i].id === item.id) {
          var updated = Object.assign({}, next[i])
          updated.bookmarked = !updated.bookmarked
          next[i] = updated
          break
        }
      }
      browseItems = next
    }
  }

  function playItem(item) {
    if (!item) return
    errorMessage = ""
    if (item.kind === "queueTrack") {
      runOp("queue.play", { index: item.index })
      return
    }
    if (item.kind === "radioStation") {
      runOp("queue.load", { provider: "radio", playlist: item.id })
      return
    }
    if (item.kind === "playlist") {
      runOp("queue.load", { provider: item.provider, playlist: item.id })
      return
    }
    if (item.kind === "album") {
      runOp("queue.load", { provider: item.provider, album: item.id })
      return
    }
    if (item.kind === "track") {
      if (item.playlistId && !inSearchMode) {
        runOp("queue.load", { provider: item.provider, playlist: item.playlistId, index: item.index })
      } else if (item.rawTrack) {
        runOp("queue.add", { tracks: [item.rawTrack], play: true })
      }
    }
  }

  function playDrilledPlaylist() {
    if (!drillPlaylistId) return
    runOp("queue.load", { provider: activeTab, playlist: drillPlaylistId })
  }

  // ---- Browse / Search calls ----
  property int _activeBrowseSeq: 0

  Process {
    id: browseProc
    command: []
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root._activeBrowseSeq !== root._browseSeq) return
        var kind = root._pendingBrowseKind
        var prov = root._pendingBrowseProvider

        // In cliamp v3, provider.catalog loads catalog pages and returns { added, total };
        // follow up with provider.playlists to list the loaded stations and regions.
        if (kind === "radioCatalog") {
          root._startBrowse("root", "radio", "", "provider.playlists", { provider: "radio", offset: 0, limit: 100 })
          return
        }

        root.busyLoading = false
        if (String(text || "").trim().length === 0) return
        var res = Model.parseJobPayload(text, "")
        if (!res.ok) {
          root.errorMessage = res.error || "Browse failed"
          return
        }
        root.errorMessage = ""
        if (res.snapshot) root.applySnapshot(res.snapshot)
        if (kind === "queue") {
          root.queueItems = Model.parseQueue(res.result)
          root.browseItems = root._filterQueue(root.queueItems, root.searchQuery)
        } else if (kind === "root") {
          var list = Model.parsePlaylists(res.result, prov)
          var cache = Object.assign({}, root._rootCache)
          cache[prov] = list
          root._rootCache = cache
          root.browseItems = list
        } else if (kind === "tracks") {
          root.browseItems = Model.parseTracks(res.result, prov, root._pendingBrowsePlaylistId)
        } else if (kind === "search") {
          root.browseItems = Model.parseTracks(res.result, prov, "")
        }
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root._activeBrowseSeq !== root._browseSeq) return
        var msg = Model.parseErrorText(text)
        if (msg.length > 0 && root._pendingBrowseKind !== "radioCatalog") {
          root.errorMessage = msg
        }
      }
    }
    onExited: function(exitCode) {
      if (root._activeBrowseSeq !== root._browseSeq) return
      if (root._pendingBrowseKind === "radioCatalog" && exitCode !== 0) {
        root._startBrowse("root", "radio", "", "provider.playlists", { provider: "radio", offset: 0, limit: 100 })
        return
      }
      if (root._pendingBrowseKind !== "radioCatalog") {
        root.busyLoading = false
      }
    }
  }

  function _startBrowse(kind, prov, playlistId, op, params) {
    _browseSeq += 1
    _activeBrowseSeq = _browseSeq
    _pendingBrowseKind = kind
    _pendingBrowseProvider = prov
    _pendingBrowsePlaylistId = playlistId || ""
    busyLoading = true
    errorMessage = ""

    if (browseProc.running) browseProc.running = false
    var cmd = [root.resolvedBin, "remote", "call", op]
    if (params !== undefined && params !== null) {
      cmd.push("--params")
      cmd.push(JSON.stringify(params))
    }
    browseProc.command = cmd
    browseProc.running = true
  }

  function _filterQueue(list, query) {
    var q = String(query || "").trim().toLowerCase()
    if (q.length === 0) return list
    var out = []
    for (var i = 0; i < list.length; i++) {
      var it = list[i]
      if (it.title.toLowerCase().indexOf(q) >= 0 || it.subtitle.toLowerCase().indexOf(q) >= 0) {
        out.push(it)
      }
    }
    return out
  }

  function selectTab(tab) {
    if (activeTab === tab && !inSearchMode && drillPlaylistId === "") return
    activeTab = tab
    searchQuery = ""
    inSearchMode = false
    drillPlaylistId = ""
    drillPlaylistName = ""
    activeRadioPreset = "all"
    loadCurrentTab(false)
  }

  function loadCurrentTab(forceRefresh) {
    if (activeTab === "queue") {
      loadQueue()
      return
    }
    inSearchMode = false
    drillPlaylistId = ""
    drillPlaylistName = ""
    if (!forceRefresh && _rootCache[activeTab] && _rootCache[activeTab].length > 0) {
      browseItems = _rootCache[activeTab]
      busyLoading = false
      return
    }
    browseItems = []
    if (activeTab === "radio") {
      _startBrowse("radioCatalog", "radio", "", "provider.catalog", { provider: "radio", offset: 0, limit: 60 })
    } else {
      _startBrowse("root", activeTab, "", "provider.playlists", { provider: activeTab, offset: 0, limit: 100 })
    }
  }

  function loadQueue() {
    _startBrowse("queue", "queue", "", "queue.list", { offset: 0, limit: 120 })
  }

  function openPlaylist(item) {
    if (!item || !item.id) return
    drillPlaylistId = item.id
    drillPlaylistName = item.title
    inSearchMode = false
    browseItems = []
    _startBrowse("tracks", item.provider || activeTab, item.id, "provider.tracks", {
      provider: item.provider || activeTab,
      playlist: item.id,
      offset: 0,
      limit: 80
    })
  }

  function goBack() {
    drillPlaylistId = ""
    drillPlaylistName = ""
    inSearchMode = false
    searchQuery = ""
    activeRadioPreset = "all"
    loadCurrentTab(false)
  }

  function runSearch(query) {
    var q = String(query || "").trim()
    searchQuery = q
    if (activeTab === "queue") {
      browseItems = _filterQueue(queueItems, q)
      return
    }
    if (q.length === 0) {
      inSearchMode = false
      activeRadioPreset = "all"
      loadCurrentTab(false)
      return
    }
    inSearchMode = true
    drillPlaylistId = ""
    drillPlaylistName = ""
    browseItems = []
    _startBrowse("search", activeTab, "", "provider.search", {
      provider: activeTab,
      query: q,
      offset: 0,
      limit: 40
    })
  }

  function selectRadioPreset(preset) {
    activeRadioPreset = preset
    if (preset === "all") {
      searchQuery = ""
      inSearchMode = false
      loadCurrentTab(false)
      return
    }
    runSearch(preset)
  }

  function refreshActive() {
    if (activeTab === "queue") {
      loadQueue()
    } else if (inSearchMode && searchQuery.length > 0) {
      runSearch(searchQuery)
    } else if (drillPlaylistId.length > 0) {
      _startBrowse("tracks", activeTab, drillPlaylistId, "provider.tracks", {
        provider: activeTab,
        playlist: drillPlaylistId,
        offset: 0,
        limit: 80
      })
    } else {
      loadCurrentTab(true)
    }
  }
}
