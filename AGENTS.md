# LoopForge platform

Preserve the platform architecture; keep deployment-specific adapters isolated. Detailed source synchronization records are maintained locally and are not required for community changes. The original local workflow runtime lives in `local/`; follow `local/AGENTS.md` there. Never copy private deployment files, credentials, staff data, or internal infrastructure into this repository.

# AGENTS.md

本文件面向所有在仓库内工作的 AI agent 与人类贡献者，约定 repo 层与 handler 层的结构规则。
新增代码必须遵守；发现历史偏差时先归位再继续。 源项目地址：https://github.com/Tencent/LoopForge

## 上游同步与二次开发

本项目采用公共核心加部署适配的维护方式。二次开发必须保留可重复同步
`Tencent/LoopForge` 上游更新、测试定制行为和发布稳定版本的能力。同步
目标不是保证零冲突，而是把冲突限制在少量明确文件中，并能通过固定流程
发现和解决。

详细背景见 `docs/upstream-sync.md`，包职责见 `docs/architecture.md`。

### Git 分支与远端

1. `upstream` 指向 `Tencent/LoopForge`，只用于拉取，不直接向它推送。
2. `origin` 指向团队自己的 fork。`origin/main` 是上游镜像，不承载定制
   提交；同步时只允许快进。
3. `origin/custom` 是二次开发集成主线。所有定制先进入 `custom`，再进入
   发布分支；禁止把定制直接提交到 `main`。
4. 功能开发从 `custom` 创建 `feature/<主题>` 分支，完成后合并回
   `custom`。多个成员共享 `custom` 时，不对它执行 rebase 或改写历史。
5. 生产发布使用 `release/<版本>` 分支和自己的 tag，不从浮动的
   `upstream/main` 或本地工作树直接部署。
6. 开始修改前先确认远端拓扑和当前分支。仓库尚未采用该拓扑时，先把现有
   定制提交到安全的定制分支，再调整 remote；不得长期用 stash 保存定制。
7. `.env`、`.local/`、`.data/`、凭据、生产数据、`.idea/`、`.codegraph/`
   和本地日志不得提交到 fork。

首次接管仓库时，remote 可按以下方式校正；已有正确拓扑时不要重复执行：

```bash
git remote rename origin upstream
git remote add origin <你的 fork URL>
git fetch --prune --tags upstream
git fetch --prune --tags origin
git branch --set-upstream-to=upstream/main main
git config remote.pushDefault origin
```

现有改动应先进入定制分支，并逐项检查暂存内容：

```bash
git switch -c custom
git status
git diff
git add <确认属于本次定制的文件>
git diff --cached
git commit -m "chore: snapshot custom baseline"
```

### 同步流程

1. 至少每两周同步一次上游；活跃开发期每周同步。不能长期积累大量上游
   变更后一次合并。
2. 同步前工作树必须干净，并把当前分支更新到 `custom` 最新提交。
3. 同步使用显式 `fetch` 加 `merge`。禁止在 `custom` 上执行
   `git pull --rebase`，禁止对已推送的定制提交 rebase。
4. 默认同步 `upstream/main`；生产候选版本优先合并明确的 release tag。
   冲突只在一个同步分支或 `custom` 上集中解决，不把上游反复合入每个
   feature 分支。
5. 冲突解决必须同时保留上游修复和定制业务规则。不能仅选择一边、静默删除
   上游改动或手工伪造同步结果。
6. 同一冲突反复出现时，应把定制改造成适配器、配置或稳定的上游扩展点；
   必要时先向上游提交通用能力，再删除本地重复补丁。

标准同步步骤：

```bash
git status --short
git fetch upstream --prune --tags
git switch custom
git merge --no-ff upstream/main

# 解决冲突后执行仓库要求的全部相关验证
go test -p=2 ./... -count=1 -timeout=180s
go vet ./...
python3 scripts/check-public.py
bash scripts/scan-secrets.sh

git push origin custom
```

建议在有定制开发的本地仓库启用冲突复用和新版冲突展示：

```bash
git config rerere.enabled true
git config rerere.autoupdate true
git config merge.conflictstyle zdiff3
```

### 定制边界

按以下顺序选择改动落点，优先选择冲突面最小的方案：

1. **部署差异。** 使用 `.env`、Compose override、启动脚本或明确的部署
   适配，不把环境地址、凭据和主机差异写入核心代码。
