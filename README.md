# codex-model-switch

在 OpenAI Codex（CLI + 桌面 App）里一键切换 GPT 与 DeepSeek，并把两边的对话自动分开。

> **English TL;DR** — One-click model switching for Codex CLI and the ChatGPT desktop app (GPT ⇄ DeepSeek), plus automatic tagging and grouping of conversation history by provider. macOS only. See [Pitfalls](#踩坑记录) for the non-obvious traps this repo works around.

---

## 它解决什么问题

Codex 换模型不只是改一行 `model`。实际会遇到三类麻烦：

1. **配置散落** —— 模型名、provider、模型目录、推理档位分散在 `config.toml` 的不同位置，还要跟着桌面 App 的档位白名单走。
2. **切换后对话混在一起** —— GPT 和 DeepSeek 的会话堆在同一个列表里，分不清哪个是哪个。
3. **一串不明显的坑** —— 详见[踩坑记录](#踩坑记录)。这些坑的共同点是：配置看起来完全正确，但请求仍然失败。

## 组成

| 文件 | 作用 |
|---|---|
| `scripts/switch-model.sh` | 改 `~/.codex/config.toml` 顶层键，切换模型/provider/档位，自动备份 |
| `scripts/launch-ds.sh` / `launch-gpt.sh` | 双击图标时执行：切配置 → 关 App → 修记忆 → 整理会话 → 重开 App |
| `scripts/sort-threads.py` | 按 provider 给对话打 `[DS]` / `[GPT]` 标题前缀，归入分区，重排顺序 |
| `scripts/fix-model-memory.py` | 修正桌面 App 模型选择器里存着的过期模型 ID |
| `scripts/sort-now.sh` | 不重启 App，立即整理一次 |
| `install.sh` | 安装脚本 + 生成桌面双击图标 |

## 安装

```bash
git clone <this-repo> codex-model-switch
cd codex-model-switch
bash install.sh
```

装完后还需要两步手工配置（安装脚本结尾会提示）：

1. 在 `~/.codex/config.toml` 的 `[model_providers.deepseek]` 段填 `experimental_bearer_token`
2. 如果默认 GPT 模型不是 `gpt-6.2-sol`，改 `switch-model.sh` 顶部的 `DEFAULT_GPT_MODEL`

## 使用

| 方式 | 操作 |
|---|---|
| 桌面 App | 双击 `Codex DeepSeek` / `Codex GPT`，App 自动重启到对应模型 |
| 终端 | `codex-switch ds` / `codex-switch gpt` / `codex-switch status` |
| 只整理会话 | 双击 `整理 Codex 分区` |
| 完全隔离的 DeepSeek CLI | `codex-ds`（用独立的 `~/.codex-ds` 配置目录） |

**切换后一定要新建对话。** 原因见下面的第 1 条坑。

## 工作原理

分三层，互相独立：

1. **配置层** —— `switch-model.sh` 只动 `config.toml` 的顶层键和 `[desktop]` 的档位白名单，改前自动备份。
2. **实例层** —— CLI 侧用两个 `CODEX_HOME`（`~/.codex` 和 `~/.codex-ds`），会话、登录态、模型记忆物理隔离。
3. **会话层** —— 直接读写 `~/.codex/state_5.sqlite` 的 `threads` 表，给标题加前缀、把对话挂到对应分区、重排 `section_position`。

第三层是侵入性的，会改数据库。脚本每次操作前都会备份，但仍建议先看一遍 `sort-threads.py` 再运行。

## 踩坑记录

这几条都是实测踩出来的，配置正确但行为不符合直觉：

**1. provider 绑定在会话上，不在配置上。**
一个对话第一次被使用时就把 `model_provider` 写进了自己的元数据。之后无论怎么改 `config.toml`，在这个对话里发消息都走原来的通道。所以切换模型后必须新建对话，否则会出现「配置是 DeepSeek，请求却打到 OpenAI」或者反过来的情况。

**2. 桌面 App 的模型选择器有自己的记忆。**
`~/.codex/.codex-global-state.json` 里的 `composer-recent-model-configurations-v1` 优先于 `config.toml` 的 `model`。App 恢复旧会话时还会把该会话的旧模型名插到列表最前面。曾经出现过配置写着 `deepseek-flash`、实际发出去却是 `gpt-5.6-sol` 的情况，就是这个原因。

**3. App 重启会重写 `global-state`。**
侧边栏的「自定义分区」配置存在 `sidebar-custom-sections-v3` 里。如果数据库里的分区归属和它不一致，App 重启时会把整段配置删掉。所以**不要试图只改数据库来建分区**——这条我们试过，会失效。改标题前缀才是可靠的。

**4. `section_position` 必须在分区内唯一。**
如果多批写入都从 `1000000` 开始编号，会出现多个对话位置相同，App 排序就乱了。正确的做法是每次按 `updated_at_ms` 倒序把整个分区重排一遍。

**5. `preferred_auth_method = "apikey"` + `forced_login_method = "api"` 会强制登出。**
这两个字段是给「用 OpenAI API Key 替代订阅登录」的场景准备的。加到自定义 provider 的配置里，Codex 会认为需要 API Key 登录，直接把 `auth.json` 删掉，ChatGPT 账号被登出。**不要加。**

**6. 桌面 App 不支持用环境变量切配置目录。**
`app.asar` 里有 61 处 `CODEX_HOME` 引用，但 `open -a ChatGPT --env CODEX_HOME=...` 实测无效，App 仍只读 `~/.codex`。`open -n` 也会被 Electron 单实例锁拦住。所以「两个独立 App 实例」做不到，CLI 侧的 `codex-ds` 是唯一能物理隔离的路径。

**7. 模型 ID 会下线。**
`deepseek-v4-flash` 已经失效，现用 `deepseek-flash` / `deepseek-v4-pro`。老对话的元数据里若存着旧 ID，点开会报 `The supported API model names are ...`。`sort-threads.py` 会把这类历史记录一并修正。

## 与 cc-switch 的区别

[cc-switch](https://github.com/farion1231/cc-switch) 是通用的 AI 编程工具配置管理器，能力比这个仓库强得多：GUI、托盘切换、50+ 供应商预设、本地代理、故障转移、用量统计。

但它**只写配置，不碰会话数据**。上表列出的第 1–4 条坑全部发生在会话层，cc-switch 不会处理。

| | 本仓库 | cc-switch |
|---|---|---|
| 管理范围 | 只有 Codex | 9~12 款工具 |
| 切换方式 | 双击图标 / 命令行 | GUI / 托盘 |
| 会话打标与分组 | 有 | 无 |
| 双 `CODEX_HOME` 隔离 | 有 | 无 |
| 供应商预设 / 代理 / 用量统计 | 无 | 有 |

**两者会互相覆盖。** 如果你在 cc-switch 里给 Codex 点了启用，它会重写 `config.toml` 和 `auth.json`，本仓库加的 `model_provider`、`model_catalog_json`、`[desktop] enabled-reasoning-efforts` 都会被冲掉。选一个用，别混。

## 兼容性

开发和测试环境：`codex-cli 0.171.0-alpha.13`、`ChatGPT.app 26.1117.41037`、macOS 27。

这套方案的第三层直接依赖 Codex 的内部数据结构（`state_5.sqlite` 的 `threads` / `thread_sections` 表、`global-state.json` 的键名）。这些都不是公开接口，**Codex 升级后可能失效**。失效时脚本通常会报「表/列不存在」或静默跳过，不会损坏数据，但需要重新适配。

## License

MIT
