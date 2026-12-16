// Pure helpers for the Daily Tasks plugin: local date keys, the selected
// day's list, and SQL builders. Kept free of QML imports so the logic stays
// readable and testable on its own.

function pad2(value) {
  return value < 10 ? "0" + value : String(value)
}

// Local calendar day, not UTC: a task due "today" follows the wall clock,
// not Greenwich.
function dateKey(date) {
  return date.getFullYear() + "-" + pad2(date.getMonth() + 1) + "-" + pad2(date.getDate())
}

function todayKey(now) {
  var date = (now instanceof Date) ? now : new Date()
  return dateKey(date)
}

// Noon avoids the DST edges where midnight can be skipped or repeated.
function parseKey(key) {
  if (typeof key !== "string") return null
  var match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(key)
  if (!match) return null
  return new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]), 12)
}

function isKey(value) {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(value)) return false
  var parsed = parseKey(value)
  return parsed !== null && dateKey(parsed) === value
}

function shiftKey(key, days) {
  var date = parseKey(key)
  if (!date) return key
  date.setDate(date.getDate() + Number(days || 0))
  return dateKey(date)
}

function normalizeTitle(value) {
  var text = String(value === undefined || value === null ? "" : value)
    .replace(/\s+/g, " ")
    .trim()
  if (text.length > 500) text = text.slice(0, 500)
  return text
}

// Detail keeps line breaks and indentation; only line endings are normalized
// and trailing whitespace is dropped. Capped so a paste cannot bloat a row.
function normalizeDetail(value) {
  var text = String(value === undefined || value === null ? "" : value)
    .replace(/\r\n?/g, "\n")
  if (text.length > 4000) text = text.slice(0, 4000)
  return text.replace(/\s+$/, "")
}

