// Run with: node tests/model.test.js
// Model.js has no exports, so it is evaluated here rather than imported.
const fs = require("fs")
const path = require("path")
const source = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8")
const Model = new Function(source + "; return { cleanText, parseSessions, errorKind, timeText, barServer, MAX_SESSIONS, MAX_TEXT }")()

let failures = 0
function check(name, actual, expected) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    failures++
    console.log("FAIL " + name + "\n  expected " + JSON.stringify(expected) + "\n  got      " + JSON.stringify(actual))
  }
}

// ---- Plex ----
const plex = Model.parseSessions("plex", JSON.stringify({ MediaContainer: { size: 2, Metadata: [
  { type: "episode", title: "Pilot", grandparentTitle: "Severance", parentIndex: 1, index: 1, duration: 3600000, viewOffset: 900000,
    User: { title: "alex" }, Player: { title: "Living Room TV", state: "playing", local: true }, Session: { id: "abc" },
    TranscodeSession: { videoDecision: "transcode" } },
  { type: "movie", title: "Dune", year: 2021, duration: 9000000, viewOffset: 100,
    User: { title: "mom" }, Player: { product: "Plex for iOS", state: "paused", local: false } }
] } }))
check("plex ok", plex.ok, true)
check("plex count", plex.sessions.length, 2)
check("plex server tag", plex.sessions[0].server, "plex")
check("plex episode leads with show", plex.sessions[0].title, "Severance")
check("plex progress", plex.sessions[0].progress, 0.25)
check("plex transcode", plex.sessions[0].method, "transcode")
check("plex direct", plex.sessions[1].method, "direct")
check("plex remote", plex.sessions[1].remote, true)
check("plex paused", plex.sessions[1].state, "paused")
check("plex empty", Model.parseSessions("plex", '{"MediaContainer":{"size":0}}'), { ok: true, sessions: [] })
check("plex wrong shape", Model.parseSessions("plex", '{"items":[]}').ok, false)

// ---- Silo ----
const silo = Model.parseSessions("silo", JSON.stringify({ items: [
  { session_id: "s1", media_type: "episode", media_title: "Pilot", series_title: "Severance", season_number: 1, episode_number: 1,
    file_duration: 3600, position_seconds: 900, is_paused: false, username: "alex", profile_name: "alex",
    client_label: "Living Room TV", effective_play_method: "remux", stream_location: "local" },
  { session_id: "s2", media_type: "movie", media_title: "Dune", file_duration: 9000, position_seconds: 0.1, is_paused: true,
    username: "mom", profile_name: "Kids", client_name: "Silo iOS", play_method: "direct", stream_location: "remote" },
  { session_id: "s3", media_type: "audiobook", media_title: "Book", file_duration: null, position_seconds: 50, username: "dad" }
], page: { has_more: false } }))
check("silo ok", silo.ok, true)
check("silo count", silo.sessions.length, 3)
check("silo server tag", silo.sessions[0].server, "silo")
check("silo episode leads with series", silo.sessions[0].title, "Severance")
check("silo progress", silo.sessions[0].progress, 0.25)
check("silo remux", silo.sessions[0].method, "remux")
check("silo same profile not repeated", silo.sessions[0].user, "alex")
check("silo other profile shown", silo.sessions[1].user, "mom (Kids)")
check("silo remote", silo.sessions[1].remote, true)
check("silo paused", silo.sessions[1].state, "paused")
check("silo book", silo.sessions[2].kind, "book")
check("silo unknown duration", silo.sessions[2].progress, 0)
check("silo empty", Model.parseSessions("silo", '{"items":[]}'), { ok: true, sessions: [] })
check("silo wrong shape", Model.parseSessions("silo", '{"MediaContainer":{}}').ok, false)

