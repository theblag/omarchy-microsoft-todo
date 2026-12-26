import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Microsoft To Do in the bar: a badge with how many tasks are due, and a panel
// to tick tasks off, star them, add new ones and switch lists. Clicking a task
// opens its details: title, due date, reminder and delete.
//
// bin/mstodo does the Microsoft side; each user signs in with their own
// account and their tokens stay in ~/.local/state/mstodo/.
//
// Task and list names are typed by users and come from the network, so every
// Text here is Text.PlainText and the bar tooltip is stripped of markup.
//
// Glyphs are \u escapes (Nerd Font Material Design icons) so the source
// survives editors that mangle private-use codepoints.
Panel {
  id: root

  moduleName: "io.github.theblag.microsoft-todo"
  ipcTarget: "io.github.theblag.microsoft-todo"
  manageIpc: false

  readonly property string iconApp: "󰝖"       // format-list-checks
  readonly property string iconOpen: "󰄰"      // checkbox-blank-circle-outline
  readonly property string iconDone: "󰄳"      // checkbox-marked-circle
  readonly property string iconStar: "󰓎"      // star
  readonly property string iconStarOff: "󰓒"   // star-outline
  readonly property string iconRefresh: "󰑐"
  readonly property string iconWeb: "󰏌"       // open-in-new
  readonly property string iconKey: "󰌋"
  readonly property string iconSignOut: "󰍃"
  readonly property string iconCopy: "󰆏"
  readonly property string iconBell: "󰂜"      // bell-outline
  readonly property string iconCalendar: "󰃭"
  readonly property string iconDelete: "󰆴"
  readonly property string iconClose: "󰅖"
  readonly property string iconPlus: "\uDB81\uDC15"      // plus
  readonly property string iconRename: "\uDB80\uDFEB"    // pencil
  readonly property string iconSun: "\uDB81\uDD99"       // weather-sunny
  readonly property string iconLoading: "\uDB81\uDF72"   // loading
  readonly property string iconExpanded: "\uDB80\uDD40"  // chevron-down
  readonly property string iconCollapsed: Commons.I18n.rightToLeft ? "\uDB80\uDD41" : "\uDB80\uDD42"
  readonly property string iconBack: Commons.I18n.rightToLeft ? "󰅂" : "󰅁"

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color urgent: bar ? bar.urgent : Commons.Color.urgent
  readonly property color accent: Commons.Color.accent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)

  // ---------------------------------------------------------------- state

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  TodoService {
    id: todo
    settings: root.settings
  }

  readonly property var tasks: todo.tasks
  // Another list was picked and is loading: its name shows, its tasks don't yet.
  readonly property bool switching: todo.switchingTo !== ""
  readonly property var shownList: todo.pendingList || todo.currentList
  // Spinner in place of the tasks while a list loads, the first one included.
  readonly property bool showSpinner: switching || (todo.signedIn === null && todo.loading)
  // Fades the new list's tasks in once they arrive.
  property real bodyOpacity: 1
  NumberAnimation {
    id: fadeIn
    target: root
    property: "bodyOpacity"
    from: 0
    to: 1
    duration: Style.duration(180)
    easing.type: Easing.OutCubic
  }
  onSwitchingChanged: {
    cursor = -1
    armedId = ""
    if (!switching) fadeIn.restart()
  }
  // The completed section under the open tasks (real lists only).
  property bool showCompleted: true
  readonly property var completedShown: showCompleted ? todo.completed : []
  // What the cursor moves over: open tasks, then the completed ones shown.
  readonly property var rows: switching ? [] : tasks.concat(completedShown)
  property int cursor: -1
  // Task id armed for deletion from the list with x (press x again).
  property string armedId: ""

  // "list" or "detail".
  property string view: "list"
  property string detailId: ""
  readonly property var detail: detailId === "" ? null
    : (todo.find(detailId) || (editingTitle ? editedTask : null))
  // "", "due" or "reminder": which calendar is open in the detail view.
  property string picker: ""
  property string pickDate: ""
  property bool deleteArmed: false
  property bool editingTitle: false
  // Stands in for the task when a refresh drops it from the view mid-edit.
  property var editedTask: null

  // "", "new" or "rename": what the list name field is open for.
  property string nameMode: ""
  // The list being renamed.
  property var nameList: null
  property bool nameSaving: false
  // Counts openings and closings, so a late answer can't touch a newer field.
  property int nameTurn: 0
  // The dropdown's last entry, which opens that field instead of a list.
  readonly property string newListValue: "action:new-list"

  // The list dropdown opens downward inside the panel's window, so while it is
  // open the panel grows to hold it (it shows up to 8 rows, then scrolls).
  readonly property real pickerNeed: {
    if (!listPicker.popupOpen) return 0
    var rows = Math.min(8, listPicker.options.length)
    return listRow.y + listRow.height + Style.spacing.xxs
      + rows * Style.spacing.popupRowHeight + Math.max(0, rows - 1) * Style.spacing.labelGap
      + Style.space(8)
  }

  readonly property string badgeMode: {
    var m = String(setting("badge", "due"))
    return m === "all" || m === "none" ? m : "due"
  }
  readonly property int badgeCount: {
    if (todo.signedIn !== true || badgeMode === "none") return 0
    return badgeMode === "all" ? todo.tasks.length : todo.dueCount
  }

  function plain(s) { return String(s || "").replace(/[<>]/g, "") }

  // Smart views get translated names; real lists keep the name the user gave.
  function viewName(view) {
    if (!view) return ""
    if (view.smart) return strings.t("smart." + String(view.id).replace("smart:", ""))
    return plain(view.name)
  }

  function viewLabel(view) {
    if (!view || !view.smart) return viewName(view)
    var icon = view.id === "smart:today" ? iconSun : (view.id === "smart:important" ? iconStar : iconCalendar)
    return icon + "  " + viewName(view)
  }

  function tooltipText() {
    if (todo.signedIn !== true) return strings.t("tooltip.signedOut")
    var name = viewName(todo.currentList)
    if (todo.dueCount > 0)
      return strings.tn("tooltip.due", todo.dueCount).arg(Commons.I18n.formatNumber(todo.dueCount)).arg(name)
    return strings.tn("tooltip.open", todo.tasks.length).arg(Commons.I18n.formatNumber(todo.tasks.length)).arg(name)
  }

  // ---------------------------------------------------------------- dates

  function pad(n) { return (n < 10 ? "0" : "") + n }
  function isoDate(d) { return d.getFullYear() + "-" + pad(d.getMonth() + 1) + "-" + pad(d.getDate()) }
  function isoDateTime(d) { return isoDate(d) + "T" + pad(d.getHours()) + ":" + pad(d.getMinutes()) }

  function parseDate(s) {
    var m = /^(\d{4})-(\d{2})-(\d{2})/.exec(String(s || ""))
    return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])) : null
  }

  function parseDateTime(s) {
    var m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$/.exec(String(s || ""))
    return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5])) : null
  }

  function daysFromToday(n, hour) {
    var d = new Date()
    d.setHours(hour === undefined ? 0 : hour, 0, 0, 0)
    d.setDate(d.getDate() + n)
    return d
  }

  // Next Monday, as To Do means by "next week".
  function nextWeek(hour) {
    var d = daysFromToday(1, hour)
    while (d.getDay() !== 1) d.setDate(d.getDate() + 1)
    return d
  }

  // Three hours from now on the hour, if that is still today.
  readonly property var laterToday: {
    var _ = todo.today  // re-evaluate when the day changes
    var d = new Date()
    d.setHours(d.getHours() + 3, 0, 0, 0)
    return d.getDate() === new Date().getDate() ? d : null
  }

  function dayLabel(date) {
    var today = parseDate(todo.today) || daysFromToday(0)
    return date.toLocaleDateString(locale, date.getFullYear() === today.getFullYear() ? "ddd d MMM" : "d MMM yyyy")
  }

  function timeLabel(date) { return date.toLocaleTimeString(locale, Locale.ShortFormat) }

  function dueText(task) {
    var due = parseDate(task && task.due)
    var today = parseDate(todo.today)
    if (!due || !today) return ""
    var days = Math.round((due - today) / 86400000)
    if (days < 0) return strings.t("due.overdue").arg(dayLabel(due))
    if (days === 0) return strings.t("due.today")
    if (days === 1) return strings.t("due.tomorrow")
    return strings.t("due.on").arg(dayLabel(due))
  }

  function reminderText(task) {
    var when = parseDateTime(task && task.reminder)
    if (!when) return ""
    if (isoDate(when) === todo.today) return timeLabel(when)
    return strings.t("reminder.at").arg(dayLabel(when)).arg(timeLabel(when))
  }

  function isLate(task) {
    return !!task && !!task.due && todo.today !== "" && task.due <= todo.today
  }

  function completedText(task) {
    var day = parseDate(task && task.completed)
    if (!day) return ""
    var days = Math.round(((parseDate(todo.today) || daysFromToday(0)) - day) / 86400000)
    if (days === 0) return strings.t("completed.today")
    if (days === 1) return strings.t("completed.yesterday")
    return strings.t("completed.on").arg(dayLabel(day))
  }

  // ---------------------------------------------------------------- navigation

  function current() { return cursor >= 0 && cursor < rows.length ? rows[cursor] : null }

  function moveCursor(dy) {
    armedId = ""
    if (rows.length === 0) { cursor = -1; return }
    cursor = cursor < 0 ? 0 : Math.max(0, Math.min(rows.length - 1, cursor + dy))
    var row = cursor < tasks.length ? openRepeater.itemAt(cursor) : doneRepeater.itemAt(cursor - tasks.length)
    if (!row) return
    Qt.callLater(function() {
      var top = row.mapToItem(flick.contentItem, 0, 0).y
      if (top < flick.contentY) flick.contentY = top
      else if (top + row.height > flick.contentY + flick.height)
        flick.contentY = top + row.height - flick.height
    })
  }

  function openDetail(task) {
    if (!task || task.pending) return
    detailId = task.id
    editingTitle = false
    picker = ""
    deleteArmed = false
    armedId = ""
    view = "detail"
    flick.contentY = 0
    keyCatcher.forceActiveFocus()
  }

  function back() {
    view = "list"
    editingTitle = false
    picker = ""
    deleteArmed = false
    detailId = ""
    flick.contentY = 0
    keyCatcher.forceActiveFocus()
  }

  function openNameField(mode) {
    nameTurn++
    nameMode = mode
    nameSaving = false
    nameList = mode === "rename" ? todo.currentList : null
    nameField.text = nameList ? nameList.name : ""
    nameField.selectAll()
    nameField.forceActiveFocus()
  }

  function closeNameField() {
    // Leave the focus alone if the user has moved on to another field.
    var focused = nameField.focus
    nameTurn++
    nameMode = ""
    nameSaving = false
    if (focused) keyCatcher.forceActiveFocus()
  }

  function submitName() {
    var name = nameField.text.trim()
    if (nameSaving || name === "") return
    if (nameList && nameList.name === name) { closeNameField(); return }
    nameSaving = true
    // On failure the field stays open with what was typed, under the error.
    var turn = nameTurn
    function saved(ok, made) {
      if (turn !== root.nameTurn) return
      root.nameSaving = false
      if (!ok) return
      // Switch to a new list only if the user is still waiting for it here.
      var waiting = nameField.focus
      root.closeNameField()
      if (made && waiting) todo.refresh(made.id)
    }
    if (nameList) todo.renameList(nameList.id, name, saved)
    else todo.createList(name, saved)
  }

  // Names the backend had to shorten, or that don't fit the field, can't be
  // renamed here: saving would lose the rest.
  function fits(item, name, field) { return !!item && !item.cut && name.length <= field.maximumLength }

  readonly property bool titleEditable: !!detail && fits(detail, detail.title, titleField)

  function editTitle() {
    if (!titleEditable) return
    editedTask = Object.assign({}, detail, { listId: todo.taskList(detail) })
    titleField.text = detail.title
    editingTitle = true
    titleField.forceActiveFocus()
  }

  // An emptied title is left as it was.
  function endTitleEdit(save) {
    if (save) todo.setTitle(detail, titleField.text)
    editingTitle = false
    keyCatcher.forceActiveFocus()
  }

  function armDelete(task) {
    if (!task || task.pending) return
    if (armedId === task.id) {
      armedId = ""
      todo.remove(task)
    } else {
      armedId = task.id
      disarm.restart()
    }
  }

  function openPicker(which) {
    if (picker === which) { picker = ""; return }
    picker = which
    var source = which === "due" ? (detail ? detail.due : "") : (detail && detail.reminder ? detail.reminder.substring(0, 10) : "")
    pickDate = which === "reminder" ? (source || isoDate(daysFromToday(1))) : (source || "")
    timeField.text = which === "reminder" && detail && detail.reminder ? detail.reminder.substring(11, 16) : "09:00"
    if (which === "due") duePicker.show(pickDate)
    else reminderPicker.show(pickDate)
  }

  readonly property bool timeValid: /^([01]?\d|2[0-3]):[0-5]\d$/.test(timeField.text)

  function setPickedReminder() {
    if (!detail || pickDate === "" || !timeValid) return
    var parts = timeField.text.split(":")
    todo.setReminder(detail, pickDate + "T" + pad(Number(parts[0])) + ":" + parts[1])
    picker = ""
    keyCatcher.forceActiveFocus()
  }

  // The task in the detail view went away (deleted, or finished elsewhere).
  // Deferred: back() changes what detail is made from, while it's updating.
  onDetailChanged: if (view === "detail" && !detail) Qt.callLater(leaveMissing)
  function leaveMissing() { if (view === "detail" && !detail) back() }
  onRowsChanged: if (cursor >= rows.length) cursor = rows.length - 1
  onOpenedChanged: if (opened) {
    cursor = -1
    armedId = ""
    if (view === "detail") back()
    closeNameField()
    flick.contentY = 0
    todo.refresh()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  Timer {
    id: disarm
    interval: 3000
    onTriggered: { root.armedId = ""; root.deleteArmed = false }
  }

  // Signing out hides whichever field was open; the panel needs its keys back.
  Connections {
    target: todo
    function onSignedInChanged() {
      if (todo.signedIn === true) return
      root.editingTitle = false
      root.closeNameField()
      if (root.opened) keyCatcher.forceActiveFocus()
    }
  }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { todo.reload(); return "ok" }
    function count(): string { return String(todo.dueCount) }
    function add(title: string): string {
      if (todo.signedIn !== true || !todo.currentList) return "not signed in"
      todo.add(title)
      return "ok"
    }
    function state(): string {
      return JSON.stringify({ signedIn: todo.signedIn, list: todo.currentList ? todo.currentList.name : null,
        lists: todo.lists.length, tasks: todo.tasks.length, completed: todo.completed.length,
        completedMore: todo.completedMore, error: todo.error, loading: todo.loading })
    }
  }

  // ---------------------------------------------------------------- bar

  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int badgeHeight: Style.space(10)
  readonly property int badgeFont: Style.space(8)
  readonly property int badgeWidth: badgeCount > 0
    ? Math.max(badgeHeight, String(badgeCount > 99 ? "99+" : badgeCount).length * Style.space(5) + Style.space(5))
    : 0
  readonly property int badgeGap: Style.space(2)
  readonly property real badgeStart: (Style.bar.iconSlot + Style.bar.iconSize) / 2 + badgeGap
  readonly property int badgeExtent: badgeCount > 0 ? badgeGap + (vertical ? badgeHeight : badgeWidth) : 0
  readonly property int barSlot: Style.bar.iconSlot + badgeExtent

  implicitWidth: vertical ? (bar ? bar.barSize : Style.bar.sizeVertical) : barSlot
  implicitHeight: vertical ? barSlot : (bar ? bar.barSize : Style.bar.sizeHorizontal)

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    slotSize: root.barSlot
    hasVisualContent: true
    opacity: todo.signedIn === true ? 1 : 0.6
    tooltipText: root.plain(root.tooltipText())

    Item {
      x: !root.vertical && LayoutMirroring.enabled ? root.width - width : 0
      width: root.vertical ? root.width : Style.bar.iconSlot
      height: root.vertical ? Style.bar.iconSlot : root.height

      OpticalGlyph {
        anchors.centerIn: parent
        width: button.canvasSize
        height: button.canvasSize
        text: root.iconApp
        fontFamily: root.fontFamily
        fontSize: Style.bar.iconFont
        paintedSize: Style.bar.iconSize
        color: button.foreground
      }
    }

    Rectangle {
      visible: root.badgeCount > 0
      height: root.badgeHeight
      width: root.badgeWidth
      radius: height / 2
      color: root.badgeMode === "due" ? root.urgent : root.accent
      x: root.vertical
        ? (root.width - width) / 2
        : (LayoutMirroring.enabled ? root.width - root.badgeStart - width : root.badgeStart)
      y: root.vertical ? root.badgeStart : (root.height - height) / 2

      Text {
        anchors.centerIn: parent
        text: root.badgeCount > 99 ? "99+" : String(root.badgeCount)
        textFormat: Text.PlainText
        font.family: root.fontFamily
        font.pixelSize: root.badgeFont
        font.bold: true
        renderType: Text.NativeRendering
        color: Commons.Color.background
      }
    }

    onPressed: function(b) {
      if (b === Qt.MiddleButton) todo.reload()
      else root.toggle()
    }
  }

  // ---------------------------------------------------------------- panel

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(
      root.view === "detail" ? detailColumn.implicitHeight : Math.max(listColumn.implicitHeight, root.pickerNeed),
      Style.space(620))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: addField.activeFocus || nameField.activeFocus || titleField.activeFocus || timeField.activeFocus
      onCloseRequested: {
        if (root.view === "detail" && root.picker !== "") root.picker = ""
        else if (root.view === "detail") root.back()
        else if (root.nameMode !== "") root.closeNameField()
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onMoveRequested: function(dx, dy) {
        if (root.view === "detail") {
          if ((dx < 0) !== Commons.I18n.rightToLeft && dx !== 0) root.back()
          return
        }
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0 && (dx > 0) !== Commons.I18n.rightToLeft) root.openDetail(root.current())
      }
      onActivateRequested: {
        if (todo.signedIn !== true) { if (!todo.signingIn) todo.login() }
        else if (root.view === "list" && root.current()) todo.toggleDone(root.current())
      }
      onDeleteRequested: {
        if (root.view === "list") root.armDelete(root.current())
      }
      onTextKey: function(t) {
        if (t === "r" || t === "R") todo.reload()
        else if (root.view === "detail") {
          if (t === "s" && root.detail) todo.toggleImportant(root.detail)
          else if (t === "d") root.openPicker("due")
          else if (t === "m") root.openPicker("reminder")
        } else {
          if (t === "a" || t === "n") { if (addField.visible) addField.forceActiveFocus() }
          else if ((t === "s" || t === "i") && root.current()) todo.toggleImportant(root.current())
          else if (t === "e") root.openDetail(root.current())
          else if (t === "o") todo.openWeb()
        }
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: root.view === "detail" ? detailColumn.implicitHeight : listColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        // ======================================================= list view

        Column {
          id: listColumn
          visible: root.view === "list"
          width: flick.width
          spacing: Style.space(12)

          PanelHero {
            width: parent.width
            title: todo.signedIn === true && root.shownList ? root.viewName(root.shownList) : strings.t("title")
            meta: todo.signedIn === true
              ? (todo.account && todo.account.username ? todo.account.username : "")
              : (todo.signedIn === false ? strings.t("signedOut") : strings.t("loading"))
            detail: todo.signedIn === true && !root.switching
              ? strings.tn("hero.open", todo.tasks.length).arg(Commons.I18n.formatNumber(todo.tasks.length))
              : ""
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: Component {
              Text {
                text: root.iconApp
                textFormat: Text.PlainText
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.display
              }
            }
            trailingControl: Component {
              PanelActionButton {
                visible: todo.signedIn === true
                iconText: root.iconRefresh
                tooltipText: strings.t("action.refresh")
                foreground: root.foreground
                fontFamily: root.fontFamily
                opacity: todo.loading ? 0.5 : 1
                onClicked: todo.reload()
              }
            }
          }

          ErrorText { width: parent.width }

          // ---------------------------------------------- signed out

          SignInRow {
            visible: todo.signedIn === false && todo.loginCode === ""
            width: parent.width
          }

          Column {
            visible: todo.loginCode !== ""
            width: parent.width
            spacing: Style.space(10)

            Text {
              width: parent.width
              text: strings.t("signIn.enterCode")
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              wrapMode: Text.WordWrap
            }
            Text {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: todo.loginCode
              textFormat: Text.PlainText
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.displayLarge
              font.letterSpacing: Style.space(3)
              font.bold: true
            }
            Row {
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(8)
              PanelActionButton {
                iconText: root.iconWeb
                tooltipText: strings.t("signIn.openPage")
                foreground: root.foreground
                fontFamily: root.fontFamily
                onClicked: todo.openLoginPage()
              }
              PanelActionButton {
                iconText: root.iconCopy
                tooltipText: strings.t("signIn.copyCode")
                foreground: root.foreground
                fontFamily: root.fontFamily
                onClicked: todo.copyCode()
              }
            }
            Text {
              width: parent.width
              horizontalAlignment: Text.AlignHCenter
              text: strings.t("signIn.waiting")
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
          }

          // ---------------------------------------------- signed in

          RowLayout {
            id: listRow
            visible: todo.signedIn === true && todo.lists.length > 1 && root.nameMode === ""
            width: parent.width
            spacing: Style.space(6)

            Dropdown {
              id: listPicker
              Layout.fillWidth: true
              showLabel: false
              foreground: root.foreground
              fontFamily: root.fontFamily
              value: shownValue()
              options: todo.lists.map(function(l) { return { value: String(l.id), label: root.viewLabel(l) } })
                .concat([{ value: root.newListValue, label: root.iconPlus + "  " + strings.t("list.new") }])
              function shownValue() { return root.shownList ? String(root.shownList.id) : "" }
              onChanged: function(v) {
                if (v === root.newListValue) {
                  // Once the popup has closed and handed its focus back.
                  Qt.callLater(function() { root.openNameField("new") })
                } else {
                  root.cursor = -1
                  todo.refresh(v)
                }
                // Picking an entry overwrote the value; follow the shown list again.
                value = Qt.binding(shownValue)
              }
            }

            // Smart views and Microsoft's own lists can't be renamed.
            PanelActionButton {
              visible: !root.switching && !!todo.currentList && !todo.currentList.smart && !todo.currentList.builtin
                && root.fits(todo.currentList, todo.currentList.name, nameField)
              iconText: root.iconRename
              tooltipText: strings.t("action.renameList")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: root.openNameField("rename")
            }
          }

          TextField {
            id: nameField
            visible: todo.signedIn === true && root.nameMode !== ""
            width: parent.width
            readOnly: root.nameSaving
            opacity: root.nameSaving ? 0.5 : 1
            placeholderText: strings.t(root.nameMode === "rename" ? "list.renamePlaceholder" : "list.newPlaceholder")
            foreground: root.foreground
            maximumLength: 120
            Keys.onReturnPressed: root.submitName()
            Keys.onEnterPressed: root.submitName()
            Keys.onEscapePressed: root.closeNameField()
          }

          TextField {
            id: addField
            visible: todo.signedIn === true && todo.currentList !== null
            // Until the picked list loads, a new task would land in the old one.
            enabled: !root.switching
            opacity: enabled ? 1 : 0.5
            width: parent.width
            placeholderText: todo.smartView !== "" && todo.defaultList()
              ? strings.t("add.placeholderIn").arg(root.plain(todo.defaultList().name))
              : strings.t("add.placeholder")
            foreground: root.foreground
            maximumLength: 400
            Keys.onReturnPressed: submit()
            Keys.onEnterPressed: submit()
            Keys.onEscapePressed: { text = ""; keyCatcher.forceActiveFocus() }
            function submit() {
              if (text.trim() === "") return
              todo.add(text)
              text = ""
            }
          }

          Column {
            id: loadingBlock
            visible: root.showSpinner
            width: parent.width
            topPadding: Style.space(18)
            bottomPadding: Style.space(18)
            spacing: Style.space(8)

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              width: Style.font.heading * 1.5
              height: width
              horizontalAlignment: Text.AlignHCenter
              verticalAlignment: Text.AlignVCenter
              text: root.iconLoading
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.heading
              transformOrigin: Item.Center

              // Linear, as constant motion should be; still when animations are off.
              RotationAnimation on rotation {
                from: 0
                to: 360
                duration: Style.duration(900)
                loops: Animation.Infinite
                running: loadingBlock.visible && !Style.reduceMotion
              }
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              text: strings.t("loading")
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          Text {
            visible: todo.signedIn === true && todo.tasks.length === 0 && !todo.loading && !root.switching
            opacity: root.bodyOpacity
            width: parent.width
            topPadding: Style.space(8)
            bottomPadding: Style.space(8)
            horizontalAlignment: Text.AlignHCenter
            text: todo.smartView !== "" ? strings.t("empty." + todo.smartView.replace("smart:", "")) : strings.t("empty")
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          Column {
            id: taskColumn
            visible: todo.signedIn === true && todo.tasks.length > 0 && !root.switching
            opacity: root.bodyOpacity
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              id: openRepeater
              model: todo.tasks
              TaskRow {
                required property var modelData
                required property int index
                width: taskColumn.width
                task: modelData
                rowIndex: index
              }
            }
          }

          Text {
            visible: taskColumn.visible && todo.tasksMore
            opacity: root.bodyOpacity
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: strings.t("list.truncated")
            textFormat: Text.PlainText
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            wrapMode: Text.WordWrap
          }

          // ---------------------------------------------- completed

          CursorSurface {
            id: completedHeader
            visible: todo.signedIn === true && todo.smartView === "" && todo.completed.length > 0 && !root.switching
            opacity: root.bodyOpacity
            width: parent.width
            foreground: root.foreground
            implicitHeight: completedHeaderRow.implicitHeight + Style.space(8)

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.showCompleted = !root.showCompleted
            }

            RowLayout {
              id: completedHeaderRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.leftMargin: Style.space(8)
              anchors.rightMargin: Style.space(8)
              spacing: Style.space(8)

              Text {
                text: root.showCompleted ? root.iconExpanded : root.iconCollapsed
                textFormat: Text.PlainText
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Text {
                Layout.fillWidth: true
                text: strings.t("completed.title")
                textFormat: Text.PlainText
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
              }
              Text {
                text: Commons.I18n.formatNumber(todo.completed.length) + (todo.completedMore ? "+" : "")
                textFormat: Text.PlainText
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }

          Column {
            id: completedColumn
            visible: completedHeader.visible && root.showCompleted
            opacity: root.bodyOpacity
            width: parent.width
            spacing: Style.space(4)

            Repeater {
              id: doneRepeater
              model: root.completedShown
              TaskRow {
                required property var modelData
                required property int index
                width: completedColumn.width
                task: modelData
                rowIndex: root.tasks.length + index
              }
            }
          }

          Chip {
            visible: completedColumn.visible && todo.completedMore
            opacity: (enabled ? 1 : 0.5) * root.bodyOpacity
            anchors.horizontalCenter: parent.horizontalCenter
            text: todo.loading && todo.completedLimit > todo.completed.length
              ? strings.t("loading") : strings.t("completed.more")
            enabled: !todo.loading
            onClicked: todo.showMoreCompleted()
          }

          PanelSeparator {
            visible: todo.signedIn === true
            foreground: root.foreground
          }

          RowLayout {
            visible: todo.signedIn === true
            width: parent.width
            spacing: Style.space(8)

            Text {
              Layout.fillWidth: true
              text: strings.t("hint.keys")
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
            }
            PanelActionButton {
              iconText: root.iconWeb
              tooltipText: strings.t("action.openWeb")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: todo.openWeb()
            }
            PanelActionButton {
              iconText: root.iconSignOut
              tooltipText: strings.t("action.signOut")
              foreground: root.foreground
              fontFamily: root.fontFamily
              onClicked: todo.logout()
            }
          }
        }

        // ======================================================= detail view

        Column {
          id: detailColumn
          visible: root.view === "detail" && root.detail !== null
          width: flick.width
          spacing: Style.space(10)

          RowLayout {
            width: parent.width
            spacing: Style.space(6)

            PanelActionButton {
              iconText: root.iconBack
              tooltipText: strings.t("action.back")
              foreground: root.foreground
              fontFamily: root.fontFamily
              Layout.alignment: Qt.AlignTop
              onClicked: root.back()
            }
            TextField {
              id: titleField
              visible: root.editingTitle
              Layout.fillWidth: true
              placeholderText: strings.t("detail.titlePlaceholder")
              foreground: root.foreground
              maximumLength: 400
              Keys.onReturnPressed: root.endTitleEdit(true)
              Keys.onEnterPressed: root.endTitleEdit(true)
              Keys.onEscapePressed: root.endTitleEdit(false)
            }
            Text {
              visible: !root.editingTitle
              Layout.fillWidth: true
              Layout.alignment: Qt.AlignVCenter
              text: root.detail ? root.detail.title : ""
              textFormat: Text.PlainText
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              font.strikeout: todo.isDone(root.detail)
              wrapMode: Text.Wrap

              MouseArea {
                anchors.fill: parent
                enabled: root.titleEditable
                cursorShape: Qt.IBeamCursor
                onClicked: root.editTitle()
              }
            }
            PanelActionButton {
              iconText: root.detail && root.detail.important ? root.iconStar : root.iconStarOff
              tooltipText: root.detail && root.detail.important ? strings.t("action.unstar") : strings.t("action.star")
              foreground: root.foreground
              fontFamily: root.fontFamily
              Layout.alignment: Qt.AlignTop
              onClicked: todo.toggleImportant(root.detail)
            }
          }

          ErrorText { width: parent.width }

          PanelSeparator { foreground: root.foreground }

          // ---------------------------------------------- due date

          SectionTitle {
            icon: root.iconCalendar
            label: strings.t("detail.due")
            value: root.detail && root.detail.due ? root.dueText(root.detail) : strings.t("detail.noDue")
            late: root.isLate(root.detail)
          }

          Flow {
            width: parent.width
            spacing: Style.space(6)

            Chip {
              text: strings.t("when.today")
              selected: !!root.detail && root.detail.due === root.isoDate(root.daysFromToday(0))
              onClicked: todo.setDue(root.detail, root.isoDate(root.daysFromToday(0)))
            }
            Chip {
              text: strings.t("when.tomorrow")
              selected: !!root.detail && root.detail.due === root.isoDate(root.daysFromToday(1))
              onClicked: todo.setDue(root.detail, root.isoDate(root.daysFromToday(1)))
            }
            Chip {
              text: strings.t("when.nextWeek")
              selected: !!root.detail && root.detail.due === root.isoDate(root.nextWeek())
              onClicked: todo.setDue(root.detail, root.isoDate(root.nextWeek()))
            }
            Chip {
              iconText: root.iconCalendar
              text: strings.t("when.pick")
              selected: root.picker === "due"
              onClicked: root.openPicker("due")
            }
            Chip {
              visible: !!root.detail && !!root.detail.due
              iconText: root.iconClose
              text: strings.t("when.remove")
              onClicked: { root.picker = ""; todo.setDue(root.detail, "") }
            }
          }

          DatePicker {
            id: duePicker
            visible: root.picker === "due"
            width: parent.width
            selected: root.detail && root.detail.due ? root.detail.due : ""
            today: todo.today
            foreground: root.foreground
            fontFamily: root.fontFamily
            prevTip: strings.t("calendar.prev")
            nextTip: strings.t("calendar.next")
            onPicked: function(date) {
              todo.setDue(root.detail, date)
              root.picker = ""
            }
          }

          PanelSeparator { foreground: root.foreground }

          // ---------------------------------------------- reminder

          SectionTitle {
            icon: root.iconBell
            label: strings.t("detail.reminder")
            value: root.detail && root.detail.reminder ? root.reminderText(root.detail) : strings.t("detail.noReminder")
          }

          Flow {
            width: parent.width
            spacing: Style.space(6)

            Chip {
              visible: root.laterToday !== null
              text: root.laterToday ? strings.t("when.laterToday").arg(root.timeLabel(root.laterToday)) : ""
              onClicked: if (root.laterToday) todo.setReminder(root.detail, root.isoDateTime(root.laterToday))
            }
            Chip {
              text: strings.t("when.tomorrowAt").arg(root.timeLabel(root.daysFromToday(1, 9)))
              selected: !!root.detail && root.detail.reminder === root.isoDateTime(root.daysFromToday(1, 9))
              onClicked: todo.setReminder(root.detail, root.isoDateTime(root.daysFromToday(1, 9)))
            }
            Chip {
              text: strings.t("when.nextWeek")
              selected: !!root.detail && root.detail.reminder === root.isoDateTime(root.nextWeek(9))
              onClicked: todo.setReminder(root.detail, root.isoDateTime(root.nextWeek(9)))
            }
            Chip {
              iconText: root.iconCalendar
              text: strings.t("when.pickTime")
              selected: root.picker === "reminder"
              onClicked: root.openPicker("reminder")
            }
            Chip {
              visible: !!root.detail && !!root.detail.reminder
              iconText: root.iconClose
              text: strings.t("when.remove")
              onClicked: { root.picker = ""; todo.setReminder(root.detail, "") }
            }
          }

          Column {
            visible: root.picker === "reminder"
            width: parent.width
            spacing: Style.space(8)

            DatePicker {
              id: reminderPicker
              width: parent.width
              selected: root.pickDate
              today: todo.today
              foreground: root.foreground
              fontFamily: root.fontFamily
              prevTip: strings.t("calendar.prev")
              nextTip: strings.t("calendar.next")
              onPicked: function(date) { root.pickDate = date }
            }

            RowLayout {
              width: parent.width
              spacing: Style.space(8)

              Text {
                text: strings.t("detail.time")
                textFormat: Text.PlainText
                color: root.dim
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              TextField {
                id: timeField
                Layout.preferredWidth: Style.space(80)
                text: "09:00"
                placeholderText: "HH:MM"
                foreground: root.foreground
                maximumLength: 5
                inputMethodHints: Qt.ImhTime
                Keys.onReturnPressed: root.setPickedReminder()
                Keys.onEnterPressed: root.setPickedReminder()
                Keys.onEscapePressed: keyCatcher.forceActiveFocus()
              }
              Item { Layout.fillWidth: true }
              Chip {
                text: strings.t("detail.setReminder")
                bordered: true
                enabled: root.pickDate !== "" && root.timeValid
                opacity: enabled ? 1 : 0.5
                onClicked: root.setPickedReminder()
              }
            }
          }

          PanelSeparator { foreground: root.foreground }

          // ---------------------------------------------- delete

          Chip {
            iconText: root.iconDelete
            text: root.deleteArmed ? strings.t("detail.confirmDelete") : strings.t("detail.delete")
            foreground: root.deleteArmed ? root.urgent : root.foreground
            onClicked: {
              if (root.deleteArmed) {
                var task = root.detail
                root.back()
                todo.remove(task)
              } else {
                root.deleteArmed = true
                disarm.restart()
              }
            }
          }
        }
      }
    }
  }

  // ---------------------------------------------------------------- parts

  component ErrorText: Text {
    visible: todo.error !== ""
    text: todo.error
    textFormat: Text.PlainText
    color: root.urgent
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
    wrapMode: Text.WordWrap
  }

  component Chip: Button {
    foreground: root.foreground
    fontFamily: root.fontFamily
    fontSize: Style.font.bodySmall
    iconSize: Style.font.bodySmall
    bordered: true
  }

  component SectionTitle: RowLayout {
    property string icon: ""
    property string label: ""
    property string value: ""
    property bool late: false
    width: parent ? parent.width : 0
    spacing: Style.space(8)

    Text {
      text: parent.icon
      textFormat: Text.PlainText
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.icon
    }
    Text {
      text: parent.label
      textFormat: Text.PlainText
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      font.bold: true
    }
    Text {
      Layout.fillWidth: true
      horizontalAlignment: Text.AlignRight
      text: parent.value
      textFormat: Text.PlainText
      color: parent.late ? root.urgent : root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
    }
  }

  component SignInRow: CursorSurface {
    hasCursor: true
    foreground: root.foreground
    implicitHeight: signInLayout.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: todo.signingIn ? Qt.BusyCursor : Qt.PointingHandCursor
      enabled: !todo.signingIn
      onClicked: todo.login()
    }

    RowLayout {
      id: signInLayout
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      spacing: Style.space(10)

      Text {
        text: root.iconKey
        textFormat: Text.PlainText
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.heading
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(1)
        Text {
          Layout.fillWidth: true
          text: todo.signingIn ? strings.t("signIn.starting") : strings.t("signIn.button")
          textFormat: Text.PlainText
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
        }
        Text {
          Layout.fillWidth: true
          text: strings.t("signIn.help")
          textFormat: Text.PlainText
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }
    }
  }

  component TaskRow: CursorSurface {
    id: row
    property var task: null
    property int rowIndex: 0
    readonly property bool done: todo.isDone(task)
    readonly property bool pending: !!task && !!task.pending
    readonly property bool armed: !!task && root.armedId === task.id
    readonly property string caption: {
      if (armed) return strings.t("delete.pressAgain")
      if (!task) return ""
      var parts = []
      if (todo.smartView !== "" && task.listName) parts.push(root.plain(task.listName))
      if (task.completed) {
        // A completed task: when it was done says more than when it was due.
        var doneOn = root.completedText(task)
        if (doneOn !== "") parts.push(doneOn)
        return parts.join("  ·  ")
      }
      var due = root.dueText(task)
      if (due !== "") parts.push(due)
      var rem = root.reminderText(task)
      if (rem !== "") parts.push(root.iconBell + " " + rem)
      return parts.join("  ·  ")
    }

    hasCursor: root.cursor === rowIndex
    foreground: root.foreground
    implicitHeight: rowLayout.implicitHeight + Style.spacing.rowPaddingX
    opacity: done || pending ? 0.5 : 1
    Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: row.pending ? Qt.ArrowCursor : Qt.PointingHandCursor
      onEntered: root.cursor = row.rowIndex
      onClicked: root.openDetail(row.task)
    }

    RowLayout {
      id: rowLayout
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(4)
      spacing: Style.space(8)

      PanelActionButton {
        iconText: row.done ? root.iconDone : root.iconOpen
        tooltipText: row.done ? strings.t("action.undo") : strings.t("action.complete")
        foreground: root.foreground
        fontFamily: root.fontFamily
        enabled: !row.pending
        Layout.alignment: Qt.AlignVCenter
        onClicked: todo.toggleDone(row.task)
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignVCenter
        spacing: Style.space(1)

        Text {
          Layout.fillWidth: true
          text: row.task ? row.task.title : ""
          textFormat: Text.PlainText
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.strikeout: row.done
          wrapMode: Text.Wrap
          maximumLineCount: 3
          elide: Text.ElideRight
        }
        Text {
          visible: row.caption !== ""
          Layout.fillWidth: true
          text: row.caption
          textFormat: Text.PlainText
          color: row.armed || (root.isLate(row.task) && !row.done) ? root.urgent : root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }
      }

      PanelActionButton {
        iconText: row.task && row.task.important ? root.iconStar : root.iconStarOff
        tooltipText: row.task && row.task.important ? strings.t("action.unstar") : strings.t("action.star")
        foreground: root.foreground
        fontFamily: root.fontFamily
        enabled: !row.pending
        opacity: row.task && row.task.important ? 1 : 0.45
        Layout.alignment: Qt.AlignVCenter
        onClicked: todo.toggleImportant(row.task)
      }
    }
  }
}
