# Antigravity Effort Slider

**English** | [简体中文](#zh-cn)

<a id="english"></a>
## English

> **Codex-style thinking effort quick slider inside Google Antigravity's Model dropdown menu — bidirectional sync & zero install-directory modifications.**

Antigravity Effort Slider is an unofficial community plugin for the Windows desktop version of Google Antigravity. It adds a compact, Codex-style thinking-effort slider between the model list and **View Usage** in the Model dropdown. Moving the slider changes the active model's real effort level, and changes made in Antigravity's native UI move the slider back.

> This project is not affiliated with or endorsed by Google. It relies on Antigravity's local Chrome DevTools Protocol (CDP) endpoint and internal React state, so a future Antigravity update may require compatibility changes.

### Highlights

- **Native workflow integration** — mounts inside Antigravity's root Model dropdown, below the last model entry and above the usage/footer block. Models without selectable effort levels are detected and the slider stays hidden.
- **Real bidirectional sync** — reads the active model family, effort catalog, default level and selected level from Antigravity's model selector, then commits through the host's own `setSelectedModel` path. Native model or effort changes are reflected back on the slider.
- **Dynamic effort levels** — levels are read from the host for each model family (`Low`, `Medium`, `High`, `XHigh`, `Auto`, `Off`, and other host-provided levels are handled by rule rather than a hard-coded model table).
- **Four motion profiles** — `fast` discrete detent snapping, `smooth` midpoint-crossing snapping, `quick` continuous tracking with a brisk release snap, and `full` inertial tracking with a smooth release rebound.
- **Mouse, touch, keyboard and optional wheel control** — drag or click the track; use arrow keys, `Home` and `End`; optionally enable wheel/trackpad stepping while the pointer is over the slider.
- **Auto and Off safety rules** — `Auto` is never placed on the manual track and dragging in Auto mode only changes decoration, never the model setting. `Off` is hidden by default unless enabled or currently active/default.
- **Same-session effort carry-over** — when enabled, switching models in the same conversation maps the last manual level onto the new model's level list. Auto, session changes and explicit non-default target selections are respected.
- **Appearance controls** — three-stop color palette, reached-tick style, level-badge ring, four particle shapes (including a custom single glyph), and stackable depth, twinkle, meteor and max-level burst effects.
- **Persistent preferences and clean rollback** — settings survive reloads and dynamic localhost ports. A failed or unconfirmed commit restores the value read back from the host and shows an inline error.
- **Zero install-directory edits** — code lives in Antigravity's user plugin directory; the sidecar only talks to a loopback-only CDP endpoint and removes its injected DOM, styles and listeners on shutdown.

### Preview

> Screenshot placeholder: add a real capture at `docs/assets/effort-slider.png` showing the open Model dropdown with the effort slider between the model list and View Usage.

<!-- Suggested embed after adding the asset:
![Effort slider in the Model dropdown](docs/assets/effort-slider.png)
-->

### How it works

```mermaid
flowchart LR
    A[Antigravity launches plugin] --> B[sidecar.json starts Node 24 main.mjs]
    B --> C[GET 127.0.0.1:9229/json/list]
    C --> D{Antigravity Hub page?}
    D -- No --> C
    D -- Yes --> E[CDP WebSocket + Runtime.addBinding]
    E --> F[Inject client-bundle.js and register reload preload]
    F --> G[Locate Model dropdown insertion point]
    G --> H[Render effort slider]
    H --> I[User drags or uses keyboard]
    I --> J[Read React Fiber model/effort state]
    J --> K[Call host setSelectedModel target option]
    K --> L[Read back real state]
    L --> H
    H --> M[User changes native UI]
    M --> H
    H -. preferences .-> N[localStorage + __aesSavePrefs binding]
    N --> O[user-settings.json in plugin directory]
```

1. **Sidecar startup.** `sidecars/effort_injector/sidecar.json` launches `main.mjs` with Node.js 24. The sidecar uses only Node built-ins and the built-in `fetch`/`WebSocket` APIs; there are no npm dependencies.
2. **Loopback-only discovery.** It polls `http://127.0.0.1:<cdpPort>/json/list`. `isAntigravityHubTarget()` accepts only `page` targets served from `localhost`, `127.0.0.1` or the `antigravity:` scheme and excludes DevTools, extensions, `about:` and `data:` targets. The configured host is forced to `127.0.0.1`.
3. **Injection and reload survival.** For each Hub page, the sidecar opens a CDP WebSocket, enables Page and Runtime domains, registers `Page.addScriptToEvaluateOnNewDocument`, and evaluates the bundle. Reloaded pages therefore receive the plugin automatically. When `client-bundle.js` changes on disk, the next poll replaces the registered script and reinjects it.
4. **Structural menu mounting.** The client watches for menu portals and inspects candidate menus. It prefers Antigravity's `model-selector-panel` / `model-selector-view-usage` hooks, with a structural fallback based on the last model entry before the usage row. The slider is inserted once, immediately before the usage/footer block.
5. **Host bridge and commit verification.** The host adapter locates the model-selector trigger and walks its React Fiber to find the active `effortIndex` map and the outer `setSelectedModel` dispatcher. A commit is scoped to the expected conversation and model family, checks that the target is still active, calls the setter, and polls for readback confirmation. If the session/model changed, the host rejects the change, or the operation times out, the slider is reconciled to the real host value. An 8-second controller deadline and a 1.2-second readback window guard against hangs.
6. **Native → slider synchronization.** Trigger attribute mutations and URL changes notify subscribers. Native model or effort changes are read back and repaint the slider; the slider's own commit echo is recognized to avoid feedback loops.
7. **Preference persistence.** Settings are stored in `localStorage` under `antigravity-effort-slider.settings` and also sent through the `__aesSavePrefs` CDP binding. The sidecar writes them to `user-settings.json` beside the plugin and prepends them as `window.__AES_INITIAL_PREFS__` on later injections, so preferences survive restarts and Antigravity's changing localhost origin.
8. **Teardown.** On `SIGINT`/`SIGTERM` (for example, when the plugin is disabled), each session removes its preload script, calls `window.__AGY_EFFORT_SLIDER__.unmount()`, and closes. The client removes its section, settings popover, styles, observers and listeners.

### Requirements

- Windows desktop with Antigravity's standard Desktop / Start Menu shortcuts.
- Node.js **24** available as `node` on `PATH` (the sidecar uses built-in `fetch`, `WebSocket`, ESM and `node:fs` without third-party packages).
- Antigravity started with loopback CDP enabled. The default is `--remote-debugging-port=9229 --remote-debugging-address=127.0.0.1`.
- PowerShell with permission to update your own desktop and Start Menu shortcuts. The script writes only to the Antigravity user plugin directory and those shortcuts.

This export ships the prebuilt `sidecars/effort_injector/client-bundle.js`; the original `scripts/build.mjs` generator is not part of this repository.

### Installation

Run from the repository root in PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action install
```

The `install` action:

1. copies the plugin payload to `%USERPROFILE%\.gemini\config\plugins\antigravity-effort-slider`;
2. preserves an existing `config.json`, `user-settings.json`, `runtime-status.json` and `backups/` during copy;
3. writes the loopback CDP host/port to `config.json`;
4. adds `--remote-debugging-port=<port> --remote-debugging-address=127.0.0.1` to `Desktop\Antigravity.lnk` and the Start Menu `Antigravity.lnk`, preserving unrelated arguments.

Restart Antigravity, then enable **Antigravity Effort Slider** in the Antigravity Plugins UI. On the first successful launch, open the Model dropdown; the **思考强度** section should appear above **View Usage**.

Custom port (the script accepts `1024`–`65535`):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action install -Port 9333
# later
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action set-port -Port 9333
```

`set-port` updates both `config.json` and the managed shortcuts. If another plugin or launcher starts Antigravity, make sure it passes the same port.

### Using the slider

| Input | Action |
| --- | --- |
| Drag or click the track | Preview a manual level; release commits the level shown on screen |
| `←` / `↓` | Decrease one manual level |
| `→` / `↑` | Increase one manual level |
| `Home` / `End` | Jump to the first / highest manual level |
| Mouse wheel or trackpad | Step levels only when **滚轮换档** is enabled, the menu is open and the pointer is over the slider |
| Right-click, touch long-press, `Shift+F10` or `ContextMenu` | Open the settings popover |
| `Esc` | Close the settings popover |

The settings popover currently uses Simplified Chinese labels. It contains:

- **手感**: `快速逐档吸附`, `过中点平滑吸附`, `连续跟手快速归位`, `惯性连续平滑回弹`.
- **功能**: carry effort across models in the same conversation (on by default), show `Off` (off by default), wheel stepping (off by default).
- **外观**: start/middle/max colors, reached-tick style, badge ring, particle shape (`dot`, `diamond`, `spark`, custom glyph), and optional far stars, twinkle, occasional meteor trail and highest-level stardust burst.
- Separate buttons restore default appearance or all default settings.

Behavior details:

- `Auto` stays a host-managed state. The slider may animate while dragged in Auto mode, but it never writes a manual effort.
- `Off` is kept visible if it is the current or default level, even when “show Off” is off.
- Carry-over only applies inside the same conversation, never from Auto, and yields when the target model is already on a non-default explicit effort.
- If the host rejects a change or does not confirm it, the inline error appears and the slider returns to the readback value.

### Managing the plugin

```powershell
# Inspect installation, shortcut arguments, CDP listener and runtime status
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action status

# Re-append the CDP flags after a proxy tool or Antigravity updater rebuilt shortcuts
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action repair-shortcuts

# Change the loopback port in config.json and managed shortcuts
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action set-port -Port 9333

# Update installed files while keeping existing settings/config
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action upgrade

# Restore shortcuts and remove the installed plugin directory
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action uninstall
```

Advanced parameters: `-InstallRoot` overrides the install directory, `-ShortcutPaths` supplies custom `.lnk` paths, and `-SourcePluginDir` points at another payload directory containing `plugin.json`.

### Coexistence with proxy and other Antigravity plugins

- The companion [`antigravity-quota-rings`](https://github.com/Geriste/antigravity-quota-rings) plugin can share the same loopback CDP port. Each plugin runs its own sidecar and injects only its own UI.
- `repair-shortcuts` removes only prior `--remote-debugging-port=...` and `--remote-debugging-address=...` flags before appending the current pair. Proxy arguments such as `--proxy-server=...` are left untouched.
- **Backup nuance:** a shortcut is backed up to `backups/Antigravity-desktop.lnk.bak` or `backups/Antigravity-startmenu.lnk.bak` only if it did not already contain `--remote-debugging-port=` when first modified. On uninstall, an existing backup replaces the whole shortcut with that saved original, so later unrelated shortcut edits are not preserved; without a backup the script strips the CDP flags. If another tool already owned those flags before this plugin was installed, uninstalling this plugin will remove them too. Review the script and your shortcuts first if you share CDP with other tools.
- If a proxy manager rebuilds shortcuts and drops the debugging flags, run `repair-shortcuts` again (or re-enable the equivalent option in that manager), then restart Antigravity.
- To use a different port, update every plugin and the shortcut to the same value. This plugin's `set-port` updates only its own `config.json` and the shortcuts; the quota plugin keeps its own `config.json`.

### Security, privacy and uninstall

- **Local-only transport.** The sidecar contacts only `127.0.0.1` CDP endpoints; it has no telemetry, update checker, analytics or external network requests.
- **No account credentials.** This plugin does not read Antigravity tokens, prompts, conversations or model responses. Its only persisted data is UI preference state in `user-settings.json` and operational status in `runtime-status.json`.
- **CDP is privileged.** Any local process that can connect to the debugging port can control the renderer. Keep the endpoint on loopback, never expose it on `0.0.0.0` or a LAN interface, and avoid untrusted local users or processes on the same machine.
- **Private host internals.** The client inspects React Fiber props (`effortIndex`, `modelOptions`, `setSelectedModel`, `conversationId`) and Antigravity-specific test IDs/classes. These are not public APIs and can change without notice; a failed lookup hides the slider rather than guessing a model setting.
- **No Antigravity installation changes.** Only user-level plugin files and shortcuts are touched. The application binaries and install directory are not patched.
- **Uninstall.** Disable or remove the plugin in Antigravity first so the sidecar receives shutdown and unmounts the UI. Then run `manage.ps1 -Action uninstall` from a checkout (or from the installed copy) to restore the shortcuts and delete `%USERPROFILE%\.gemini\config\plugins\antigravity-effort-slider`, including its preferences and backup files. Back up custom settings first if you want to keep them. Manual fallback: disable the plugin, delete that directory, and remove the two CDP flags or restore the `.lnk` backups yourself.

### Repository layout

```text
antigravity-effort-slider/
├── plugin.json                         # Antigravity plugin manifest
├── config.json                         # Loopback host, port, sidecar polling interval
├── LICENSE                             # MIT license and upstream attribution
├── README.md
├── scripts/
│   └── manage.ps1                      # install / upgrade / repair / status / set-port / uninstall
├── sidecars/
│   └── effort_injector/
│       ├── sidecar.json                # Node sidecar launch descriptor
│       ├── main.mjs                    # CDP discovery, injection, prefs bridge, teardown
│       └── client-bundle.js            # Prebuilt slider, settings UI and host adapter
└── skills/
    └── effort-slider/
        └── SKILL.md                    # Antigravity built-in management skill
```

Generated files `runtime-status.json`, `user-settings.json`, `backups/` and `*.bak` are local-only and ignored by Git.

### License

MIT — see [LICENSE](LICENSE). The slider implementation is derived from `dsh-codex-effort-slider`; the original copyright and license notices are retained in [LICENSE](LICENSE) and the bundle header.

---

<a id="zh-cn"></a>
## 简体中文

> **在 Google Antigravity 的 Model 一级下拉菜单中提供 Codex 风格的思考强度快捷滑块——双向同步、零修改安装目录。**

Antigravity Effort Slider 是面向 Windows 桌面版 Google Antigravity 的非官方社区插件。它在 Model 下拉菜单的模型列表与 **View Usage** 之间加入一个紧凑的思考强度滑块：拖动滑块会切换当前模型的真实思考强度；在原生界面切换模型或档位时，滑块也会自动回读并对齐。

> 本项目与 Google 无关联，也未获其认可。它依赖 Antigravity 的本机 Chrome DevTools Protocol（CDP）和内部 React 状态，未来 Antigravity 更新可能需要适配。

### 功能亮点

- **融入原生流程**：滑块挂载在 Model 一级下拉菜单中、最后一个模型项之后和用量/底部操作区之前；当前模型没有可选档位时自动隐藏。
- **真正的双向同步**：从原生模型选择器读取当前模型族、档位目录、默认档和当前档，再通过宿主自身的 `setSelectedModel` 通道提交；原生切换模型或档位后，滑块同步刷新。
- **动态档位**：按模型族读取宿主提供的档位，支持 `Low`、`Medium`、`High`、`XHigh`、`Auto`、`Off` 及其他由宿主返回的档位，不依赖写死的模型表。
- **四种手感**：`fast` 快速逐档吸附、`smooth` 过中点平滑吸附、`quick` 连续跟手并在松手时快速归位、`full` 惯性连续跟踪并平滑回弹。
- **多种操作方式**：鼠标拖动/点击轨道、触摸、方向键、`Home`/`End`；还可选开启指针悬停滑块时的滚轮/触控板换档。
- **Auto / Off 规则**：`Auto` 不占手动刻度，在 Auto 下拖动只改变装饰，绝不提交档位；`Off` 默认隐藏，但当前或默认档为 Off 时始终保留。
- **同会话沿用档位**：开启后，在同一会话切换模型时把上次手动档位映射到新模型；尊重 Auto、会话切换以及目标模型已有的非默认选择。
- **丰富外观**：三段配色、已过刻度样式、档位标记彩环、四种粒子形状（含自定义单字符），以及可叠加的远景星、微闪、流星拖尾和最高档星尘爆发。
- **持久化与失败回滚**：外观/手感配置跨重载和随机 localhost 端口保留；提交失败、超时或宿主未确认时，回读真实值并显示内联错误。
- **零修改安装目录**：代码位于用户插件目录，Sidecar 仅连接本机回环 CDP；退出时清理注入的 DOM、样式和监听器。

### 效果预览

> 截图占位：后续请将打开 Model 下拉菜单、滑块位于模型列表与 View Usage 之间的真实截图保存为 `docs/assets/effort-slider.png`。

### 工作原理

```mermaid
flowchart LR
    A[Antigravity 启用插件] --> B[sidecar.json 启动 Node 24 main.mjs]
    B --> C[GET 127.0.0.1:9229/json/list]
    C --> D{是 Antigravity Hub 页面?}
    D -- 否 --> C
    D -- 是 --> E[CDP WebSocket + Runtime.addBinding]
    E --> F[注入 client-bundle.js 并注册重载预加载脚本]
    F --> G[定位 Model 下拉菜单插入点]
    G --> H[渲染思考强度滑块]
    H --> I[用户拖动或键盘操作]
    I --> J[读取 React Fiber 模型/档位状态]
    J --> K[调用宿主 setSelectedModel 提交目标档位]
    K --> L[回读真实状态]
    L --> H
    H --> M[用户操作原生界面]
    M --> H
    H -. 外观与功能偏好 .-> N[localStorage + __aesSavePrefs 绑定]
    N --> O[插件目录 user-settings.json]
```

1. **Sidecar 启动**：`sidecars/effort_injector/sidecar.json` 以 Node.js 24 启动 `main.mjs`。Sidecar 仅使用 Node 内置模块及内置 `fetch`/`WebSocket`，无任何 npm 依赖。
2. **仅本机发现**：轮询 `http://127.0.0.1:<cdpPort>/json/list`。`isAntigravityHubTarget()` 只接受 `localhost`、`127.0.0.1` 或 `antigravity:` 协议提供的 `page` 目标，并排除 DevTools、扩展、`about:`、`data:`。配置中的主机被强制为 `127.0.0.1`。
3. **注入与重载恢复**：对每个 Hub 页面建立 CDP WebSocket，启用 Page/Runtime，注册 `Page.addScriptToEvaluateOnNewDocument` 并执行 bundle。页面重载后会自动恢复注入；磁盘上的 `client-bundle.js` 更新后，下一轮轮询会替换预加载脚本并重新注入。
4. **结构化定位菜单**：客户端监听菜单 Portal，优先使用 Antigravity 的 `model-selector-panel` / `model-selector-view-usage` 稳定钩子，并以“View Usage 前最后一个模型项”的结构信号兜底。滑块只挂载一次，位于用量/底部操作区之前。
5. **宿主桥接与提交校验**：从模型选择按钮沿 React Fiber 向上查找含 `effortIndex` Map 与 `modelOptions` 的组件，并优先选择外层的 `setSelectedModel` 分发函数。提交绑定当前会话与模型族，调用宿主 setter 后轮询回读；控制器 8 秒超时、宿主侧 1.2 秒回读窗口。若会话/模型已切换、目标不可用、超时或回读不一致，滑块回退到真实状态并提示错误。
6. **原生 → 滑块同步**：监听触发按钮属性和 URL 变化；原生模型或档位变化会回读并重绘。插件识别自身提交产生的回声，避免同步死循环。
7. **偏好持久化**：设置写入 `localStorage` 的 `antigravity-effort-slider.settings`，同时通过 `__aesSavePrefs` CDP 绑定交给 Sidecar 保存到插件目录的 `user-settings.json`。后续注入会以前置 `window.__AES_INITIAL_PREFS__` 恢复，从而跨重启和动态 localhost 端口保留。
8. **退出清理**：收到 `SIGINT`/`SIGTERM`（例如禁用插件）时，移除预加载脚本、调用 `window.__AGY_EFFORT_SLIDER__.unmount()` 并关闭连接；客户端移除滑块区域、设置面板、样式、观察器和事件监听。

### 环境要求

- Windows 桌面版 Antigravity，使用默认的桌面与开始菜单快捷方式。
- `PATH` 中可直接调用 Node.js **24** 的 `node`（Sidecar 使用内置 ESM、`fetch`、`WebSocket`、`node:fs`，无需安装依赖）。
- Antigravity 使用本机回环 CDP 启动，默认参数为 `--remote-debugging-port=9229 --remote-debugging-address=127.0.0.1`。
- 当前用户有权限修改自己的桌面和开始菜单快捷方式。脚本只写入 Antigravity 用户插件目录及这两个快捷方式。

本导出包直接提供预构建的 `sidecars/effort_injector/client-bundle.js`，原始 `scripts/build.mjs` 生成器未包含在仓库中。

### 安装与启用

在仓库根目录打开 PowerShell：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action install
```

`install` 会：

1. 将插件载荷复制到 `%USERPROFILE%\.gemini\config\plugins\antigravity-effort-slider`；
2. 复制时保留已有的 `config.json`、`user-settings.json`、`runtime-status.json` 与 `backups/`；
3. 将本机回环 CDP 主机/端口写入 `config.json`；
4. 给桌面 `Antigravity.lnk` 和开始菜单 `Antigravity.lnk` 追加 `--remote-debugging-port=<端口> --remote-debugging-address=127.0.0.1`，同时保留其他无关参数。

重启 Antigravity，在 Plugins 界面启用 **Antigravity Effort Slider**。首次成功启动后打开 Model 下拉菜单，**View Usage** 上方应出现「思考强度」区域。

自定义端口（脚本允许 `1024`–`65535`）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action install -Port 9333
# 之后修改
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action set-port -Port 9333
```

`set-port` 会同时更新 `config.json` 和受管快捷方式。如果由其他插件或启动器启动 Antigravity，请确保其使用同一端口。

### 操作说明

| 操作 | 效果 |
| --- | --- |
| 拖动或点击轨道 | 预览手动档位；松手后提交屏幕当前显示的档位 |
| `←` / `↓` | 降低一档 |
| `→` / `↑` | 提高一档 |
| `Home` / `End` | 跳到最低 / 最高手动档 |
| 鼠标滚轮或触控板 | 仅当开启「滚轮换档」、菜单打开且指针在滑块上时逐档切换 |
| 右键、触摸长按、`Shift+F10` 或 `ContextMenu` | 打开设置面板 |
| `Esc` | 关闭设置面板 |

设置面板目前为简体中文，包含：

- **手感**：快速逐档吸附、过中点平滑吸附、连续跟手快速归位、惯性连续平滑回弹。
- **功能**：切换模型沿用档位（默认开）、显示 Off 档位（默认关）、滚轮换档（默认关）。
- **外观**：起始/中段/最高档颜色、已过刻度样式、档位标记彩环、粒子形状（圆点/菱形/四角星/自定义字符），以及默认关闭且可叠加的远景小星、星光微闪、偶发流星拖尾、最高档星尘爆发。
- 可分别恢复默认外观或恢复全部默认设置。

行为规则：

- `Auto` 由宿主管理；在 Auto 下拖动只改变视觉效果，绝不写入手动档位。
- 当前档或默认档为 `Off` 时，即使关闭“显示 Off 档位”也保留显示。
- 沿用档位只在同一会话内生效，不从 Auto 沿用；目标模型已有非默认的显式档位时不覆盖。
- 宿主拒绝、未确认或超时时，显示内联错误并恢复为回读到的真实值。

### 常用管理命令

```powershell
# 查看安装、快捷方式参数、CDP 监听和运行状态
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action status

# 静默代理等工具重建快捷方式后，重新追加 CDP 参数
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action repair-shortcuts

# 同时修改 config.json 与受管快捷方式的回环端口
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action set-port -Port 9333

# 更新已安装文件，保留现有设置与配置
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action upgrade

# 还原快捷方式并删除已安装插件目录
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\manage.ps1 -Action uninstall
```

高级参数：`-InstallRoot` 覆盖安装目录，`-ShortcutPaths` 指定自定义 `.lnk` 路径，`-SourcePluginDir` 指向另一个包含 `plugin.json` 的载荷目录。

### 与代理类插件共存

- 配套的 [`antigravity-quota-rings`](https://github.com/Geriste/antigravity-quota-rings) 可与本插件共用同一个回环 CDP 端口；两者各自运行 Sidecar、只注入自己的界面。
- `repair-shortcuts` 仅移除旧的 `--remote-debugging-port=...` 与 `--remote-debugging-address=...`，再追加当前端口；`--proxy-server=...` 等代理参数不受影响。
- **备份细节**：只有首次修改时快捷方式原本不含 `--remote-debugging-port=` 才会备份到 `backups/Antigravity-desktop.lnk.bak` 或 `backups/Antigravity-startmenu.lnk.bak`。卸载时优先用整个备份覆盖快捷方式，因此备份之后的其他无关快捷方式改动不会保留；没有备份则剥离 CDP 参数。如果安装本插件前已有其他工具依赖这两个参数，卸载本插件也会移除它们，共享 CDP 时请先检查脚本与快捷方式。
- 如果代理管理工具重建快捷方式后丢失调试参数，重新执行 `repair-shortcuts`（或在该工具中恢复等效设置）并重启 Antigravity。
- 如需更换端口，请同步更新所有相关插件与快捷方式。本插件的 `set-port` 只修改自己的 `config.json` 和快捷方式；额度圆环插件需要单独修改其配置。

### 安全、隐私与卸载

- **仅本机通信**：Sidecar 只访问 `127.0.0.1` 上的 CDP，没有遥测、更新检查、统计或外部网络请求。
- **不读取账号凭证**：本插件不读取 Antigravity 的令牌、提示词、会话或模型回复；落盘数据只有外观/功能偏好 `user-settings.json` 和运行状态 `runtime-status.json`。
- **CDP 权限很高**：能连接调试端口的本机进程可以控制渲染器。请始终绑定回环地址，不要改为 `0.0.0.0` 或暴露到局域网，也不要与不受信任的本机用户/进程共用会话。
- **依赖宿主内部实现**：客户端读取 React Fiber 的 `effortIndex`、`modelOptions`、`setSelectedModel`、`conversationId` 以及 Antigravity 专属 testid/类名。它们不是公开 API，升级后可能变化；找不到可靠状态时宁可不显示滑块，也不猜测模型档位。
- **不修改 Antigravity 安装目录**：只涉及用户级插件文件和快捷方式，不修改应用二进制或安装目录。
- **卸载步骤**：先在 Antigravity 中禁用或移除插件，让 Sidecar 收到退出信号并卸载界面；再在仓库或安装副本中运行 `manage.ps1 -Action uninstall`，还原快捷方式并删除 `%USERPROFILE%\.gemini\config\plugins\antigravity-effort-slider`（包含偏好与备份）。如需保留自定义设置请先备份。手动兜底：禁用插件后删除该目录，并自行移除两个 CDP 参数或还原 `.lnk` 备份。

### 目录结构

```text
antigravity-effort-slider/
├── plugin.json                         # Antigravity 插件清单
├── config.json                         # 回环主机、端口、Sidecar 轮询间隔
├── LICENSE                             # MIT 许可证与上游署名
├── README.md
├── scripts/
│   └── manage.ps1                      # install / upgrade / repair / status / set-port / uninstall
├── sidecars/
│   └── effort_injector/
│       ├── sidecar.json                # Node Sidecar 启动描述
│       ├── main.mjs                    # CDP 发现、注入、偏好桥接、退出清理
│       └── client-bundle.js            # 预构建的滑块、设置面板与宿主适配器
└── skills/
    └── effort-slider/
        └── SKILL.md                    # Antigravity 内置管理技能
```

`runtime-status.json`、`user-settings.json`、`backups/` 与 `*.bak` 均为本机运行产物，已被 `.gitignore` 排除。

### 开源许可

MIT，详见 [LICENSE](LICENSE)。滑块实现衍生自 `dsh-codex-effort-slider`，原始版权与许可声明保留在 [LICENSE](LICENSE) 与 bundle 文件头中。
