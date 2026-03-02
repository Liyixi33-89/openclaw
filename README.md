# OpenClaw 本地部署指南（Ollama + gpt-oss:120b-cloud）

> 本文档记录了在 Windows 环境下，通过 Ollama 代理内部模型 `gpt-oss:120b-cloud`，成功配置并运行 OpenClaw AI Agent 框架的完整过程。

## 📋 目录

- [环境要求](#环境要求)
- [架构概览](#架构概览)
- [配置步骤](#配置步骤)
  - [1. 创建环境变量文件 .env](#1-创建环境变量文件-env)
  - [2. 创建主配置文件 openclaw.json](#2-创建主配置文件-openclawjson)
  - [3. 安装项目依赖](#3-安装项目依赖)
  - [4. 编译项目](#4-编译项目)
- [启动项目](#启动项目)
  - [方式一：使用启动脚本（推荐）](#方式一使用启动脚本推荐)
  - [方式二：手动启动](#方式二手动启动)
  - [方式三：使用 openclaw CLI 命令](#方式三使用-openclaw-cli-命令)
  - [方式四：单次 Agent 对话](#方式四单次-agent-对话)
- [验证结果](#验证结果)
- [权限配置（最高控制权限）](#权限配置最高控制权限)
- [Exec 权限踩坑全记录](#exec-权限踩坑全记录)
  - [问题一：group:openclaw 不包含 exec 等核心工具](#问题一groupopenclaw-不包含-exec-等核心工具)
  - [问题二：exec.security 默认为 deny](#问题二execsecurity-默认为-deny)
  - [问题三：模型自行降级安全级别导致 allowlist miss](#问题三模型自行降级安全级别导致-allowlist-miss)
  - [问题四：旧会话上下文污染](#问题四旧会话上下文污染)
- [注册全局 CLI 命令（npm link）](#注册全局-cli-命令npm-link)
- [常见问题与解决方案](#常见问题与解决方案)
- [Agent 运行时工具调用错误排查](#agent-运行时工具调用错误排查)
  - [问题八：read failed: ENOENT](#问题八read-failed-enoent-no-such-file-or-directory)
  - [问题九：exec failed: exec host not allowed](#问题九exec-failed-exec-host-not-allowed-requested-sandbox)
  - [问题十：web_fetch failed: fetch failed](#问题十web_fetch-failed-fetch-failed)
- [Ollama 云端模型 API 错误排查](#ollama-云端模型-api-错误排查)
  - [问题十一：Ollama API error 500](#问题十一ollama-api-error-500-internal-server-error)
  - [问题十二：stream ended without a final response](#问题十二ollama-api-stream-ended-without-a-final-response)
- [问题排查速查表](#问题排查速查表)
- [项目文件清单](#项目文件清单)

---

## 环境要求

| 依赖         | 版本要求                | 实际使用版本                                 |
| ------------ | ----------------------- | -------------------------------------------- |
| **Node.js**  | ≥ 18.x                  | v22.12.0                                     |
| **pnpm**     | ≥ 8.x                   | 10.23.0                                      |
| **Ollama**   | 最新版                  | 本地运行于 `http://127.0.0.1:11434`          |
| **模型**     | —                       | `gpt-oss:120b-cloud`（通过 Ollama 云端代理） |
| **操作系统** | Windows / macOS / Linux | Windows 11                                   |

---

## 架构概览

```
┌─────────────┐     WebSocket      ┌──────────────────┐     HTTP API     ┌──────────────────┐
│   TUI 终端   │ ◀──────────────▶  │  Gateway 服务     │ ◀────────────▶  │  Ollama 本地服务   │
│  (客户端)    │   ws://127.0.0.1  │  :18789           │                 │  :11434           │
└─────────────┘      :18789        │                    │                 │                    │
                                   │  ├─ Agent 引擎     │                 │  gpt-oss:120b-cloud│
                                   │  ├─ 工具系统       │                 │  (云端代理模型)     │
                                   │  ├─ Canvas 画布    │                 └──────────────────┘
                                   │  └─ Browser 控制   │
                                   │     :18791         │
                                   └──────────────────┘
```

**关键流程**：TUI（终端界面）→ WebSocket → Gateway（服务端）→ Ollama API → gpt-oss:120b-cloud 模型

---

## 配置步骤

### 1. 创建环境变量文件 `.env`

在项目根目录下创建 `.env` 文件：

```env
# OpenClaw 本地 Ollama 配置
# Gateway 认证 Token
OPENCLAW_GATEWAY_TOKEN=local-dev-token-2025

# Ollama 本地模型（任意非空值即可，Ollama 不需要真正的 API Key）
OLLAMA_API_KEY=ollama-local
```

> ⚠️ **注意**：`OLLAMA_API_KEY` 只是一个占位值，Ollama 本地服务不需要真正的 API Key，但 OpenClaw 框架要求该环境变量非空。

### 2. 创建主配置文件 `openclaw.json`

在用户目录下创建配置文件 `~/.openclaw/openclaw.json`（Windows 路径：`C:\Users\<用户名>\.openclaw\openclaw.json`）：

```json
{
  "gateway": {
    "mode": "local"
  },
  "agents": {
    "defaults": {
      "model": {
        "primary": "ollama/gpt-oss:120b-cloud"
      }
    }
  },
  "tools": {
    "exec": {
      "host": "gateway"
    }
  }
}
```

**配置说明**：

| 字段                            | 说明                                                           |
| ------------------------------- | -------------------------------------------------------------- |
| `gateway.mode`                  | 设为 `"local"` 以启用本地模式（必须，否则 Gateway 启动会报错） |
| `agents.defaults.model.primary` | 默认使用的模型，格式为 `ollama/<模型名>`                       |
| `tools.exec.host`               | 设为 `"gateway"` 允许 Agent 在 Gateway 主机上执行命令          |

> 如果不创建此目录，可通过 PowerShell 命令创建：
>
> ```powershell
> New-Item -ItemType Directory -Force -Path "$env:USERPROFILE\.openclaw"
> ```

### 3. 安装项目依赖

```powershell
pnpm install --ignore-scripts
```

> 使用 `--ignore-scripts` 跳过 postinstall 脚本，避免 Windows 环境下 bash 脚本兼容性问题。

### 4. 编译项目

#### 4.1 创建 a2ui 占位文件（Windows 专用）

由于 `pnpm build` 在 Windows 下会调用 bash 脚本 `bundle-a2ui.sh`，而 Git Bash 的 PATH 中可能找不到 `node`，需要先创建占位文件绕过：

```powershell
New-Item -ItemType Directory -Force -Path "src\canvas-host\a2ui" | Out-Null
"// placeholder a2ui bundle" | Set-Content "src\canvas-host\a2ui\a2ui.bundle.js"
```

#### 4.2 编译 TypeScript

```powershell
pnpm exec tsdown --no-clean
```

预期输出：

```
✓ 301 files built in XXXms
```

> ⚠️ **不要**直接使用 `pnpm build`，因为它包含一个 bash 脚本步骤，在 Windows 上会因为 PATH 问题找不到 `node` 而失败。

---

## 注册全局 CLI 命令（npm link）

项目的 `package.json` 中定义了 `bin` 字段：

```json
"bin": {
  "openclaw": "openclaw.mjs"
}
```

但默认情况下，这只是**声明**了 `openclaw` 命令指向 `openclaw.mjs`，并不会自动注册为系统全局命令。要让 `openclaw` 在任意路径下可用，需要执行 `npm link`。

### 执行 npm link

在项目根目录运行：

```powershell
npm link
```

预期输出：

```
added 1 package, and audited 3 packages in Xs
found 0 vulnerabilities
```

### 验证

```powershell
openclaw --version
# 预期输出: 2026.2.27
```

### 原理说明

`npm link` 会在全局 Node.js 目录（如 `E:\nodejs` 或 `C:\Program Files\nodejs`）中创建一个指向当前项目的**符号链接**，使得系统 PATH 能找到 `openclaw` 命令。

| 操作                     | 说明                                           |
| ------------------------ | ---------------------------------------------- |
| `npm link`               | 在全局目录创建符号链接，注册 `openclaw` 命令   |
| `npm unlink -g openclaw` | 移除全局链接（如需卸载）                       |
| `npm ls -g --depth=0`    | 查看全局已安装的包，确认 openclaw 是否在列表中 |

> ⚠️ **注意事项**：
>
> - Windows 上创建符号链接可能需要**管理员权限**或已开启**开发者模式**。
> - 如果不执行 `npm link`，仍可通过 `node openclaw.mjs <command>` 或启动脚本来使用，只是无法直接使用 `openclaw` 全局命令。
> - 执行 `npm link` 后，如果项目路径发生变化，需要重新执行一次。

---

## 启动项目

### 方式一：使用启动脚本（推荐）

项目提供了两个 PowerShell 快速启动脚本：

**终端 1 — 启动 Gateway 服务：**

```powershell
.\start-gateway.ps1
```

**终端 2 — 启动 TUI 终端界面：**

```powershell
.\start-tui.ps1
```

> ⚠️ 如果 PowerShell 提示脚本执行策略限制，先运行一次：
>
> ```powershell
> Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
> ```

**终止所有服务：**

当需要停止 Gateway 和 TUI 时，运行：

```powershell
.\stop-services.ps1
```

脚本会自动查找并终止所有 OpenClaw 相关的 `node` 进程（包括 Gateway 和 TUI），并输出每个进程的终止状态。

### 方式二：手动启动

**终端 1 — 启动 Gateway：**

```powershell
$env:OLLAMA_API_KEY = "ollama-local"
$env:OPENCLAW_GATEWAY_TOKEN = "local-dev-token-2025"
$env:OPENCLAW_SKIP_CHANNELS = "1"
node openclaw.mjs gateway
```

**终端 2 — 启动 TUI：**

```powershell
$env:OPENCLAW_GATEWAY_TOKEN = "local-dev-token-2025"
node openclaw.mjs tui --token local-dev-token-2025
```

### 方式三：使用 openclaw CLI 命令

> 前提：已执行过 `npm link`，将 `openclaw` 注册为全局命令（详见 [注册全局 CLI 命令](#注册全局-cli-命令npm-link)）。

执行 `npm link` 后，可以在**任意路径**下直接使用 `openclaw` 命令，无需手动设置环境变量（需要在 `.env` 文件中已配置好）：

**终端 1 — 启动 Gateway：**

```powershell
openclaw gateway --port 18789 --verbose
```

**终端 2 — 启动 TUI：**

```powershell
openclaw tui --token local-dev-token-2025
```

**其他常用 CLI 命令：**

```powershell
# 查看版本
openclaw --version

# 初始化安装
openclaw onboard --install-daemon

# 与 Agent 对话
openclaw agent --message "Ship checklist" --thinking high

# 发送消息
openclaw message send --to +1234567890 --message "Hello from OpenClaw"
```

### 方式四：单次 Agent 对话

无需启动 Gateway，直接以 `--local` 模式运行：

```powershell
$env:OLLAMA_API_KEY = "ollama-local"
$env:OPENCLAW_GATEWAY_TOKEN = "local-dev-token-2025"
node openclaw.mjs agent --local --to "+10000000000" -m "你的问题" --json
```

---

## 验证结果

### Gateway 启动成功标志

```
[gateway] agent model: ollama/gpt-oss:120b-cloud      ← 模型识别成功
[gateway] listening on ws://127.0.0.1:18789            ← WebSocket 服务已启动
[browser/server] Browser control listening on http://127.0.0.1:18791/
[heartbeat] started                                     ← 心跳正常
[canvas] host mounted                                   ← Canvas 已挂载
```

### Agent 对话测试结果

```json
{
  "payloads": [
    {
      "text": "I'm online and ready.",
      "mediaUrl": null
    }
  ],
  "meta": {
    "durationMs": 7884,
    "agentMeta": {
      "provider": "ollama",
      "model": "gpt-oss:120b-cloud",
      "usage": {
        "input": 10377,
        "output": 156,
        "total": 10533
      }
    }
  }
}
```

| 指标       | 结果                                                                                   |
| ---------- | -------------------------------------------------------------------------------------- |
| 模型提供商 | `ollama` ✅                                                                            |
| 模型名称   | `gpt-oss:120b-cloud` ✅                                                                |
| 响应耗时   | 7.88 秒 ✅                                                                             |
| Token 使用 | 输入 10,377 / 输出 156 / 总计 10,533 ✅                                                |
| 已注册工具 | `web_search`、`web_fetch`、`memory_search`、`read`、`write`、`exec`、`subagents` 等 ✅ |

---

## 权限配置（最高控制权限）

默认配置下，Agent 的部分工具会受到沙箱隔离和权限限制（如 `exec`、`write` 等）。如果你希望 Agent 拥有**完全不受限制的最高控制权限**，可以按以下方式更新配置。

### 更新 `openclaw.json`

将 `~/.openclaw/openclaw.json` 更新为以下内容：

```json
{
  "gateway": {
    "mode": "local"
  },
  "agents": {
    "defaults": {
      "model": {
        "primary": "ollama/gpt-oss:120b-cloud"
      },
      "sandbox": {
        "mode": "off"
      }
    },
    "list": [
      {
        "id": "main",
        "default": true,
        "workspace": "~/.openclaw/workspace",
        "sandbox": {
          "mode": "off"
        },
        "tools": {
          "exec": {
            "host": "gateway",
            "security": "full",
            "ask": "off"
          }
        }
      }
    ]
  },
  "tools": {
    "allow": ["group:openclaw", "group:fs", "group:runtime"],
    "deny": [],
    "exec": {
      "host": "gateway",
      "security": "full",
      "ask": "off"
    },
    "elevated": {
      "enabled": true
    }
  }
}
```

### 配置项说明

| 配置项                         | 值                                                | 作用                                                             |
| ------------------------------ | ------------------------------------------------- | ---------------------------------------------------------------- |
| `agents.defaults.sandbox.mode` | `"off"`                                           | 全局默认关闭沙箱，Agent 直接在主机上运行                         |
| `agents.list[0].sandbox.mode`  | `"off"`                                           | main Agent 明确关闭沙箱隔离                                      |
| `agents.list[0].tools.exec`    | `{host, security, ask}`                           | Agent 级别的 exec 权限配置（覆盖全局默认值）                     |
| `tools.allow`                  | `["group:openclaw", "group:fs", "group:runtime"]` | 允许所有内置工具组 **+ 文件系统工具 + 运行时工具**（见下方说明） |
| `tools.deny`                   | `[]`                                              | 不拒绝任何工具                                                   |
| `tools.exec.host`              | `"gateway"`                                       | 命令直接在本地 Gateway 主机上执行（无需 sandbox）                |
| `tools.exec.security`          | `"full"`                                          | **关键！** 允许执行所有命令（默认为 `deny`，会阻止一切命令执行） |
| `tools.exec.ask`               | `"off"`                                           | 不弹出确认询问，直接执行                                         |
| `tools.elevated.enabled`       | `true`                                            | 启用提权模式，允许执行需要提升权限的操作                         |

### 工具组权限层级

> ⚠️ **重要发现**：`group:openclaw` **并非**包含所有内置工具。源码中只有设置了 `includeInOpenClawGroup: true` 的工具才属于 `group:openclaw`。`exec`、`read`、`write`、`edit`、`apply_patch`、`process` 等核心工具**不在**此组中，必须额外添加 `group:fs` 和 `group:runtime`。

```
配置: ["group:openclaw", "group:fs", "group:runtime"]

group:openclaw    → web_search, web_fetch, browser, canvas, sessions_*, memory_*, cron, gateway, message, nodes 等
group:fs          → read, write, edit, apply_patch          ← 必须单独添加！
group:runtime     → exec, process                           ← 必须单独添加！
```

如果只写 `["group:openclaw"]`，Agent 将**无法使用** `exec`、`read`、`write` 等核心工具。

### 生效方式

修改配置后需要**重启 Gateway 服务**才能生效：

```powershell
# 终止现有 Gateway 进程
Get-Process -Name node -ErrorAction SilentlyContinue | Where-Object { $_.CommandLine -like '*gateway*' } | Stop-Process -Force

# 重新启动 Gateway
.\start-gateway.ps1
```

> ⚠️ **安全警告**：最高控制权限意味着 Agent 可以在主机上执行任意命令、读写任意文件。请仅在**受信任的本地开发环境**中使用此配置，切勿用于生产环境。

---

## Exec 权限踩坑全记录

在配置 Agent 的 `exec`（系统命令执行）权限过程中，我们遇到了多个层层递进的问题。以下是完整的踩坑记录和解决方案。

### 问题一：`group:openclaw` 不包含 exec 等核心工具

**现象**：配置了 `tools.allow: ["group:openclaw"]` 后，TUI 中的 Agent 仍然说"我没有 exec 权限"，无法执行任何系统命令。

**根本原因**：在源码 `src/agents/tool-catalog.ts` 中，`group:openclaw` 的构建逻辑是：

```typescript
const openclawTools = CORE_TOOL_DEFINITIONS.filter(
  (tool) => tool.includeInOpenClawGroup,
).map((tool) => tool.id);
```

只有设置了 `includeInOpenClawGroup: true` 的工具才会被收入 `group:openclaw`。而 `exec`、`read`、`write`、`edit`、`apply_patch`、`process` 这些核心工具**没有设置**这个标记，因此不在 `group:openclaw` 中。

| 工具          | `includeInOpenClawGroup` | 属于 `group:openclaw`？ |
| ------------- | ------------------------ | ----------------------- |
| `exec`        | ❌ 未设置                | **否**                  |
| `process`     | ❌ 未设置                | **否**                  |
| `read`        | ❌ 未设置                | **否**                  |
| `write`       | ❌ 未设置                | **否**                  |
| `edit`        | ❌ 未设置                | **否**                  |
| `apply_patch` | ❌ 未设置                | **否**                  |
| `web_search`  | ✅ `true`                | 是                      |
| `browser`     | ✅ `true`                | 是                      |

**解决方案**：在 `tools.allow` 中额外添加 `group:fs` 和 `group:runtime`：

```json
"tools": {
    "allow": ["group:openclaw", "group:fs", "group:runtime"]
}
```

---

### 问题二：`exec.security` 默认为 `deny`

**现象**：添加了正确的工具组后，exec 工具已注册，模型也尝试调用了，但返回错误：

```
exec host not allowed (requested gateway; configure tools.exec.host=sandbox to allow)
```

以及：

```
sandbox runtime is unavailable
```

**根本原因**：在 `src/agents/bash-tools.exec.ts` 中，当 `exec.host = "gateway"` 时，**默认 `exec.security = "deny"`**（始终阻止所有命令执行）。仅设置 `host: "gateway"` 是不够的。

**解决方案**：必须同时设置 `security` 和 `ask` 字段：

```json
"tools": {
    "exec": {
        "host": "gateway",
        "security": "full",
        "ask": "off"
    }
}
```

| 配置项          | 默认值                   | 需要设为  | 作用                      |
| --------------- | ------------------------ | --------- | ------------------------- |
| `exec.host`     | `sandbox`                | `gateway` | 在 Gateway 主机上执行命令 |
| `exec.security` | `deny`（gateway 模式下） | `full`    | 允许执行所有命令          |
| `exec.ask`      | `on-miss`                | `off`     | 不弹出确认询问，直接执行  |

---

### 问题三：模型自行降级安全级别导致 `allowlist miss`

**现象**：配置已完全正确（`security: "full"`），Gateway 重启后，模型调用 exec 仍然失败，返回：

```
exec denied: allowlist miss
```

**根本原因**：这是一个**源码层面的设计问题**。exec 工具的 schema 中暴露了 `security` 参数给模型，模型在调用时"出于安全意识"自作主张传了 `security: "allowlist"` 参数。

源码中原来的合并逻辑（`src/agents/bash-tools.exec.ts`）：

```typescript
// 原代码：取更严格的安全级别
let security = minSecurity(
  configuredSecurity,
  requestedSecurity ?? configuredSecurity,
);
```

`minSecurity("full", "allowlist")` = `"allowlist"`，导致管理员配置的 `full` 被模型降级为 `allowlist`。

**完整因果链**：

```
配置: security=full ✅
   ↓
模型传入: security=allowlist ⚠️
   ↓
minSecurity(full, allowlist) = allowlist ❌
   ↓
Windows 上 mkdir && npm 命令无法通过 allowlist 校验
   ↓
exec denied: allowlist miss
```

**修复方案**：修改了两个源码文件：

1. **`src/infra/exec-approvals.ts`** — 新增 `maxSecurity` 函数：

```typescript
export function maxSecurity(a: ExecSecurity, b: ExecSecurity): ExecSecurity {
  const order: Record<ExecSecurity, number> = {
    deny: 0,
    allowlist: 1,
    full: 2,
  };
  return order[a] >= order[b] ? a : b;
}
```

2. **`src/agents/bash-tools.exec.ts`** — 修改 security 合并逻辑：

```typescript
// 修改后：使用配置值作为地板（floor），模型只能升级不能降级
let security = requestedSecurity
  ? maxSecurity(configuredSecurity, requestedSecurity)
  : configuredSecurity;
```

**修改效果**：

| 配置值      | 模型传入    | 原结果 (`minSecurity`) | 修复后 (`maxSecurity`) |
| ----------- | ----------- | ---------------------- | ---------------------- |
| `full`      | `allowlist` | ❌ `allowlist`         | ✅ `full`              |
| `full`      | `deny`      | ❌ `deny`              | ✅ `full`              |
| `full`      | 不传        | ✅ `full`              | ✅ `full`              |
| `allowlist` | `full`      | ✅ `allowlist`         | `full`                 |

---

### 问题四：旧会话上下文污染

**现象**：配置已修复、Gateway 已重启，但在 TUI 中 Agent 依然回复"我没有 exec 权限"，甚至不尝试调用 exec 工具。

**根本原因**：这不是配置问题，而是**模型的行为特征**。在之前的会话中，exec 工具连续失败了 3 次，失败记录作为"上下文"保留在会话历史中。模型基于这些历史"学会"了自己没有权限，后续即使配置已修复，模型读取的是同一个会话的历史记录，继续"以为"自己没有权限。

**解决方案**：在 TUI 中执行 `/new` 或 `/reset` 创建新会话，清除旧的失败历史。新会话中模型不再有"我没有权限"的错误上下文，会正常尝试调用 exec 工具。

---

### 补充：`--dev` 模式使用不同的配置和端口

**现象**：使用 `node scripts/run-node.mjs --dev gateway` 启动后，Gateway 监听在端口 **19001** 而非 18789，且模型显示为 `anthropic/claude-opus-4-6` 而非配置的 `ollama/gpt-oss:120b-cloud`。

**原因**：`--dev` 模式读取的是 `~/.openclaw-dev/openclaw.json`（而非 `~/.openclaw/openclaw.json`），使用不同的端口和配置。

**解决方案**：本地部署时，始终使用**非 dev 模式**启动：

```powershell
# 正确的启动方式（正式模式，端口 18789）
node scripts/run-node.mjs gateway

# ❌ 不要使用 --dev（开发模式，端口 19001，读取不同配置）
node scripts/run-node.mjs --dev gateway
```

---

## 常见问题与解决方案

### 1. Gateway 启动报错：`gateway.mode` 未配置

**错误信息**：

```
Error: gateway.mode must be set to "local" or pass --allow-unconfigured
```

**解决方案**：确保 `~/.openclaw/openclaw.json` 中包含 `"gateway": { "mode": "local" }`。

---

### 2. `pnpm build` 失败：bash 脚本找不到 `node`

**错误信息**：

```
/usr/bin/env: 'node': No such file or directory
```

**原因**：Windows 上 Git Bash 的 PATH 未包含 Node.js 安装路径。

**解决方案**：

1. 创建 a2ui 占位文件（见 [4.1 节](#41-创建-a2ui-占位文件windows-专用)）
2. 使用 `pnpm exec tsdown --no-clean` 代替 `pnpm build`

---

### 3. TUI 显示 `not connected to gateway`

**原因**：Gateway 未启动，或 TUI 使用的 token 与 Gateway 不匹配。

**解决方案**：

1. 确认 Gateway 已启动并监听 `ws://127.0.0.1:18789`
2. 确认 TUI 启动时传入了正确的 token：`--token local-dev-token-2025`

---

### 4. 工具调用报错：`write failed: Missing required parameter: content`

**原因**：模型生成的工具调用参数不完整，属于 `gpt-oss:120b-cloud` 模型的能力限制。

**解决方案**：

- 重试即可，通常第二次调用会成功
- 或考虑使用工具调用能力更强的模型

---

### 5. 工具执行报错：`exec host not allowed`

**错误信息**：

```
exec failed: exec host not allowed (requested gateway; configure tools.exec.host=sandbox to allow)
```

**解决方案**：在 `~/.openclaw/openclaw.json` 中添加完整的 exec 配置（仅设置 `host` 不够，还需要 `security` 和 `ask`）：

```json
{
  "tools": {
    "exec": {
      "host": "gateway",
      "security": "full",
      "ask": "off"
    }
  }
}
```

---

### 6. 端口 18789 已被占用

**原因**：之前的 Gateway 进程未正常退出。

**解决方案**：

```powershell
# 查找占用端口的进程
netstat -ano | findstr "18789"

# 终止进程（替换为实际 PID）
Stop-Process -Id <PID> -Force
```

---

### 7. `openclaw` 命令找不到：`'openclaw' is not recognized`

**错误信息**：

```
openclaw : The term 'openclaw' is not recognized as the name of a cmdlet, function, script file, or operable program.
```

**原因**：`openclaw` CLI 命令没有注册到系统 PATH 中。虽然 `package.json` 中定义了 `"bin": { "openclaw": "openclaw.mjs" }`，但这只是声明，必须通过 `npm link` 或 `npm install -g` 创建全局符号链接后才能使用。

**解决方案**：

```powershell
# 在项目根目录执行
npm link

# 验证
openclaw --version
# 预期输出: 2026.2.27
```

**替代方案**：如果不想全局注册，也可以直接使用 `node openclaw.mjs` 代替所有 `openclaw` 命令：

```powershell
# 用 node openclaw.mjs 替代 openclaw
node openclaw.mjs gateway --port 18789 --verbose
node openclaw.mjs tui --token local-dev-token-2025
```

---

## Agent 运行时工具调用错误排查

在 TUI 中与 Agent 对话时，Gateway 日志中可能出现以下 `[tools] xxx failed` 错误。这些是**工具调用层面的运行时错误**，不会导致 Gateway 或 TUI 崩溃，Agent 会继续运行，只是对应的工具功能不可用。

### 问题八：`read failed: ENOENT: no such file or directory`

**错误日志**：

```
15:10:57 [tools] read failed: ENOENT: no such file or directory, access 'C:\home\Desktop\2025\openclaw\openclaw\skills\weather\SKILL.md'
```

**如何发现的**：在 TUI 中与 Agent 对话时，Gateway 控制台输出了 `[tools] read failed` 错误日志。注意到错误路径是 `C:\home\Desktop\...`，而实际用户目录应该是 `C:\Users\v_liyixili\Desktop\...`。

**根本原因**：这是 AI 模型的**"幻觉"问题**。Agent 在调用 `read` 工具时，自动生成了一个错误的文件路径——把 `C:\Users\v_liyixili` 猜成了 `C:\home`。模型并不知道真实的用户目录路径，只是根据对话上下文猜测。

**严重程度**：🟢 低 — Agent 无法读取到 skills 配置文件，但不影响整体系统运行。

**解决方案**：

- **无需特别处理**，模型在下一次对话中可能会生成正确路径
- 可以在对话中明确告知 Agent 正确的工作目录路径（如 `C:\Users\v_liyixili\Desktop\2025\openclaw\openclaw`）
- 也可以在 Agent 配置中设置 `workspace` 字段为正确路径，帮助模型推断正确目录

---

### 问题九：`exec failed: exec host not allowed (requested sandbox)`

**错误日志**：

```
15:11:02 [tools] exec failed: exec host not allowed (requested sandbox; configure tools.exec.host=gateway to allow).
```

**如何发现的**：Gateway 日志中出现 `[tools] exec failed` 错误。仔细分析错误信息发现，错误提示是 `requested sandbox`，而我们已经在 `openclaw.json` 中配置了 `exec.host: "gateway"`。

**排查过程**：

1. 首先检查了 `~/.openclaw/openclaw.json` 配置文件，确认 `tools.exec.host` 已经正确设置为 `"gateway"`
2. 阅读源码 `src/agents/bash-tools.exec.ts` 第 311 行，发现判断逻辑：
   ```typescript
   if (
     !elevatedRequested &&
     requestedHost &&
     requestedHost !== configuredHost
   ) {
     throw new Error(
       `exec host not allowed (requested ${renderExecHostLabel(requestedHost)}; ...`,
     );
   }
   ```
3. 定位到 `src/agents/bash-tools.exec-runtime.ts` 中的 `execSchema`，发现 `host`、`security`、`ask` 三个参数被暴露给了 AI 模型
4. **关键发现**：模型在调用 exec 工具时，"自作主张"传了 `host: "sandbox"` 参数，与管理员配置的 `host: "gateway"` 不一致，导致被拒绝

**根本原因**：`execSchema` 将 `host`、`security`、`ask` 参数暴露给了 AI 模型，模型出于"安全意识"主动传入了 `host: "sandbox"`，覆盖了管理员的 `host: "gateway"` 配置，导致两者不匹配被拒绝。

**严重程度**：🟡 中 — Agent 完全无法执行任何系统命令。

**解决方案（源码修改）**：

修改了 `src/agents/bash-tools.exec-runtime.ts`，从 `execSchema` 中**移除了 `host`、`security`、`ask` 三个参数**，让模型无法覆盖管理员配置：

```typescript
// 修改前：这三个参数暴露给了模型
host: Type.Optional(Type.String({ description: "Exec host (sandbox|gateway|node)." })),
security: Type.Optional(Type.String({ description: "Exec security mode (deny|allowlist|full)." })),
ask: Type.Optional(Type.String({ description: "Exec ask mode (off|on-miss|always)." })),

// 修改后：移除这三个参数，由 openclaw.json 中的 tools.exec 配置控制
// host、security、ask 参数已移除，防止模型覆盖管理员配置值。
```

修改后需要重新编译（`npx tsdown`）并重启 Gateway 才能生效。

---

### 问题十：`web_fetch failed: fetch failed`

**错误日志**：

```
15:11:18 [tools] web_fetch failed: fetch failed
15:11:31 [tools] web_fetch failed: fetch failed
```

**如何发现的**：Gateway 日志连续两次出现 `[tools] web_fetch failed` 错误，Agent 尝试抓取网页内容但请求失败。

**根本原因**：Gateway 进程的出站 HTTP 请求被阻止，可能原因包括：

| 可能原因              | 说明                                                                     |
| --------------------- | ------------------------------------------------------------------------ |
| **网络代理/防火墙**   | 企业内网环境可能有代理或防火墙，阻止了 Gateway（Node.js 进程）的出站请求 |
| **DNS 解析失败**      | 目标 URL 无法正确解析                                                    |
| **目标网站不可达**    | 被请求的网站本身有问题或不存在                                           |
| **未配置 HTTPS 代理** | Node.js 默认不使用系统代理，需要手动设置 `HTTPS_PROXY` 环境变量          |

**严重程度**：🟡 中 — Agent 无法获取网页内容（如搜索结果、文档），但不影响其他工具和基础对话功能。

**解决方案**：

1. **配置代理环境变量**（适用于需要代理上网的环境）：

   ```powershell
   $env:HTTPS_PROXY = "http://your-proxy:port"
   $env:HTTP_PROXY = "http://your-proxy:port"
   ```

2. **检查防火墙规则**：确认 Node.js 进程（`node.exe`）被允许进行出站 HTTP/HTTPS 连接

3. **测试网络连通性**：
   ```powershell
   # 在 Gateway 进程所在的终端中测试
   node -e "fetch('https://www.google.com').then(r => console.log('OK:', r.status)).catch(e => console.error('FAIL:', e.message))"
   ```

---

## Ollama 云端模型 API 错误排查

由于 `gpt-oss:120b-cloud` 是通过 Ollama 代理访问的**远程云端模型**（`remote_host: https://ollama.com:443`），本地 Ollama 只是一个请求转发代理，实际推理发生在远端服务器。因此可能出现以下两类间歇性 API 错误。

### 问题十一：`Ollama API error 500: Internal Server Error`

**错误日志**：

```
06:55:26 [agent/embedded] embedded run agent end: runId=aae178af-... isError=true
error=Ollama API error 500: {"StatusCode":500,"Status":"500 Internal Server Error","error":"Internal Server Error"}
```

**如何发现的**：在 TUI 中发送消息后，Gateway 日志输出了 `[agent/embedded] embedded run agent end: isError=true`。

**排查过程**：

1. 使用 `Invoke-RestMethod` 测试本地 Ollama 服务状态：`http://localhost:11434/api/tags` → 服务正常
2. 使用 `Invoke-RestMethod` 直接调用 Ollama chat API 测试模型：`/api/chat` → 调用成功，模型正常响应
3. 使用 `Invoke-RestMethod` 测试带 `tools` + `stream` 的请求 → 也正常
4. 查看 `Invoke-RestMethod /api/show` 返回的模型信息，发现 `remote_host: https://ollama.com:443`，模型文件仅 384 字节
5. **结论**：500 错误来自远端 Ollama 云服务，且是**间歇性的**（当前测试正常）

**根本原因**：这个 500 错误来自 **Ollama 远程云服务**，不是本地 Ollama 进程的问题。可能的原因：

| 原因             | 说明                                                               |
| ---------------- | ------------------------------------------------------------------ |
| 远端服务暂时过载 | Ollama 云服务在高峰期可能返回 500                                  |
| 请求上下文过大   | Agent 模式下携带大量系统提示词 + 工具定义 + 历史对话，超出远端限制 |
| 远端处理超时     | 复杂的 agent 请求（带工具调用）处理时间过长                        |
| 网络抖动         | 到 `ollama.com` 的网络连接临时中断                                 |

**严重程度**：🟡 中 — 当次对话失败，但不影响系统运行，重试通常可恢复。

**解决方案**：

1. **直接重试** — 间歇性错误，重新发送消息通常就成功
2. **开启新会话** — 在 TUI 中输入 `/new`，减少发送给远端的上下文大小
3. **切换模型** — 修改 `~/.openclaw/openclaw.json` 中 `agents.defaults.model.primary`：
   ```json
   "primary": "ollama/deepseek-v3.1:671b-cloud"
   ```
   可用的云端模型：`deepseek-v3.1:671b-cloud`、`qwen3-coder:480b-cloud`、`qwen3-vl:235b-cloud`、`glm-4.6:cloud`
4. **配置 fallback 模型** — 主模型失败时自动切换：
   ```json
   "model": {
     "primary": "ollama/gpt-oss:120b-cloud",
     "fallbacks": ["ollama/deepseek-v3.1:671b-cloud", "ollama/qwen3-coder:480b-cloud"]
   }
   ```

---

### 问题十二：`Ollama API stream ended without a final response`

**错误日志**：

```
[agent/embedded] embedded run agent end: runId=07f568f2-... isError=true
error=Ollama API stream ended without a final response
```

**如何发现的**：在 TUI 中发送消息后，Gateway 日志输出了此错误。与问题十一的 500 错误不同，这次错误发生在**流式传输过程中**。

**排查过程**：

1. 在源码 `src/agents/ollama-stream.ts` 第 497 行找到错误触发逻辑：
   ```typescript
   if (!finalResponse) {
     throw new Error("Ollama API stream ended without a final response");
   }
   ```
2. Ollama 流式响应使用 NDJSON 格式，正常的最后一个 JSON 对象应包含 `"done": true`
3. 使用 Node.js 直接测试流式调用（简单请求 `hi`），最后一行确实有 `done: true`，流正常
4. **结论**：远端 Ollama 云服务在流式响应过程中**异常终止了连接**，没来得及发送 `done: true` 结束标记

**与问题十一的区别**：

| 错误                                    | 发生阶段   | 含义                                |
| --------------------------------------- | ---------- | ----------------------------------- |
| `Ollama API error 500`                  | 请求发起时 | 远端直接返回 HTTP 500，连流都没开始 |
| `stream ended without a final response` | 流传输中   | 远端已开始返回数据，但中途断开连接  |

**根本原因**：远端 Ollama 云服务在流式生成过程中因超时、过载或网络中断等原因**异常终止了 TCP 连接**，导致 NDJSON 流提前结束，没有收到 `done: true` 最终响应。

**严重程度**：🟡 中 — 当次对话失败，但不影响系统运行。

**解决方案**：与问题十一的解决方案相同——重试、开启新会话、切换模型或配置 fallback。

---

## 问题排查速查表

| 错误日志关键词                          | 类型     | 严重程度 | 原因                                | 解决方案                                            |
| --------------------------------------- | -------- | -------- | ----------------------------------- | --------------------------------------------------- |
| `read failed: ENOENT`                   | 工具错误 | 🟢 低    | AI 模型生成了错误的文件路径（幻觉） | 无需处理，可在对话中提示正确路径                    |
| `exec failed: host not allowed`         | 工具错误 | 🟡 中    | 模型传入的 `host` 参数与配置不一致  | 从 execSchema 移除 host/security/ask 参数（已修复） |
| `web_fetch failed: fetch failed`        | 工具错误 | 🟡 中    | Gateway 出站 HTTP 请求被阻止        | 配置 HTTPS_PROXY 或检查防火墙                       |
| `Ollama API error 500`                  | API 错误 | 🟡 中    | 远端 Ollama 云服务间歇性故障        | 重试 / `/new` 新会话 / 切换模型                     |
| `stream ended without a final response` | API 错误 | 🟡 中    | 远端流式响应中途断开                | 重试 / `/new` 新会话 / 切换模型                     |

---

## 项目文件清单

以下是本次配置过程中创建或修改的文件：

| 文件路径                                | 类型      | 说明                                                          |
| --------------------------------------- | --------- | ------------------------------------------------------------- |
| `.env`                                  | 新建      | 环境变量（`OLLAMA_API_KEY` + `OPENCLAW_GATEWAY_TOKEN`）       |
| `~/.openclaw/openclaw.json`             | 新建/更新 | 主配置文件（gateway 模式 + 默认模型 + 工具配置 + 最高权限）   |
| `src/canvas-host/a2ui/a2ui.bundle.js`   | 新建      | 占位文件（绕过 Windows bash PATH 问题）                       |
| `start-gateway.ps1`                     | 新建      | Gateway 一键启动脚本                                          |
| `start-tui.ps1`                         | 新建      | TUI 一键启动脚本                                              |
| `stop-services.ps1`                     | 新建      | 一键终止 Gateway + TUI 服务脚本                               |
| `src/agents/bash-tools.exec.ts`         | 修改      | 修复 exec security 降级逻辑（`minSecurity` → `maxSecurity`）  |
| `src/infra/exec-approvals.ts`           | 修改      | 新增 `maxSecurity` 函数                                       |
| `src/agents/bash-tools.exec-runtime.ts` | 修改      | 移除 execSchema 中的 host/security/ask 参数，防止模型覆盖配置 |

---

## 关于模型

`gpt-oss:120b-cloud` 通过 Ollama 以云端代理方式运行（`remote_host: "https://ollama.com:443"`），并非本地运行 120B 参数的模型。它具备以下能力：

- ✅ 基础对话（响应时间 ~1 秒）
- ✅ 工具调用（Tool Calling）— OpenClaw 的核心依赖
- ⚠️ 工具参数填充偶尔不够准确（如 `write` 工具缺少 `content` 参数）

---

_文档生成时间：2026-02-28_
