# ✦ AgentPets

**无背景透明悬浮在 macOS 桌面上的 8-bit 像素小精灵，一眼看清所有 AI Agent 正在干什么、有没有卡住、是不是在等你审批或回复。**

[English](README.md) | [简体中文](README_ZH.md)

<p align="center">
  <img src="assets/demo.gif" alt="AgentPets 效果演示" width="680" />
</p>

---

## 为什么做 AgentPets？

同时在终端和桌面端开多个 AI Agent 时，最头疼的就是不知道谁卡在权限弹窗、谁干完活在等你回复、谁长时间没动静疑似卡住。

**AgentPets** 直接在桌面角落放一排 16×16 粗颗粒 Logo 抽象像素小精灵——**零背景底框、原生 SwiftUI 超低占用**：

- **内置 11 个主流 Agent + 首次启动自动发现**：
  - **Claude App** & **Claude CLI**（通过 `CLAUDE_CODE_ENTRYPOINT` 自动分流）
  - **Codex**
  - **Antigravity App** & **Antigravity CLI**（通过 `transcriptPath` 自动分流）
  - **Gemini CLI**
  - **Muse**
  - **Cursor**、**Windsurf**、**OpenCode**、**Aider**
- **7 种清晰像素状态**：
  | 状态 | 像素气泡 | 小精灵动作 | 提醒方式 |
  |---|---|---|---|
  | **干活中** | 绿色像素小键盘 | 欢快节拍跳动 | 静默 |
  | **思考中** | 白色 `...` 气泡 | 轻柔起伏 | 静默 |
  | **求审批!** | 闪烁红 `!` 气泡 | 剧烈跳动 + 红光晕 | 自动拉到最顶层 + 提示音 + 系统通知 |
  | **卡住了** | 蓝色大汗滴 | 微微发抖 + 黄光晕 | 自动拉到最顶层 + 提示音 + 系统通知 |
  | **等你回复** | 青色 `?` 气泡 | 睁眼轻跳 | 轻提示音 `Tink` + 通知（15 分钟后转空闲） |
  | **摸鱼中** | 漂浮 `zZ` | 闭眼完全静止 | 静默 |
  | **休眠中** | 无 | 半透明完全静止 | 静默 |
- **精灵与饰品工坊（Pet Studio）**：
  - 自由勾选要显示的 Agent，为每只小精灵搭配 **7 种像素饰品**（终端护目镜 `>_`、像素小皇冠、头戴耳机、头顶小嫩芽、可爱蝴蝶结、酷酷墨镜、无饰品）和配色主题，并支持 **小 / 中 / 大** 3 档尺寸。
- **多开会话安全聚合**：
  - 按 `session_id` / `conversationId` 分别记录会话并按优先级合并（`求审批 > 卡住 > 干活 > 思考 > 等你回复 > 空闲`），一个会话结束不会盖掉另一个正在干活或等审批的会话。
- **顺手交互**：
  - 拖动小精灵可自由摆放在桌面任意位置（自动记住坐标）。
  - **单击**展开紧凑详情小窗（5 秒无操作自动收起，鼠标悬停暂停倒计时）。
  - **双击**直接跳转激活对应的 App 或终端窗口。
  - 顶部菜单栏 `✦` 快捷控制：置顶/贴桌面底层切换、仅显示活跃精灵、静音勿扰、卡住阈值、演示模式、打开精灵工坊。

---

## 快速安装（macOS 14+）

需要 macOS 14+ 与 Xcode Command Line Tools（自带 `swiftc`）。

```bash
git clone https://github.com/<your-username>/AgentPets.git
cd AgentPets
chmod +x build.sh install.sh uninstall.sh
./build.sh
./install.sh
```

- 如果不想自动修改 Claude Code / Antigravity 的 Hook 配置，可运行 `./install.sh --no-hooks`。
- 编译 Apple Silicon + Intel 通用二进制（Universal Binary）：`./build.sh --universal`。
- 干净卸载（移除应用、开机自启与 Hook）：`./uninstall.sh`。

---

## 通用状态上报协议

任意 Agent、Hook 或自定义脚本都可以用一行命令接入 AgentPets：

```bash
~/.local/bin/agent-pets-report <agent_id> <state> [任务摘要] [详情] [窗口名] [会话ID]
```

- **`agent_id`**：`claude_app`, `claude_cli`, `codex`, `agy_app`, `agy_cli`, `gemini`, `muse`, `cursor`, `windsurf`, `opencode`, `aider`
- **`state`**：`working`, `thinking`, `approval`, `stuck`, `waiting_reply`, `idle`

### 可选 5h / 周额度悬停进度条

AgentPets 本体始终坚持 **100% 纯本地、零联网、不碰凭证**。你可以按需接入 5 小时与周额度，鼠标悬停在对应小精灵上方时自动浮出迷你进度条：

#### 1. Claude（App & CLI）— 官方 `statusLine` 全自动同步
Claude Code 官方 `statusLine` 会直接把 `rate_limits`（5h 与 7d 用量）JSON 传给本地命令，一键开启（不会覆盖你已有的自定义 `statusLine`）：

```bash
python3 scripts/install-hooks.py --with-claude-quota
```

或手动在 `~/.claude/settings.json` 中添加：
```json
"statusLine": {
  "type": "command",
  "command": "~/.local/bin/agent-pets-report --claude-statusline"
}
```

#### 2. 其他 Agent（Antigravity、Codex、Gemini CLI、Cursor、Muse 等）
可通过任意本地脚本或外部额度工具写入（Antigravity 与 Gemini CLI 额度池彼此独立）：

```bash
~/.local/bin/agent-pets-report --quota <agent> <5h百分比> <周百分比> [5h重置时间] [周重置时间]

# 示例：
~/.local/bin/agent-pets-report --quota claude 42 68 "2h 15m" "3d"
~/.local/bin/agent-pets-report --quota agy 25 50 "3h 10m" "4d"
~/.local/bin/agent-pets-report --quota gemini 15 30 "4h" "5d"
```

额度文件保存在 `~/.local/share/agent-pets/quota/<agent>.json`（`claude.json` 由 `Claude` 和 `CC>_` 共用；`agy.json` 由 `AGY` 和 `AGY>_` 共用；`gemini.json` 独立）。

---

## 隐私与安全

- **100% 纯本地运行**：零联网请求、零埋点、零云端同步。
- **不接触密钥与完整对话**：Hook 仅读取事件名、工具名和首行简短摘要。详见 [SECURITY.md](SECURITY.md)。

---

## 开源协议

[MIT](LICENSE)
