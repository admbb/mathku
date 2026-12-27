# MathkuKit 复习接口交接

本增量只改 Packages/MathkuKit。上游为 Issue 两份补丁按 e6d95eb、aa5a1c9 顺序应用后的树。
在 aa5a1c9 工作树根目录对本次单提交补丁执行 git apply --check，再 git apply。

## App 接入范围

下一段只写 Apps/Mathku/MathkuApp.swift 和 Apps/Mathku/Mathku.xcodeproj/project.pbxproj。
保留 Model 和 Study，在同一本地包上增加 FileExchange、SQLiteStore 两个产品到
packageProductDependencies 与 Frameworks 阶段。资源由 SwiftPM 处理。不要改 scheme、包、样例或契约。
App 装配依赖、显示题面与答案、转发生命周期和操作，禁止直接操作 SQL 或自行推算评分。

在后台加载 SeedDeck.load()，用真实的 catalog.problems 列表选择题目。
每个本地档案使用持久的 StableID，每个窗口独立创建 ReviewSession。
dbURL 指向已建好的 Application Support 目录下独立的 review-v1.sqlite 文件。
不同窗口可共用同一档案的 store。切换档案时丢弃旧会话并重新装配。

```swift
let catalog = try SeedDeck.load()
let store = try SQLiteStudyStore(url: dbURL, profile: profile)
let session = ReviewSession(catalog: catalog, store: store)
let a = try await session.start(problem: problem.id, revision: problem.revision, focus: .whole)
// 题面可读且窗口激活后才开始累计
await session.foreground(a.id, active: true, at: ProcessInfo.processInfo.systemUptime)
// 每次显式提交生成一次 opId 与 UTC 毫秒，重试保持原值
let receipt = try await session.rate(a.id, .hard, at: ProcessInfo.processInfo.systemUptime,
                                     occurredMs: utcMillis, opId: opId)
```

- start 显式建卡或复用已有卡，切换时替换旧尝试。单独建卡用 ensureCard(problem:revision:focus:)。
  预览只用 catalog.read(_:revision:)。题面显示 a.problem.stem、a.prompts 和可选 scene.alt。
  对照从 a.problem.parts 与 solutions 取完整内容，揭示只改视图内存，无需先揭示才能评分。
- 前后台切换按顺序调用 foreground，active 为 false 时拒绝所有评分。
  所有入口共用 permits(_:_:at:) 与 rate。opId 可用 StableID("op_" + UUID().uuidString.lowercased())。
  提交期间禁重复点击，成功后显示 receipt.command.rating 和 receipt.version。
  locked 留题，busy 或 storage 留题并允许重试，staleVersion 提示进度已更新并重新 start。
  operationConflict 表示操作号被不同载荷占用。不要把它当作成功。
- 单步撤销用 try await session.undo(receipt, occurredMs: utcMillis)，返回新尝试，回到 L0 重新计时。
  重启后从 store.effectiveCount() 读取当前档案累计有效次数。数据库调用放在后台。
  仅当前会话保留撤销入口。存储端重复提交原命令返回原回执，重启不恢复未提交尝试。

## API 验收

在仓库根运行 npm test 和 node --test Packages/MathkuKit/Tests/journal.test.mjs。
后者直接执行 Swift 中的 SQL，并静态核对依赖和示例。GitHub 托管 macOS 运行
swift test --package-path Packages/MathkuKit，随后构建并在模拟器核对以下条件。

1. teacher_demo/path 修订 1 有两问三解。整题、part(p2)、solution(square) 分别显示 2、1、1 问。
   重复建卡返回原 ID，未知目标拒绝。揭示前后不写事件。
2. 前台 5 秒、后台 5 秒、再前台 9 秒拒绝 Good，再 1 秒允许。Again、Hard 在前台可立即提交。
3. 三卡按 1、2、3 提交各得版本 1，甲有效次数 3，乙 0。重复 opId 同载荷回原回执，
   不同载荷拒绝。另一窗口原版本写入失败。写入失败无部分版本变化。
4. 撤销最后一次后当前卡版本 2，重复撤销失败，重开后甲 2 次、乙 0 次，原始事件共 4 条。

仅支持内置受检样例的阅读投影和独立 SQLite 评分日志。未知库或版本拒绝写入。
回退前保留日志文件，旧 App 不读取该文件。后续完整库需在副本上迁移、对账后切换。
未实现外部 ZIP 导入、题库升级、FSRS、配额或排期恢复。以上条件不代表 P0/P1 已通过。
