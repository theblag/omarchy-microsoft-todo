import QtQuick
import Quickshell
import Quickshell.Io

// Talks to bin/mstodo and holds the widget's state. Every command is an argv
// array, never a shell string, so task titles can't become shell code.
//
// Changes show up immediately: each edit is applied to the local list first,
// then sent to Microsoft in order, and the list is re-read once they're done.
Item {
  id: root

  property var settings: ({})
  readonly property string script:
    Qt.resolvedUrl("bin/mstodo").toString().replace(/^file:\/\//, "")

  // null until the first check comes back.
  property var signedIn: null
  property var account: null
  property string webUrl: "https://to-do.office.com/tasks/"
  property var lists: []
  property var currentList: null
  property var tasks: []
  // Whether there are more open tasks than the backend hands over.
  property bool tasksMore: false
  // The most recently completed tasks of a real list (none in smart views).
  property var completed: []
  property bool completedMore: false
  // How many completed tasks to read; "show more" raises it, a new list resets it.
  readonly property int completedPage: 5
  readonly property int completedStep: 20
  property int completedLimit: completedPage
  property string today: ""
  property string error: ""
  readonly property bool loading: fetcher.running

  // The list or smart view picked but not loaded yet ("" when none): the panel
  // shows its name and a spinner instead of the previous list's tasks.
  property string switchingTo: ""
  readonly property var pendingList: {
    if (switchingTo === "") return null
    for (var i = 0; i < lists.length; i++) if (String(lists[i].id) === switchingTo) return lists[i]
    return null
  }

  // Ticks changed here but not yet moved between the open and completed
  // lists (still undoable): task id -> done.
  property var doneIds: ({})

  readonly property int dueCount: {
    var n = 0
    for (var i = 0; i < tasks.length; i++) {
      var t = tasks[i]
      if (t.due && today !== "" && t.due <= today && !isDone(t)) n++
    }
    return n
  }

  // Device code sign-in.
  readonly property bool signingIn: loginProc.running
  property string loginCode: ""
  property string loginUrl: ""

  readonly property int interval: {
    var n = parseInt(String(settings && settings.interval !== undefined ? settings.interval : 300), 10)
    if (!isFinite(n) || n <= 0) return 0
    return Math.max(60, Math.min(3600, n))
  }

  function run(args) { return ["python3", script].concat(args) }

  // The backend prints one JSON object; take the last line in case of noise.
  function parse(text) {
    var lines = String(text || "").trim().split("\n")
    try { return JSON.parse(lines[lines.length - 1] || "null") } catch (e) { return null }
  }

  function trimError(s) {
    s = String(s || "").replace(/\s+/g, " ").trim()
    return s.length > 160 ? s.substring(0, 157) + "…" : s
  }

  function listId() { return currentList && !currentList.smart ? String(currentList.id) : "" }

  // "smart:today", "smart:important", "smart:planned" or "" for a real list.
  readonly property string smartView: currentList && currentList.smart ? String(currentList.id) : ""

  function defaultList() {
    for (var i = 0; i < lists.length; i++) if (lists[i].default && !lists[i].smart) return lists[i]
    for (var j = 0; j < lists.length; j++) if (!lists[j].smart) return lists[j]
    return null
  }

  // The real list a task lives in (smart views mix lists).
  function taskList(task) { return task && task.listId ? String(task.listId) : listId() }

  function find(id) {
    for (var i = 0; i < tasks.length; i++) if (tasks[i].id === id) return tasks[i]
    for (var j = 0; j < completed.length; j++) if (completed[j].id === id) return completed[j]
    return null
  }

  // Same order as the backend: dated first (soonest first), then important,
  // then newest.
  function sorted(list) {
    return list.slice().sort(function(a, b) {
      if (!!a.due !== !!b.due) return a.due ? -1 : 1
      if (a.due !== b.due) return a.due < b.due ? -1 : 1
      if (!!a.important !== !!b.important) return a.important ? -1 : 1
      return a.created > b.created ? -1 : (a.created < b.created ? 1 : 0)
    })
  }

  // ------------------------------------------------------------ fetching

  property string _wantList: ""
  property bool _refetch: false
  // Bumped by every edit; a fetch that started before an edit is stale.
  property int _edits: 0
  property int _fetchEdits: 0

  property bool _wantFresh: false
  // A failed edit is followed by a re-read; its message has to outlive that.
  property bool _keepError: false

  // A refresh the user asked for skips the backend's short-lived snapshot.
  function reload() {
    _wantFresh = true
    refresh()
  }

  function refresh(listId) {
    if (listId !== undefined && listId !== null && listId !== "") {
      _wantList = String(listId)
      if (!currentList || _wantList !== String(currentList.id)) {
        completedLimit = completedPage
        switchingTo = _wantList
      } else {
        switchingTo = ""
      }
    }
    if (fetcher.running || actor.running || queue.length > 0) { _refetch = true; return }
    var args = ["tasks", "--completed", String(completedLimit)]
    if (_wantList !== "") args.push("--list", _wantList)
    if (_wantFresh) args.push("--fresh")
    _wantList = ""
    _wantFresh = false
    _fetchEdits = _edits
    fetcher.start(run(args))
  }

  function applyTasks(data) {
    var listChanged = !currentList || !data.list || currentList.id !== data.list.id
    signedIn = true
    account = data.account || null
    webUrl = String(data.webUrl || webUrl)
    lists = Array.isArray(data.lists) ? data.lists : []
    currentList = data.list || null
    today = String(data.today || "")
    tasks = Array.isArray(data.tasks) ? data.tasks : []
    tasksMore = data.tasksMore === true
    completed = Array.isArray(data.completed) ? data.completed : []
    completedMore = data.completedMore === true
    if (listChanged) {
      doneIds = ({})
      completedLimit = completedPage
    } else {
      // Keep a tick only while the server still disagrees with it.
      var keep = ({})
      for (var id in doneIds) {
        var t = find(id)
        if (t && !!t.completed !== doneIds[id]) keep[id] = doneIds[id]
      }
      doneIds = keep
    }
    if (!_keepError) error = ""
    _keepError = false
    switchingTo = ""
  }

  // Read the next few completed tasks of this list.
  function showMoreCompleted() {
    if (!completedMore || smartView !== "") return
    completedLimit = Math.min(400, completed.length + completedStep)
    refresh()
  }

  function signedOut() {
    signedIn = false
    account = null
    lists = []
    currentList = null
    tasks = []
    tasksMore = false
    completed = []
    completedMore = false
    completedLimit = completedPage
    doneIds = ({})
    switchingTo = ""
  }

  Runner {
    id: fetcher
    onDone: function(code, output) {
      var data = root.parse(output)
      if (code === 2) {
        root.signedOut()
        root.error = ""
      } else if (code === 0 && data && !data.error) {
        // A list picked while this fetch ran is read next; don't flash the
        // old one in between.
        var superseded = root._refetch && root.switchingTo !== ""
          && (!data.list || String(data.list.id) !== root.switchingTo)
        if (root._fetchEdits !== root._edits) root._refetch = true
        else if (!superseded) root.applyTasks(data)
      } else {
        root.switchingTo = ""
        root.error = root.trimError(data && data.message ? data.message : "Could not load tasks.")
      }
      if (root._refetch) {
        root._refetch = false
        Qt.callLater(root.refresh)
      }
    }
  }

  // ------------------------------------------------------------ edits

  // Edits run one at a time so the backend never races itself.
  property var queue: []

  function enqueue(args, onDone) {
    if (!actor.running && queue.length === 0) {
      // A new round of edits: the last round's error is old news.
      error = ""
      _keepError = false
    }
    _edits++
    queue = queue.concat([{ args: args, onDone: onDone || null }])
    pump()
  }

  function pump() {
    if (actor.running || queue.length === 0) return
    var next = queue[0]
    queue = queue.slice(1)
    actor.job = next
    actor.start(run(next.args))
  }

  Runner {
    id: actor
    property var job: null
    onDone: function(code, output) {
      var data = root.parse(output)
      var job = actor.job
      actor.job = null
      if (code === 2) root.signedOut()
      else if (code !== 0) {
        root.error = root.trimError(data && data.message ? data.message : "Microsoft To Do didn't accept that change.")
        root._keepError = true
      }
      if (job && job.onDone) job.onDone(code === 0, data)
      if (root.queue.length > 0) root.pump()
      else settle.restart()
    }
  }

  // Re-read the list once edits are done; the pause leaves a ticked-off task
  // on screen long enough to undo.
  Timer {
    id: settle
    interval: 1500
    onTriggered: root.refresh()
  }

  function patchLocal(id, fields) {
    function patch(t) { return t.id === id ? Object.assign({}, t, fields) : t }
    tasks = sorted(tasks.map(patch))
    completed = completed.map(patch)
  }

  function editable(task) { return !!task && !task.pending && taskList(task) !== "" }

  function taskArgs(cmd, task) { return [cmd, "--list", taskList(task), "--task", String(task.id)] }

  // From a smart view a new task goes to the default list, starred in
  // Important and due today in Today and Planned, as in the To Do apps.
  function add(title) {
    title = String(title || "").trim()
    var target = smartView !== "" ? defaultList() : currentList
    if (title === "" || !target) return
    var important = smartView === "smart:important"
    var due = smartView === "smart:today" || smartView === "smart:planned" ? today : null
    var tempId = "pending-" + Date.now()
    tasks = sorted([{
      id: tempId, title: title, important: important, due: due, reminder: null,
      created: new Date().toISOString(), pending: true,
      listId: String(target.id), listName: String(target.name)
    }].concat(tasks))
    var args = ["add", "--list", String(target.id), "--title", title]
    if (important) args.push("--important")
    if (due) args.push("--due", due)
    enqueue(args, function(ok, data) {
      if (ok && data && data.task) {
        var made = Object.assign({}, data.task, { listId: String(target.id), listName: String(target.name) })
        root.tasks = root.sorted(root.tasks.map(function(t) { return t.id === tempId ? made : t }))
      } else {
        root.tasks = root.tasks.filter(function(t) { return t.id !== tempId })
      }
    })
  }

  // onDone(ok, list) runs once Microsoft answers; the caller decides whether
  // to switch to the new list.
  function createList(name, onDone) {
    name = String(name || "").trim()
    if (name === "") return
    // "--name=x" rather than "--name x", so a name may start with a dash.
    enqueue(["add-list", "--name=" + name], function(ok, data) {
      var made = ok && data && data.list ? data.list : null
      if (made) root.lists = root.lists.concat([made])
      if (onDone) onDone(ok, made)
    })
  }

  function renameList(id, name, onDone) {
    name = String(name || "").trim()
    if (name === "") return
    enqueue(["rename-list", "--list", String(id), "--name=" + name], function(ok, data) {
      if (ok && data && data.list) {
        root.lists = root.lists.map(function(l) { return l.id === data.list.id ? data.list : l })
        if (root.currentList && root.currentList.id === data.list.id) root.currentList = data.list
      }
      if (onDone) onDone(ok)
    })
  }

  function isDone(task) {
    if (!task) return false
    return doneIds[task.id] !== undefined ? doneIds[task.id] : !!task.completed
  }

  function toggleDone(task) {
    if (!editable(task)) return
    var undo = isDone(task)
    var next = Object.assign({}, doneIds)
    if (!undo === !!task.completed) delete next[task.id]; else next[task.id] = !undo
    doneIds = next
    var args = taskArgs("complete", task)
    if (undo) args.push("--undo")
    enqueue(args)
  }

  function toggleImportant(task) {
    if (!editable(task)) return
    var on = !task.important
    patchLocal(task.id, { important: on })
    var args = taskArgs("important", task)
    if (!on) args.push("--off")
    enqueue(args)
  }

  function setTitle(task, title) {
    title = String(title || "").trim()
    if (!editable(task) || title === "" || title === task.title) return
    patchLocal(task.id, { title: title })
    enqueue(taskArgs("update", task).concat(["--title=" + title]))
  }

  // date: "YYYY-MM-DD" or "" to remove.
  function setDue(task, date) {
    if (!editable(task)) return
    patchLocal(task.id, { due: date || null })
    enqueue(taskArgs("update", task).concat(["--due", date || "none"]))
  }

  // when: "YYYY-MM-DDTHH:MM" (local) or "" to remove.
  function setReminder(task, when) {
    if (!editable(task)) return
    patchLocal(task.id, { reminder: when || null })
    enqueue(taskArgs("update", task).concat(["--reminder", when || "none"]))
  }

  function remove(task) {
    if (!editable(task)) return
    tasks = tasks.filter(function(t) { return t.id !== task.id })
    completed = completed.filter(function(t) { return t.id !== task.id })
    enqueue(taskArgs("delete", task))
  }

  // ------------------------------------------------------------ sign-in

  function login() {
    if (loginProc.running) return
    error = ""
    loginCode = ""
    loginUrl = ""
    loginProc.command = run(["login"])
    loginProc.running = true
  }

  function cancelLogin() {
    if (loginProc.running) loginProc.signal(15)
    loginCode = ""
    loginUrl = ""
  }

  function logout() {
    cancelLogin()
    enqueue(["logout"], function() { root.signedOut() })
  }

  function copyCode() {
    if (loginCode !== "") Quickshell.execDetached(["wl-copy", "--", loginCode])
  }

  function openLoginPage() {
    if (loginUrl !== "") Qt.openUrlExternally(loginUrl)
  }

  function openWeb() {
    if (/^https:\/\/to-do\.(live|office)\.com\//.test(webUrl)) Qt.openUrlExternally(webUrl)
  }

  Process {
    id: loginProc
    stdout: SplitParser {
      onRead: function(line) {
        var data = null
        try { data = JSON.parse(line) } catch (e) { return }
        if (!data) return
        if (data.event === "code") {
          var code = String(data.userCode || "")
          var url = String(data.url || "")
          // Only trust a short code and a Microsoft sign-in address.
          if (!/^[A-Za-z0-9-]{4,16}$/.test(code)) return
          if (!/^https:\/\/([a-z0-9-]+\.)*(microsoft|microsoftonline|live)\.com\//.test(url)) return
          root.loginCode = code
          root.loginUrl = url
          root.copyCode()
          root.openLoginPage()
        } else if (data.event === "done") {
          root.loginCode = ""
          root.refresh()
        } else if (data.error) {
          root.error = root.trimError(data.message)
        }
      }
    }
    onExited: function() {
      root.loginCode = ""
      root.loginUrl = ""
    }
  }

  // ------------------------------------------------------------ polling

  // Background refresh is on by default (every 5 minutes) for the badge;
  // setting interval to 0 turns it off so tasks load only when the panel opens.
  Timer {
    interval: Math.max(60, root.interval) * 1000
    repeat: true
    running: root.interval > 0 && root.signedIn === true
    onTriggered: root.refresh()
  }

  // Desktop notifications for reminders that are due: the backend sends each
  // one once (notify-send) and remembers it, so this just asks every minute.
  // It works from a saved copy and contacts Microsoft only every 5 minutes.
  Runner { id: reminders }
  function checkReminders() {
    reminders.start(run(["remind"]))
    // Again as the next clock minute starts, since reminders are set to the
    // minute; the half second keeps an early timer from landing before it.
    nextMinute.interval = 60500 - Date.now() % 60000
    nextMinute.restart()
  }
  Timer {
    id: nextMinute
    onTriggered: if (root.signedIn === true) root.checkReminders()
  }
  onSignedInChanged: {
    if (signedIn !== true) nextMinute.stop()
    else if (!nextMinute.running) checkReminders()
  }

  Component.onCompleted: refresh()
}
