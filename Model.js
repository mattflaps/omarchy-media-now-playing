// Pure helpers for the Media Now Playing plugin. No QML imports, so tests can run it in node.
// Every server's sessions are turned into the same row shape:
// { key, server, kind, title, itemTitle, season, episode, year, album, user, player,
//   state, method, remote, viewOffset, duration, progress }   (times in ms)

var MAX_SESSIONS = 20
var MAX_TEXT = 160
var MAX_RAW = 2000000
var SERVERS = ["plex", "silo", "jellyfin"]

// Server data is untrusted: drop control characters, collapse whitespace, cap length.
function cleanText(value) {
  if (value === undefined || value === null) return ""
  var text = String(value).replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim()
  return text.length > MAX_TEXT ? text.substring(0, MAX_TEXT - 1) + "…" : text
}

function cleanInt(value) {
  var n = Number(value)
  return isFinite(n) && n >= 0 ? Math.floor(n) : 0
}

function kindOf(type) {
  var t = String(type || "").toLowerCase()
  if (t === "episode") return "episode"
  if (t === "movie") return "movie"
  if (t === "track" || t === "audio" || t === "song" || t === "music") return "track"
  if (t === "audiobook" || t === "book") return "book"
  return "other"
}

function finish(row, index) {
  if (row.duration > 0) row.viewOffset = Math.min(row.viewOffset, row.duration)
  row.progress = row.duration > 0 ? row.viewOffset / row.duration : 0
  if (row.title === "") row.title = row.itemTitle
  if (row.key === "") row.key = row.server + index
  return row
}

function blankRow(server) {
  return { key: "", server: server, kind: "other", title: "", itemTitle: "", season: 0, episode: 0, year: 0,
           album: "", user: "", player: "", state: "playing", method: "direct", remote: false,
           viewOffset: 0, duration: 0, progress: 0 }
}

// ---- Plex: /status/sessions ----
function plexRow(item, index) {
  var row = blankRow("plex")
  var player = item.Player || {}
  var transcode = item.TranscodeSession || null
  row.kind = kindOf(item.type)
  row.key = cleanText((item.Session && item.Session.id) || item.sessionKey || item.ratingKey)
  row.itemTitle = cleanText(item.title)
  row.title = row.kind === "episode" || row.kind === "track" ? cleanText(item.grandparentTitle) : row.itemTitle
  row.season = cleanInt(item.parentIndex)
  row.episode = cleanInt(item.index)
  row.album = cleanText(item.parentTitle)
  row.year = cleanInt(item.year)
  row.user = cleanText(item.User ? item.User.title : "")
  row.player = cleanText(player.title || player.product || player.platform)
  var state = String(player.state || "")
  row.state = state === "paused" || state === "buffering" ? state : "playing"
  row.method = transcode && (transcode.videoDecision === "transcode" || transcode.audioDecision === "transcode") ? "transcode"
             : transcode ? "direct_stream" : "direct"
  row.remote = player.local === false
  row.duration = cleanInt(item.duration)
  row.viewOffset = cleanInt(item.viewOffset)
  return finish(row, index)
}

// ---- Silo: /api/v2/admin/sessions ----
function siloMethod(item) {
  var m = String(item.effective_play_method || item.play_method || "").toLowerCase()
  if (m === "transcode" || m === "remux" || m === "direct_stream" || m === "direct") return m
  return item.transcode_audio === true ? "direct_stream" : "direct"
}

function siloRow(item, index) {
  var row = blankRow("silo")
  row.kind = kindOf(item.media_type)
  row.key = cleanText(item.session_id)
  row.itemTitle = cleanText(item.media_title)
  row.title = row.kind === "episode" ? cleanText(item.series_title) : row.itemTitle
  row.season = cleanInt(item.season_number)
  row.episode = cleanInt(item.episode_number)
  var user = cleanText(item.username)
  var profile = cleanText(item.profile_name)
  row.user = profile !== "" && profile !== user ? (user !== "" ? user + " (" + profile + ")" : profile) : user
  row.player = cleanText(item.client_label || item.client_name || item.device_platform || item.client_label_full)
  row.state = item.is_paused === true ? "paused" : "playing"
  row.method = siloMethod(item)
  row.remote = String(item.stream_location || "") === "remote"
  row.duration = cleanInt(item.file_duration) * 1000
  row.viewOffset = cleanInt(Number(item.position_seconds) * 1000)
  return finish(row, index)
}