// ---- Jellyfin ----
const jf = Model.parseSessions("jellyfin", JSON.stringify([
  { Id: "j1", UserName: "alex", DeviceName: "Shield", Client: "Jellyfin Android TV",
    NowPlayingItem: { Type: "Episode", Name: "Pilot", SeriesName: "Severance", ParentIndexNumber: 1, IndexNumber: 1, RunTimeTicks: 36000000000 },
    PlayState: { PositionTicks: 9000000000, IsPaused: false, PlayMethod: "Transcode" } },
  { Id: "j2", UserName: "mom", Client: "Jellyfin Web" },
  { Id: "j3", UserName: "dad", DeviceName: "iPhone",
    NowPlayingItem: { Type: "Audio", Name: "Song", AlbumArtist: "Artist", Album: "Album", RunTimeTicks: 2000000000 },
    PlayState: { PositionTicks: 500000000, IsPaused: true, PlayMethod: "DirectPlay" } }
]))
check("jellyfin ok", jf.ok, true)
check("jellyfin skips idle sessions", jf.sessions.length, 2)
check("jellyfin server tag", jf.sessions[0].server, "jellyfin")
check("jellyfin episode leads with series", jf.sessions[0].title, "Severance")
check("jellyfin ticks to ms", jf.sessions[0].duration, 3600000)
check("jellyfin progress", jf.sessions[0].progress, 0.25)
check("jellyfin transcode", jf.sessions[0].method, "transcode")
check("jellyfin track leads with artist", jf.sessions[1].title, "Artist")
check("jellyfin paused", jf.sessions[1].state, "paused")
check("jellyfin direct", jf.sessions[1].method, "direct")
check("jellyfin empty", Model.parseSessions("jellyfin", "[]"), { ok: true, sessions: [] })
check("jellyfin wrong shape", Model.parseSessions("jellyfin", '{"items":[]}').ok, false)

// ---- Untrusted input ----
check("unknown server", Model.parseSessions("emby", "[]").ok, false)
check("garbage", Model.parseSessions("silo", "<html>nope</html>").ok, false)
check("empty", Model.parseSessions("plex", "").ok, false)
check("control chars stripped", Model.cleanText("a\u0000b\nc"), "a b c")
check("long text capped", Model.cleanText("x".repeat(500)).length, Model.MAX_TEXT)
const markup = '<img src="https://example.invalid/tracker">'
check("markup stays literal", Model.parseSessions("silo", JSON.stringify({ items: [{ media_type: "movie", media_title: markup }] })).sessions[0].title, markup)
const many = { items: Array.from({ length: 50 }, (_, i) => ({ media_type: "movie", media_title: "M" + i })) }
check("count capped", Model.parseSessions("silo", JSON.stringify(many)).sessions.length, Model.MAX_SESSIONS)
check("position never passes duration",
  Model.parseSessions("silo", JSON.stringify({ items: [{ media_type: "movie", media_title: "x", file_duration: 10, position_seconds: 99 }] })).sessions[0].progress, 1)
check("negative position is zero",
  Model.parseSessions("silo", JSON.stringify({ items: [{ media_type: "movie", media_title: "x", file_duration: 10, position_seconds: -4 }] })).sessions[0].viewOffset, 0)
check("null items skipped", Model.parseSessions("jellyfin", "[null, 1, \"x\"]"), { ok: true, sessions: [] })

// ---- Bar logo ----
check("logo: nothing", Model.barServer({ plex: 0, silo: 0, jellyfin: 0 }), "")
check("logo: plex only", Model.barServer({ plex: 2, silo: 0, jellyfin: 0 }), "plex")
check("logo: silo only", Model.barServer({ plex: 0, silo: 1 }), "silo")
check("logo: jellyfin only", Model.barServer({ jellyfin: 1 }), "jellyfin")
check("logo: mixed is generic", Model.barServer({ plex: 1, silo: 1, jellyfin: 0 }), "")

// ---- Errors / time ----
check("ok", Model.errorKind(0, ""), "")
check("no token", Model.errorKind(2, ""), "noToken")
check("bad url", Model.errorKind(3, ""), "badUrl")
check("401", Model.errorKind(22, "curl: (22) The requested URL returned error: 401"), "unauthorized")
check("500 is unreachable", Model.errorKind(22, "curl: (22) The requested URL returned error: 500"), "unreachable")
check("timeout", Model.errorKind(28, "timed out"), "unreachable")
check("minutes", Model.timeText(125000), "2:05")
check("hours", Model.timeText(3725000), "1:02:05")

if (failures) { console.log(failures + " failed"); process.exit(1) }
console.log("all passed")