2. **业务数据。** SOP、项目角色、模型、执行器、知识来源等通过平台数据
   和迁移维护，不把具体团队的流程写死到引擎。
3. **外部系统适配。** Git 托管、身份、Tracker、通知等差异放到明确的
   adapter 或适配包。保持 `engine`、`repo`、`httpapi` 的通用契约稳定。
4. **可上游化修复。** 公共缺陷、通用能力和无业务耦合的改进优先提交上游
   PR。上游合并后删除对应本地补丁。
5. **不可避免的核心修改。** 改动保持最小，按单一目的拆分提交，补回归
   测试，并在提交说明中记录数据库 schema、API 和 runner 协议兼容性。
6. 不修改上游 Go module 名、包边界和 `AGENTFLOW_` 环境变量，除非任务明确
   要求不兼容变更。不得复制上游目录做第二套并行实现。

前端改动仍须先读根目录 `design.md`。优先扩展配置、样式作用域或现有
组件契约，避免无必要地重写嵌入的 `web/` 上游页面。

数据库迁移必须保持上游脚本原编号、原名和原内容。定制迁移使用不会与上游
冲突的独立序号或目录，并写清执行顺序、前置条件和回滚风险；不得通过启动时
自愈逻辑替代迁移。

### 发布与验证

1. 每次上游同步合并都运行最小相关验证；合并结果在发布前运行平台完整
   检查。不要用“上游已经测过”代替定制代码的验证。
2. 涉及登录、语言、主题、执行链路或前端交互时，按 `CONTRIBUTING.zh-CN.md`
   运行对应浏览器验收。
3. 涉及迁移、API、runner 协议或数据语义时，额外验证旧数据、旧 runner 和
   升级路径，不能只验证全新安装。
4. 发布分支从已通过验证的 `custom` 创建，合并提交和发布说明必须记录
   对应的上游 tag 或 commit、定制版本、迁移要求和验证结果。
5. 无法运行的测试必须明确标记“未运行”及原因；不得把跳过或未执行写成
   通过。

### 许可与安全

LoopForge 使用 MIT 许可。二次开发、分发或部署时必须保留根目录
`LICENSE` 中的版权和第三方组件许可，不删除素材来源与署名。禁止把私有
部署文件、凭据、员工数据、生产数据或内部基础设施复制进公共 fork；提交前
执行仓库的 secret scan。

## repo 层（internal/repo）

每个领域一个 Repo，文件与方法一一归属：

| 领域 Repo | 拥有 |
|---|---|
| `CatalogRepo` | agents/rules/skills/MCP servers/executors/sandboxes（docker 内嵌 Dockerfile，native 只有环境变量）/workflows/repositories/sync config/schedule jobs/definition revisions/generic templates |
| `ProjectsRepo` | projects、project members |
| `IssuesRepo` | issues、issue comments |
| `TasksRepo` | tasks（跨实例幂等记录） |
| `UsersRepo` | users、credentials（含平台共享 CodeBuddy Key）、platform admins |
| `TokensRepo` | API tokens |
| `AssistantRepo` | Studio 助手会话、定时 prompts |
| `RunsRepo` | runs 及其子资源、run leases、workflow metrics、run evals |
| `RunnersRepo` | CLI runner 注册表、runner tasks/events |
| `DeliveryRepo` | MR delivery 状态与锁 |
| `AnalyticsRepo` | 只读运营分析视图 |
| `PreviewsRepo` | run previews |
| `EngineInstancesRepo` | engine instances |
| `EvolutionRepo` | 资产进化：evo policies/findings/proposals/replays/signals/samples、asset versions、run asset pins |

规则：

1. **禁止在 `Store` 上新增领域方法。** `Store`（repo.go）只做两件事：
   - 组合各领域 Repo（匿名嵌入）与连接生命周期（`Open`/`Close`）；
   - 必须跨领域合并的视图（现已全部降级进领域 Repo，如
     `CatalogRepo.Workflow`/`Workflows` 合并 generic_templates）。
   - 合并视图的行为契约：`CatalogRepo.Workflows` 先按 `UpdatedAt` 排序
     workflows 表行，generic 模板恒追加在尾部（不得混入排序）；
     `Workflow(id)` generic 模板优先于同 ID 物理行；写路径
     （`PutWorkflow`/`DeleteWorkflow`）经 `storedWorkflow` 只看物理表。