// ---- Jellyfin: /Sessions (only sessions with a NowPlayingItem are streams) ----
function jellyfinRow(item, index) {
  var now = item.NowPlayingItem
  if (!now || typeof now !== "object") return null
  var play = item.PlayState || {}
  var row = blankRow("jellyfin")
  row.kind = kindOf(now.Type)
  row.key = cleanText(item.Id)
  row.itemTitle = cleanText(now.Name)
  row.title = row.kind === "episode" ? cleanText(now.SeriesName)
            : row.kind === "track" ? cleanText(now.AlbumArtist || (Array.isArray(now.Artists) ? now.Artists[0] : ""))
            : row.itemTitle
  row.season = cleanInt(now.ParentIndexNumber)
  row.episode = cleanInt(now.IndexNumber)
  row.album = cleanText(now.Album)
  row.year = cleanInt(now.ProductionYear)
  row.user = cleanText(item.UserName)
  row.player = cleanText(item.DeviceName || item.Client)
  row.state = play.IsPaused === true ? "paused" : "playing"
  var m = String(play.PlayMethod || "")
  row.method = m === "Transcode" ? "transcode" : m === "DirectStream" ? "direct_stream" : "direct"
  row.remote = false
  row.duration = Math.floor(cleanInt(now.RunTimeTicks) / 10000)
  row.viewOffset = Math.floor(cleanInt(play.PositionTicks) / 10000)
  return finish(row, index)
}

// Returns { ok, sessions } from one server's raw JSON text.
function parseSessions(server, raw) {
  var text = String(raw || "")
  if (text.length === 0 || text.length > MAX_RAW) return { ok: false, sessions: [] }
  var data
  try { data = JSON.parse(text) } catch (e) { return { ok: false, sessions: [] } }
  var items, toRow
  if (server === "plex") {
    var container = data && data.MediaContainer
    if (!container || typeof container !== "object") return { ok: false, sessions: [] }
    items = Array.isArray(container.Metadata) ? container.Metadata : []
    toRow = plexRow
  } else if (server === "silo") {
    if (!data || typeof data !== "object" || !Array.isArray(data.items)) return { ok: false, sessions: [] }
    items = data.items
    toRow = siloRow
  } else if (server === "jellyfin") {
    if (!Array.isArray(data)) return { ok: false, sessions: [] }
    items = data
    toRow = jellyfinRow
  } else {
    return { ok: false, sessions: [] }
  }
  var sessions = []
  for (var i = 0; i < items.length && sessions.length < MAX_SESSIONS; i++) {
    var item = items[i]
    if (!item || typeof item !== "object") continue
    var row = toRow(item, i)
    if (row && row.title !== "") sessions.push(row)
  }
  return { ok: true, sessions: sessions }
}

// Maps the helper's exit code and stderr to an error key ("" means success).
function errorKind(exitCode, stderrText) {
  if (exitCode === 0) return ""
  if (exitCode === 2) return "noToken"
  if (exitCode === 3) return "badUrl"
  if (exitCode === 22 && /\b40[13]\b/.test(String(stderrText || ""))) return "unauthorized"
  return "unreachable"
}

// Which logo the bar shows: the one server with streams, otherwise "" (generic icon).
function barServer(counts) {
  var found = ""
  for (var i = 0; i < SERVERS.length; i++) {
    if ((counts[SERVERS[i]] || 0) > 0) {
      if (found !== "") return ""
      found = SERVERS[i]
    }
  }
  return found
}

function pad2(n) { return n < 10 ? "0" + n : String(n) }

// 3725000 ms -> "1:02:05"; 125000 -> "2:05".
function timeText(ms) {
  var total = Math.floor(cleanInt(ms) / 1000)
  var h = Math.floor(total / 3600)
  var m = Math.floor((total % 3600) / 60)
  var s = total % 60
  return h > 0 ? h + ":" + pad2(m) + ":" + pad2(s) : m + ":" + pad2(s)
}

function stateGlyph(state) {
  if (state === "paused") return "󰏤"
  if (state === "buffering") return "󰔟"
  return "󰐊"
}

function kindGlyph(kind) {
  if (kind === "episode") return "󰟞"
  if (kind === "movie") return "󰿎"
  if (kind === "track") return "󰎆"
  if (kind === "book") return "󰋋"
  return "󰐌"
}
