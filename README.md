# Daily Tasks

A local daily task list for the Omarchy bar. Browse a week at a time and
manage each day's tasks in a portable SQLite database. No Obsidian required.

## Use

- Click the bar badge to open the weekly view. The badge counts open tasks
  due today or earlier.
- Use the week arrows and click a date to view that day's tasks. Use Today
  to return to the current date. A dot under a date means that day still has
  open tasks; today's date is drawn in the accent colour with an accent
  border. Existing tasks without a date are available under Undated.
- Search is hidden until you press `/`, `Ctrl+F`, or the magnifier in the
  header. `Esc` clears the filter and returns to the list. Hide done toggles
  visibility without changing the completion totals or deleting tasks.
- Enter in the add field saves to the selected day. Click a task's circle
  to toggle it or double-click its title to rename it.
- With the list focused, set a task's status with a letter:
  `t` not started, `i` in progress, `h` hold, `s` submitted, `o` delegated,
  `x` done. Pressing the same letter again returns it to not started.
  Clicking the status badge still toggles done. Each status has its own color;
  completed tasks stay hidden until the Hide done button is toggled.
- Every row has a trash icon on the right; click it or press `Delete` to
  remove the selected task. Selecting a row also reveals move up/down, pin,
  and move-to-day controls.
- Select a task and press Alt+Up / Alt+Down (or use the arrows that appear
  in the row) to change its manual priority order. The order is stored in
  SQLite as `position`, so it survives day changes and restarts.
- Select a task and click Move to…, then click any date in the week strip
  (use the week arrows to reach another week, or Alt+Left/Right for one day
  at a time). Click Undated to remove its date. A move collapses a pinned
  span to that single day. Esc cancels the move.
- Select a task and click Pin to make it repeat daily. A pinned task shows a
  pin at the right. It is stored once as a span: `from_date` is where it
  started and `to_date` advances to today while it stays open, so the same row
  appears on every day in between. Completing it keeps the span and marks it
  done on those days; pinning it again or unpinning stops or resumes the
  advance. Deleting removes the whole span. Move to… collapses it to the
  chosen single day.

| Key | Action |
| --- | --- |
| Ctrl+F / Ctrl+N | focus search / add |
| Alt+Left / Alt+Right | select the previous / next day |
| Alt+Up / Alt+Down | move the selected task up / down in the order |
| t / i / h / s / o / x | set not-started / in-progress / hold / submitted / delegated / done; same key again returns to not started |
| Alt+Shift+Left / Alt+Shift+Right | select the same weekday in the previous / next week |
| Tab / Shift+Tab | move between controls |
| Up / Down in the list | select a task |
| Space or Enter in the list | toggle completion |
| F2 / Delete in the list | rename / delete the selected task |
| Esc | cancel renaming, cancel a move, or close the panel |

Ordinary characters always go to the focused text field.

## Storage

Defaults to `$XDG_DATA_HOME/omarchy-todo/tasks.db` (usually
`~/.local/share/omarchy-todo/tasks.db`). Set `dbPath` on the widget's bar
entry in `~/.config/omarchy/shell.json` to use another file. The parent
directory is created if missing.

The file is ordinary SQLite with one table:

```sql
CREATE TABLE tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL CHECK(length(title) BETWEEN 1 AND 500),
  from_date TEXT,           -- first pending day; NULL = undated
  to_date TEXT,             -- last pending day; advances for pinned open tasks
  done INTEGER NOT NULL DEFAULT 0 CHECK(done IN (0, 1)), -- kept in sync with status
  status TEXT NOT NULL DEFAULT 'todo'
    CHECK(status IN ('todo','doing','hold','submitted','delegated','done')),
  pinned INTEGER NOT NULL DEFAULT 0 CHECK(pinned IN (0, 1)),
  carried INTEGER NOT NULL DEFAULT 0 CHECK(carried IN (0, 1)), -- legacy flag, unused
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

Schema version: `PRAGMA user_version` (currently 5). Older databases upgrade
automatically on first load: `due` becomes `to_date`, `from_date` and
`position` and `status` are added, old pin copies of one series are merged
into a single span, positions are assigned in the previous display order,
and completed rows get `status = 'done'`. `carried` is a
legacy column from the first pin design and is ignored. A non-pinned task has
`from_date = to_date`.
To move to another machine, use SQLite's `.backup` to create a snapshot, then
point `dbPath` at the copied file on the destination:

```bash
sqlite3 ~/.local/share/omarchy-todo/tasks.db ".backup 'daily-tasks-backup.db'"
```

Use a sync tool to transfer backups, not to merge simultaneous writes to
live copies of the database.

## Scripting

```bash
omarchy-shell aikenhong.todo add "Water the plants"
omarchy-shell aikenhong.todo toggle
```

The IPC `add` command always adds to today, regardless of which date is
selected in the panel.
