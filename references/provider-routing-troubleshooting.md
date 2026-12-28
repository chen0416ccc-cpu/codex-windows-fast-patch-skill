# 会话提供商切换排查手册

遇到「已选 B 却仍在用 A」「报错后再发总说运行中」「快速切换后仍要求重启」「右键菜单报错」时，先保留现场，按下文查一条会话。文中的 A、B、C 都是示例 ID。

## 先选对工具

| 目标 | 操作 | 影响 |
| --- | --- | --- |
| 让旧会话跟随默认提供商 | 安装会话提供商切换补丁，打开「统一使用默认提供商」 | 已加载的空闲会话立即切换，运行中的任务结束后切换，未加载的历史会话下次使用时切换 |
| 调整某一条持久侧边聊天 | 右键顶部标签、摘要中的条目或左侧栏置顶项 → 会话提供商 | 可选「跟随主会话」「跟随默认提供商」或固定到一家。只影响此侧聊 |
| 单独固定或修复一条会话 | 侧栏右键或标题菜单 → 会话提供商 | 两种模式都能指定。首项清除覆盖，「固定到原提供商」保留例外 |
| 一次性整理本地历史及归档 | 看 [独立统一会话](provider-workflows.md#provider-history-sync) | 可在原版运行。先预演和备份，确认批量范围并停止写入后才执行 |
| 只想找出卡住的原因 | 运行下面的只读命令 | 不需要安装补丁，不发送消息，不改策略 |

每次切换前核对目标提供商的身份和模型支持。继续对话可能向新提供商发送过往消息及项目上下文。不要为了复现问题代用户重发旧消息。不要把整份日志、配置、数据库、签名材料或安装包附在反馈中。

## 第一分钟先取得证据

1. 按会话 ID 确认目标。标题可以重复。用 Desktop 的线程列表或可用的本地只读 RPC 查实时状态、活动标志和更新时间。记下出错时间和时区，区分最后一次收到上游响应和后来被本地拦截的操作。
2. 从 Skill 根目录运行以下命令。`$ThreadId` 换成目标 UUID。使用 Python 3.11 及以上版本。可删去 `--include-http` 跳过日志查询。

```powershell
$ThreadId = '<目标会话 UUID>'
python -I -X utf8 .\scripts\diagnose-provider-routing.py --thread-id $ThreadId --include-http
```

3. 脚本默认查 `%USERPROFILE%\.codex`。另一个 Desktop 数据目录用 `--codex-home` 显式指定。索引目录按 `--sqlite-home`、配置的 `sqlite_home`、进程的 `CODEX_SQLITE_HOME`、Desktop 主目录依次选取。策略库始终跟主目录。不要把隔离 CLI 的 home 当作 Desktop，也不要全局改环境变量。
4. 脚本以 `mode=ro` 和 `query_only` 打开 SQLite，按会话 ID 查询，逐库取快照。只显示必要的 ID、状态、时间、数量和错误分类。可选的 HTTP 提示从该会话最近 250 条日志中最多取 8 条，按 UTC 列出。有日志来源字段时，只保留本构建 HTTP 客户端中能识别出单个 Responses 地址的记录。旧结构只给数字提示。对外分享报告也要先去掉会话、模型和提供商标识。

| 读数 | 来自哪里 | 怎样解释 |
| --- | --- | --- |
| `config_default` 与 `config_model` | `config.toml` 的 `model_provider` 和 `model` | 两个独立选择。配置层可覆盖默认值，运行时以 `modelProvider/list.defaultProviderId` 为准 |
| `policy.follow / mode / pin / original` | `cwfp-provider-routing-v1.sqlite` 中的 `policy`、`routes` | 开关、单条意愿和首次接管时的原 ID。旧版 `allow_pins=0` 会暂停固定，不可静默恢复 |
| `index.provider / model` | `state_5.sqlite` 的 `threads` | 当前磁盘索引。与 `thread/read.modelProvider`、实际加载状态一起核实 |
| `estimated_target / binding_differs` | 由基础配置和策略推算 | `true` 说明目标与索引不同。核对是否未加载、仍有任务、正在重载或切换失败。检查菜单和实时状态 |
| `last_turn` | `thread_history_1.sqlite` 中按 `rollout_ordinal` 倒序的最后一轮 | 历史投影可能滞后。`failed` 不代表现在空闲，更不能拿它单独授权卸载 |
| `recent_http_hints[].matches_target_host` | 可选日志与目标配置的主机名比对 | `true` 表示请求的主机名与**当前推算目标**一致。只有能可靠取到两边主机名时才提供。相同主机可以对应多个 ID。脚本不输出主机名、请求路径、参数和响应正文 |
| `queued` | `queue_1.sqlite` 的 `queued_items` | 仅反映该会话仍在本机队列的条数。先确认是否已经提交，避免重复发送 |
| `warnings / live_status` | 读取边界 | 缺库、锁定、旧表或目标不存在会降级。`null` 和 `unknown` 只表示未知，不能按 0 或空闲处理 |

**选择顺序**　单独固定取指定 ID，固定到原提供商取首次记录的 ID。侧聊选「跟随默认提供商」时，`mode=default` 直接采用当前默认 ID，即使关闭统一也会跟随。没有单独指定的持久侧聊跟随主会话的目标 ID。其余普通会话在统一开启时取当前默认 ID，关闭时取原 ID。若从未接管过，则沿用原绑定。名称只是显示文字，重名时查主机名，再看 ID。同名同域名也可以对应不同的配置。禁用、已删除或受组织管理的目标应停止并请用户另选，不自动转发到其他服务。

## 上下文设置没有按预期生效

1. 确认会话实际使用的提供商 ID 和模型 ID。名称和域名可能重复。左下角的「启用模型特调」与「统一使用默认提供商」相互独立。模型特调开启时，模型值优先于所有提供商设置。关闭时保留特调记录。
2. 如果保存后仍显示旧值，先看下一轮的 `thread/tokenUsage/updated`。核心有时会扣除预留空间，例如设置 128,000 时可能返回 121,600。正在运行、已经排队或首次保存前的会话会沿用原值，避免中断任务或丢失还没有落盘的会话。切换供应商、恢复默认绑定和关闭模型特调都不会清掉上下文规则。
3. 若提示另一窗口修改过设置，重新打开后按最新记录编辑。手填压缩阈值必须为小于窗口的正整数。不要通过修改全局配置解决单一模型或提供商的问题。完整验证步骤见[上下文设置](provider-workflows.md#context-settings)。

## 快速切换列表贴住窗口底部或看起来有重复项

如果设置页靠近窗口底部，旧版快速切换列表可能在第一次展开时仍按未完成布局的高度定位，底部内容会被窗口裁掉。先把窗口拉高或滚动设置页只能暂时绕过这个显示问题，不能作为安装成功的判断。

当前补丁在打开列表时同时测量实际高度、可滚动内容高度以及锚点上下的可用空间。底部空间不够时列表向上展开，内容超过可用区域时在列表内部滚动。打开后的下一帧会再次定位，以覆盖 Chromium、Shadow DOM 和 top layer 的异步布局。回归测试把设置面板固定在短窗口底部，确认弹出框的上下边界都在视口内，并滚动到最后一个提供商检查仍可访问。

如果已经安装过旧版会话提供商补丁，更新器会按 `cwfp-routing-*` 标记拆出旧注入内容，先核对恢复后的模块完整哈希，再写入新版 UI。它不会把旧注入内容当作原始文件，也不会因为 UI 源码变动而误报“已安装”。

名称和地址相同的提供商不是同一项。列表会在需要时显示提供商 ID，例如 `openai · aihub.top · openai-custom` 和 `openai · aihub.top · magpie`。切换前用 ID 区分目标，不要因为显示名称相同就删除或合并配置。删除其中一项可能破坏它自己的模型目录、认证方式或会话绑定。

## 点选以后仍显示原提供商

第八版只有确认结束的失败会话会立即重载。普通会话只保存策略，目标已经是 B 时再次点同一行还会被忽略。菜单中的「待切换」可能一直持续到下次恢复或发送。第九版区分下面几种情况。

| 菜单 | 要核实的事实 | 处理 |
| --- | --- | --- |
| 切换中 | 正在核对、卸载或重新加载，旧值仍是最近一次确认的绑定 | 等待完成。应用内菜单自动刷新，Windows 原生菜单重新打开再看 |
| 任务结束后切换 | 本轮仍在运行、等待审批或最后一轮仍在进行 | 保留本轮，允许改选。收到完成或空闲通知后，按最新设置切换 |
| 立即切换 | 会话尚未加载，或旧版本保存的选择尚未应用 | 可直接点选。打开菜单查看不会改变绑定 |
| 点击重试 | 切换未完成，可能是其他窗口占用、身份或路径改变、上轮结束状态无法确认 | 先核实原因。若自动恢复未完成，重新核对实时绑定和索引。重试只尝试更改绑定 |
| 勾 | 读取到的提供商 ID 与所选规则的目标一致 | 仍需核对模型。菜单不会向目标服务发送测试消息 |

1. 用 `thread/loaded/list` 的全部分页确定本连接的加载集合，按 ID 读取父级。改主会话后只同步继承这条规则的已加载侧聊。独立跟随默认值和固定到某家的侧聊保留选择。未加载的父级可能已固定，查询归属不需要唤醒它。全局切换不能扫描改写历史。手动选择某条未加载的会话时允许单独恢复并核验该条。
2. 快捷入口调用 `modelProvider/default/set`。原生入口写入配置并通过读回检查后调用 `syncDefault`，后者只同步当前值，不能再次写默认配置。打开菜单的 `get` 也不能代替写入。
3. 用客户端现有的 `registerInternalNotificationHandler` 接收 `turn/completed` 和 `thread/status/changed`。两种通知可以先后到达，且有时先于规则保存。按会话合并，只有尚有变更的会话才补查。每次重新核实连接、归属、活动标志、提供商列表和最新策略。用户改回当前值时撤销等待。失效连接和归档或删除的会话停止处理。恢复和发送入口继续复查，不能只依赖通知。
4. Windows 上首次重载可能把同一绝对路径变成带 `\\?\` 前缀的形式。按 Windows 规则规范化后比较，同时核对 ID、归属、旧提供商与索引。仅因前缀变化报错还可能阻止回退。若冷启动时索引已经匹配，`turn/start` 仍要求先恢复未加载的会话，否则可能返回 `thread not found`。
5. 用 `--switch-only` 测试真实核心和本机回环服务。保持一次响应未完成，切换、撤销、再次改选默认值，检查原任务没有中断，完成后在下次发送前读取实际绑定。再验证空闲侧聊、单独跟随、固定例外、冷启动和全量恢复。单看目标 ID 或下一条消息成功，无法判定切换时机。

## 独立会话显示读取失败

若一条看起来正常的主会话显示「读取失败，点击重试」，而其他会话可以展开，先看来源和实际安装版本。旧版只接受来源为空或 `user` 的会话。由 Agent 创建、后续由用户直接操作的独立会话可能带有 `agent_created_thread`。旧版让这条记录进入右键菜单，却在读取时拒绝它，菜单把原因折叠成了重试。统一切换也会跳过主会话，侧聊解析父级时还会失败。

1. 先运行只读诊断。看主会话的 `index.kind` 及侧聊的 `index.parent_kind`。第八版将满足条件的独立主会话标为 `agent_created_thread`。真正的子代理应显示 `subagent`，无法核实来源时看 `thread_unverified`、`parent_unavailable` 等警告。不要依据标题判断。索引估计无法确认实时托管、共享和活动状态。
2. 从 `thread/read` 核对 `threadSource` 与 `source`，例如前者为 `agent_created_thread`、后者为 `vscode`。要求本地、持久、有匹配的索引路径和来源、无附属父级、无代理身份、无 `parentThreadId`，且 `thread_spawn_edges` 中没有该 ID 的子记录。普通分支可带有 `forkedFromId`。切换前在同一写入事务内再核对路径、来源、归档、附属和派生关系。若证据冲突，先检查实际索引目录和核心版本。
3. 旧版已开启统一也可能继续向 A 发送。升级后，在相同的统一设置下，用模拟服务把默认从 A 改到 B，对比普通会话和独立会话各自的请求地址。两者都要验证未加载时的菜单、恢复、发送和侧聊继承。单看 `notLoaded`、旧的进行中历史投影或菜单勾选，无法判定发送结果。不要更改原始来源、伪造父级、批量同步或重放真实消息。
4. 另测刚创建的会话第一次从 A 切到 B 再恢复 A。只测重启后恢复会漏掉首次卸载超时。第八版给独立会话的创建请求设置零秒空闲卸载延迟，保留创建时的模型和提供商参数。保存后再核实身份并应用策略。仍在运行或被其他窗口使用时要等待，不强制卸载。
5. 应用内菜单和系统原生菜单都只显示已知本地原因。永久不支持的类型直接说明原因，临时读取故障才允许重试。原生菜单需要重新打开。切勿把上游原始错误、凭据、请求地址或用户路径显示在菜单里。

## 侧边聊天仍然请求旧提供商

主会话用 B，侧聊选了 B 支持的模型却向 A 发请求，可能得到 404。旧版把附属会话排除在外，又漏掉了侧聊创建请求。右侧模型选择与提供商绑定分开保存。先查实际请求主机和模型，避免反复更换模型或统一整个历史库。

1. 用侧聊自己的 ID 运行只读诊断。`index.attached` 为真表示索引里有关联。`index.provider` 是侧聊当前绑定，`parent_estimated_target` 是主会话预计使用的提供商，`estimated_target` 还会考虑侧聊自己的指定。主会话要等任务结束后切到 B 时，跟随它的空闲侧聊可先使用 B。关闭统一模式后，主会话单独指定的 B 仍有效。侧聊指定 C 时只有该侧聊用 C。侧聊选择「跟随默认提供商」时使用 `op=route,mode=default`，每次从 `modelProvider/list` 读取当前默认 ID。切勿调用更改全局默认值的 `op=default`。即使两种跟随目标暂时相同也要按模式显示唯一选中项。
2. 用 `thread/read` 的 `attachedToThreadId` 与 `threads.attached_thread_parent_id` 交叉确认。普通分叉也有 `forkedFromId`，子代理使用 `parentThreadId`。遇到 `parent_unavailable`、`invalid_attachment` 或 `attachment_cycle_or_depth`，先核对主会话和归档状态，禁止猜测默认值或批量修复。磁盘判断无法确认共享、托管和运行中限制。
3. 新建持久侧聊时，`thread/fork` 的 `threadId` 是来源会话。仅对本机用户的 `attachToSource:true` 传入目标 `modelProvider`，保留外层 `params.request` 及模型。勿改来源会话。已有侧聊即使没有单独规则且统一关闭，也要查主会话。恢复、发送和队列入口复查关联、原绑定和目标。策略或关联改变时停止本次转发。
4. 若重启后侧聊模型变成全局模型，检查冷恢复的 `thread/resume`。即使提供商未变化，省略模型也可能回到全局值。内部重绑和外部恢复都要保留侧聊模型，显式模型优先。测试时让侧聊与全局选不同的模型，核实回环服务收到的模型名和路径。不要向真实服务重发旧消息。
5. 顶部标签与左侧置顶项共用标签菜单，摘要列表使用同一个侧聊条目生成函数。这个版本有两份异步加载的 `hy81` 模块，加载顺序不固定。两份都要更新。分别测试应用内菜单与 Windows 原生菜单，从标签指定、在摘要核对、从置顶项恢复跟随，再回到标签核对。原生菜单预读超时时应保留其他操作。应用内菜单展开时重新读取，避免展示旧选择。

### 旧错误还留在历史索引时

一次实际排查中，A 返回 404，切回 B 后新一轮在 B 收到 200 并正常完成，但 `thread_turns` 仍把更早的失败列在最后。脚本保留原始历史读数，同时用以下两条警告提示时间差。

- `index_newer_than_history_check_live_turn` 表示会话索引更新时间晚于历史轮次。改设置也能更新时间，不能仅凭这一项认定有新请求。
- `http_newer_than_history_check_live_turn` 表示这条会话还有更晚的请求线索。按 UTC 对齐最近的 `thread_settings_applied`、`task_started`、目标主机和响应状态，再按同一 `turn_id` 找 `task_complete` 或 `turn_aborted`。实时状态优先查 `thread/read` 和 `thread/turns/list`。不要根据旧 404 去重装、迁移或自动重试。

一次对话可产生多次模型请求。HTTP 200 只说明该次请求收到成功响应，还要看同一轮的完成事件、错误字段和是否有最终回复。若只有 `turn_aborted`，应记录为已中断。若 `task_complete.error` 非空，按失败处理。全局模型、恢复会话时短暂记录的模型、真正开始该轮前的模型可能不同，按紧邻发送的记录核实。

## 看现象定位故障

| 现象 | 核实与处理 |
| --- | --- |
| 400、404、`modelNotFound` | 核对出错时间、实际目标 ID、请求所用模型和服务支持的模型 ID。400 还可能是参数或协议问题，404 也可能是路径或网关部署问题。切换提供商不会替换模型。只在需要时单独调整模型，并说明界面可能写回共享配置 |
| 原先有上游错误，之后每次立即出现「会话正在运行」 | 若没有新上游记录，最后一轮已失败且队列为空，检查 `systemError` 被当成 `active` 的旧版缺陷。按下节验证，禁止清空历史、删队列或批量迁移 |
| 菜单已选 B，索引还是 A | 先看当前使用的 A 与目标 B。切换中等待读回，运行中等本轮结束，未打开的会话可点「立即切换」。失败时核对原因后点「点击重试」。勾只表示本机绑定与选择一致，需另外核实目标服务支持的模型 |
| 仍有活动任务或等待授权 | 让该轮继续使用原提供商。换供应商的发送或入队可能被拒，任务结束后再试。不要强制取消、重启或清空审批 |
| 自动恢复未完成、路径不符、被其他窗口占用 | 暂停重试并重新读取目标 ID、路径、绑定、加载列表和策略。确认是否有第二个窗口、切换过连接或自定义数据库目录。先保全当前数据，只处理这条会话 |
| `Cannot serialize value`，尤其是设置过单条例外后才出现 | `node:sqlite` 的行对象没有普通原型。Desktop 的序列化器会拒绝嵌套的这种对象。显式拣选字段构造普通对象，再用实际构建的序列化器测试读取、保存、重开、恢复 |
| 手动切换一次后，快捷切换也总提示重启 | 原生设置写入配置，快捷入口调用 `modelProvider/default/set`。必须重读默认 ID、配置和同一个客户端，刷新本地配置缓存。旧回调捕获的初始 ID 可能过时。只有纯提供商选择且网关定义、授权方式、要求和连接检查一致时才清除过期提示。网关编辑、登录方式修改、断连或检查失败仍保留原生提示 |
| 侧栏有入口，标题菜单没有，或出现旧弹窗 | 分别测试侧栏和标题菜单。应用菜单挂载 React 子菜单，系统原生菜单预先读取可序列化描述，读取超时应保留其他项目。检查两处入口、悬停、右方向键、Esc、快速重开、长列表和不可用项。旧弹窗测试只覆盖旧控件 |
| 会话不见或目录缺失 | 先查归档、项目目录、会话来源和历史索引。远程、共享、子代理、自动化、临时与归档会话不适用在线路由。历史整理与恢复目录见独立入口 |

## 为什么出错后要再查最后一轮

曾有会话由 A 接收不支持的模型并返回 404。用户随后固定 B。策略库已经保存 B，索引仍为 A，后续操作全部被本地拦住。旧逻辑把所有非空闲状态当作运行中。`systemError` 可以在失败结束后持续存在。另一个极端是无条件把它当成空闲，这可能打断刚开始的任务。

1. 从 `thread/read` 确认 ID、来源、当前提供商、路径、活动标志及加载状态。普通 `idle` 可按需切换。冷恢复允许 `notLoaded`。活动任务、非空活动标志、挂起审批或未知状态拒绝跨提供商切换。
2. 对 `systemError` 调用 `thread/turns/list`，参数用 `{threadId, sortDirection: "desc", limit: 1, itemsView: "notLoaded"}`。只取一轮元数据。该构建接受 `failed`、`interrupted`、`completed` 三种终态。没有轮次 ID、`inProgress`、未知枚举、读取失败均不放行。
3. 再读线程。已加载的失败会话在取消订阅前复查同一个轮次和状态，确认身份、路径、绑定未漂移。等待真正卸载。`thread_unload_delay_secs=0` 只缩短普通本机会话取消订阅后的延迟，不能终止正在运行的任务。
4. 仅对 ID、原绑定、归档标记和路径都匹配的单行做事务更新。原生 `thread/resume` 指定目标并核对实际返回值。失败时尝试恢复原绑定和订阅。若回退也失败，明确提示重新核查，禁止沿旧路由继续发送。
5. 菜单保存规则后立即切换空闲会话和已确认结束的失败会话。菜单不调用发送，也不重放历史。用户紧接着点重试时，同一会话的请求等待那次绑定完成。失败则拦下该次发送。在恢复、发送和队列入口复查已有策略。
6. 两条入口都要测。Desktop 的客户端队列和内部扩展请求走不同分发路径。`thread/start`、`thread/fork`、`thread/resume` 可能包在 `params.request` 里，保留外层选项。内部探测要避免再进入路由。另测 `turn/start`、`turn/addUserMessage`、`thread/queue/add` 和 `thread/queue/start`。勿把其他线程的状态或响应串到本线程。

## 安装与中断后的处理

在已核实来源的完整 Skill 根目录，用 64 位 Windows PowerShell 5.1 运行。`$SkillRoot` 是含有 `SKILL.md` 的目录。第一条调用只做预演。第二条在用户同意备份、签名、安装和短暂重启，且其他任务可安全中断时执行。

```powershell
$SkillRoot = (Get-Location).Path
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$SkillRoot\scripts\start-provider-routing-repair.ps1"
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$SkillRoot\scripts\start-provider-routing-repair.ps1" -Install
```

- 使用专项入口 `-OnlyProviderRouting`。脚本按本机已注册程序构建，其他人拿到完整 Skill 即可使用。Node 需支持 `node:sqlite`，Python 需 3.11 以上。SDK 的 `makeappx.exe` 和 `signtool.exe` 需可用并核查微软签名。缺工具时使用入口的 `-InstallPrerequisites` 从固定版本 Windows SDK BuildTools 下载配套工具。建议用有足够空间的本地短路径作为 `-DataRoot`。不要把其他人已签名的 MSIX、证书或个人备份当成通用发布包。
- 第十一版支持已登记的 Windows x64 26.1215.5372、8310、9514 和 26.1218.6710 模块。原版、已识别旧版和 `stale-current` 可以升级，`already-patched` 表示六处已匹配。对 v9、v10 标记按完整边界还原，再验证原版模块 SHA-256。6710 共享菜单模块还要精确核验已知的 v10 注入块，原有模型列表和 Fast 补丁需保留并验证两种安装顺序。遇到其他版本按[本机适配步骤](local-adaptation.md)继续。
- 旧版菜单只有两个补丁位置，第五版有三个。先按已知旧摘要和边界还原，再对原始模块校验。遇到 `Unsupported`、`Mixed`、锚点缺失或重复时暂停写入，继续查明差异。用对应版本的干净原件核实新旧调用语义、序列化方式、受支持的 RPC 和菜单渲染，再补精确版本与测试。不要只改白名单里的哈希，或把其他补丁覆盖掉。
- 为测试和正式打包使用不同目录。旧版 `test-asar-integrity.ps1` 收尾时会清理传入目录，共用目录可能导致 MakeAppx 报 `0x80070002`。新版只清理自己创建的子目录。若遇到文件缺失，先核对源程序，重新生成并验证更新包和回退包。
- 打包前核对 `app.asar` 和 `webview.asar`，检查启动器 `ChatGPT.exe` 的两个完整性记录。更新后核心 `app\resources\codex.exe` 应保持原样。回退包要与部署前程序内容一致，版本号高于更新包。程序回退与会话数据恢复分开处理。自定义索引目录须另外核实备份覆盖范围。
- 安装脚本输出运行目录。`run-id.txt` 指向本轮子目录。保存计划摘要、备份位置和交接。独立安装进程需要 Windows 管理员确认。弹窗超时、取消或失去控制台时，先查本轮状态、PID、启动时间、桌面会话、安装日志和当前注册包。确认未放行、无存活安装器且源包未变后才能重新发起。不要同时开两个安装器。不要绕开 UAC，也不要手工伪造 `release.json`。

| 本轮文件或状态 | 下一步 |
| --- | --- |
| 没有 `status.json` | 查 `dryrun.log`、`pack.log`、`recovery.log`、管理员确认结果和进程。没有启动证据就不能报告正在安装 |
| `checking` 或 `ready` | 比对 `plan.json`、进程身份和 `install.log`。由原协调程序生成 `handoff.md` 并放行。已放行后不要再次启动安装 |
| 重启中或命令被中断 | 回到原会话，首先读已有 `status.json`、`install.log` 和 `result.md`。工具中断本身不能判断成败 |
| `installed` | 查实际注册版本、文件哈希、当前窗口及其程序路径。再查统一开关、单条规则、模型与绑定，并用完整 Skill 预演，应返回 `already-patched` |
| `recovered` 或 `failed` | 前者表示更新未完成，原内容仍可启动或已回退。后者先查日志和已注册内容再决定下一步。不要重复部署、卸载应用或整库回灌 |

如果旧安装器记录 `Codex did not start from the installed package path`，把安装日志里的激活、超时和回退时间与 Windows 的 AppModel-Runtime 进程记录、客户端日志中的 `stdio_transport_spawned` 和 `window ready-to-show` 对齐。客户端日志以 UTC 记时。一次激活返回的进程可能很快退出，之后同一包才出现可用窗口。即使旧版回退期间曾看到新窗口，也须按最后的注册版本、文件摘要和安装结果判断。

当前专用安装器最多检查约两分钟。首次激活至少 25 秒后，若同一登录会话里连续三次都没有目标路径的桌面和核心进程，复核注册包未变且健康后只再激活一次。正在加载的窗口或核心无需二次启动。只有主窗口与包内核心同时存在、窗口进程稳定八秒才通过，超时仍走原有恢复流程。用 `scripts/test-provider-launch.ps1` 离线验证慢启动、进程替换、错误路径、会话隔离和失败回退条件。

## 数据和索引的常见误判

- 原始 `session_meta.payload.model_provider` 可能仍记录最初的值。检查最近适用的 `thread_settings_applied` 中 `thread_settings.model_provider_id`、当前索引和活动核心。会话提供商切换补丁由原生核心记录绑定变更，不直接改写历史消息。若怀疑重建索引后回退，先在隔离副本复现。
- 部分历史为压缩或多帧 `.zst`。历史投影可能保存字节偏移。避免把整份 JSONL 重排或直接修改压缩文件。遇到截断、被占用或不可读历史先保护原件并查独立同步脚本的预演。单条诊断不可升级为全库迁移。策略的 `original` 只能追溯到首次记录时，无法推回之前已被批量覆盖的值。
- 运行中的 SQLite 可能有 WAL。用在线备份 API 并检查备份，不要只复制主文件。故障发生后若其他会话已有新进展，避免覆盖整个数据库。程序启动可能刷新 `config.toml` 中的版本路径和本地命名管道。分别比较 `model`、`model_provider`、`model_providers`、跟随策略及每条规则，不要因文件散列变化就还原旧路径。

## 可复用的回归测试

以下命令在 Skill 根目录运行。测试只用临时目录、合成会话和本机回环服务。安装前后均可测试受支持的程序。每条命令检查退出码，失败时先处理该项。`--recovery-only` 用于快速复现，去掉它还会测试同名服务、双会话、统一开关、单条固定、跨重启和索引重建。

```powershell
$pkg = Get-AppxPackage -Name OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
$res = Join-Path $pkg.InstallLocation 'app\resources'
$lab = Join-Path ([IO.Path]::GetTempPath()) ('provider-check-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $lab | Out-Null
node .\scripts\test-provider-routing-versions.cjs
node .\scripts\test-provider-routing.cjs $lab "$res\app.asar"
node .\scripts\test-provider-routing-menu.cjs "$res\app.asar"
node .\scripts\test-provider-routing-thread-menu.cjs "$res\app.asar"
node .\scripts\test-provider-routing-core.cjs "$res\codex.exe" $lab --switch-only
node .\scripts\test-provider-routing-core.cjs "$res\codex.exe" $lab --created-only
node .\scripts\test-provider-routing-core.cjs "$res\codex.exe" $lab --side-only
node .\scripts\test-provider-routing-core.cjs "$res\codex.exe" $lab --recovery-only
node .\scripts\test-provider-routing-core.cjs "$res\codex.exe" $lab
python -I -X utf8 .\scripts\test-provider-routing-diagnosis.py $lab
python -X utf8 .\scripts\test-provider-history.py $lab
powershell -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\test-provider-routing-deployment.ps1 -TemporaryRoot $lab
```

若打包提示找不到 `makeappx.exe`，先查运行目录中的临时 SDK 缓存。安装入口会为每次打包单独设置 `TEMP` 和 `TMP`，上一轮缓存未必可见。使用已核实来源的同版本 x64 工具及配套文件，校验 `makeappx.exe` 和 `signtool.exe` 的 Microsoft Corporation 签名。需要下载时使用入口的 `-InstallPrerequisites` 选项。保留失败日志，确认此前没有生成有效包或启动安装器后再重试。若入口未把 SDK 清理开关传给两个包构建阶段，等正式包与回退包都验证完，再清理本次运行目录下的 SDK 缓存。

有各版本 `resources` 目录时，给 `test-provider-routing-versions.cjs` 追加 `"stock=$stockDir" "v8=$oldDir" "current=$newDir"` 等实际路径。它逐模块验证升级输出一致，改坏一个字节必须拒绝。不传目录只测试版本组合。菜单测试读取并运行包内注入的描述代码。可选的 `test-provider-routing-ui.py` 依赖 Chrome 和 Python Playwright，只验证设置及旧对话框夹具。

**验收顺序**　先把主会话固定到 B，第一条侧聊跟随主会话，第二条跟随默认，第三条单独固定。全局默认从 A 切到 C，验证第一条保持 B、第二条从 A 变 C、第三条保持固定。分别关闭统一、重启、取消覆盖并再次验证。再让 A 对模拟消息返回 404。固定 B，核对加载后的实际绑定已变，菜单操作产生的推理请求数为 0。模拟用户主动重试，B 只接收 1 次。再测失败轮次变化、读取失败、运行中、无法恢复、待选目标、另一条会话、重启和取消覆盖。真实界面、模拟请求、静态包检查与用户实际服务分别报告。没有真实网络证据时，不能声称外部供应商已经收到了消息。
