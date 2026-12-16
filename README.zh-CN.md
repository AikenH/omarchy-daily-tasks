[English](README.md) | **简体中文**

# Omarchy 每日待办

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Omarchy](https://img.shields.io/badge/Omarchy-4.x-purple)](https://omarchy.org)

一个本地优先的 [Omarchy](https://omarchy.org) 顶栏每日待办清单。它以紧凑的周视图面板打开，所有内容存在一个普通的 SQLite 文件里，不连接任何网络服务。

面板按真实的一天来设计：先看今天，跳到别的日期，写下接下来要做的事，设置工作流状态，手动调整优先级，并把重复性工作 pin 住，让它一直出现到完成为止。已完成的内容默认收起，需要时再展开。

## 预览

<img src="docs/panel-380.png" width="380" alt="每日待办面板（演示数据）">

*演示数据。界面跟随 shell 语言和当前 Omarchy 主题；此预览为简体中文。*

## 功能

- **本地 SQLite 存储**：默认在 `$XDG_DATA_HOME/omarchy-todo/tasks.db`，`dbPath` 可以指向任意位置。
- **周视图**：今天高亮、有未完成任务的日期带圆点、按天查看，另有“无日期”分组。
- **工作流状态**：未开始、进行中、搁置、已提交、已委托、已完成，各自有颜色，一个按键切换。
- **行内详情**：选中条目会在标题下方展开纯文本 detail；点击详情区域即可编辑，支持多行并保留换行。
- **每日 pin 以跨天段保存**：pinned 任务只有一行，`to_date` 在未完成时每天推进，而不是为每天复制一条。
- **手动优先级**：同一天内的顺序存在 SQLite 的 `position` 里。
- **键盘优先**：添加、搜索、状态、完成、重命名、排序、移动、删除都能用键盘完成。
- **主题感知**：基于 Omarchy shell 的 `KeyboardPanel`、`Button`、`TextField`、tooltip 和动效 token 构建。
- **英文 / 简体中文**：跟随 shell 语言实时切换，不需要重启。
- **无后台守护进程、无构建步骤、无遥测**：插件是 QML，需要时调用 `sqlite3` CLI 读写。

## 环境要求

- Omarchy 4.5+（在 Omarchy 4.5.0-3 上开发和测试）。
- `sqlite3` 命令行工具，支持 JSON 输出（`sqlite3` 3.33 或更新；Arch 包名是 `sqlite`）。
- 不需要额外语言运行时、构建步骤或 Python 依赖。

## 安装

克隆到 Omarchy 期望的插件 id 目录下。目录名必须保持为 `aikenhong.todo`：

```bash
git clone https://github.com/AikenH/omarchy-daily-tasks.git \
  ~/.config/omarchy/plugins/aikenhong.todo
```

验证并放到顶栏：

```bash
cd ~/.config/omarchy/plugins/aikenhong.todo
omarchy plugin validate .

# 选一个适合你的顶栏位置。centerEnd 靠近时钟和系统组件，比较合适。
omarchy bar put aikenhong.todo --section centerEnd

# 如果 shell 没有通过文件监听自动加载，强制重扫插件。
omarchy-shell shell rescanPlugins
```

如果你的 `omarchy bar put` 版本不支持给这个组件传 section，可以直接编辑
`~/.config/omarchy/shell.json`：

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

保存 `shell.json` 会热重载顶栏。插件的 manifest id 是 `aikenhong.todo`；IPC 和
`omarchy bar` 都使用这个 id。

## 使用

点击顶栏徽标打开面板。徽标统计今天或更早的未完成任务，包括进行中、搁置、已提交和已委托。面板总是打开今天。

### 日期、添加与搜索

- 周条显示当前周。用箭头翻页，点击日期切换，或用“今天”回到当前日期。
- 日期下方的圆点表示当天还有未完成任务。今天用 accent 颜色和边框标出。
- 在添加框输入后按 Enter，任务会加到选中的日期。切到“无日期”后添加的任务不保存日期。
- 搜索默认隐藏；按 `/`、`Ctrl+F` 或点放大镜打开。`Esc` 清空搜索并回到列表。
- “隐藏已完成”只切换可见性，不改变统计，也不删除任务。

### 状态

列表聚焦时按状态字母。再按同一个字母会回到“未开始”。

| 状态 | 键 | 颜色 | 用途 |
| --- | --- | --- | --- |
| 未开始 | `t` | 弱化空框 | 已记录，尚未开始 |
| 进行中 | `i` | 主题 accent | 正在处理 |
| 搁置 | `h` | 主题 warning | 主动暂停 |
| 已提交 | `s` | 蓝色 | 已提交，等待反馈 |
| 已委托 | `o` | 紫色 | 下一步由别人处理 |
| 已完成 | `x` | 绿色 | 完成，同时写 done 标记 |

点击状态徽标仍然切换完成状态。`status` 和 `done` 保持同步：
`status = 'done'` 意味着 `done = 1`，其他状态意味着 `done = 0`。

### 行操作与删除

- **删除**：每一行右侧都有垃圾桶图标。点它，或选中后按 `Delete`。删除立即执行，没有二次确认。
- 选中一行后，右侧还会出现上移/下移、Pin、移动到其他日期等操作。
- 删除会移除整条任务；对 pinned 任务来说，会移除整条跨天段，而不只是当天那一行。

### 详情

- 选中任务后，标题下方会以 `>` 引导的一行小字展开详情；其他行保持紧凑。没有详情的任务在选中时显示弱化的“点击添加详情…”占位。
- 点击详情进入编辑。编辑器无边框，使用更小的 caption 字号，支持多行并保留换行，最多 4000 个字符。
- 编辑时：`Enter` 插入换行；`Ctrl+Enter`、`Tab` 或点击外部保存；`Esc` 放弃修改。点其他行会先保存当前详情。
- 详情跟随任务移动或 pin；删除任务会一并删除详情。状态字母快捷键只在列表本身聚焦时生效，因此在详情编辑器中打字不会改变任务状态。

### 排序、移动与 pin

- 选中任务后按 `Alt+Up` / `Alt+Down`，或点行内的箭头，手动调整优先级。顺序保存在
  `position`，跨天和重启都不会丢。
- 选中任务后点 **Move to…**，再点周条里的日期。用周箭头翻到别的周，或用
  `Alt+Left` / `Alt+Right` 一天一天移动。**无日期** 会移除日期。`Esc` 取消移动。
  移动会把 pinned 的跨天段折叠到单日。
- 选中任务后点 **Pin**。pinned 任务右侧显示 pin，并以跨天段保存：`from_date`
  是起点，`to_date` 在任何非完成状态下推进到今天，因此它会出现在中间的每一天。
  完成会停止推进；取消 pin 保留跨天段但停止每日重复；再次 pin 会恢复推进。
  删除会移除整条跨天段。

### 键盘

| 按键 | 操作 |
| --- | --- |
| `Ctrl+F` / `Ctrl+N` | 聚焦搜索 / 添加 |
| `/` | 聚焦搜索 |
| `Alt+Left` / `Alt+Right` | 上一天 / 下一天 |
| `Alt+Shift+Left` / `Alt+Shift+Right` | 上一周 / 下一周的同一个星期几 |
| `Alt+Up` / `Alt+Down` | 选中任务上移 / 下移 |
| `t` `i` `h` `s` `o` `x` | 设置状态；再按同一个键回到未开始 |
| `Up` / `Down` | 选择任务 |
| `Space` / `Enter` | 切换完成状态 |
| `F2` | 重命名选中任务 |
| `Delete` | 删除选中任务 |
| `Ctrl+Enter` | 保存正在编辑的详情（`Enter` 换行） |
| `Tab` / `Shift+Tab` | 在控件之间移动；保存正在编辑的详情 |
| `Esc` | 取消重命名、详情编辑或移动，或关闭面板 |

普通字符总是进入当前聚焦的输入框；状态字母只在列表本身聚焦时生效。

## 存储

默认数据库：

```text
$XDG_DATA_HOME/omarchy-todo/tasks.db
# 通常是 ~/.local/share/omarchy-todo/tasks.db
```

父目录不存在时会自动创建。要换文件，在顶栏条目上设置 `dbPath`：

```bash
omarchy bar set aikenhong.todo dbPath '~/Documents/daily-tasks.db'
```

或者在 `~/.config/omarchy/shell.json` 里内联：

```json
{ "id": "aikenhong.todo", "dbPath": "~/Documents/daily-tasks.db" }
```

插件会展开开头的 `~`。数据库就是普通 SQLite，没有专有格式，也不依赖 Obsidian vault。

### Schema

Schema 版本：`PRAGMA user_version`（当前为 **6**）。

```sql
CREATE TABLE tasks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL CHECK(length(title) BETWEEN 1 AND 500),
  detail TEXT NOT NULL DEFAULT '', -- 纯文本，最多 4000 字符
  from_date TEXT,           -- 第一个待办日；NULL = 无日期
  to_date TEXT,             -- 最后一个待办日；pinned 未完成时推进
  done INTEGER NOT NULL DEFAULT 0 CHECK(done IN (0, 1)), -- 与 status 同步
  status TEXT NOT NULL DEFAULT 'todo'
    CHECK(status IN ('todo','doing','hold','submitted','delegated','done')),
  pinned INTEGER NOT NULL DEFAULT 0 CHECK(pinned IN (0, 1)),
  carried INTEGER NOT NULL DEFAULT 0 CHECK(carried IN (0, 1)), -- 旧字段，已忽略
  series_id INTEGER,        -- pinned 谱系；未 pin 时为 NULL
  position INTEGER NOT NULL DEFAULT 0, -- 当天内的手动顺序
  created_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ','now')),
  completed_at TEXT,        -- UTC ISO 时间，或 NULL
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%SZ','now'))
);

CREATE INDEX tasks_due ON tasks(done, to_date);
CREATE INDEX tasks_series ON tasks(series_id, to_date);
CREATE INDEX tasks_span ON tasks(from_date, to_date);
CREATE INDEX tasks_order ON tasks(done, position);
```

旧数据库会在第一次加载时自动升级：`due` 改名为 `to_date`；新增 `from_date`、
`position` 和 `status`；旧的同系列 pin 副本合并成一条跨天段；按之前的显示顺序分配
`position`；已完成的记录写成 `status = 'done'`；并新增默认为空字符串的 `detail`。
`carried` 是早期 pin 设计留下的旧字段，已忽略。非 pinned 任务满足 `from_date = to_date`。

### 备份与迁移

用 SQLite 自带的 backup 命令生成一致快照：

```bash
sqlite3 ~/.local/share/omarchy-todo/tasks.db \
  ".backup 'daily-tasks-backup.db'"
```

把快照复制到另一台机器，把 `dbPath` 指向它，再打开面板。不要在两边同时写入时用
文件同步工具同步活动数据库；同步备份文件即可。

## IPC 与脚本

插件注册 `aikenhong.todo` IPC target：

```bash
omarchy-shell aikenhong.todo open
omarchy-shell aikenhong.todo close
omarchy-shell aikenhong.todo toggle
omarchy-shell aikenhong.todo add "喝水"
omarchy-shell aikenhong.todo refresh
```

`add` 总是加到今天，与面板里当前选中的日期无关。`refresh` 会从磁盘重新加载所有顶栏
实例，适合用其他工具直接改数据库后刷新。

也可以直接查询 SQLite：

```bash
sqlite3 -header -column ~/.local/share/omarchy-todo/tasks.db \
  "SELECT id, status, done, to_date, title FROM tasks ORDER BY done, position, id;"
```

## 隐私

插件不发起网络请求，没有遥测，也不运行守护进程。它只读写你指定的 SQLite 文件
（以及插件自己的 QML 文件和翻译目录）。任务标题以明文保存在该文件中；请像保护其他
个人数据一样保护它。

## 开发

没有构建步骤。保存 `~/.config/omarchy/plugins/aikenhong.todo/` 下的文件时，Omarchy
会自动重载插件代码；如果没有生效，运行：

```bash
omarchy-shell shell rescanPlugins
```

常用检查：

```bash
omarchy plugin validate .
omarchy agent look plugin .
```

`omarchy agent look plugin` 会用当前主题渲染顶栏组件，不会影响正在运行的顶栏，并报告
QML 错误。

仓库结构：

| 文件 | 用途 |
| --- | --- |
| `Panel.qml` | 顶栏徽标、KeyboardPanel、周视图、焦点/按键处理、面板 IPC |
| `Store.qml` | sqlite3 进程串行化、schema 启动、写入、跨实例刷新 |
| `Model.js` | SQL 构造、日期键、跨天段和任务解析 |
| `TaskRow.qml` | 单条任务行、标题/详情内联编辑、状态徽标、行操作 |
| `WeekStrip.qml` | 周日历、圆点、箭头、今天/搜索按钮 |
| `i18n/en.json`、`i18n/zh-CN.json` | 扁平翻译目录 |

插件通过 `sqlite3 -json` 子进程访问数据库，而不是嵌入数据库绑定，这样单个数据库文件
可以方便地跨机器迁移。写入通过 `Store.qml` 里的单一队列执行，避免两个显示器上的实例
同时写同一个文件。

### 翻译

翻译目录是 `i18n/` 下的扁平 JSON 文件，文件名使用 Omarchy 的语言代码。在 `en.json`
旁边新增同 key 的文件即可。字符串使用 `%1`、`%2` 等占位符，由 `.arg()` 填充；请保持
整句翻译，不要把翻译片段拼成句子。缺失的 key 会回退到英文。插件会实时跟随 shell 的
语言设置。

## 贡献

欢迎提交 issue 和 pull request。提交前请运行 `omarchy plugin validate .`，任务标题保持
纯文本（UI 使用 `textFormat: Text.PlainText`），不要加入网络访问或后台服务。如果新增
状态或 schema 字段，请同时提供迁移路径，并在 README 中补充说明。

## 许可证

[MIT](LICENSE) © 2026 AikenH

为 [Omarchy](https://omarchy.org) 和基于 Quickshell 的 shell 构建。
