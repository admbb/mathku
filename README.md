# mathku v2.0 交付索引

**[开发 Agent 启动提示词](AGENT-DEVELOPMENT.md)** · 内含 P0–P4 开发顺序、第一轮可运行场景、模块约束和交付标准。

**先读 [完整研发任务书](mathku-v2.0.md)**。本次交付用于架构评审和后续立项，保留了 [v1.0 原稿](baseline/mathku-v1.0.md)。文件名中的 v2.0 为文档版本。此包不含 iPad 可执行程序。

| 想核对的问题 | 入口 |
|---|---|
| 需求和工程默认值各有哪些 | [01-产品范围](docs/01-产品范围.md) |
| 18 个模块分别负责什么 | [02-模块契约](docs/02-模块契约.md) |
| 怎样在题目页为某问或某种方法单独建卡 | [03-题目与学习数据](docs/03-题目与学习数据.md) |
| 怎样确认查看解析不会影响评分 | [04-复习与调度](docs/04-复习与调度.md) |
| 怎么替换 GeoGebra，如何验收手写与手势 | [05-iPad与渲染](docs/05-iPad与渲染.md) |
| 怎样发布题包、保留旧进度和恢复备份 | [06-制题更新与恢复](docs/06-制题更新与恢复.md) |
| 按什么顺序开发和验收 | [07-验收与发行](docs/07-验收与发行.md) |
| 以后改一处需要回归哪些内容 | [08-维护与升级](docs/08-维护与升级.md) |

## 可执行的契约检查

- [模块清单](contracts/modules.json) 和 [SQLite 参考约束](contracts/reference.sql) 可直接交给工程团队。JSON Schema 使用 2020-12，.invalid 仅用作本地标识。使用前先注册 scene，再解析 content 和 bridge。其余为 manifest、focus 和 rating。
- [示例题包](examples/mathku-demo.mathku) 是普通 ZIP 容器，其 [解包目录](examples/deck/) 含清单、正式题目、目录与 Markdown 原稿。教师分享范围仅限该容器。外围的建卡、评分和桥消息样例只供本地测试。不要把整个交付 ZIP 当题包导入。
- 按 [建卡请求](examples/focus.json) 建立三张卡。分别评估整题、第 2 问、代数解法。使用 [评分样例](examples/rating.json) 与 [几何消息样例](examples/bridge.json) 检查字段和计算结果。场景命令尚未在 GeoGebra 中运行。
- [本地测试记录](test-results.txt) 包含结构、示例、公式恒等式和内存 SQLite 约束测试。没有测试 Swift 应用、商业分发权、真实手势、完整 FSRS、云端备份或生产恢复。Node 22 的 SQLite 实验性提示来自测试环境。

## 维护方法

使用 Node.js 22.13 以上版本，当前实测 22.22.2。在解压根目录运行以下命令。首次安装开发依赖需访问 npm 或已有缓存。

```powershell
npm.cmd ci --ignore-scripts --no-audit --no-fund
npm.cmd run build
npm.cmd test
```

编辑时以 docs/ 八份分章为准，build 会生成合订本和 examples/deck/。演示题源为 examples/content.json，生成脚本只处理此演示的命令型几何。新增场景格式请先升级生成器。修改示例后在空输出路径用下列命令重新打包，避免附加外层目录。

```powershell
[System.IO.Compression.ZipFile]::CreateFromDirectory((Resolve-Path 'examples/deck').Path, (Join-Path (Get-Location) 'examples/demo-new.mathku'))
```

题库内容、评分、形状和 SQL 关系的部分规则需要应用用例校验。示例测试不能代替完整协议实现。后续工程应将 40 项验收逐项写入随附的 [空白验收记录](acceptance.md)，保存对应实测证据。
