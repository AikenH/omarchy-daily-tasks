**English** | [简体中文](README.zh-CN.md)

# Daily Tasks for Omarchy

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Omarchy](https://img.shields.io/badge/Omarchy-4.x-purple)](https://omarchy.org)

A local-first daily task list for the [Omarchy](https://omarchy.org) bar. It
opens as a compact weekly panel, stores everything in one ordinary SQLite
file, and never talks to a network service.

The panel is designed for the way a day actually gets planned: look at today,
jump to another day, write down what is next, set a workflow status, order the
list by hand, and pin recurring work so it keeps showing up until it is done.
Completed work stays out of the way until you ask for it.

## Preview

<img src="docs/preview.png" width="380" alt="Daily Tasks panel showing demo tasks">

*Demo data. The UI follows the shell language and the active Omarchy theme; this preview uses Simplified Chinese.*

## Features

- **Local SQLite storage** at `$XDG_DATA_HOME/omarchy-todo/tasks.db` by
  default; point `dbPath` anywhere.
- **Weekly view** with today highlighted, open-day dots, per-day tasks, and an
  Undated bucket.
- **Workflow statuses**: not started, in progress, hold, submitted, delegated,
  and done, each with its own color and a one-key toggle.
- **Inline task details**: selecting a row expands its plain-text detail below
  the title; click the detail area to edit, with multi-line support.
- **Daily pinning as a span**: a pinned task is one row whose `to_date` advances
  until the task is completed, instead of creating a duplicate for every day.
- **Manual priority order** within a day, stored in SQLite.
- **Keyboard-first operation** for add, search, status, completion, renaming,
  ordering, moving, and deleting.
- **Theme-aware UI** built on the Omarchy shell's `KeyboardPanel`, `Button`,
  `TextField`, tooltips, and motion tokens.
- **English and Simplified Chinese** catalogs, following the shell language
  live without a restart.
- **No background daemon, no build step, no telemetry.** The plugin is QML and
  calls the `sqlite3` CLI when it needs to read or write.

## Requirements

- Omarchy 4.5+ (developed and tested on Omarchy 4.5.0-3).
- The `sqlite3` command-line tool with JSON output support (`sqlite3` 3.33 or
  newer; the Arch package is `sqlite`).
- No extra language runtime, package build, or Python dependency.

## Install

Clone the repository under the plugin id Omarchy expects. The directory name
must stay `aikenhong.todo`:

```bash
git clone https://github.com/AikenH/omarchy-daily-tasks.git \
  ~/.config/omarchy/plugins/aikenhong.todo
```

Validate it and put it on the bar:

```bash
cd ~/.config/omarchy/plugins/aikenhong.todo
omarchy plugin validate .

# Pick a section that suits your bar. centerEnd is a good place next to the
# clock and system widgets.
omarchy bar put aikenhong.todo --section centerEnd

# Force a plugin rescan if the shell did not pick it up from the file watcher.
omarchy-shell shell rescanPlugins
```

If your version of `omarchy bar put` does not accept the section argument for
this widget, add the entry directly to `~/.config/omarchy/shell.json`:

```json
{
  "bar": {
    "layout": {
      "centerEnd": [
        { "id": "aikenhong.todo" }
      ]
    }
  }
}
```

Saving `shell.json` hot-reloads the bar. The plugin's manifest entry is
`aikenhong.todo`; that is the id used by IPC and by `omarchy bar`.

## Usage

Click the bar badge to open the panel. The badge counts open tasks due today or
earlier, including in-progress, hold, submitted, and delegated work. The panel
always opens on today.

### Days, add, and search

- The week strip shows the current week. Use the arrows to turn pages, click a
  date to select it, or use Today to return.
- A small dot under a date means that day still has open tasks. Today is drawn
  in the accent color with an accent border.
- Type in the add field and press Enter to add a task to the selected day. The
  Undated button switches to the date-less bucket; adding there stores no date.
- Search is hidden until you press `/`, `Ctrl+F`, or the magnifier. `Esc`
  clears it and returns to the list.
- Hide done toggles visibility only; it does not change totals or delete
  anything.

### Statuses

With the list focused, press the status letter. Pressing the same letter again
returns the task to **not started**.

| Status | Key | Color | Use |
| --- | --- | --- | --- |
| Not started | `t` | muted empty box | captured, not begun |
| In progress | `i` | theme accent | you are working on it |
| Hold | `h` | theme warning | deliberately paused |
| Submitted | `s` | blue | handed in, waiting |
| Delegated | `o` | violet | someone else owns the next move |
| Done | `x` | green | finished; also sets the done flag |

Clicking the status badge still toggles completion. Status and the `done`
column are kept in sync: `status = 'done'` means `done = 1`, and any other
status means `done = 0`.

### Row actions and deletion

- **Delete** has a trash icon on every row. Click it, or press `Delete` with
  the row selected. Deletion is immediate and has no confirmation.
- Selecting a row reveals the other actions: move up/down, Pin, and Move
  to another day.
- Delete the whole task with the trash icon; for a pinned task this removes
  its entire span, not just the selected day.

### Details

- Selecting a task expands its detail as a compact indented note below the
  title, led by `>`; other rows stay compact. A task without a detail shows a
  muted “Click to add details…” placeholder while selected.
- Click the detail note to edit it. The editor is borderless, uses a slightly
  smaller body-small font, supports multiple lines, and preserves line breaks.
  Details are capped at 4000 characters.
- While editing: `Enter` inserts a newline; `Ctrl+Enter`, `Tab`, or clicking
  outside saves; `Esc` discards the edit. Clicking another row saves first.
- The detail follows the task when it moves or is pinned; deleting the task
  deletes its detail. Status letter shortcuts apply only when the list itself
  has focus, so typing in the detail editor never changes the task status.

### Order, move, and pin

- Select a task and press `Alt+Up` / `Alt+Down`, or use the arrows in the row,
  to change its manual priority order. The order lives in `position` and
  survives day changes and restarts.
- Select a task and click **Move to…**, then click a date in the week strip.
  Use the week arrows to reach another week, or `Alt+Left` / `Alt+Right` for
  one day at a time. **Undated** removes its date. `Esc` cancels the move. A
  move collapses a pinned span to that single day.
- Select a task and click **Pin**. A pinned task shows a pin at the right and
  is stored once as a span: `from_date` is where it started and `to_date`
  advances to today while any non-done status remains. It appears on every day
  in between. Completing it stops the advance; unpinning keeps the span but
  stops the daily repeat. Pinning again resumes it. Deleting removes the
  whole span.

### Keyboard

| Key | Action |
| --- | --- |
| `Ctrl+F` / `Ctrl+N` | focus search / add |
| `/` | focus search |
| `Alt+Left` / `Alt+Right` | select the previous / next day |
| `Alt+Shift+Left` / `Alt+Shift+Right` | same weekday, previous / next week |
| `Alt+Up` / `Alt+Down` | move the selected task up / down |
| `t` `i` `h` `s` `o` `x` | set status; the same key again returns to not started |
| `Up` / `Down` | select a task |
| `Space` / `Enter` | toggle completion |
| `F2` | rename the selected task |
| `Delete` | delete the selected task |
| `Ctrl+Enter` | save an open detail edit (`Enter` inserts a newline) |
| `Tab` / `Shift+Tab` | move between controls; saves an open detail edit |
| `Esc` | cancel renaming, a detail edit, or a move, or close the panel |

Ordinary characters always go to the focused text field; the status letters
apply only while the list itself has focus.

## Storage

The default database is:

```text
$XDG_DATA_HOME/omarchy-todo/tasks.db
# usually ~/.local/share/omarchy-todo/tasks.db
```

The parent directory is created if missing. To use another file, set `dbPath`
on the widget's bar entry:

```bash
omarchy bar set aikenhong.todo dbPath '~/Documents/daily-tasks.db'
```

or keep it inline in `~/.config/omarchy/shell.json`:

```json
{ "id": "aikenhong.todo", "dbPath": "~/Documents/daily-tasks.db" }
```

A leading `~` is expanded by the plugin. The database is plain SQLite; no
proprietary format or Obsidian vault is involved.

### Schema

Schema version: `PRAGMA user_version` (currently **6**).

```sql
CREATE TABLE tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL CHECK(length(title) BETWEEN 1 AND 500),
  detail TEXT NOT NULL DEFAULT '', -- plain text, up to 4000 characters
  from_date TEXT,           -- first pending day; NULL = undated
  to_date TEXT,             -- last pending day; advances for pinned open tasks
  done INTEGER NOT NULL DEFAULT 0 CHECK(done IN (0, 1)), -- kept in sync with status
  status TEXT NOT NULL DEFAULT 'todo'
    CHECK(status IN ('todo','doing','hold','submitted','delegated','done')),
  pinned INTEGER NOT NULL DEFAULT 0 CHECK(pinned IN (0, 1)),
  carried INTEGER NOT NULL DEFAULT 0 CHECK(carried IN (0, 1)), -- legacy, unused
  series_id INTEGER,        -- pinned lineage; NULL until pinned
  position INTEGER NOT NULL DEFAULT 0, -- manual order within the day
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ','now')),
  completed_at TEXT,        -- UTC ISO timestamp, or NULL
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ','now'))
);

CREATE INDEX tasks_due ON tasks(done, to_date);
CREATE INDEX tasks_series ON tasks(series_id, to_date);
CREATE INDEX tasks_span ON tasks(from_date, to_date);
CREATE INDEX tasks_order ON tasks(done, position);
```

Older databases upgrade automatically on first load: `due` becomes `to_date`;
`from_date`, `position`, and `status` are added; old pin copies of one series
are merged into a span; positions are assigned in the previous display order;
completed rows become `status = 'done'`; and `detail` is added with an empty
default. `carried` is a legacy column from the first pin design and is
ignored. A non-pinned task has `from_date = to_date`.

### Backup and moving

Use SQLite's own backup command for a consistent snapshot:

```bash
sqlite3 ~/.local/share/omarchy-todo/tasks.db \
  ".backup 'daily-tasks-backup.db'"
```

Copy the snapshot to the other machine, point `dbPath` at it, and open the
panel. Do not sync a live database with a file-sync tool while both copies
are being written; sync backups instead.

## IPC and scripting

The plugin registers the `aikenhong.todo` IPC target:

```bash
omarchy-shell aikenhong.todo open
omarchy-shell aikenhong.todo close
omarchy-shell aikenhong.todo toggle
omarchy-shell aikenhong.todo add "Water the plants"
omarchy-shell aikenhong.todo refresh
```

`add` always adds to today, regardless of the date selected in the panel.
`refresh` reloads the store from disk on every bar instance, useful after
editing the database from another tool.

The SQLite file can also be queried directly:

```bash
sqlite3 -header -column ~/.local/share/omarchy-todo/tasks.db \
  "SELECT id, status, done, to_date, title FROM tasks ORDER BY done, position, id;"
```

## Privacy

The plugin makes no network requests, has no telemetry, and runs no daemon.
It reads and writes only the SQLite file you point it at (plus the plugin's own
QML files and catalogs). Task titles are stored in plaintext in that file;
protect it like any other personal data.

## Development

There is no build step. Omarchy reloads plugin code when a file under
`~/.config/omarchy/plugins/aikenhong.todo/` is saved; if that does not happen,
run:

```bash
omarchy-shell shell rescanPlugins
```

Useful checks:

```bash
omarchy plugin validate .
omarchy agent look plugin .
```

`omarchy agent look plugin` renders the bar widget against the current theme
without touching the running bar and reports QML errors.

Repository layout:

| File | Purpose |
| --- | --- |
| `Panel.qml` | Bar badge, KeyboardPanel, week view, focus/key handling, panel IPC |
| `Store.qml` | sqlite3 process serialization, schema boot, mutations, peer refresh |
| `Model.js` | SQL builders, date keys, span and task parsing |
| `TaskRow.qml` | One task row, inline title/detail editors, status badge, row actions |
| `WeekStrip.qml` | Week calendar, dots, arrows, today/search buttons |
| `i18n/en.json`, `i18n/zh-CN.json` | Flat translation catalogs |

The plugin shells out to `sqlite3 -json` rather than embedding a database
binding, so a single binary file remains portable across machines. Writes go
through one queue in `Store.qml` to avoid two monitors racing each other on the
same file.

### Translations

Catalogs are flat JSON files in `i18n/`, named with the Omarchy language code.
Add a file next to `en.json` and translate the same keys. Strings use `%1`,
`%2`, … placeholders filled by `.arg()`; keep each string whole instead of
concatenating translated fragments. Missing keys fall back to English.
The plugin follows the shell's language setting live.

## Contributing

Issues and pull requests are welcome. Run `omarchy plugin validate .` before
sending a change, keep task titles as plain text (the UI sets
`textFormat: Text.PlainText`), and avoid adding network access or a background
service. If you add a new status or schema field, include the migration path
and a short note in the README.

## License

[MIT](LICENSE) © 2026 AikenH

Built for [Omarchy](https://omarchy.org) and the Quickshell-based shell.