2. 新实体先找所属领域 Repo；确实没有就新建一个 `XxxRepo`，并在 `newStore`
   中装配。领域间协作用 `newStore` 里的显式指针注入（如 `RunsRepo` 持有
   `issues`/`catalog`），不允许循环依赖。
3. 领域 Repo 的共享依赖只有 gorm 句柄（`deps`），不要往 `deps` 加别的。
4. 写一个文件挂多个领域 receiver 是坏味道；同一领域的方法可分布在多个文件
   （如 `runs.go`/`run_evals.go` 都属 `RunsRepo`），但文件不得为其他领域定义方法。

## 迁移与 seed（migrations/）

1. **代码不做迁移、不做 seed。** `repo.Open()` 只负责连接和 gorm
   AutoMigrate 的增量 DDL（补缺失的表/列/索引）。基线 schema、数据迁移
   （改数据、删行、删列）和 seed 数据一律写成 `migrations/` 下的 SQL
   脚本。官方 Compose 安装与升级按部署文档执行指定的 SQL。迁移 041 由
   `./start.sh pull` 在确认目标镜像兼容且数据库仍有旧资产表后、启动新版前执行。
   其余需要运维处理的迁移按发布说明手动执行。
2. 每个分支自带自己的迁移脚本，不做任何自动化生成（没有 seedgen 之类的
   工具）。脚本命名 `NNN_描述.sql`，按序号递增。
3. 禁止新增 `ensureXxx`/`migrateXxx`/`seedXxx` 之类的启动自愈逻辑写入
   生产路径。测试专用的默认数据只存在于 `internal/repo/opentest.go`
   （`OpenTest`，仅测试调用，生产代码不得引用）。

## handler 层（internal/httpapi）

1. 每个领域一个 handler struct（`authHandlers`、`usersHandlers`、
   `catalogHandlers`、`issuesHandlers`、`tasksHandlers`、`runsHandlers`、
   `previewsHandlers`、`streamHandlers`、`runnersHandlers`、
   `scheduleHandlers`、`tokenHandlers`、`syncHandlers`、
   `assistantHandlers`、`mcpHandlers`、
   `marketHandlers`、`evolutionHandlers`…），在 `server.go` 的 `Server` 中以指针装配。
2. **新领域必须新建自己的 handler struct**，不要把方法挂到现有领域 handler
   或 `Server` 上。
3. 同一领域的多个文件允许（`run_eval.go`/`run_workspace.go` 属
   `runsHandlers`），但一个文件不得为别的领域 handler 定义方法。
   纯共享的包级 helper（无 receiver）可以放独立 helper 文件。
4. `Server` 只保留服务级端点与入口装配（`health`、`capabilities`、
   `openAPI`、`bootstrap`、`observabilitySpec`、`otel` 等）。
5. 跨领域协作走显式注入（如 `issuesHandlers` 持有 `tasks`/`stream`），
   与 repo 层同构。

## 前端设计参考（chatbot/、web/）

1. 前端改动先读根目录 `design.md`，沿用其中的布局、图标、动效与交付约定。
2. 视觉结构与布局参考 Grasp（MIT，许可见 `chatbot/src/assets/provider-logos/LICENSE.grasp`）。
3. 图标、动效与组件设计语言参考 Harness UI（MIT，许可见 `web/app/harness-ui-LICENSE.txt`）。
4. 引入上游素材或代码时保留 MIT 许可与来源说明，许可文件位置见
   `design.md`「设计参考」。

## 历史整改记录

- 2026-09：`platform_admin.go` 全部并入 `UsersRepo`；`generic_store.go`
  模板 CRUD 并入 `CatalogRepo`；`run_preview.go` 拆出 `previewsHandlers`
  （runner 侧上传端点归还 `runners.go`）；`agent_tool_native.go` 的领域
  方法归还 `assistant.go`/`clarify_mcp.go`，只留包级 helper；
  `Workflow`/`Workflows` 合并视图降级进 `CatalogRepo`（写路径经
  `storedWorkflow` 只看物理表）；删除全部代码内 seed/数据迁移
  （`seed`/`ensureGenericDockerDefaults`/`ensurePlatformAdmins`/
  `migrateLegacyProjectTapd`），`Open` 只留连接 + gorm AutoMigrate，
  `migrations/` 清空为手动 SQL 脚本目录，测试默认数据移入
  `internal/repo/opentest.go`。
