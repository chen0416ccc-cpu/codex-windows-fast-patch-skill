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

这是社区维护的 **Agent Skill**。

> [!WARNING]
> **仅支持 Windows。部分修复包含重新安装 Codex 的步骤。** 期间应用会关闭，当前对话可能中断；安装完成后重新打开 Codex，回到原修复对话发送“继续”即可接着处理。具体见[重装说明](#哪些修复会重新安装-codex)。

## 能修复什么

| 问题 | 覆盖范围 |
| --- | --- |
| **模型与速度选项缺失** | Fast Mode、在模型列表添加想要的模型、Power 拖动条、Ultra 开关 |
| **界面与插件异常** | 强制汉化、Goal 等入口消失、插件市场与安装按钮不可用 |
| **浏览器不可用** | 内置浏览器、Chrome 控制、自定义供应商下特定的登录依赖错误 |
| **电脑操控异常** | Computer Use / Any App、跨调用窗口操作、部分 Win10 截图故障 |
| **手机远控失效** | 入口、二维码、配对和版本过期问题，第三方 API 登录下实现原生远程操控 |
| **[会话提供商切换](#切换模型提供商与统一会话)** | 快速补丁实现可以在侧栏快速切换默认提供商，点击即换无需重启Codex |
| **会话异常** | 新建对话 `inputSchema` 报错、切换供应商后历史消失、恢复后目录缺失、切换供应商后旧会话无法使用 |
| **配置管理** | 配置、技能和市场的备份恢复 |

手机远控为可选功能，普通修复不会自动启用。

## 安装

准备好 Windows 版 Codex Desktop、Git，以及支持 Agent Skills 的 AI 助手。在 PowerShell 中执行：

```powershell
$SkillRoot = "$env:USERPROFILE\.codex\skills\codex-windows-fast-patch"
git clone https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill.git $SkillRoot
```

这一步只安装 skill。完成后重启使用它的 AI 助手，让其加载技能。

Claude Code 可将目标改为 `$env:USERPROFILE\.claude\skills\codex-windows-fast-patch`；其他客户端使用各自的 skills 目录。后续命令中的 `$SkillRoot` 都应指向你的实际安装位置。已经安装过的副本直接按下文更新，不要重复克隆。

## 使用

**安装后，直接向 AI 助手描述问题，例如：**

```text
使用 codex-windows-fast-patch，检查并修复 Codex 更新后的······（填写你遇到的问题或想修复和添加的功能）。保留我的配置与会话，完成后做后台核验并清理临时文件。
```

**需要手机远程控制功能时单独提出：**

```text
使用 codex-windows-fast-patch 修复手机远控功能，
保留我的第三方 API 配置、原有登录和会话记录。
```

## 更新

每次智能体开始使用技能时，都会按流程检查本地skills版本，自动更新版本至与github最新版本对其。

```powershell
$update = Join-Path $SkillRoot 'scripts\update-skill-from-github.ps1'
$check = & $update -SkillRoot $SkillRoot
$check | Select-Object Status, Source, Branch, Installed, Main, CleanMatch, Reason
```

如果已有自己的 fork，再额外对比本项目的 `main`，不要只检查 fork 是否最新。具体见[远端审查与发布流程](references/remote-review-and-publication.md)。

这是更新修复工具，不是更新 Codex 客户端。普通安装、更新和本机修复不要求用户维护仓库、推送分支或提交 PR。只有人类明确要求智能体为本项目准备、提交或修改 PR 时，才应用 [PR 贡献规范](AGENTS.md#human-directed-pr-contributions)，并按请求范围验证和发布；没有贡献请求时，只报告本地修复结果与验证边界。

## 切换模型提供商与统一会话

| 想做什么 | 使用哪个入口 | 生效时间 |
| --- | --- | --- |
| 切换全局供应商后，全部会话跟随此供应商 | 侧栏左下角 →「统一使用默认提供商」 | 已加载的空闲会话立即切换，运行中的任务结束后切换，未加载的下次使用时切换 |
| 让侧聊跟随主会话、跟随全局提供商或单独指定 | 右键侧聊标签、摘要中的侧聊或左侧已置顶的侧聊 →「会话提供商」 | 新侧聊创建时继承，手动选择立即生效，正在执行时等本轮结束 |
| 只让某条会话使用指定提供商 | 侧栏右键或标题菜单 →「会话提供商」 | 点选后立即切换，正在执行时等本轮结束 |
| 设置一家提供商的上下文窗口 | 在「会话提供商」「默认提供商」或设置页的快速切换列表中，点提供商右侧的滑杆图标 | 新会话创建时生效，已有会话在空闲后下次发送时生效 |
| 让同一模型在各家提供商下使用相同的窗口 | 侧栏左下角 →「模型上下文设置」→ 开启「启用模型特调」，按名称或 ID 搜索模型 | 只覆盖已单独设置的模型，关闭后保留数值并恢复跟随提供商 |
| 一次性统一现有记录，包括归档 | 独立脚本 `sync-codex-provider-history.ps1` | 关闭写入程序后批量处理 |

**切换前请确认目标提供商可信，并且支持所选模型。** 续聊所需的历史消息和项目上下文会发送给新提供商。名称相同也要核对提供商 ID。

### 供应商快捷切换补丁安装

把下面这段话发给 AI 助手即可。

```text
使用 codex-windows-fast-patch 安装会话提供商切换功能。
```

这是可选的客户端补丁，常规修复不会自动安装。

### 设置上下文窗口和压缩阈值

点滑杆只打开设置，点提供商名称才会切换。Windows 原生菜单使用「提供商上下文设置」子菜单。主会话和侧聊各自按实际使用的模型和提供商选择窗口。

「启用模型特调」默认关闭，与「统一使用默认提供商」互相独立。开启后，**模型特调优先于提供商设置**，两者都没设置时沿用原配置。例如，提供商 A 设为 64K，B 设为 512K，单独设为 128K 的模型在两家都用 128K。关掉特调后，该模型在 A 用 64K，在 B 用 512K。

可以选预设或手填 token 数，1K 为 1,000。自动压缩阈值默认取窗口的 85%，也可手填小于窗口的正整数。保存不会打断当前任务。实际容量受模型和服务限制，调大窗口无法恢复已压缩的历史。[查看生效时机和限制](references/provider-workflows.md#context-settings)

### 自动清理

会话供应商补丁预演成功后会清理自己的临时目录。安装成功后，脚本核对目标版本、桌面窗口、核心进程和落盘记录，再删除本次制包目录、签名安装包和回退包。完整非手机修复通过验收后也会清理自己的制包文件。日志和供应商补丁的状态快照默认保留。可从供应商安装记录的 `cleanup` 或完整修复记录的 `cleanupStatus` 单独查看清理结果。失败、回退或验收不全时保留材料。[查看清理范围](references/deployment-and-cleanup.md)

### 独立统一会话 · 无需安装客户端补丁

把下面这段话发给 AI 助手即可。

```text
使用 codex-windows-fast-patch 统一会话供应商，使得在当前所使用供应商下可以使用所有会话。
```

## 哪些修复会重新安装 Codex

是否重装取决于故障原因，不是每次使用 skill 都会重装：

| 修复内容 | 通常的处理方式 |
| --- | --- |
| 会话提供商切换补丁（`-OnlyProviderRouting`） | 首次启用需修改客户端并重新安装，之后通过新入口切换无需重装 |
| Fast Mode、Power/Ultra、客户端过滤导致的模型不显示 | 修改客户端后重新安装 |
| 强制汉化、Goal / 插件 / 浏览器 / Any App 的客户端入口异常 | 修改客户端后重新安装 |
| 修复手机远控、配对或版本问题，新建对话 `inputSchema` 报错 | 需要修改客户端或原生程序时重新安装 |
| Chrome / Computer Use 的缓存、运行时路径、市场配置，以及已支持的 Chrome 登录依赖错误 | 通常只修本地环境，不重装 |
| 模型目录补全、统一会话供应商、找回丢失的历史会话、缺失工作目录 | 通常只改配置或数据，不重装 |

同样是“浏览器不能用”或“模型不显示”，也可能只是缓存或配置问题，以实际检查结果为准。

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