// SQLite string literal. Only the title is ever free text; ids are coerced
// to integers and dates are checked against the key pattern before reaching
// a builder, so the whole batch stays a single fixed-shape argv string.
function sqlText(value) {
  return "'" + String(value).replace(/'/g, "''") + "'"
}

var STATUSES = ["todo", "doing", "hold", "submitted", "delegated", "done"]

function validStatus(value) {
  return STATUSES.indexOf(String(value)) !== -1
}

var COLUMNS = "id, title, detail, from_date, to_date, done, status, pinned, carried, series_id, position, created_at, completed_at, updated_at"

function selectSql() {
  return "SELECT " + COLUMNS + " FROM tasks ORDER BY done ASC, position ASC, id ASC"
}

// Schema v3 stores a task as a span: from_date..to_date. A pinned open task
// only moves to_date forward, so one row covers every day it was pending.
// `existingColumns` comes from pragma_table_info; v1/v2 databases migrate in
// place, and old per-day pin copies are merged into one span.
function spanMergeSql() {
  return "DROP TABLE IF EXISTS temp._span; "
    + "CREATE TEMP TABLE _span AS SELECT COALESCE(series_id, id) AS sid, "
    + "MIN(COALESCE(from_date, to_date)) AS f, MAX(to_date) AS t, MAX(id) AS keeper "
    + "FROM tasks GROUP BY COALESCE(series_id, id); "
    + "UPDATE tasks SET from_date = (SELECT f FROM _span WHERE sid = COALESCE(tasks.series_id, tasks.id)), "
    + "to_date = (SELECT t FROM _span WHERE sid = COALESCE(tasks.series_id, tasks.id)) "
    + "WHERE id IN (SELECT keeper FROM _span); "
    + "DELETE FROM tasks WHERE COALESCE(series_id, id) IN (SELECT sid FROM _span) "
    + "AND id NOT IN (SELECT keeper FROM _span); "
    + "DROP TABLE _span; "
}

function initSql(existingColumns) {
  var columns = Array.isArray(existingColumns) ? existingColumns : []
  var has = function(name) { return columns.indexOf(name) !== -1 }
  var upgrade = columns.length > 0
  var preV3 = upgrade && !has("from_date")
  var hasDue = has("due")
  var hasTo = has("to_date")
  var sql = "BEGIN IMMEDIATE; "
    + "CREATE TABLE IF NOT EXISTS tasks ("
    + "id INTEGER PRIMARY KEY AUTOINCREMENT, "
    + "title TEXT NOT NULL CHECK(length(title) BETWEEN 1 AND 500), "
    + "detail TEXT NOT NULL DEFAULT '', "
    + "from_date TEXT, "
    + "to_date TEXT, "
    + "done INTEGER NOT NULL DEFAULT 0 CHECK(done IN (0, 1)), "
    + "status TEXT NOT NULL DEFAULT 'todo' CHECK(status IN ('todo','doing','hold','submitted','delegated','done')), "
    + "pinned INTEGER NOT NULL DEFAULT 0 CHECK(pinned IN (0, 1)), "
    + "carried INTEGER NOT NULL DEFAULT 0 CHECK(carried IN (0, 1)), "
    + "series_id INTEGER, "
    + "position INTEGER NOT NULL DEFAULT 0, "
    + "created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ','now')), "
    + "completed_at TEXT, "
    + "updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ','now'))"
    + "); "
  if (upgrade) {
    if (!has("pinned")) sql += "ALTER TABLE tasks ADD COLUMN pinned INTEGER NOT NULL DEFAULT 0; "
    if (!has("carried")) sql += "ALTER TABLE tasks ADD COLUMN carried INTEGER NOT NULL DEFAULT 0; "
    if (!has("series_id")) sql += "ALTER TABLE tasks ADD COLUMN series_id INTEGER; "
    sql += "UPDATE tasks SET series_id = id WHERE series_id IS NULL; "
    if (hasDue && !hasTo) sql += "ALTER TABLE tasks RENAME COLUMN due TO to_date; "
    if (!has("from_date")) sql += "ALTER TABLE tasks ADD COLUMN from_date TEXT; "
    sql += "UPDATE tasks SET from_date = to_date WHERE from_date IS NULL; "
    if (preV3) sql += spanMergeSql()
    if (!has("position")) {
      sql += "ALTER TABLE tasks ADD COLUMN position INTEGER NOT NULL DEFAULT 0; "
        + "UPDATE tasks SET position = (SELECT rn FROM (SELECT id, "
        + "ROW_NUMBER() OVER (ORDER BY done, to_date IS NULL, to_date, id) AS rn FROM tasks) s "
        + "WHERE s.id = tasks.id); "
    }
    if (!has("status")) {
      sql += "ALTER TABLE tasks ADD COLUMN status TEXT NOT NULL DEFAULT 'todo'; "
        + "UPDATE tasks SET status = 'done' WHERE done = 1; "
    }
    if (!has("detail")) {
      sql += "ALTER TABLE tasks ADD COLUMN detail TEXT NOT NULL DEFAULT ''; "
    }
  }
  sql += "CREATE INDEX IF NOT EXISTS tasks_due ON tasks(done, to_date); "
    + "CREATE INDEX IF NOT EXISTS tasks_order ON tasks(done, position); "
    + "CREATE INDEX IF NOT EXISTS tasks_series ON tasks(series_id, to_date); "
    + "CREATE INDEX IF NOT EXISTS tasks_span ON tasks(from_date, to_date); "
    + "PRAGMA user_version = 6; COMMIT; "
    + selectSql()
  return sql
}

function addSql(title, day) {
  var key = isKey(day) ? sqlText(day) : "NULL"
  return "INSERT INTO tasks (title, from_date, to_date, position) VALUES ("
    + sqlText(title) + ", " + key + ", " + key
    + ", (SELECT COALESCE(MAX(position), 0) + 1 FROM tasks))"
}

function setDoneSql(id, done) {
  var now = "strftime('%Y-%m-%dT%H:%M:%SZ','now')"
  return "UPDATE tasks SET done = " + (done ? 1 : 0)
    + ", status = " + sqlText(done ? "done" : "todo")
    + ", completed_at = " + (done ? now : "NULL")
    + ", updated_at = " + now
    + " WHERE id = " + Number(id)
}

function setStatusSql(id, status) {
  var target = validStatus(status) ? String(status) : "todo"
  var done = target === "done"
  var now = "strftime('%Y-%m-%dT%H:%M:%SZ','now')"
  return "UPDATE tasks SET status = " + sqlText(target)
    + ", done = " + (done ? 1 : 0)
    + ", completed_at = " + (done ? now : "NULL")
    + ", updated_at = " + now
    + " WHERE id = " + Number(id)
}

// Moving a task collapses it to a single day.
function setDaySql(id, day) {
  var key = isKey(day) ? sqlText(day) : "NULL"
  return "UPDATE tasks SET from_date = " + key + ", to_date = " + key
    + ", updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now')"
    + " WHERE id = " + Number(id)
}

function renameSql(id, title) {
  return "UPDATE tasks SET title = " + sqlText(title)
    + ", updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now')"
    + " WHERE id = " + Number(id)
}

function setDetailSql(id, detail) {
  return "UPDATE tasks SET detail = " + sqlText(normalizeDetail(detail))
    + ", updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now')"
    + " WHERE id = " + Number(id)
}

function setPinnedSql(id, pinned) {
  return "UPDATE tasks SET pinned = " + (pinned ? 1 : 0)
    + ", series_id = COALESCE(series_id, id)"
    + ", updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now')"
    + " WHERE id = " + Number(id)
}

// A pinned task that is still open extends its span to today. No copy is
// created: from_date keeps the first day and to_date moves forward. The SQL is
// idempotent, so a restart or a second monitor is harmless.
function carrySql(day) {
  var today = isKey(day) ? day : todayKey()
  var key = sqlText(today)
  return "BEGIN IMMEDIATE; "
    + "UPDATE tasks SET to_date = " + key
    + ", updated_at = strftime('%Y-%m-%dT%H:%M:%SZ','now')"
    + " WHERE pinned = 1 AND done = 0 AND to_date IS NOT NULL AND to_date < " + key + "; "
    + "COMMIT; "
    + selectSql()
}

function removeTaskSql(id) {
  return "DELETE FROM tasks WHERE id = " + Number(id)
}

// Swap two neighbouring tasks' manual order. Positions are passed in rather
// than read back from the table: SQLite evaluates the CASE row by row, and a
// subquery would see the first row's new value and duplicate it.
function swapPositionSql(firstId, firstPosition, secondId, secondPosition) {
  var a = Number(firstId)
  var b = Number(secondId)
  var pa = Number(firstPosition)
  var pb = Number(secondPosition)
  return "UPDATE tasks SET position = CASE id "
    + "WHEN " + a + " THEN " + pb + " WHEN " + b + " THEN " + pa + " END "
    + "WHERE id IN (" + a + ", " + b + ")"
}

// ---- Reading the shell back in. Rows come from `sqlite3 -json`; anything
//      malformed is skipped rather than rendered.

function parseTasks(raw) {
  var text = String(raw || "").trim()
  if (text === "") return []
  var rows
  try {
    rows = JSON.parse(text)
  } catch (error) {
    return null
  }
  if (!Array.isArray(rows)) return null

  var tasks = []
  for (var i = 0; i < rows.length && tasks.length < 5000; i++) {
    var row = rows[i]
    if (!row || typeof row !== "object") continue

    var id = Number(row.id)
    if (!(id > 0) || id !== Math.floor(id)) continue

    var title = normalizeTitle(row.title)
    if (title === "") continue

    tasks.push({
      id: id,
      title: title,
      detail: typeof row.detail === "string" ? normalizeDetail(row.detail) : "",
      from: isKey(row.from_date) ? row.from_date : null,
      to: isKey(row.to_date) ? row.to_date : null,
      done: Number(row.done) === 1,
      status: validStatus(row.status) ? row.status : (Number(row.done) === 1 ? "done" : "todo"),
      pinned: Number(row.pinned) === 1,
      carried: Number(row.carried) === 1,
      seriesId: Number(row.series_id) > 0 ? Number(row.series_id) : 0,
      position: Number(row.position) || 0,
      createdAt: typeof row.created_at === "string" ? row.created_at : "",
      completedAt: typeof row.completed_at === "string" ? row.completed_at : "",
      updatedAt: typeof row.updated_at === "string" ? row.updated_at : ""
    })
  }
  return tasks
}

// ---- The panel shows one day at a time. The strip walks a Monday-based
//      week around the selected day; the list and its search stay in the
//      database's order, with completed work moved after open work.

// Seven local calendar keys, Monday first, for the week holding dayKey.
// Walked in UTC: a civil date grid has no wall clock, and a local-midnight
// cursor can skip or repeat a date where DST starts at midnight.
function weekDays(dayKey) {
  var parsed = parseKey(dayKey)
  if (!parsed) parsed = new Date()
  var cursor = new Date(Date.UTC(parsed.getFullYear(), parsed.getMonth(), parsed.getDate()))
  var weekday = cursor.getUTCDay() || 7
  cursor.setUTCDate(cursor.getUTCDate() - weekday + 1)

  var days = []
  for (var i = 0; i < 7; i++) {
    days.push(cursor.getUTCFullYear() + "-"
      + pad2(cursor.getUTCMonth() + 1) + "-"
      + pad2(cursor.getUTCDate()))
    cursor.setUTCDate(cursor.getUTCDate() + 1)
  }
  return days
}

// Exactly the selected day's tasks. An empty selectedDay means the undated
// list ("someday"), which the same panel day view can show.
function dayTasks(tasks, selectedDay) {
  var list = []
  if (!Array.isArray(tasks)) return list
  for (var i = 0; i < tasks.length; i++) {
    var task = tasks[i]
    if (!task) continue
    var first = task.from || task.to
    var last = task.to || task.from
    if (selectedDay === "") {
      if (!first && !last) list.push(task)
    } else if (first && last && first <= selectedDay && selectedDay <= last) {
      list.push(task)
    }
  }
  return list
}

function displayTasks(dayTasks, query, hideDone) {
  var source = Array.isArray(dayTasks) ? dayTasks : []
  var needle = String(query === undefined || query === null ? "" : query)
    .trim()
    .toLowerCase()
  if (needle === "" && !hideDone) return source

  var filtered = []
  for (var i = 0; i < source.length; i++) {
    var task = source[i]
    if (!task) continue
    if (hideDone && task.done === true) continue
    if (needle !== "" && String(task.title || "").toLowerCase().indexOf(needle) < 0) continue
    filtered.push(task)
  }
  return filtered
}

// Days in the current data that still have open work, for the week strip's
// event dots. Completed-only days stay unmarked, like the list below.
function openDays(tasks) {
  var days = ({})
  for (var i = 0; i < tasks.length; i++) {
    var task = tasks[i]
    if (!task || task.done) continue
    var first = task.from || task.to
    var last = task.to || task.from
    if (!first || !last) continue
    var cursor = first
    for (var guard = 0; cursor <= last && guard < 370; guard++) {
      days[cursor] = true
      cursor = shiftKey(cursor, 1)
    }
  }
  return days
}

// What the bar badge answers: work that wants attention now.
function actionableCount(tasks, today) {
  var count = 0
  for (var i = 0; i < tasks.length; i++) {
    var task = tasks[i]
    if (!task.done && task.to && task.to <= today) count++
  }
  return count
}
