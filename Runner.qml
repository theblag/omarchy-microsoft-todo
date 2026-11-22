import QtQuick
import Quickshell.Io

// Runs one command and reports its exit code with its complete stdout. The
// handler parses it: a JS array sent through a signal stops being an Array.
//
// A Process can report that it exited before its StdioCollector has the
// output, which would hand back the previous run's text, so this waits for
// both (with a short grace period in case the stream never reports).
Item {
  id: root

  signal done(int code, string output)
  readonly property bool running: busy
  property bool busy: false

  property int _code: 0
  property bool _exited: false
  property bool _streamed: false
  property string _text: ""

  function start(command) {
    if (busy) return false
    busy = true
    _exited = false
    _streamed = false
    _text = ""
    proc.command = command
    proc.running = true
    return true
  }

  function _finish() {
    if (!_exited || !_streamed || !busy) return
    grace.stop()
    busy = false
    done(_code, _text)
  }

  Process {
    id: proc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root._text = String(text || "")
        root._streamed = true
        root._finish()
      }
    }
    onExited: function(code) {
      root._code = code
      root._exited = true
      grace.restart()
      root._finish()
    }
  }

  Timer {
    id: grace
    interval: 1000
    onTriggered: {
      root._streamed = true
      root._finish()
    }
  }
}
