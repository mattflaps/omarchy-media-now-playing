import QtQuick
import Quickshell.Io
import "Model.js" as Model

// Polls one media server's live sessions through sessions.sh. Off when its URL
// is empty. Checks every interval seconds in the background, and every 5
// seconds while the panel is open so progress bars move.
Item {
  id: root

  property string kind: ""            // plex | silo | jellyfin
  property string serverUrl: ""
  property string tokenFile: ""
  property int interval: 30
  property bool panelOpen: false

  readonly property bool enabled: serverUrl !== ""
  property var sessions: []
  property string errorKind: ""
  property bool loaded: false
  readonly property bool busy: proc.running
  readonly property int count: sessions.length
  readonly property string helperPath: String(Qt.resolvedUrl("sessions.sh")).replace(/^file:\/\//, "")

  // Exit and stream-finished have no guaranteed order, so finish only once all three arrive.
  property int _exitCode: -1
  property bool _outDone: false
  property bool _errDone: false

  function refresh() {
    if (!enabled || proc.running) return
    _exitCode = -1
    _outDone = false
    _errDone = false
    proc.command = ["bash", helperPath, kind, serverUrl, tokenFile]
    proc.running = true
  }

  function finish() {
    if (_exitCode < 0 || !_outDone || !_errDone) return
    var err = Model.errorKind(_exitCode, errOut.text)
    if (err === "") {
      var parsed = Model.parseSessions(kind, out.text)
      if (parsed.ok) sessions = parsed.sessions
      else err = "badResponse"
    }
    if (err !== "") sessions = []
    errorKind = err
    loaded = true
    _exitCode = -1
  }

  function reset() {
    sessions = []
    errorKind = ""
    loaded = false
    refresh()
  }

  onPanelOpenChanged: if (panelOpen) refresh()
  onServerUrlChanged: reset()
  onTokenFileChanged: reset()

  Timer {
    interval: (root.panelOpen ? 5 : root.interval) * 1000
    running: root.enabled
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Process {
    id: proc
    stdout: StdioCollector {
      id: out
      waitForEnd: true
      onStreamFinished: { root._outDone = true; root.finish() }
    }
    stderr: StdioCollector {
      id: errOut
      waitForEnd: true
      onStreamFinished: { root._errDone = true; root.finish() }
    }
    onExited: function(exitCode) {
      root._exitCode = exitCode
      root.finish()
    }
  }
}
