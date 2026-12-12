# codex-deepseek-switch

One-click model switching between GPT and DeepSeek for OpenAI Codex — both the CLI and the ChatGPT desktop app — plus automatic tagging and grouping of conversation history by provider. macOS only.

在 OpenAI Codex（CLI 与 ChatGPT 桌面 App）里一键切换 GPT 和 DeepSeek，并自动按 provider 给对话打标、分组。仅支持 macOS。

---

## What it solves / 解决什么问题

Codex does not switch models by editing a single line. Three things go wrong in practice.

在 Codex 里换模型，不是改一行 `model` 就完事。实际会撞上三类问题。

**1. Configuration is scattered.** Model name, provider, model catalog and reasoning effort live in different places in `config.toml`, and the desktop app validates reasoning levels against its own allow-list.

**1. 配置是散的。** 模型名、provider、模型目录、推理档位分布在 `config.toml` 的不同位置，而桌面 App 还会用自己的一份档位白名单做校验。

**2. Conversations pile up.** GPT and DeepSeek threads end up in one flat list with no way to tell which is which.

**2. 对话堆在一起。** GPT 和 DeepSeek 的会话混在同一个列表里，分不清哪个是哪个。

**3. A handful of non-obvious traps.** See [Pitfalls](#pitfalls). Their common trait: the configuration looks completely correct, yet requests still fail.

**3. 一串不明显的坑。** 详见[踩坑记录](#pitfalls)。它们的共同点是：配置看起来完全正确，请求却依然失败。

## What's inside / 仓库组成

| File / 文件 | What it does | 作用 |
|---|---|---|
| `scripts/switch-model.sh` | Rewrites top-level keys in `~/.codex/config.toml` — model, provider, catalog, effort — with an automatic backup before every write. | 改写 `~/.codex/config.toml` 的顶层键：模型、provider、模型目录、档位，每次写入前自动备份。 |
| `scripts/launch-ds.sh` / `launch-gpt.sh` | What the desktop icons run: switch config → quit app → fix memory → sort threads → relaunch app. | 桌面图标实际执行的流程：切配置 → 关 App → 修记忆 → 整理会话 → 重开 App。 |
| `scripts/sort-threads.py` | Tags threads with `[DS]` / `[GPT]` title prefixes, assigns them to sections by provider, and re-sorts `section_position`. | 按 provider 给对话打 `[DS]` / `[GPT]` 标题前缀、归入对应分区、重排 `section_position`。 |
| `scripts/fix-model-memory.py` | Repairs stale model IDs left in the desktop app's model picker memory. | 修正桌面 App 模型选择器里残留的过期模型 ID。 |
| `scripts/sort-now.sh` | Sorts immediately without restarting the app. | 不重启 App，立即整理一次。 |
| `install.sh` | Installs the scripts and generates the macOS double-click icons. Supports `--uninstall`. | 安装脚本并生成 macOS 双击图标，支持 `--uninstall`。 |

## Install / 安装

```bash
git clone https://github.com/hgjkhf/codex-deepseek-switch.git
cd codex-deepseek-switch
bash install.sh
```

Two manual steps remain after the installer finishes — it prints both.

安装脚本跑完后还剩两步手工配置，脚本结尾会提示。

**First, give DeepSeek its API key.** Edit `~/.codex/config.toml` and set `experimental_bearer_token` inside the `[model_providers.deepseek]` section — or copy `config/deepseek.config.toml.example` to `~/.codex/deepseek.config.toml` and replace the placeholder.

**第一，填 DeepSeek 的 API Key。** 编辑 `~/.codex/config.toml`，在 `[model_providers.deepseek]` 段里设置 `experimental_bearer_token`；或者把 `config/deepseek.config.toml.example` 复制成 `~/.codex/deepseek.config.toml` 并替换其中的占位符。

**Second, set your default GPT model.** If it is not `gpt-6.2-sol`, change `DEFAULT_GPT_MODEL` at the top of `~/.codex/switch-model.sh`.

**第二，设置你的默认 GPT 模型。** 如果不是 `gpt-6.2-sol`，改 `~/.codex/switch-model.sh` 顶部的 `DEFAULT_GPT_MODEL`。

## Usage / 使用

| How | 方式 |
|---|---|
| Double-click `Codex DeepSeek` or `Codex GPT`. The app quits and relaunches on the chosen model. | 双击 `Codex DeepSeek` 或 `Codex GPT`，App 会自动退出并在对应模型下重启。 |
| Run `codex-switch ds` / `codex-switch gpt` / `codex-switch status` from a terminal. | 终端里执行 `codex-switch ds` / `codex-switch gpt` / `codex-switch status`。 |
| Double-click `整理 Codex 分区` to sort threads without touching the model. | 双击 `整理 Codex 分区`，只整理会话、不切模型。 |
| Run `codex-ds` for a fully isolated DeepSeek CLI instance using its own `~/.codex-ds`. | 执行 `codex-ds` 启动完全隔离的 DeepSeek CLI 实例，使用独立的 `~/.codex-ds`。 |

**Start a new conversation after every switch.** The reason is pitfall #1 below — it is the single most common source of confusion with this setup.

**每次切换后一定要新建对话。** 原因见下面的第 1 条坑 —— 这是这套方案最容易踩、也最难自查的地方。

## How it works / 工作原理

Three independent layers.

分三层，互相独立。

**Configuration layer.** `switch-model.sh` only touches top-level keys in `config.toml` and the reasoning allow-list under `[desktop]`. Every write is preceded by a timestamped backup.

**配置层。** `switch-model.sh` 只动 `config.toml` 的顶层键和 `[desktop]` 下的档位白名单，每次写入前都会生成带时间戳的备份。

**Instance layer.** On the CLI side, two separate `CODEX_HOME` directories (`~/.codex` and `~/.codex-ds`) keep sessions, login state and model memory physically separate.

**实例层。** CLI 侧用两个独立的 `CODEX_HOME`（`~/.codex` 与 `~/.codex-ds`），会话、登录态、模型记忆物理隔离。

**Conversation layer.** Scripts read and write the `threads` table in `~/.codex/state_5.sqlite` directly to add title prefixes, assign sections and re-order positions.

**会话层。** 脚本直接读写 `~/.codex/state_5.sqlite` 的 `threads` 表，加标题前缀、分配分区、重排顺序。

The third layer is invasive: it modifies the database. Backups are taken before every operation, but read `sort-threads.py` before running it.

第三层是侵入性的，会改数据库。每次操作前都会备份，但建议先读一遍 `sort-threads.py` 再运行。

## Pitfalls / 踩坑记录

<a id="pitfalls"></a>

All seven were found by hitting them. In each case the configuration looked right while the behaviour did not.

这七条全是实测撞出来的。每一条的共同特征是：配置看着没问题，行为就是不对。

### 1. Provider is bound to the conversation, not to the config / provider 绑定在会话上，不在配置上

The first time a conversation is used, its `model_provider` is written into that thread's own metadata. Changing `config.toml` afterwards has no effect inside that thread — messages keep going to the original channel. This is why "config says DeepSeek but requests hit OpenAI" (and the reverse) happens. **Always start a new conversation after switching.**

一个对话第一次被使用时，它的 `model_provider` 就会写进该会话自己的元数据。之后再改 `config.toml`，在这个对话里发消息仍然走原来的通道。这就是「配置写的是 DeepSeek，请求却打到 OpenAI」（以及反过来）的成因。**切换后必须新建对话。**

### 2. The desktop app's model picker has its own memory / 桌面 App 的模型选择器有自己的记忆

`composer-recent-model-configurations-v1` inside `~/.codex/.codex-global-state.json` takes priority over `model` in `config.toml`. When the app restores a previous conversation, it also pushes that thread's old model name to the front of the list. A configuration reading `deepseek-flash` can end up sending `gpt-5.6-sol` — that is exactly this mechanism.

`~/.codex/.codex-global-state.json` 里的 `composer-recent-model-configurations-v1` 优先级高于 `config.toml` 的 `model`。App 恢复旧会话时，还会把该会话的旧模型名插到列表最前面。出现过配置写着 `deepseek-flash`、实际发出去却是 `gpt-5.6-sol` 的情况，就是这个原因。

### 3. The app rewrites `global-state` on every restart / App 重启会重写 `global-state`

Sidebar sections are stored under `sidebar-custom-sections-v3`. If the database's section assignment disagrees with that key, the app deletes the entire config on restart. **Do not try to create sections by writing to the database alone** — we tried, it does not survive. Title prefixes are the reliable layer.

侧边栏的「自定义分区」配置存在 `sidebar-custom-sections-v3` 里。如果数据库里的分区归属和它不一致，App 重启时会把整段配置删掉。**不要试图只改数据库来建分区** —— 我们试过，活不过一次重启。改标题前缀才是可靠的那一层。

### 4. `section_position` must be unique within a section / `section_position` 必须在分区内唯一

If several batches each start numbering at `1000000`, multiple threads end up with identical positions and the app's ordering becomes arbitrary. The correct approach is to re-sort the entire section by `updated_at_ms` descending on every run.

如果多批写入都从 `1000000` 开始编号，就会出现多个对话位置相同，App 的排序就变成随机的。正确做法是每次按 `updated_at_ms` 倒序把整个分区重排一遍。

### 5. `preferred_auth_method` + `forced_login_method` force a logout / 这两个字段会强制登出

These two fields exist for the "use an OpenAI API key instead of a subscription" scenario. Adding them alongside a custom provider makes Codex believe an API-key login is required, and it deletes `auth.json` outright, logging you out of ChatGPT. **Do not add them.**

这两个字段是给「用 OpenAI API Key 替代订阅登录」的场景准备的。加到自定义 provider 的配置里，Codex 会认为需要 API Key 登录，直接把 `auth.json` 删掉，ChatGPT 账号被登出。**不要加。**

### 6. The desktop app ignores `CODEX_HOME` / 桌面 App 不认 `CODEX_HOME`

`app.asar` contains 61 references to `CODEX_HOME`, but `open -a ChatGPT --env CODEX_HOME=...` has no effect — the app still reads only `~/.codex`. `open -n` is blocked by Electron's single-instance lock. Two independent app instances are therefore impossible; `codex-ds` on the CLI side is the only path to real isolation.

`app.asar` 里有 61 处 `CODEX_HOME` 引用，但 `open -a ChatGPT --env CODEX_HOME=...` 实测无效，App 仍然只读 `~/.codex`。`open -n` 会被 Electron 的单实例锁拦住。所以两个独立的 App 实例做不到，CLI 侧的 `codex-ds` 是唯一能实现真正隔离的路径。

### 7. Model IDs get retired / 模型 ID 会下线

`deepseek-v4-flash` no longer exists; the current IDs are `deepseek-flash` and `deepseek-v4-pro`. Threads whose metadata holds a retired ID fail with `The supported API model names are ...` when reopened. `sort-threads.py` rewrites those historical records as well.

`deepseek-v4-flash` 已经失效，现用 `deepseek-flash` 与 `deepseek-v4-pro`。元数据里存着旧 ID 的对话，重新打开时会报 `The supported API model names are ...`。`sort-threads.py` 会把这些历史记录一并修正。

## Versus cc-switch / 与 cc-switch 的区别

[cc-switch](https://github.com/farion1231/cc-switch) is a general-purpose configuration manager for AI coding tools, and it is far more capable than this repo: a GUI, tray switching, 50+ provider presets, a local proxy, failover and usage statistics.

[cc-switch](https://github.com/farion1231/cc-switch) 是通用的 AI 编程工具配置管理器，能力比这个仓库强得多：GUI、托盘切换、50+ 供应商预设、本地代理、故障转移、用量统计。

But it only writes configuration — it never touches conversation data. Pitfalls 1 through 4 above all live in the conversation layer, and cc-switch does not address any of them.

但它**只写配置，不碰会话数据**。上面第 1 到第 4 条坑全部发生在会话层，cc-switch 一个都不处理。

| | This repo / 本仓库 | cc-switch |
|---|---|---|
| Scope / 管理范围 | Codex only / 只有 Codex | 9–12 tools / 9~12 款工具 |
| Switching / 切换方式 | Desktop icons, CLI / 桌面图标、命令行 | GUI, tray / GUI、托盘 |
| Thread tagging and grouping / 会话打标与分组 | Yes / 有 | No / 无 |
| Dual `CODEX_HOME` isolation / 双 `CODEX_HOME` 隔离 | Yes / 有 | No / 无 |
| Provider presets, proxy, usage stats / 供应商预设、代理、用量统计 | No / 无 | Yes / 有 |

**They overwrite each other.** Enabling Codex inside cc-switch rewrites `config.toml` and `auth.json`, wiping the `model_provider`, `model_catalog_json` and `[desktop] enabled-reasoning-efforts` entries this repo relies on. Pick one.

**两者会互相覆盖。** 在 cc-switch 里给 Codex 点启用，它会重写 `config.toml` 和 `auth.json`，把本仓库依赖的 `model_provider`、`model_catalog_json`、`[desktop] enabled-reasoning-efforts` 全部冲掉。选一个用，别混。

## Compatibility / 兼容性

Built and tested against `codex-cli 0.171.0-alpha.13`, `ChatGPT.app 26.1117.41037`, macOS 27.

开发和测试环境：`codex-cli 0.171.0-alpha.13`、`ChatGPT.app 26.1117.41037`、macOS 27。

The conversation layer depends directly on Codex internals — the `threads` and `thread_sections` tables in `state_5.sqlite`, and specific keys in `global-state.json`. None of these are public interfaces, so **a Codex update may break this**. When it does, the scripts typically fail loudly (missing table/column) or skip silently; they will not corrupt your data, but they will need re-adapting.

会话层直接依赖 Codex 的内部结构：`state_5.sqlite` 的 `threads` / `thread_sections` 表，以及 `global-state.json` 的特定键名。这些都不是公开接口，**Codex 升级后可能失效**。失效时脚本通常会明确报错（表或列不存在）或静默跳过，不会损坏数据，但需要重新适配。

## License

MIT

Copyright (c) 2026 Lucas
