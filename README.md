<div align="center">

<img src="assets/readme-mark.png" width="104" height="104" alt="">

<h1>Codex Windows Fast Patch Skill</h1>

<p>让 AI 助手修复 Windows 版 Codex Desktop 更新后失效的模型列表、浏览器、电脑操控等功能。</p>

<p>
  <img src="https://img.shields.io/badge/Windows-0078D4?style=flat-square" alt="Windows">
  <img src="https://img.shields.io/badge/Agent%20Skills-2563EB?style=flat-square" alt="Agent Skills">
  <img src="https://img.shields.io/badge/PowerShell-475569?style=flat-square" alt="PowerShell">
</p>

<p><strong>中文</strong> &nbsp;/&nbsp; <a href="README.en.md">English</a></p>

<p>
  <a href="#能修复什么">能修复什么</a> &nbsp;·&nbsp;
  <a href="#安装">安装</a> &nbsp;·&nbsp;
  <a href="#使用">使用</a> &nbsp;·&nbsp;
  <a href="#更新">更新</a> &nbsp;·&nbsp;
  <a href="#哪些修复会重新安装-codex">重装说明</a> &nbsp;·&nbsp;
  <a href="#更多帮助">更多帮助</a>
</p>

</div>

这是社区维护的 **Agent Skill**。仓库里的已验证版本可以直接复用。遇到更新的客户端，Agent 会[在本机对照已知版本继续适配](references/local-adaptation.md)，找出变化的模块、验证修改并重新预演。你无需等作者逐版发布，也无需把私人修复上传到 GitHub。若证据不足，Agent 应保留原件并说明具体卡在哪一步。

