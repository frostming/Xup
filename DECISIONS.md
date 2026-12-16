# 产品决策记录

- 2026-11-04 Sparkle 应用：Xup 直接解析 appcast、下载 zip/dmg、校验签名后原地替换，必要时请求管理员权限；失败时提示。
- 2026-11-04 形态：纯菜单栏应用（LSUIElement），不占 Dock；主窗口从菜单栏"打开 Xup"进入。
- 2026-11-04 定时检测默认只通知，不自动更新；设置里可开启自动更新。
- 2026-11-04 关注列表：每个来源只检查/更新用户勾选的软件；关注集合为空的来源不检查。应用来源沿用"添加应用"。
- 2026-11-04 新增来源：Skills（Vercel skills CLI）与插件（Claude Code / Codex 插件），作为两个侧栏分区。
- 2026-11-04 v1 不做：下载百分比、停止按钮。
- 2026-11-04 用户再次确认：Homebrew / npm / uv 一律白名单（界面称"关注"），不勾选的不检测、不更新；无勾选的来源整体跳过（不跑 brew update）。
- 2026-11-04 自更新型应用：自动识别 electron-updater；其余可手动配置来源（GitHub Releases / Tauri JSON / latest-mac.yml / appcast）；都没有时提供"启动应用"让其自更新。
- 2026-11-04 部署目标改为 macOS 26，使系统启用 Liquid Glass 新设计（SwiftPM 会把部署目标写入 SDK 字段）。
- 2026-11-04 v1.1 立项：electron-updater blockmap 增量下载（见 docs/ROADMAP-v1.1-blockmap.md）；v1 维持整包。
- 2026-11-04 v1.1 增加：Agent 友好接口（config.json + JSON Schema + `xup` CLI（--json）+ SKILL.md；MCP 可选 v1.2），见 docs/ROADMAP-v1.1-agent-interface.md。
- 2026-11-04 v1.1 交付（1.1.0）：blockmap 增量下载 + Agent 接口（config.json/schema/热加载、`xup` CLI、SKILL.md）。CLI 目标名 xup-cli、二进制放 Contents/Helpers/xup（避免与 Xup 大小写冲突）。
- 2026-11-04 新增功能：更新历史（history.jsonl，最多 2000 条；主窗口"更新历史"视图、菜单栏面板摘要、`xup history` CLI）。
- 2026-11-04 新增需求：每条目可配更新方式——手动（默认）/ 空闲时自动（无键鼠输入 ≥ N 分钟，默认 5）；应用多一个"自动下载，手动重启"（后台下载校验暂存，用户点"安装并重启"才替换；可选子开关：空闲且应用未运行时自动安装）。全局"自动更新"开关改为"新关注条目的默认更新方式"。
- 2026-11-04 IA 调整：主页面显示所有关注条目及当前版本（默认不隐藏"最新"），工具栏加"全部 | 仅可更新"筛选；每个来源分区加"已关注 | 已安装"分段，"已安装"即原设置 › 软件 的勾选清单；设置 › 应用 列表移除（应用管理全在主界面）；设置窗口只保留"通用"一页（Agents 规则作为其中一节）。
- 2026-11-19 Agents 规则修正：内置 Codex 补上 `codex update`（之前未配置，显示"未知安装方式"无法更新）。agents.json 是首次启动时复制的，内置规则后续的修正进不去，因此加载时对内置已有的 binary 用内置值补上用户没写的字段（用户写了的不动、自定义 agent 原样、删掉的内置 agent 不加回）；`"updateCommand": []` 表示明确不要更新命令。安装方式判断顺序改为 Cellar/Caskroom → node_modules 等 → uv → 其余 /homebrew/，使 Homebrew 的 node 装的全局 npm 包（/opt/homebrew/lib/node_modules）归 npm 而非 brew。
- 2026-11-19 内置 Antigravity CLI（`agy`）：原生二进制，没有 npm 包，所以 AgentSpec 新增 `githubRepo`（owner/repo），没有 `npmPackage` 时用该仓库 latest release 的 tag 当最新版本；更新命令 `agy update`。之后新增的内置 agent 也要进入已有的 agents.json：UserDefaults `seenBuiltinAgents` 记录已经写进过文件的内置 binary（没有记录的旧文件按最初 7 个算已见），加载时把没见过、且文件里没有同名 binary 的内置 agent 追加到文件末尾一次，之后用户删掉不再加回。agents.json 路径改为与 config.json 同目录（由 ConfigStore 的 url 推出），否则用临时 config 的测试会读写真实的 agents.json。
- 2026-11-19 Xup 不允许处于隐藏状态：菜单栏 App 没有 Dock 图标、不在 ⌘Tab 里，被隐藏后用户无法取消隐藏，且隐藏时 MenuBarExtra 面板点了不显示。启动完成时与 didHide 时若 `NSApp.isHidden` 则 `unhideWithoutActivation()`（`open -j` 直接以隐藏状态启动、不发 didHide，所以启动时要单独检查）。CLI 自动拉起改为 `open -g`（去掉 `-j`）。
