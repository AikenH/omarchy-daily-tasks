import QtQuick
import Quickshell
import Quickshell.Io
import "Model.js" as Model

// The whole persistence layer: one sqlite3 process at a time, each call a
// fixed SQL batch that ends by returning the full list, so a mutation and
// the state it produced arrive together with no refetch race.
//
// Values reach SQL only through Model's escaping; the database path is a
// single argv element, never a shell string.
Item {
  id: root

  // Only a host for properties and processes; it never paints.
  visible: false
  width: 0
  height: 0

  // Bound by the panel to the widget's shell.json "dbPath".
  property string dbPathInput: ""

  property var tasks: []
  property bool ready: false
  property string error: ""

  property string activePath: ""
  readonly property string home: Quickshell.env("HOME") || ""
  readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (home + "/.local/share")
  readonly property string resolvedPath: resolvePath(dbPathInput)

  property string mkdirDir: ""
  property var queue: []
  property bool busy: false
  // The day the last carry-up batch was queued, so a 30s tick or a second
  // panel does not rebuild the same copies.
  property string lastCarryDay: ""
  property bool schemaDone: false
  property int migrationRetries: 0

  property bool runStreamDone: false
  property string runOutput: ""
  property string runError: ""
  property int runCode: -1

  // Give the bar a beat to inject settings before the first query, and
  // coalesce rapid path edits into one boot.
  onDbPathInputChanged: scheduleBoot()
  Component.onCompleted: scheduleBoot()

  function scheduleBoot() {
    bootTimer.restart()
  }

  function boot() {
    var path = root.resolvedPath
    if (path === "") {
      root.error = "No database path"
      return
    }
    if (path === root.activePath && (root.ready || root.busy || mkdirProc.running || schemaProc.running)) return

    // A different file needs a fresh queue: the old one may still be
    // draining statements against the previous database.
    root.activePath = path
    root.queue = []
    root.tasks = []
    root.ready = false
    root.error = ""
    root.lastCarryDay = ""
    root.schemaDone = false
    root.migrationRetries = 0
    root.mkdirDir = parentOf(path)
    mkdirProc.running = true
  }

  function resolvePath(raw) {
    var path = String(raw === undefined || raw === null ? "" : raw).trim()
    if (path === "") path = root.dataHome + "/omarchy-todo/tasks.db"
    else if (path === "~") path = root.home
    else if (path.indexOf("~/") === 0) path = root.home + path.slice(1)
    return path
  }

  function parentOf(path) {
    var slash = path.lastIndexOf("/")
    if (slash < 0) return "."
    if (slash === 0) return "/"
    return path.slice(0, slash)
  }

  function reload() {
    if (root.activePath === "") return
    root.enqueue(Model.selectSql())
  }

  function addTask(title, due) {
    var text = Model.normalizeTitle(title)
    if (text === "") return false
    root.mutate(Model.addSql(text, Model.isKey(due) ? due : null))
    return true
  }

  function setDone(id, done) {
    if (!validId(id)) return
    root.mutate(Model.setDoneSql(id, done === true))
  }

  function setDay(id, day) {
    if (!validId(id)) return
    root.mutate(Model.setDaySql(id, Model.isKey(day) ? day : null))
  }

  function renameTask(id, title) {
    if (!validId(id)) return false
    var text = Model.normalizeTitle(title)
    if (text === "") return false
    root.mutate(Model.renameSql(id, text))
    return true
  }

  function remove(id) {
    if (!validId(id)) return
    root.mutate(Model.removeTaskSql(id))
  }

  function swapPositions(first, firstPosition, second, secondPosition) {
    if (!validId(first) || !validId(second)) return
    root.mutate(Model.swapPositionSql(first, firstPosition, second, secondPosition))
  }

  function setStatus(id, status) {
    if (!validId(id) || !Model.validStatus(status)) return
    root.mutate(Model.setStatusSql(id, status))
  }

  function setDetail(id, detail) {
    if (!validId(id)) return
    root.mutate(Model.setDetailSql(id, Model.normalizeDetail(detail)))
  }

  function setPinned(id, pinned) {
    if (!validId(id)) return
    root.mutate(Model.setPinnedSql(id, pinned === true))
  }

  // One copy per pinned series per day; safe to call on boot, on open, and on
  // every midnight tick.
  function carryForward(day) {
    if (!Model.isKey(day) || root.activePath === "") return
    if (day === root.lastCarryDay) return
    root.lastCarryDay = day
    root.enqueue(Model.carrySql(day))
  }

  function validId(id) {
    var value = Number(id)
    return value > 0 && value === Math.floor(value)
  }

  function mutate(body) {
    if (root.activePath === "") return
    root.enqueue("BEGIN IMMEDIATE; " + body + "; COMMIT; " + Model.selectSql())
  }

  function enqueue(sql) {
    root.queue = root.queue.concat([sql])
    root.drain()
  }

  function drain() {
    if (root.busy || root.queue.length === 0 || root.activePath === "") return
    var sql = root.queue[0]
    root.queue = root.queue.slice(1)

    root.busy = true
    root.runStreamDone = false
    root.runOutput = ""
    root.runError = ""
    root.runCode = -1

    sqlProc.command = ["sqlite3", "-json", "-cmd", ".timeout 3000", "-batch", root.activePath, sql]
    sqlProc.running = true
  }

  // Both side effects must land before the result counts: the collector
  // finishes first, the exit code arrives with the process.
  function settle() {
    if (!root.busy || root.runCode < 0 || !root.runStreamDone) return

    var code = root.runCode
    var output = root.runOutput
    var stderr = root.runError
    root.busy = false

    if (code !== 0) {
      var detail = String(stderr || "").trim()
      // Two bars (one per monitor) boot together; both can see a v1 schema and
      // race the ALTERs. The loser retries the column check, now seeing v2.
      if (!root.ready && root.migrationRetries < 3) {
        root.migrationRetries++
        root.error = ""
        root.queue = []
        migrationRetry.start()
        return
      }
      root.error = detail !== "" ? detail : ("sqlite3 exited " + code)
      // Let the next tick try the idempotent carry again.
      root.lastCarryDay = ""
    } else {
      var parsed = Model.parseTasks(output)
      if (parsed === null) {
        root.error = "Could not parse the database output"
      } else {
        root.error = ""
        root.tasks = parsed
        root.ready = true
      }
    }
    root.drain()
  }

  Timer {
    id: bootTimer
    interval: 120
    repeat: false
    onTriggered: root.boot()
  }

  Process {
    id: mkdirProc
    command: ["mkdir", "-p", root.mkdirDir]
    onExited: function(code) {
      if (code !== 0) {
        root.error = "Could not create " + root.mkdirDir
        return
      }
      schemaProc.command = ["sqlite3", "-json", "-batch", root.activePath,
        "SELECT name FROM pragma_table_info('tasks')"]
      schemaProc.running = true
    }
  }

  // Column list before CREATE/ALTER, so v1 databases upgrade in place.
  function finishSchema(raw) {
    if (root.schemaDone) return
    root.schemaDone = true
    var names = []
    try {
      var rows = JSON.parse(String(raw || "").trim() || "[]")
      if (Array.isArray(rows)) for (var i = 0; i < rows.length; i++)
        if (rows[i] && typeof rows[i].name === "string") names.push(rows[i].name)
    } catch (error) {
      names = []
    }
    root.enqueue(Model.initSql(names))
  }

  Timer {
    id: migrationRetry
    interval: 250
    repeat: false
    onTriggered: {
      root.schemaDone = false
      schemaProc.command = ["sqlite3", "-json", "-batch", root.activePath,
        "SELECT name FROM pragma_table_info('tasks')"]
      schemaProc.running = true
    }
  }

  Process {
    id: schemaProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.finishSchema(text)
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.runError = String(text || "")
    }
    onExited: function(code) {
      if (code !== 0) root.error = "Could not read the task schema"
    }
  }

  Process {
    id: sqlProc
    running: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.runOutput = String(text || "")
        root.runStreamDone = true
        root.settle()
      }
    }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.runError = String(text || "")
    }
    onExited: function(code) {
      root.runCode = code
      root.settle()
    }
  }
}
