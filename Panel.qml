import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// Daily Tasks: a bar badge for what wants attention now, and a day view with
// quick-add, search, keyboard navigation, and a plain SQLite file behind it.
Panel {
  id: root

  moduleName: "aikenhong.todo"
  ipcTarget: "aikenhong.todo"
  // The base handler's open/close/toggle surface is declared below with the
  // extra add/refresh routes, so the base must not register a second one.
  manageIpc: false

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property date now: new Date()
  // The day the calendar shows. Never empty: the undated view is a separate
  // mode, so WeekStrip always has a real date to highlight.
  property string selectedDay: Model.todayKey(root.now)
  property bool showUndated: false
  property bool hideDone: true
  // The search row is a passive hint until the user asks for it with / ,
  // Ctrl+F, or a click. Opening the panel never starts in a text field.
  property bool searching: false
  // The task waiting for a destination; the week strip becomes a picker.
  property int movingId: 0
  property int selectedId: 0
  property int editingId: 0
  property int detailEditingId: 0
  property string detailDraft: ""
  // Mirrored from the open inline editors so panel shortcuts can stand aside
  // while an input method is composing.
  property bool editorComposing: false
  property bool editorFocused: false
  property bool detailComposing: false
  property bool detailFocused: false

  readonly property string todayKey: Model.todayKey(root.now)
  readonly property var locale: Qt.locale(Commons.I18n.formatLocale)

  readonly property color foreground: Commons.Color.popups.text
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: Commons.Color.urgent
  readonly property color muted: Commons.Color.muted
  readonly property string contentFontFamily: Style.font.family
  readonly property bool vertical: root.bar ? root.bar.vertical === true : false

  readonly property string dbPathSetting: String(setting("dbPath", ""))

  // The bar badge answers "what wants attention now": open work due today or
  // earlier, regardless of the day the panel is showing.
  readonly property var eventDays: Model.openDays(store.tasks)
  readonly property var movingTask: root.taskById(root.movingId)
  readonly property int actionableCount: Model.actionableCount(store.tasks, root.todayKey)

  // One flat, ordered list: the selected day (or the undated set), filtered by
  // the search text and the hide-done switch. This is the harness-visible list.
  readonly property var visibleItems: Model.displayTasks(root.dayItems,
    root.searching ? searchField.text : "", root.hideDone)

  readonly property var dayItems: Model.dayTasks(store.tasks, root.showUndated ? "" : root.selectedDay)
  readonly property var undatedItems: Model.dayTasks(store.tasks, "")
  readonly property int totalCount: root.dayItems.length
  readonly property int doneCount: root.countDone(root.dayItems)
  readonly property int openCount: root.totalCount - root.doneCount

  readonly property string statsLabel: strings.t("stats.progress")
    .arg(Commons.I18n.formatNumber(root.doneCount))
    .arg(Commons.I18n.formatNumber(root.totalCount))
    .arg(Commons.I18n.formatNumber(root.openCount))
  readonly property string undatedLabel: strings.tn("action.undated", root.undatedItems.length)
    .arg(Commons.I18n.formatNumber(root.undatedItems.length))
  readonly property string barTooltip: root.actionableCount > 0
    ? strings.tn("bar.tooltip", root.actionableCount).arg(Commons.I18n.formatNumber(root.actionableCount))
    : strings.t("bar.tooltipNone")

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Store {
    id: store
    dbPathInput: root.dbPathSetting
  }

  Timer {
    interval: 30000
    running: true
    repeat: true
    onTriggered: {
      root.now = new Date()
      root.checkRollover()
    }
  }

  // Mutations land in another instance's queue only after its own SQL round
  // trip; a short delay lets the write commit first.
  Timer {
    id: peerTimer
    interval: 300
    onTriggered: root.pushPeers()
  }

  Connections {
    target: store
    function onTasksChanged() { root.reconcileCursor() }
    function onReadyChanged() { root.checkRollover() }
  }

  // Pinned tasks that were not finished roll into today once per day. The
  // store's SQL is idempotent, so re-opening or a second monitor is safe.
  function checkRollover() {
    if (!store.ready) return
    store.carryForward(root.todayKey)
  }

  function open() {
    root.now = new Date()
    root.selectedDay = root.todayKey
    root.showUndated = false
    root.endEditing(false)
    root.searching = false
    root.movingId = 0
    root.selectedId = 0
    searchField.text = ""
    if (store.ready) store.reload()
    root.checkRollover()
    root.reconcileCursor()
    root.controller.show()
  }

  function close() {
    root.endEditing(false)
    root.searching = false
    root.movingId = 0
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function reloadFromDisk() {
    store.reload()
  }

  function instances() {
    if (root.bar && typeof root.bar.moduleWidgets === "function") return root.bar.moduleWidgets(root.moduleName)
    return [root]
  }

  function pushPeers() {
    var list = root.instances()
    for (var i = 0; i < list.length; i++) {
      var item = list[i]
      if (item && item !== root && typeof item.reloadFromDisk === "function") item.reloadFromDisk()
    }
  }

  function reloadAll() {
    var list = root.instances()
    for (var i = 0; i < list.length; i++) {
      if (list[i] && typeof list[i].reloadFromDisk === "function") list[i].reloadFromDisk()
    }
  }

  function mutate(body) {
    body()
    peerTimer.restart()
  }

  function countDone(items) {
    var count = 0
    for (var i = 0; i < items.length; i++) if (items[i].done) count++
    return count
  }

  // ---- Day selection. The undated switch is deliberately not part of the
  //      calendar state, so WeekStrip keeps highlighting the chosen day while
  //      the list shows legacy rows with no due date.
  function taskById(id) {
    for (var i = 0; i < store.tasks.length; i++)
      if (store.tasks[i].id === id) return store.tasks[i]
    return null
  }

  function startMove(task) {
    if (!task || task.done) return
    root.endEditing()
    root.movingId = task.id
    root.selectedId = task.id
    listFocus.forceActiveFocus()
  }

  function cancelMove() {
    root.movingId = 0
  }

  // Applies the pending move and follows the task to its new day.
  function completeMove(day) {
    var task = root.movingTask
    root.movingId = 0
    if (!task) return
    root.endEditing()
    root.mutate(function() { store.setDay(task.id, day) })
    if (day === "") {
      root.showUndated = true
    } else {
      root.showUndated = false
      root.selectedDay = day
    }
    root.reconcileCursor()
    root.scrollToSelected()
  }

  function selectDay(day) {
    if (!Model.isKey(day)) return
    if (root.movingId > 0) {
      root.completeMove(day)
      return
    }
    root.endEditing()
    root.showUndated = false
    root.selectedDay = day
    root.reconcileCursor()
    root.scrollToSelected()
  }

  // Alt+Left/Right: move the pending task one day while it is being placed;
  // otherwise just walk the view.
  function stepDay(days) {
    var from = Model.isKey(root.selectedDay) ? root.selectedDay : root.todayKey
    var target = Model.shiftKey(from, days)
    if (root.movingId > 0) {
      root.completeMove(target)
      return
    }
    root.endEditing()
    root.showUndated = false
    root.selectedDay = target
    root.reconcileCursor()
    root.scrollToSelected()
  }

  // Week arrows only turn the page, even while choosing a move target, so a
  // distant date can be reached and then clicked.
  function shiftWeek(days) {
    var from = Model.isKey(root.selectedDay) ? root.selectedDay : root.todayKey
    root.endEditing()
    root.showUndated = false
    root.selectedDay = Model.shiftKey(from, days)
    root.reconcileCursor()
    root.scrollToSelected()
  }

  function toggleUndated() {
    if (root.movingId > 0) {
      root.completeMove("")
      return
    }
    root.endEditing()
    root.showUndated = !root.showUndated
    root.reconcileCursor()
    root.scrollToSelected()
  }

  function statusLetter(status) {
    if (status === "doing") return "i"
    if (status === "hold") return "h"
    if (status === "submitted") return "s"
    if (status === "delegated") return "o"
    return ""
  }

  // Distinct, theme-aware status colors: accent for doing, the theme's
  // warning for hold, and readable blue/violet/green for the delegated,
  // submitted, and done lanes on both dark and light backgrounds.
  function statusColor(status) {
    if (status === "doing") return root.accent
    if (status === "hold") return Commons.Color.warning
    var background = Commons.Color.popups.background
    var lightTheme = (background.r * 0.299 + background.g * 0.587 + background.b * 0.114) > 0.5
    var lightness = lightTheme ? 0.40 : 0.66
    if (status === "submitted") return Qt.hsla(0.55, 0.65, lightness, 1.0)
    if (status === "delegated") return Qt.hsla(0.78, 0.55, lightness, 1.0)
    if (status === "done") return Qt.hsla(0.33, 0.55, lightness, 1.0)
    return root.muted
  }

  function setStatus(task, status) {
    if (!task || !status) return
    var current = task.status || (task.done ? "done" : "todo")
    var target = current === status ? "todo" : status
    root.mutate(function() { store.setStatus(task.id, target) })
    root.selectedId = task.id
  }

  // ---- Cursor. Kept by task id so filtering, reordering, or a midnight tick
  //      does not move the selection to a different task.
  function selectedIndex() {
    var items = root.visibleItems
    for (var i = 0; i < items.length; i++) if (items[i].id === root.selectedId) return i
    return -1
  }

  function reconcileCursor() {
    if (root.editingId > 0) {
      var found = false
      for (var i = 0; i < store.tasks.length; i++) if (store.tasks[i].id === root.editingId) found = true
      if (!found) root.endEditing()
    }
    if (root.detailEditingId > 0) {
      if (!root.taskById(root.detailEditingId) || root.selectedIndex() < 0) root.clearDetailEditing()
    }
    // No cursor by default: a row is only marked once the user moves the
    // list selection. A vanished or filtered-out row clears it.
    if (root.movingId > 0) {
      var moving = root.movingTask
      if (!moving || moving.done) root.movingId = 0
    }
    if (root.selectedIndex() < 0) root.selectedId = 0
  }

  function scrollToSelected() {
    var index = root.selectedIndex()
    if (index < 0 || !listScroll || listScroll.height <= 0) return
    var item = listRepeater.itemAt(index)
    if (!item) return
    var top = item.y
    var bottom = top + item.height
    var viewTop = listScroll.contentY
    var viewBottom = viewTop + listScroll.height
    if (top < viewTop) {
      listScroll.contentY = Math.max(0, top)
    } else if (bottom > viewBottom) {
      listScroll.contentY = Math.min(bottom - listScroll.height,
        Math.max(0, listScroll.contentHeight - listScroll.height))
    }
  }

  // Manual order: swap with the neighbour in the same completion group.
  function moveTask(task, delta) {
    if (!task) return
    var index = root.selectedIndex()
    if (index < 0) return
    var items = root.visibleItems
    var neighbour = items[index + delta]
    if (!neighbour || neighbour.done !== task.done) return
    root.mutate(function() { store.swapPositions(task.id, task.position, neighbour.id, neighbour.position) })
    root.selectedId = task.id
  }

  function moveCursor(delta) {
    var items = root.visibleItems
    if (items.length === 0) return
    var index = root.selectedIndex()
    var next = index < 0
      ? (delta > 0 ? 0 : items.length - 1)
      : Math.max(0, Math.min(items.length - 1, index + delta))
    if (root.movingId > 0 && root.movingId !== items[next].id) root.cancelMove()
    root.selectedId = items[next].id
    root.scrollToSelected()
  }

  function moveCursorToEnd(last) {
    var items = root.visibleItems
    if (items.length === 0) return
    var target = items[last ? items.length - 1 : 0]
    if (root.movingId > 0 && root.movingId !== target.id) root.cancelMove()
    root.selectedId = target.id
    root.scrollToSelected()
  }

  function selectedTask() {
    var index = root.selectedIndex()
    return index < 0 ? null : root.visibleItems[index]
  }

  function toggleSelected() {
    var task = root.selectedTask()
    if (!task) return
    root.mutate(function() { store.setDone(task.id, !task.done) })
  }

  function deleteSelected() {
    var task = root.selectedTask()
    if (!task) return
    if (root.editingId === task.id) root.endEditing()
    if (root.detailEditingId === task.id) root.clearDetailEditing()
    root.mutate(function() { store.remove(task.id) })
  }

  // ---- Add. The selected day is the due date; in the undated view the task
  //      is stored with NULL instead. The bar/IPC route always adds today.
  function commitAdd() {
    if (addField.inputMethodComposing) return
    var due = root.showUndated ? "" : root.selectedDay
    if (!store.addTask(addField.text, due)) return
    addField.text = ""
    root.now = new Date()
    peerTimer.restart()
  }

  function togglePin(task) {
    if (!task) return
    var next = !task.pinned
    root.mutate(function() {
      store.setPinned(task.id, next)
      // A daily task needs a day to start from.
      if (next && !task.to) store.setDay(task.id, root.todayKey)
    })
  }

  function addExternal(title) {
    root.now = new Date()
    if (store.addTask(title, root.todayKey)) peerTimer.restart()
  }

  function focusSearch() {
    root.endEditing()
    root.searching = true
    Qt.callLater(function() {
      searchField.forceActiveFocus()
      searchField.selectAll()
    })
  }

  // Collapse the filter without closing the panel; the list keeps its focus.
  function endSearch() {
    searchField.text = ""
    root.searching = false
    listFocus.forceActiveFocus()
  }

  function focusAdd() {
    root.endEditing()
    addField.forceActiveFocus()
    addField.selectAll()
  }

  // A view switch or filter rebuilds the delegates, so an inline editor must
  // close before that happens. Detail edits are committed; title edits keep
  // their existing cancel-on-blur behavior. Focus returns to the list only
  // when the editor itself had it; a search/add field keeps focus.
  function endEditing(restoreFocus) {
    if (root.detailEditingId > 0) root.finishDetailEdit(restoreFocus !== false, root.detailDraft)
    if (root.editingId === 0) return
    var editorHadFocus = root.editorFocused
    var shouldRestore = restoreFocus !== false
    root.editingId = 0
    root.editorComposing = false
    root.editorFocused = false
    if (shouldRestore && editorHadFocus && !searchField.activeFocus && !addField.activeFocus) listFocus.forceActiveFocus()
  }

  // ---- Editing one title at a time.
  function startEdit(task) {
    if (!task) return
    root.cancelMove()
    if (root.editingId !== 0 && root.editingId !== task.id) root.endEditing()
    root.selectedId = task.id
    root.editorComposing = false
    root.editorFocused = false
    root.editingId = task.id
    root.scrollToSelected()
  }

  function commitEdit(task, title) {
    var renamed = task ? store.renameTask(task.id, title) : false
    root.editingId = 0
    root.editorComposing = false
    root.editorFocused = false
    // Deferred: the Return that committed this edit is still in flight, and
    // handing the list focus synchronously would also activate the row.
    Qt.callLater(function() {
      if (root.editingId === 0) listFocus.forceActiveFocus()
    })
    if (renamed) peerTimer.restart()
  }

  function cancelEdit() {
    root.editingId = 0
    root.editorComposing = false
    root.editorFocused = false
    listFocus.forceActiveFocus()
  }

  // ---- Detail editing. The panel holds the draft and the edited task id; the
  //      row only owns the visible TextEdit. Clicking the detail block starts
  //      an edit, Ctrl+Enter/Tab/click-outside commits, Esc cancels.
  function clearDetailEditing() {
    root.detailEditingId = 0
    root.detailDraft = ""
    root.detailComposing = false
    root.detailFocused = false
  }

  function finishDetailEdit(restoreFocus, text) {
    if (root.detailEditingId === 0) return
    var task = root.taskById(root.detailEditingId)
    var normalized = Model.normalizeDetail(text === undefined ? root.detailDraft : text)
    var wasFocused = root.detailFocused
    root.clearDetailEditing()
    if (task && normalized !== String(task.detail || "")) {
      root.mutate(function() { store.setDetail(task.id, normalized) })
    }
    if (restoreFocus !== false && wasFocused && !searchField.activeFocus && !addField.activeFocus) {
      Qt.callLater(function() {
        if (root.detailEditingId === 0 && root.editingId === 0) listFocus.forceActiveFocus()
      })
    }
  }

  function startDetailEdit(task) {
    if (!task) return
    root.cancelMove()
    root.endEditing()
    root.selectedId = task.id
    root.detailDraft = String(task.detail || "")
    root.detailComposing = false
    root.detailFocused = false
    root.detailEditingId = task.id
    root.scrollToSelected()
    Qt.callLater(root.scrollToSelected)
  }

  function cancelDetailEdit() {
    if (root.detailEditingId === 0) return
    root.clearDetailEditing()
    listFocus.forceActiveFocus()
  }

  function noteDetailText(taskId, text) {
    if (root.detailEditingId === taskId) {
      root.detailDraft = String(text === undefined || text === null ? "" : text)
    }
  }

  function noteDetailComposing(taskId, composing) {
    if (root.detailEditingId === taskId) root.detailComposing = composing
  }

  function noteDetailFocused(taskId, focused) {
    if (root.detailEditingId !== taskId) return
    if (focused) {
      root.detailFocused = true
      return
    }
    root.detailFocused = false
    root.finishDetailEdit(false, root.detailDraft)
  }

  // ---- Focus and keys. Only panel chords are intercepted; ordinary text,
  //      including slash, space, j/k/t/m/e/x/d, reaches whichever field has
  //      focus. Bare characters are never commands.
  function textComposing() {
    if (root.editorComposing) return true
    if (root.detailComposing) return true
    if (searchField.activeFocus && searchField.inputMethodComposing) return true
    if (addField.activeFocus && addField.inputMethodComposing) return true
    return false
  }

  function focusRing() {
    var items = root.searching ? [searchField, listFocus, addField] : [listFocus, addField]
    if (addButton.visible) items.push(addButton)
    if (hideDoneButton.visible) items.push(hideDoneButton)
    if (undatedButton.visible) items.push(undatedButton)
    return items
  }

  function cycleFocus(direction) {
    var items = root.focusRing()
    var current = -1
    for (var i = 0; i < items.length; i++) {
      if (items[i].activeFocus) {
        current = i
        break
      }
    }
    var next = current < 0
      ? (direction > 0 ? 0 : items.length - 1)
      : (current + direction + items.length) % items.length
    if (items[next] === listFocus) root.reconcileCursor()
    items[next].forceActiveFocus()
  }

  // Panel-wide chords, shared by the panel scope and by fields/editors that
  // accept their own keys before anything bubbles up. Returns true when the
  // event was handled.
  function handlePanelChord(event) {
    var modifiers = event.modifiers
    var shift = (modifiers & Qt.ShiftModifier) !== 0
    var ctrl = (modifiers & Qt.ControlModifier) !== 0
    var alt = (modifiers & Qt.AltModifier) !== 0
    var meta = (modifiers & Qt.MetaModifier) !== 0

    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
      if (root.textComposing()) {
        event.accepted = true
        return true
      }
      if (root.editingId > 0 || root.detailEditingId > 0) {
        // The editor commits on Tab; if composition blocked that, stay put.
        event.accepted = true
        return true
      }
      root.cycleFocus((event.key === Qt.Key_Backtab || shift) ? -1 : 1)
      event.accepted = true
      return true
    }

    if (root.textComposing()) return false

    // Chords that leave text editing untouched: Ctrl+Left/Right stays native
    // word navigation in every field.
    if (ctrl && !alt && !meta) {
      if (event.key === Qt.Key_F) {
        root.focusSearch()
        event.accepted = true
        return true
      }
      if (event.key === Qt.Key_N) {
        root.focusAdd()
        event.accepted = true
        return true
      }
      return false
    }

    // Day stepping is Alt+Left/Right; Alt+Shift jumps a week. readingKey
    // follows the current reading direction for mirrored layouts.
    if (alt && !ctrl && !meta) {
      var horizontal = Util.readingKey(event)
      if (horizontal === Qt.Key_Left || horizontal === Qt.Key_Right) {
        var step = horizontal === Qt.Key_Right ? 1 : -1
        root.stepDay(shift ? step * 7 : step)
        event.accepted = true
        return true
      }
    }
    return false
  }

  // Search and add fields forward their keys here before the TextField sees
  // them, then fall through to normal text editing.
  function handleFieldKey(event) {
    if (root.handlePanelChord(event)) return true
    if (root.textComposing()) return false
    if (event.key === Qt.Key_Escape) {
      if (searchField.activeFocus && root.searching) root.endSearch()
      else if (root.movingId > 0) root.cancelMove()
      else root.close()
      return true
    }
    return false
  }

  // The inline editor forwards here too; Escape cancels the rename.
  function handleEditorKey(event) {
    if (root.handlePanelChord(event)) return true
    if (root.textComposing()) return false
    if (event.key === Qt.Key_Escape) {
      root.cancelEdit()
      return true
    }
    return false
  }

  // Detail is multi-line: Enter inserts a newline, Ctrl+Enter or Tab saves,
  // Esc cancels. Panel chords still work while the editor has focus.
  function handleDetailEditorKey(event) {
    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
      if (root.textComposing()) {
        event.accepted = true
        return true
      }
      root.finishDetailEdit(true, root.detailDraft)
      event.accepted = true
      return true
    }
    if (root.handlePanelChord(event)) return true
    if (root.textComposing()) return false
    var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
    var alt = (event.modifiers & Qt.AltModifier) !== 0
    var meta = (event.modifiers & Qt.MetaModifier) !== 0
    if (ctrl && !alt && !meta && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
      root.finishDetailEdit(true, root.detailDraft)
      return true
    }
    if (event.key === Qt.Key_Escape) {
      root.cancelDetailEdit()
      return true
    }
    return false
  }

  // Keys that reach the panel's own scope (list, buttons, empty space).
  function handleKey(event) {
    if (root.handlePanelChord(event)) return
    if (root.textComposing()) return
    if (event.key === Qt.Key_Escape) {
      if (root.editingId > 0 || root.detailEditingId > 0) return
      if (root.movingId > 0) {
        root.cancelMove()
        event.accepted = true
        return
      }
      root.close()
      event.accepted = true
    }
  }

  function handleListKey(event) {
    if ((event.modifiers & Qt.AltModifier) && (event.key === Qt.Key_Up || event.key === Qt.Key_Down)) {
      var moveTask = root.selectedTask()
      if (moveTask) root.moveTask(moveTask, event.key === Qt.Key_Up ? -1 : 1)
      event.accepted = true
      return
    }
    if (event.text === "/" && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0) {
      root.focusSearch()
      event.accepted = true
      return
    }
    var statusKeys = { t: "todo", i: "doing", h: "hold", s: "submitted", o: "delegated", x: "done" }
    if (event.text && statusKeys[event.text]
        && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0) {
      var statusTask = root.selectedTask()
      if (statusTask) {
        root.setStatus(statusTask, statusKeys[event.text])
        event.accepted = true
        return
      }
    }
    // Tab is handled here as well as on the fields: Backtab must not fall
    // through to Qt's window-level traversal and leave the panel.
    if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
      root.handlePanelChord(event)
      return
    }
    if (event.key === Qt.Key_Up) {
      root.moveCursor(-1)
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Down) {
      root.moveCursor(1)
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Home) {
      root.moveCursorToEnd(false)
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_End) {
      root.moveCursorToEnd(true)
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      if (event.isAutoRepeat) {
        event.accepted = true
        return
      }
      root.toggleSelected()
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_F2) {
      if (event.isAutoRepeat) {
        event.accepted = true
        return
      }
      root.startEdit(root.selectedTask())
      event.accepted = true
      return
    }
    if (event.key === Qt.Key_Delete) {
      if (event.isAutoRepeat) {
        event.accepted = true
        return
      }
      root.deleteSelected()
      event.accepted = true
    }
  }

  function noteEditorComposing(taskId, composing) {
    if (root.editingId === taskId) root.editorComposing = composing
  }

  function noteEditorFocused(taskId, focused) {
    if (root.editingId !== taskId) return
    if (focused) {
      root.editorFocused = true
      return
    }
    // Focus left the editor without a commit or cancel (a click on another
    // control): close the edit so a hidden editor cannot hold Escape hostage.
    root.editorFocused = false
    root.endEditing()
  }

  ShellIpc {
    target: "aikenhong.todo"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function add(title: string): void { root.addExternal(title) }
    function refresh(): void { root.reloadAll() }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    hasVisualContent: true
    fixedWidth: root.vertical ? Style.bar.iconSlot : Math.max(Style.bar.iconSlot, barContent.implicitWidth + Style.space(14))
    fixedHeight: root.vertical ? Style.bar.iconSlot : -1
    horizontalMargin: Style.space(7)
    verticalPadding: Style.space(3)
    tooltipText: root.barTooltip
    onPressed: function(mouseButton) { root.toggle() }

    Row {
      id: barContent
      anchors.centerIn: parent
      spacing: Style.space(3)

      OpticalGlyph {
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas
        paintedSize: Style.bar.iconSize
        text: "󰄬"
        color: button.foreground
        fontFamily: button.fontFamily
      }

      Text {
        visible: !root.vertical && root.actionableCount > 0
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: Commons.I18n.formatNumber(root.actionableCount)
        color: button.foreground
        font.family: button.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  KeyboardPanel {
    id: panel
    objectName: "todoPanel"
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: listFocus
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight)

    Item {
      id: keyScope
      anchors.fill: parent
      focus: true
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) { root.handleKey(event) }

      Column {
        id: contentColumn
        width: parent.width
        spacing: Style.space(12)

        WeekStrip {
          width: parent.width
          selectedDay: root.selectedDay
          todayDay: root.todayKey
          locale: root.locale
          strings: strings
          eventDays: root.eventDays
          onDaySelected: function(day) { root.selectDay(day) }
          onWeekRequested: function(delta) { root.shiftWeek(delta * 7) }
          onSearchRequested: root.focusSearch()
        }

        Row {
          width: parent.width
          visible: root.movingId > 0
          spacing: Style.space(8)

          Text {
            width: Math.max(0, parent.width - cancelText.width - parent.spacing)
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: strings.t("move.prompt").arg(root.movingTask ? root.movingTask.title : "")
            color: root.accent
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Text {
            id: cancelText
            textFormat: Text.PlainText
            text: strings.t("move.cancel")
            color: cancelHover.containsMouse ? root.foreground : root.muted
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.caption

            MouseArea {
              id: cancelHover
              anchors.fill: parent
              anchors.margins: -Style.space(4)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: root.cancelMove()
            }
          }
        }

        Item {
          id: searchRow
          width: parent.width
          height: root.searching ? searchField.implicitHeight : 0
          visible: root.searching

          TextField {
            id: searchField
            objectName: "todoSearch"
            width: parent.width
            placeholderText: strings.t("search.placeholder")
            foreground: root.foreground
            accent: root.accent
            font.family: root.contentFontFamily
            onTextChanged: {
              root.endEditing()
              root.reconcileCursor()
              root.scrollToSelected()
            }
            onActiveFocusChanged: if (activeFocus) root.endEditing()
            onAccepted: if (!searchField.inputMethodComposing) listFocus.forceActiveFocus()
            Keys.onPressed: function(event) {
              if (root.handleFieldKey(event)) event.accepted = true
            }
          }
        }

        Item {
          id: statsRow
          width: parent.width
          height: Math.max(statsText.implicitHeight, statsControls.implicitHeight)

          Text {
            id: statsText
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, statsRow.width - statsControls.width - Style.space(8))
            textFormat: Text.PlainText
            elide: Text.ElideRight
            text: root.statsLabel
            color: root.muted
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.caption
          }

          Row {
            id: statsControls
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(4)

            Button {
              id: undatedButton
              objectName: "todoUndated"
              text: root.undatedLabel
              selected: root.showUndated
              focusable: true
              foreground: root.foreground
              accent: root.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(2)
              onClicked: root.toggleUndated()
            }

            Button {
              id: hideDoneButton
              objectName: "todoHideDone"
              text: strings.t("action.hideDone")
              iconText: root.hideDone ? "󰄲" : "󰄱"
              selected: false
              focusable: true
              bordered: false
              foreground: root.muted
              accent: root.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.caption
              iconSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(2)
              onClicked: {
                root.endEditing()
                root.hideDone = !root.hideDone
                root.reconcileCursor()
                root.scrollToSelected()
              }
            }
          }
        }

        Row {
          id: addRow
          width: parent.width
          spacing: Style.space(6)

          TextField {
            id: addField
            objectName: "todoAdd"
            width: Math.max(0, addRow.width - addButton.width - addRow.spacing)
            placeholderText: root.showUndated
              ? strings.t("add.undatedPlaceholder")
              : strings.t("add.placeholder")
            foreground: root.foreground
            accent: root.accent
            font.family: root.contentFontFamily
            onAccepted: root.commitAdd()
            onActiveFocusChanged: if (activeFocus) root.endEditing()
            Keys.onPressed: function(event) {
              if (root.handleFieldKey(event)) event.accepted = true
            }
          }

          Button {
            id: addButton
            objectName: "todoAddButton"
            text: strings.t("add.action")
            focusable: true
            bordered: true
            foreground: root.foreground
            accent: root.accent
            fontFamily: root.contentFontFamily
            fontSize: Style.font.body
            horizontalPadding: Style.space(10)
            verticalPadding: Style.spacing.controlPaddingY
            onClicked: root.commitAdd()
          }
        }

        Text {
          width: parent.width
          visible: store.error !== ""
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          text: strings.t("error.db").arg(store.error)
          color: root.urgent
          font.family: root.contentFontFamily
          font.pixelSize: Style.font.caption
        }

        FocusScope {
          id: listFocus
          objectName: "todoList"
          width: parent.width
          height: Math.min(listColumn.implicitHeight, Style.space(360))
          activeFocusOnTab: true
          focus: true
          Keys.onPressed: function(event) { root.handleListKey(event) }

          Flickable {
            id: listScroll
            anchors.fill: parent
            contentWidth: width
            contentHeight: listColumn.implicitHeight
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick

            Column {
              id: listColumn
              width: listScroll.width
              spacing: Style.space(2)

              Repeater {
                id: listRepeater
                model: root.visibleItems

                delegate: TaskRow {
                  required property var modelData
                  width: listColumn.width
                  task: modelData
                  selected: root.selectedId === modelData.id
                  editing: root.editingId === modelData.id
                  detailEditing: root.detailEditingId === modelData.id
                  focusCue: listFocus.activeFocus
                  foreground: root.foreground
                  accent: root.accent
                  urgent: root.urgent
                  muted: root.muted
                  fontFamily: root.contentFontFamily
                  moveLabel: strings.t("action.move")
                  pinLabel: modelData.pinned ? strings.t("action.unpin") : strings.t("action.pin")
                  pinned: modelData.pinned === true
                  status: modelData.status || (modelData.done ? "done" : "todo")
                  statusLetter: root.statusLetter(modelData.status)
                  statusColor: root.statusColor(modelData.status)
                  deleteLabel: strings.t("action.delete")
                  detailPlaceholder: strings.t("detail.placeholder")
                  detailEditHint: strings.t("detail.editHint")
                  canMoveUp: {
                    var i = root.selectedIndex()
                    return i > 0 && root.visibleItems[i - 1].done === modelData.done
                  }
                  canMoveDown: {
                    var i = root.selectedIndex()
                    return i >= 0 && i < root.visibleItems.length - 1
                      && root.visibleItems[i + 1].done === modelData.done
                  }
                  keyHandler: root.handleEditorKey
                  detailKeyHandler: root.handleDetailEditorKey

                  onSelectRequested: {
                    root.endEditing()
                    if (root.movingId > 0 && root.movingId !== modelData.id) root.cancelMove()
                    root.selectedId = modelData.id
                    listFocus.forceActiveFocus()
                  }
                  onToggleRequested: root.mutate(function() { store.setDone(modelData.id, !modelData.done) })
                  onEditRequested: root.startEdit(modelData)
                  onRemoveRequested: {
                    if (root.detailEditingId === modelData.id) root.clearDetailEditing()
                    root.mutate(function() { store.remove(modelData.id) })
                  }
                  onMoveRequested: root.startMove(modelData)
                  onPinRequested: root.togglePin(modelData)
                  onMoveUpRequested: root.moveTask(modelData, -1)
                  onMoveDownRequested: root.moveTask(modelData, 1)
                  onCommitEdit: function(title) { root.commitEdit(modelData, title) }
                  onCancelEdit: root.cancelEdit()
                  onComposingChanged: root.noteEditorComposing(modelData.id, composing)
                  onEditorFocusedChanged: root.noteEditorFocused(modelData.id, editorFocused)
                  onDetailEditRequested: root.startDetailEdit(modelData)
                  onDetailTextEdited: function(text) { root.noteDetailText(modelData.id, text) }
                  onCommitDetailEdit: function(text) { root.finishDetailEdit(true, text) }
                  onCancelDetailEdit: root.cancelDetailEdit()
                  onDetailComposingChanged: root.noteDetailComposing(modelData.id, detailComposing)
                  onDetailFocusedChanged: root.noteDetailFocused(modelData.id, detailFocused)
                }
              }

              Column {
                id: emptyState
                width: listColumn.width
                visible: root.visibleItems.length === 0
                spacing: Style.space(4)
                topPadding: Style.space(24)
                bottomPadding: Style.space(24)

                Text {
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  textFormat: Text.PlainText
                  text: strings.t("empty.title")
                  color: root.foreground
                  font.family: root.contentFontFamily
                  font.pixelSize: Style.font.body
                }

                Text {
                  width: parent.width
                  horizontalAlignment: Text.AlignHCenter
                  textFormat: Text.PlainText
                  text: searchField.text !== "" ? strings.t("empty.search") : strings.t("empty.body")
                  color: root.muted
                  font.family: root.contentFontFamily
                  font.pixelSize: Style.font.caption
                }
              }
            }
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          elide: Text.ElideRight
          text: strings.t("footer.hints")
          color: root.muted
          font.family: root.contentFontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