> [!WARNING]
> **仅支持 Windows。部分修复包含重新安装 Codex 的步骤。** 期间应用会关闭，当前对话可能中断；安装完成后重新打开 Codex，回到原修复对话发送“继续”即可接着处理。具体见[重装说明](#哪些修复会重新安装-codex)。

## 能修复什么

一键修复已包含 CUA 浏览器代理恢复：已继承有效的 `HTTP_PROXY` 和 `HTTPS_PROXY` 时保留运行时原件；否则从 Windows 显式 HTTP 系统代理生成受管理的本地 runtime 补丁，保留原件备份，代理改变后可重新应用。修改后需重启 Codex，并分别验证 Chrome 与内置浏览器。仅修复此项可运行 `scripts/install-computer-use-local.ps1 -OnlyRuntimeProxy`；加 `-StrictVerifyOnly` 只检查。暂不支持把 PAC、带认证或非 HTTP 代理用作回退。

| 问题 | 覆盖范围 |
| --- | --- |
| **模型与速度选项缺失** | Fast Mode、被隐藏的已有模型、Power 拖动条、Ultra 开关 |
| **界面与插件异常** | 语言重置、Goal 等入口消失、插件市场与安装按钮不可用、客户端过滤隐藏的 Image-guided Assets |
| **浏览器不可用** | 内置浏览器、Chrome 控制、自定义供应商下特定的登录依赖错误 |
| **电脑操控异常** | Computer Use / Any App、跨调用窗口操作、部分 Win10 截图故障 |
| **手机远控失效** | 入口、二维码、配对和版本过期问题，保留第三方 API 主使用方式 |
| **[会话提供商切换](#切换模型提供商与统一会话)** | 在侧栏快速切换默认提供商，让旧会话跟随默认值，或为单条会话固定提供商 |
| **会话异常** | 新建对话 `inputSchema` 报错、切换供应商后历史消失、恢复后目录缺失 |
| **配置管理** | 配置、技能和市场的备份恢复 |

手机远控为可选功能，普通修复不会自动启用。

新版 26.1027 若仅“设置中缺少手机远控入口或点击无反应”，可先运行手机脚本的
`-OnlySettingsEntry -DryRun`。该模式只修入口显示和路由，保留认证与权限检查，
不包含新版隔离登录或原生连接适配，不能视为扫码连接已修复。详情见[手机远控排查](references/remote-control-debug-cases.md)。
同版本另有精确绑定的 [0.166 原生隔离远控适配](references/remote-control-native-local-261027.md)，
已完成该版本组合的用户手机连接验收，包含系统代理与清理边界说明；不自动套用旧版完整修复流程，
也不把用户确认当作已独立采集手机消息回环或实际模型请求地址。

补丁是否适用取决于当前版本和文件内容，不能把旧补丁强套到未知版本。模型仍需由你的供应商提供，本项目不提供模型 API 或额度。会话恢复以本地历史数据仍在为前提；修复缺失目录不会找回被删除的项目文件。

## 安装

准备好 Windows 版 Codex Desktop、Git，以及支持 Agent Skills 的 AI 助手。在 PowerShell 中执行：

```powershell
$SkillRoot = "$env:USERPROFILE\.codex\skills\codex-windows-fast-patch"
git clone https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill.git $SkillRoot
```

这一步只安装 skill，不会重装 Codex。完成后重启使用它的 AI 助手，让其加载技能。

Claude Code 可将目标改为 `$env:USERPROFILE\.claude\skills\codex-windows-fast-patch`；其他客户端使用各自的 skills 目录。后续命令中的 `$SkillRoot` 都应指向你的实际安装位置。已经安装过的副本直接按下文更新，不要重复克隆。

## 使用

**安装后，直接向 AI 助手描述问题，例如：**

```text
使用 codex-windows-fast-patch，检查并修复 Codex 更新后的模型与速度选项缺失、界面与插件异常、
浏览器和电脑操控问题。保留我的配置与会话，完成后做后台核验并清理临时文件。
```

默认采用后台只读验收，不自动打开计算器等测试应用，不切换原生窗口焦点或发送鼠标键盘输入。运行时、插件、窗口枚举等检查会分别报告；真实截图和原生输入测试仅在你明确要求或同意后执行，未执行时会如实注明。

### 更新后统一检查与恢复

项目现在包含统一入口，不需要从某次聊天复制临时脚本：

```powershell
& "$SkillRoot\scripts\codex-after-update.ps1"
& "$SkillRoot\scripts\codex-after-update.ps1" -CheckApp
& "$SkillRoot\scripts\codex-after-update.ps1" -RepairPlugins -RepairApp
```

第一条只检查当前包的安装事务、实时模型目录和插件/运行时；没有当前包的验收记录时，会明确返回 `app-check-needed`，不会因为插件正常就宣称应用补丁正常。第二条还会对当前包运行完整补丁试运行，逐项检查语言、插件、浏览器/电脑控制、Fast 和 Ultra 路径，并清理本次临时副本；可用 `-CheckRoot 'D:\CodexChecks'` 指定空间充足的临时目录。第三条显式修复插件，并在试运行确认需要且兼容时调用带回退保护的完整非手机安装器，会请求正常 UAC 并重启 Codex。已安装但未验收的事务只续做验收；安装器运行中或状态不明时不会再启动一个。

模型白名单默认从当前提供方的 `model/list` 获取可见模型和用户选中的默认模型，保留各模型原有 reasoning/service tiers，避免更新修复回退到旧的写死列表。也可显式传 `-CustomModels @('your-model-a','your-model-b')`；这只控制已有目录项的可见性，不会创造模型或速度能力。恢复启动器默认也使用实时目录；读取失败会停止并给出诊断，而不悄悄使用旧列表。

输出包含机器可读 JSON 状态。可加 `-ReportPath '<新的报告路径>.json'` 保存报告（不会覆盖已有文件）；`-WhatIf` 允许诊断，但不修复插件、不启动安装器、不保存报告。完整包诊断需要临时磁盘空间，不修改已安装应用。工具不会安装定时任务、自动监控或后台自动重启。商店仍可覆盖包内补丁；本入口用于在更新后发现并恢复兼容的已知路径，未知结构会报告不支持并停止安装，不能保证所有未来版本都自动兼容。详细状态与边界见[更新后验证](references/post-update-verification.md)。

外部浏览器扩展验收支持 Chrome 或 Edge。仅在 Edge 安装扩展时，会通过官方诊断检查 Edge 自己的配置目录，无需再往 Chrome 安装扩展，也不会把两个浏览器的用户目录互相映射。实际网页访问仍需分别核验。

**需要手机远控时单独提出：**

```text
使用 codex-windows-fast-patch 修复手机远控，
保留我的第三方 API 配置、原有登录和会话记录。
```

<details>
<summary><strong>Chrome 是否需要额外登录？</strong></summary>

对于明确配置 `requires_openai_auth=false` 的供应商，支持修复特定版本的 `Codex auth token is unavailable` 错误，且保持代理请求头开启、不借用手机授权。这不是所有登录问题的通用绕过，具体条件见[Chrome 兼容说明](references/restriction-debug-cases.md#chrome-custom-provider-request-header-authentication-dependency)。

</details>

## 更新

每次智能体开始使用技能时，包括新电脑第一次使用，都会按流程检查实际加载的副本，并在聊天中报告本地版本、GitHub `main` 版本和结果。刚克隆的副本通常已是最新版。检查由调用技能触发，没有后台定时任务。恢复中断的安装时优先读取原记录，保留安装器使用的脚本。也可以在 PowerShell 中单独检查。

```powershell
$update = Join-Path $SkillRoot 'scripts\update-skill-from-github.ps1'
$check = & $update -SkillRoot $SkillRoot
$check | Select-Object Status, Source, Branch, Installed, Main, CleanMatch, Reason
```

当状态为 `review-main` 时，先用 `git -C $SkillRoot diff $check.Before $check.Main` 核对差异，再执行 `& $update -SkillRoot $SkillRoot -ReviewedMain $check.Main`。智能体会在本项目干净的 `main` 分支上自动完成审查、复核提交、快进和重新读取。开发分支、指定版本和未提交的修改都会保留。Git 拉取失败时会尝试用 GitHub 公开 API 只读核对版本，无法据此安装。加 `-Offline` 可跳过技能联网检查。单独运行 `codex-after-update.ps1` 时，报告会包含 `skillUpdate`，运行中的脚本保持原样。

如果已有自己的 fork，再额外对比本项目的 `main`，不要只检查 fork 是否最新。非 Git 安装副本应核实记录的来源和版本、保留本机修改，需要源码比对时再使用持久源码 checkout；普通诊断不要求用户建立仓库。具体见[远端审查与发布流程](references/remote-review-and-publication.md)。

这是更新修复工具，不是更新 Codex 客户端。普通安装、更新和本机修复不要求用户维护仓库、推送分支或提交 PR。只有人类明确要求智能体为本项目准备、提交或修改 PR 时，才应用 [PR 贡献规范](AGENTS.md#human-directed-pr-contributions)，并按请求范围验证和发布；没有贡献请求时，只报告本地修复结果与验证边界。

## 切换模型提供商与统一会话

| 想做什么 | 使用哪个入口 | 生效时间 |
| --- | --- | --- |
| 切换全局默认后，让旧会话跟随 | 侧栏左下角 →「统一使用默认提供商」 | 已加载的空闲会话立即切换，运行中的任务结束后切换，未加载的下次使用时切换 |
| 让侧聊跟随主会话、跟随默认提供商或单独固定 | 右键侧聊标签、摘要中的侧聊或左侧已置顶的侧聊 →「会话提供商」 | 新侧聊创建时继承，手动选择立即生效，正在执行时等本轮结束 |
| 只让某条会话使用指定提供商 | 侧栏右键或标题菜单 →「会话提供商」 | 点选后立即切换，正在执行时等本轮结束 |
| 一次性统一现有记录，包括归档 | 独立脚本 `sync-codex-provider-history.ps1` | 关闭写入程序后批量处理 |

**切换前请确认目标提供商可信，并且支持所选模型。** 续聊所需的历史消息和项目上下文可能发送给新提供商。名称相同也要核对提供商 ID。

### 会话提供商切换

把下面这段话发给 AI 助手即可。

```text
使用 codex-windows-fast-patch 安装会话提供商切换功能。
保留现有会话和提供商设置，让我能在侧栏切换默认提供商，也能为单条会话固定提供商。
```

这是可选的客户端补丁，常规修复不会自动安装。手动操作时，先用第一条命令预演，确认允许备份、签名、安装和重启后再执行第二条。

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$SkillRoot\scripts\start-provider-routing-repair.ps1"
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$SkillRoot\scripts\start-provider-routing-repair.ps1" -Install
```

已登记 Windows x64 `26.1215.5372`、`8310`、`9514` 及能还原到对应原件的旧版补丁。单独安装走 `-OnlyProviderRouting`，检查两个 ASAR 的六个模块、标签栏和包版本。已是当前补丁时跳过重装。遇到新版本先在本机比对和验证，禁止直接写入未知或混装文件。

同时要求完整非手机修复和供应商切换时，按[组合修复流程](references/local-adaptation.md#combined-repair)使用 `-WithProviderRouting`，在同一份候选包中预演、回读并验收。默认关闭这个选项。只修本地插件时，无需为它重装客户端。

**报错后切不动时**，先看[会话提供商排查手册](references/provider-routing-troubleshooting.md)。客户端会先确认上一轮已经结束，再切换这条会话的提供商。菜单操作不重发消息。切换失败时，核对原因后点目标旁的「点击重试」。确认打勾且模型受支持后，再重试原消息一次。手册附带只读诊断脚本、故障对照表、安装中断处理和离线测试。

使用 64 位 Windows PowerShell 5.1、支持 `node:sqlite` 的 Node.js 和 Python 3.11 或更高版本。缺少 Windows SDK 打包工具时，可在获准下载后给安装命令追加 `-InstallPrerequisites`。安装使用本机客户端生成更新包和回退包。首次安装可能创建并信任本机代码签名证书，需要 Windows 管理员确认。脚本先备份配置与会话索引数据库，再由独立进程原位更新并重启。安装或启动验证失败时会检查原版或尝试回退。重启后查看输出的运行目录中 `run-id.txt` 指向的子目录，检查 `status.json`、`install.log` 和 `result.md`。不要分享本机备份、签名材料或安装包。

### 自动清理

会话供应商补丁预演成功后会清理自己的临时目录。安装成功后，脚本核对目标版本、桌面窗口、核心进程和落盘记录，再删除本次制包目录、签名安装包和回退包。完整非手机修复通过验收后也会清理自己的制包文件。日志和供应商补丁的状态快照默认保留。可从供应商安装记录的 `cleanup` 或完整修复记录的 `cleanupStatus` 单独查看清理结果。失败、回退或验收不全时保留材料。

需要留包排查或回退时加 `-KeepArtifacts`。仅供应商专项安装可用 `-Install -RemoveRunBackup` 在成功后连同本次专用快照一起清理，两种选项互斥。清理后无法再用这些包或快照回滚。[查看清理范围](references/deployment-and-cleanup.md)

- 点侧栏左下角的名称，展开「默认提供商」即可切换。下面一行能直接开关统一。子菜单底部有「切换说明」和需要确认的「恢复原有绑定」。
- 也可以打开「设置 → 模型提供商与网关 → 会话提供商」。**统一使用默认提供商**默认关闭。关闭时普通会话各用各的，开启后，没有单独指定的普通会话跟随默认提供商。已加载的空闲会话立即切换，运行中的任务继续用原提供商，任务结束后自动应用最后一次选择。未加载的历史会话在下次使用时切换。再关闭时，这些会话各自用回原来的提供商。
- 「快速切换默认提供商」始终显示。点选后核对当前默认值，纯切换核实成功后无需重启。未统一时，新会话和主动选择「跟随默认提供商」的侧聊都会使用新默认值。名称相同时看域名，仍相同时看 ID。超过五家可按名称、域名或 ID 搜索。列表靠近窗口底部时会自动向上展开，内容过长时在列表内滚动。鼠标悬停或点击圆圈问号可查看说明。在本机三点菜单里切换已有提供商时，配置和实际默认值核对通过后无需重启。改动网关、登录方式或无法核实时，仍按原生提示处理。
- 右键会话或打开会话标题菜单，悬停「会话提供商」或按右方向键展开。选完立即切换。核实绑定前显示「切换中」，核实成功后才打勾。若显示「任务结束后切换」，可以继续改选。旧版保存的规则或尚未打开的会话可点「立即切换」，无需先发消息。点名称直接固定到这一家，按 Esc 退出不改动。首项取消单独指定，统一开启时跟随默认，关闭时使用原提供商。「固定到原提供商」能让这条会话在统一开启时仍使用原提供商。单独指定不随统一开关改变。续聊时相关历史和项目上下文可能发送给新提供商。
- **侧边聊天默认跟随主会话。** 右键顶部侧聊标签、「摘要 → 侧边聊天」中的条目，或左侧栏已置顶的侧聊，打开「会话提供商」。三个入口共用同一设置。假设主会话固定在 B，全局默认从 A 改成 C，选「跟随主会话」的侧聊仍用 B，选「跟随默认提供商」的侧聊会从 A 改用 C。直接点某一家就固定到该提供商。关闭统一开关也会保留侧聊的选择。模型需单独核对。
- 「恢复原有绑定」关闭统一并清除全部单条覆盖。已加载的空闲会话立即恢复，正在执行的会话在任务结束后恢复，未加载的会话下次使用时恢复。侧聊重新跟随主会话，全局默认值不变。请保留 `<CODEX_HOME>\cwfp-provider-routing-v1.sqlite`，它记录策略、会话 ID 和首次记录时的提供商 ID。更早被批量统一覆盖的绑定只能从当时的备份找回。
- **由 Agent 创建的独立会话**保存后也能统一切换或单独指定。它的侧聊保留两种跟随方式。遇到菜单无法读取时，可查看[来源排查步骤](references/provider-routing-troubleshooting.md#独立会话显示读取失败)。
- 支持本机普通会话和持久侧边聊天。运行中的任务会继续，跨提供商发送或排队被拒时请等任务结束再试。安装后，即使关闭跟随，普通会话取消订阅后也采用零秒卸载延迟，重新打开时可能需要重新加载。

### 独立统一会话 · 无需安装客户端补丁

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\sync-codex-provider-history.ps1" -DryRun
```

预演时检查目标 ID、受影响文件、读取错误和备份空间。默认取 `config.toml` 顶层的 `model_provider`，缺省为 `openai`，也可用 `-Provider <ID>` 指定。若提示有在线跟随、固定或待恢复记录，请先处理，避免覆盖统一结果。确认后关闭桌面端、CLI 和其他写入程序，保留相同参数并去掉 `-DryRun` 执行。

脚本保留双库同步、缺失记录迁移和可选的 `-RepairMissingCwdDirs`。它会同时核对普通及归档记录的首行和最后一条适用的会话设置事件。读取 `.jsonl.zst` 需要 Python 的 `zstandard`。损坏文件默认阻止写入，显式跳过时数据库仍会更新。原文件、数据库备份和清单默认放在 `<CodexHome>\backups_state\history-sync-agent` 下，请妥善保管。详细步骤和验收见 [历史恢复操作](references/provider-workflows.md#provider-history-sync)。

## 哪些修复会重新安装 Codex

是否重装取决于故障原因，不是每次使用 skill 都会重装：

| 修复内容 | 通常的处理方式 |
| --- | --- |
| 会话提供商切换（`-OnlyProviderRouting`） | 首次启用需修改客户端并重新安装，之后通过新入口切换无需重装 |
| Fast Mode、Power/Ultra、客户端过滤导致的模型不显示 | 修改客户端后重新安装 |
| 语言重置、Goal / 插件 / 浏览器 / Any App 的客户端入口异常 | 修改客户端后重新安装 |
| 手机远控的入口、配对或版本问题，新建对话 `inputSchema` 报错 | 需要修改客户端或原生程序时重新安装 |
| Chrome / Computer Use 的缓存、运行时路径、市场配置，以及已支持的 Chrome 登录依赖错误 | 通常只修本地环境，不重装 |
| 模型目录补全、历史会话可见性、缺失工作目录、备份、配对后的 API 地址 | 通常只改配置或数据，不重装 |

同样是“浏览器不能用”或“模型不显示”，也可能只是缓存或配置问题，以实际检查结果为准。

### 重装期间会发生什么

**可以直接在当前 Codex 对话里发起修复。** 需要安装时，由智能体安排独立安装进程接手，让安装在 Codex 窗口关闭后仍能继续。

1. 开始前，智能体应说明本次是否需要重装，先备份并保存修复进度；需要管理员权限时，按 Windows 提示授权。
2. 重装期间，Codex 窗口会退出，当前修复对话可能中断，应用会暂时无法使用。这是安装过程中的预期现象，不代表配置或会话记录被清空。
3. 安装完成后，若 Codex 没有自动打开，就手动打开它，回到**原来的修复对话**发送“继续”，让智能体检查安装结果、完成验收和清理，不必重新开一轮修复。

这里的“重装”采用保留用户数据的原位更新，不是先卸载再安装。**如果安装明确报错，或安装完成后仍打不开，就需要按失败处理并排查，不能当作正常等待。**

可恢复安装器会在日志旁保留独立的状态文件，记录源版本、目标版本、安装进程、验收和清理结果。重启后可用 `scripts/get-model-experience-repair-status.ps1 -StatePath <状态文件路径>` 只读查询；如果又更新了 Codex，应先确认新版本是否已替代旧修复，避免重复安装。详细步骤和配置变更核对见[更新后续接与验收](references/post-update-verification.md)。

ASAR 解包和打包优先复用 npm 缓存中可运行的本地工具，不依赖 npm 的在线索引或离线索引元数据；仅在没有可用工具时沿用 npx/pnpm 获取方式。已选定工具执行失败时直接停止，不通过重新下载掩盖归档错误。正式打包在复制应用目录之前检查 Windows SDK 工具，避免完成耗时补丁后才发现缺少打包依赖；现有有效 SDK 缓存可复用。

## 更多帮助

| 想了解什么 | 文档 |
| --- | --- |
| 完整执行流程、参数和备份操作 | [SKILL.md](SKILL.md)，供智能体与维护者按需查阅 |
| 模型、浏览器、插件或安装故障 | [常见问题排查](references/restriction-debug-cases.md) |
| dots 新入口缺失、账号与云端访问条件 | [dots 只读诊断](references/dots-diagnostics.md)，不包含云端资格解锁 |
| 手机远控的授权、配对和 API 问题 | [手机远控排查](references/remote-control-debug-cases.md) |
| Win10 截图的适用版本与验证范围 | [Win10 截图兼容说明](references/win10-computer-use-screenshot-backend.md) |
| 本机是 Win11，如何分析和验证 Win10 截图问题 | [Win10 客体与独立验证工具](references/win10-validation-on-win11.md) |

仍有问题请[提交 issue](https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill/issues/new)，附上 Windows / Codex 版本、问题现象和脱敏日志。不要上传 `auth.json`、API key、OAuth token 或浏览器资料；敏感信息处理见 [SECURITY.md](SECURITY.md)。

<p align="center">感谢 <a href="https://linux.do/">LinuxDo 社区</a> 的讨论与反馈。</p>
