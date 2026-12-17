# ✦ AgentPets

**无背景透明悬浮在 macOS 桌面上的 8-bit 像素小精灵，一眼看清所有 AI Agent 正在干什么、有没有卡住、是不是在等你审批或回复。**

[English](README.md) | [简体中文](README_ZH.md)

<p align="center">
  <img src="assets/demo.gif" alt="AgentPets 效果演示" width="680" />
</p>

---

## 让你的 AI 帮你安装

```text
请阅读 https://github.com/muffinman-99/AgentPets/blob/main/SETUP_FOR_AGENTS.md ，帮我安装 AgentPets。请一步一步告诉我在做什么，需要我决定的先问我。
```

任何能在你电脑上运行命令的 AI 助手都可以（Claude Code、Antigravity、Codex 等）。只会聊天的 AI 也行，它会一步步告诉你复制什么。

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
  | **等你回复** | 青色 `?` 气泡 | 睁眼轻跳 | 轻提示音 `Tink` + 通知（你切到对应 App 看过后收起，最长 15 分钟） |
  | **摸鱼中** | 漂浮 `zZ` | 闭眼完全静止 | 静默 |
  | **休眠中** | 无 | 实心灰度（不透底下文字），完全静止 | 静默 |
- **精灵与饰品工坊（Pet Studio）**：
  - 自由勾选要显示的 Agent，为每只小精灵搭配 **6 种像素饰品**（像素小皇冠、头戴耳机、头顶小嫩芽、可爱蝴蝶结、酷酷墨镜、无饰品；`CC>_` 和 `AGY>_` 自带 CLI 终端护目镜标识）与 7 种配色，支持 **小 / 中 / 大** 3 档尺寸和 **3 档背景样式**（无背景透明 / 毛玻璃半透明 / 深色胶囊底）。
- **多开会话安全聚合**：
  - 按 `session_id` / `conversationId` 分别记录会话并按优先级合并（`求审批 > 卡住 > 干活 > 思考 > 等你回复 > 空闲`），一个会话结束不会盖掉另一个正在干活或等审批的会话。
- **零位移顺手交互**：
  - 拖动（> 5pt 阈值防误触）自由摆放在桌面任意位置并自动记住坐标。
  - **鼠标悬停**：在正上方浮出状态卡片，包含当前任务和 5h / 周额度进度条（非激活窗口也生效）。
  - **单击**：弹出独立详情小窗（主精灵条 0 位移，5 秒无操作自动收起，悬停暂停倒计时，内嵌额度条）。
  - **双击**：直接把已打开的对应 App 或终端窗口拉到最前。
  - 顶部菜单栏 `✦`：装扮、尺寸、背景、置顶、只看运行中、勿扰、卡住判定、演示模式。界面支持 16 种语言，默认跟随系统，可在菜单里切换。

---

## 快速安装（macOS 14+）

需要 macOS 14+ 与 Xcode Command Line Tools（自带 `swiftc`）。

```bash
git clone https://github.com/muffinman-99/AgentPets.git
cd AgentPets
chmod +x build.sh install.sh uninstall.sh
./build.sh
./install.sh
```

- 如果不想自动修改 Claude Code / Antigravity 的 Hook 配置，可运行 `./install.sh --no-hooks`。
- 编译 Apple Silicon + Intel 通用二进制（Universal Binary）：`./build.sh --universal`。
- 干净卸载（移除应用、开机自启与 Hook）：`./uninstall.sh`。

---

## 快速安装（Windows 10/11）

需要 python.org 的 Python 3.9 以上版本。界面支持 16 种语言。

```powershell
git clone https://github.com/muffinman-99/AgentPets.git
cd AgentPets
python windows\install.py
```

说明和卸载见 [windows/README.md](windows/README.md)。让 AI 帮你装：让它按 [windows/SETUP_FOR_AGENTS.md](windows/SETUP_FOR_AGENTS.md) 操作。

## 通用状态上报协议

任意 Agent、Hook 或自定义脚本都可以用一行命令接入 AgentPets：

```bash
~/.local/bin/agent-pets-report <agent_id> <state> [任务摘要] [详情] [窗口名] [会话ID]
```

- **`agent_id`**：`claude_app`, `claude_cli`, `codex`, `agy_app`, `agy_cli`, `gemini`, `muse`, `cursor`, `windsurf`, `opencode`, `aider`
- **`state`**：`working`, `thinking`, `approval`, `stuck`, `waiting_reply`, `idle`

### 额度显示（5h / 周）

鼠标悬停在小精灵上即可看到已用比例和重置倒计时。**默认关闭**：首次启动的引导窗口（之后在菜单栏「设置引导…」）里按来源逐个开启。开启后启动时、每 5 分钟、以及悬停时（数据超过 2 分钟）更新。

| Agent | 数据来源 |
|---|---|
| Claude App / CLI | `claude -p "/usage"`（需安装并登录 Claude Code CLI） |
| Antigravity App / CLI | `agy -p "/usage"`，分 Gemini 与 Claude/GPT 两组（需安装并登录 `agy`） |
| Codex | 本地会话日志 `~/.codex/sessions` 里的 `rate_limits` 字段（用过一次才有，过期不显示） |
| Muse | 没有查询接口；让 Muse 自己把数字写进 `~/.local/share/agent-pets/quota/muse.json`（格式见 AGENTS.md），卡片显示更新时间 |
| 其他 | 暂无自动来源，可手动写入 |

手动写入（任意 Agent）：

```bash
~/.local/bin/agent-pets-report --quota <agent> <5h百分比> <周百分比> [5h重置时间] [周重置时间]
```

---

## 隐私与安全

- **无埋点、无云同步**：AgentPets 自己不发任何网络请求。额度查询默认关闭；你开启后，它才会运行官方的 `claude` / `agy` 命令（由这些 CLI 联网查询你自己的额度）或读取 Codex 本地日志。
- **不接触密钥与用户原话**：Hook 仅记录事件名、工具名和目录名，不保存聊天原话与任何凭证。详见 [SECURITY.md](SECURITY.md)。

---

## 让你的 AI Agent 直接上手二开

想加新 Agent、改 16×16 像素造型、加新饰品，或接入自定义额度/Hook？直接把 **[AGENTS.md](AGENTS.md)** 和 **[CONTRIBUTING.md](CONTRIBUTING.md)** 喂给你的任意 AI 编程助手（Claude Code、Codex、Antigravity、Cursor 等），里面写清了全部文件职责、像素调色板字符表、JSON 协议和一步步的修改配方。

---

## 开源协议

[MIT](LICENSE)
