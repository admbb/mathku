# 《mathku》项目研发任务书（iPad Pro 11 英寸优先版）

**文档版本**：v1.0（工程基线版）  
**产品名称**：`mathku`  
**首发目标硬件**：iPad Pro 11 英寸（优先适配 M4 / M5 机型及前代 11 英寸 Pro 全系）  
**核心定位**：面向高阶数学压轴题的 **“解题思维触发器（Trigger-to-Strategy）× 动态几何交互 × FSRS 间隔重复”** 离线优先原生复习系统。

---

## 一、第一性原理拆解与硬件场景锚定

将“卡片滑动复习”迁移至 **iPad Pro 11 英寸** 这一特定物理终端时，决定产品成败的底层约束由以下三点构成：

1. **记忆对象约束**：压轴题间隔重复的核心并非“背诵整页解答”，而是固化 **“题眼条件 $\rightarrow$ 破题构造策略”** 的神经提取路径，单卡有效思考周期应压缩在 **30–90 秒**，并配合渐进式脚手架打破“看懂解析即会做”的流畅度错觉。
2. **11 英寸横屏物理空间约束**：iPad Pro 11 英寸（M4/M5）的逻辑分辨率为横屏 **`1210 × 834 pt`**（物理像素 `2420 × 1668 px @2x`，264 PPI；前代 1–4 代为 `1194 × 834 pt`；开启“更多空间”模式为 `1366 × 1024 pt`）。该画幅处于 **“刚好能舒适承载左图右文双栏，但容不下任何冗余边框与工具栏堆砌”** 的临界点，因此必须贯彻 **无框纸墨排版（Borderless Editorial Layout）** 与 **控件外置化**。
3. **多模态输入并发约束**：iPad Pro 11 英寸同时具备 **手指触控（滑动翻卡、拖拽动点）** 与 **Apple Pencil（120Hz ProMotion 随手演算与辅助线勾画）**。若不从底层做输入通道解耦，必将爆发“滚动解析误触划卡”“拖动动点误触翻页”“写草稿误触画布”三重交互灾难。

**核心工程结论：`mathku` 在 iPad Pro 11 英寸上必须定位为“横屏双栏精装刷题台 + 原生低延迟草稿纸 + 离线动态几何沙盒”三位一体的系统，严禁做成移动端竖屏卡片 App 的简单放大版。**

---

## 二、多视角架构推演与技术选型共识

针对 iPadOS 端落地路径，从 **iPadOS 原生架构师**、**动态几何与公式渲染工程师**、**认知与人机交互设计师** 三个视角展开推演并收敛共识。

### 1. 技术路线对比

| 架构路线 | 核心技术组合 | 优势 | 劣势 | 结论 |
| :--- | :--- | :--- | :--- | :--- |
| **方案 A：纯 Web / PWA** | React + KaTeX + GeoGebra CDN + IndexedDB | 跨平台零成本，原型直接复用 | 无法调用原生 `PencilKit`（手写延迟与笔锋差距显著）；Safari 离线缓存有容量回收风险；120Hz 弹性物理手势与触觉反馈弱 | **淘汰**（仅作验证原型） |
| **方案 B：全原生 SwiftUI + 本地引擎桥接（Hybrid Core）** | **SwiftUI + SwiftData/GRDB + PencilKit + 本地离线 `WKWebView`（封装 GeoGebra Classic 6 与 KaTeX）** | 原生 120Hz 手势与 `PencilKit` 零延迟；离线可用无网络依赖；本地 SQLite/SwiftData 数据绝对安全；外置原生控件零跳动 | 需维护一套轻量的 `Swift ↔ JS` 桥接协议（JSBridge），需处理 `WKWebView` 内存回收 | **采用（唯一最优解）** |
| **方案 C：跨端框架（Flutter / RN）** | Flutter + WebView + 自研手写画板 | 未来迁移 Android/Windows 成本低 | 无法享受苹果生态开箱即用的 `PencilKit` 压感/悬停/轻捏（Apple Pencil Pro）体验，且 WebView 嵌入混合合成层在 iPadOS 上偶发掉帧 | **暂不优先**（待 iPad 端验证后再考虑独立客户端） |

### 2. 三视角收敛的五项硬性工程共识
1. **双引擎边界清晰化**：一切 UI 框架、导航、滑动卡片物理容器、外部几何控制条（滑块/按钮/层级胶囊）、FSRS 调度引擎、题库存储与手写草稿层，**100% 使用 Swift 原生实现**；仅将 **GeoGebra 几何视口** 与 **KaTeX 富公式排版块** 托管在无边框、预热的离线 `WKWebView` 实例池中。
2. **输入物理分层（Input Multiplexing）**：默认状态下，**Apple Pencil 落笔直接唤醒透明 `PencilKit` 草稿层书写（`drawingPolicy = .pencilOnly`）**，**手指触控穿透草稿层直接操作 GeoGebra 动点、滚动题干或滑动判卡**，实现“边拖点边演算”零模式切换。
3. **离线优先（Offline-First）**：App 安装包内置完整的 **GeoGebra Classic 6 HTML5 精简离线包** 与 **KaTeX 字体/脚本包**，通过 `WKURLSchemeHandler`（自定义 `mathku-local://` 协议）零网络毫秒级加载，彻底杜绝弱网白屏与 CDN 波动。
4. **单实例预热池（WebView Warm Pool）**：为消除切换含图题目时的 GeoGebra 初始化卡顿（冷启动约 600–1200ms），常驻 1 个主渲染 `WKWebView` 与 1 个后台预加载 `WKWebView`，切卡时直接复写构造指令（`reset()` + `evalCommand()`）而非销毁重建实例。
5. **色彩与视觉刚性约束**：延续暖纸白出版级美学（主底色 `#F8F7F4`、纯白几何视口 `#FFFFFF`、发丝分隔线 `#E7E5E0`）；GeoGebra 几何对象**强制高对比度学术配色**（主轨迹/动点深红 `#B91C1C`、辅助构造深蓝 `#1D4ED8`、度量/垂线深绿 `#15803D`、轨迹圆/对称深紫 `#6D28D9`），**全局禁止使用黄色及低对比度浅色**，白底仅呈现干净的无冗余标注几何线条。

---

## 三、iPad Pro 11 英寸专属人机工程学与布局规范

### 1. 基准视口与自适应矩阵

| 运行形态 | 逻辑分辨率（pt） | 含动态几何题布局 | 纯代数题布局 | 安全区与栏宽分配 |
| :--- | :--- | :--- | :--- | :--- |
| **横屏主态（默认推荐）** | `1210 × 834`（M4/M5）<br>`1194 × 834`（1–4代） | **非对称双栏**：左几何舞台 `56%`（约 `678 pt`）+ 右题面与脚手架 `44%`（约 `532 pt`） | **居中单栏精装书页**：最大阅读宽度 `760 pt`，左右等距暖纸白留白 | 顶栏极简导航 `48 pt`；卡片内边距水平 `20 pt`；双栏间仅 `1 pt` 发丝分隔线 |
| **更多空间（More Space）** | `1366 × 1024` | 非对称双栏 `55% / 45%`，可常驻右侧迷你 FSRS 参数胶囊 | 居中单栏最大宽度 `800 pt` | 字号维持系统 Dynamic Type 基准不强制放大 |
| **竖屏副态** | `834 × 1210` | **上下堆叠**：上方纯净几何视口（高 `420 pt`）+ 外置控制条（`46 pt`）+ 下方题面滚动区 | 单栏全宽（水平留白 `48 pt`） | 底部三态判定区固定于底端 `72 pt` 安全区之上 |
| **Split View 分屏（1/2）** | 约 `600 × 834` | 自动降级为竖屏上下堆叠模式（几何区高 `320 pt`） | 单栏紧凑排版 | 隐藏次要统计徽章，保留完整判卡闭环 |

### 2. 纯净几何视口与外部控制条规范（核心视觉红线）
* **画布零遮挡红线**：GeoGebra 视口内严禁出现任何悬浮按钮、悬浮药丸、原生左侧工具箱、代数输入框、顶部工具栏以及画布内嵌的时间滑块 `t`。
* **左侧纵排结构**：
  * **上方区域（`flex: 1`）**：`100%` 纯白无遮挡 GeoGebra 视口，强制锁定 `appName: "classic"` 与 `perspective: "G"`（仅绘图区），通过 CSS 隐藏 `.toolbarPanel` / `.algebraView` 且对容器尺寸监听实施 `150ms` 防抖与 `>= 4pt` 阈值过滤，彻底根治工具箱跳出问题。
  * **下方外部控制条（固定高 `46 pt`，底色 `#FAFAF8`，顶边 `1 pt solid #E7E5E0`）**：
    * **左区（驱动组）**：原生 SwiftUI 按钮——`播放/暂停`（由 Swift `CADisplayLink` 或 `TimelineView` 驱动参数步进，丝滑 60/120fps）、`重置视图`、`轨迹开关`（仅对支持轨迹的题目如瓜豆原理显式高亮）、`全屏沉浸`。
    * **中区（双向联动参数条）**：原生极简 `Slider`（映射动点参数如 $x_P$ 或角度 $\theta$）+ 等宽字体实时几何度量读数（如 `∠APB = 36.87°`、`PA+PB = 7.21`）。拖动原生滑块驱动画布动点，拖动或播放画布动点实时回写滑块与读数。
    * **右区（脚手架联动胶囊）**：`L0 原题` | `L1 题眼` | `L2 辅助` 三段式选择器，与右侧题面解锁层级双向绑定；已解锁后允许用户在 L0/L1/L2 间自由来回切换对照，未解锁层级置灰锁定防止剧透。
* **全屏沉浸模式**：展开全屏时依然遵守“画布零遮挡”，全部驱动、参数滑块与层级切换控件收敛至模态窗口底部独立 `52 pt` 外部工具栏。

### 3. 防误触手势与 Apple Pencil Pro 专项适配
* **三态判定交互解耦**：
  * **防盲滑保护**：L0 态（未展开任何提示）时，允许左滑/点选 `未掌握`（完全无思路），**物理锁定并禁止**直接右滑 `已掌握`（必须至少展开至 L1 或经过 15 秒强制静默思考锁后解锁）。
  * **手势隔离区**：GeoGebra 视口区域及外部控制条区域设为 `CardSwipeExclusionZone`，彻底拦截水平拖拽事件不向卡片外层冒泡。
  * **判卡方式**：在右侧题面区域支持水平拖拽判卡（左滑 = 未掌握、右滑 = 已掌握，拖拽超 35% 触发 `UIImpactFeedbackGenerator(.medium)` 触感与色彩蒙版）；**`不熟练` 严禁绑定上下滑动**（避免与长解析垂直滚动冲突），固定由卡片右下角/底栏三态按钮组（`未掌握` / `不熟练` / `已掌握`）及外接妙控键盘快捷键（`1/←`、`2/↓`、`3/→`、`Space` 展开下一层、`Cmd+Z` 单步撤销）触发。
* **Apple Pencil 专项优化**：
  * **双通道并存**：Pencil 落笔自动在全卡片（覆盖左图右文）上层透明 `PencilKit` 画布书写，方便直接在几何图上画辅助线或在题干空白处列方程；提供一键“仅清草稿”与“将本次手写草稿保存为本题笔记快照”按钮。
  * **Apple Pencil Pro 扩展**：支持 **轻捏（Squeeze）** 快速呼出极简笔刷/橡皮/荧光笔径向菜单，**双敲（Double Tap）** 切换笔与橡皮，**悬停（Hover）** 预览笔尖落点与参数滑块微调。

---

## 四、核心功能模块与工程技术规格

### 模块 1：FSRS v5 间隔重复与防雪崩调度引擎（纯 Swift 原生）

1. **核心数学模型（DSR 三要素）**
   每张卡片维护独立状态向量 $(D, S, \text{state}, \text{due}, \text{reps}, \text{lapses})$。采用 FSRS-4.5/v5 幂律遗忘曲线计算经过 $t$ 天后的当前回忆概率 $R$：
   $$R(t, S) = \left(1 + \frac{19}{81} \cdot \frac{t}{S}\right)^{-0.5}$$
   其中当 $t = S$ 时，$R(S, S) = 0.9$。给定全局目标保留率 $R_{\text{target}}$（**压轴题默认设定为 $0.85$**，支持用户在设置中于 $0.75\text{–}0.95$ 间微调），反解下一次复习间隔天数 $I$：
   $$I(S, R_{\text{target}}) = \frac{81}{19} \cdot S \cdot \left(R_{\text{target}}^{-2} - 1\right)$$

2. **三态反馈精确映射规则**

| 用户操作 | FSRS Rating | 队列流转行为 | 参数影响 | 附加认知干预 |
| :--- | :---: | :--- | :--- | :--- |
| **未掌握** | `Again (1)` | `lapses + 1`，移入**当日短期重学池**（间隔 10 分钟或插入本轮第 3 张之后再现） | $S$ 骤降，$D$ 显著上升 | 弹出 1 秒快捷错因标签（思路卡壳 / 构造盲区 / 分类漏解 / 计算失误） |
| **不熟练** | `Hard (2)` | 留在长周期队列，给予极短缓冲间隔（如 1–2 天） | $S$ 仅微增，$D$ 小幅上升 | 若连续 2 次触发 `Hard`，自动打上 **「需完整落笔」** 徽章 |
| **已掌握** | `Good (3)` | 按 FSRS 曲线指数拉长间隔；默认隐藏 `Easy (4)` 防止过度自信 | $S$ 正常增长，$D$ 微降 | 当间隔首次跨越 30 天回流时，触发一次 **「重演算验证」** 标记 |

3. **防复习雪崩队列生成器**
   * 硬性配置每日负荷红线（默认 `dailyNewLimit = 3`，`dailyReviewLimit = 12`，用户可自定义）。
   * 断签多日导致到期队列积压超过上限时，按 **紧迫度优先级分数** 动态截断排序：
     $$\text{Priority} = (1 - R_{\text{now}}) + 0.15 \cdot \ln(1 + \text{lapses})$$
     优先抢救遗忘概率最高且历史顽固易错的压轴母题，剩余超限卡片顺延平滑消化，防止系统崩溃。

### 模块 2：GeoGebra Classic 6 离线桥接与双向协议（JSBridge）

在 `WKWebView` 内注入统一的 `mathku-ggb-bridge.html` 宿主容器，严格定义双向异步消息契约：

* **Swift $\rightarrow$ JS 指令集（通过 `evaluateJavaScript` 或消息通道）**：
  * `loadScene(payload: GGBScenePayload)`：支持三种片源加载模式——① 纯指令数组 `commands[]`；② 本地 `.ggb` 文件 Base64 字符串；③ 离线/缓存素材 ID。自动执行 `reset()` $\rightarrow$ 批量构造 $\rightarrow$ 强制应用高对比度配色校验 $\rightarrow$ 设置视口边界 `setCoordSystem(xmin, xmax, ymin, ymax)`。
  * `setScaffoldLayer(level: 0 | 1 | 2)`：批量调用 `setVisible(objName, true/false)`，将辅助圆、对称点、铅垂线、最优切点与右侧 L0/L1/L2 脚手架精准同步。
  * `setParamValue(name: String, value: Double)`：响应外部原生 `Slider` 拖动或动画帧更新，无抖动驱动动点位置。
  * `setTracing(objNames: [String], enabled: Bool)`：开关从动点轨迹跟踪（瓜豆原理等）。
  * `resetView()`：恢复初始坐标视野、动点初值并清空轨迹残影。

* **JS $\rightarrow$ Swift 回调集（通过 `WKScriptMessageHandler`：`window.webkit.messageHandlers.mathkuBridge.postMessage(...)`）**：
  * `onReady`：引擎与当前题图渲染完成，Swift 端淡出骨架屏（Fade-out `200ms`），杜绝白屏闪烁。
  * `onParamChanged(paramValue, metrics)`：当用户在画布内直接用手指拖动动点 `P` 时，通过 `registerObjectUpdateListener` 以节流频率（`60Hz`）将当前参数值与实时度量指标（角度、线段和、面积）回传 Swift 原生控制条更新显示。
  * `onError(code, message)`：脚本语法错误捕获，回退至静态配图或报错提示，不阻塞刷题主流程。

### 模块 3：渐进式脚手架与 KaTeX 出版级题面

* 卡片结构严格划分为四层数据：
  * **L0（原题干）**：Markdown + LaTeX 题面 +（可选）纯静态几何图或 GeoGebra L0 纯净态。
  * **L1（题眼与特征条件）**：1–2 句凝练提示，点明突破口（如“定弦定角联想隐圆”“结构对称尝试同构”），同步点亮 GeoGebra L1 关键高亮对象。
  * **L2（破题骨架）**：3–4 步核心推导锚点与关键构造方程，同步浮现 GeoGebra L2 全部辅助线与最优临界态。
  * **L3（完整规范解析 + 个人错因复盘）**：完整解答、易错边界提醒，以及可随时编辑的个人笔记与历史手写草稿缩略图。
* 渲染层采用本地离线 **KaTeX（同步渲染）**，禁用增量延迟排版，确保翻卡瞬间零公式闪烁、零布局跳动（CLS = 0）。

### 模块 4：低摩擦录题与多源数据互通

1. **三通道快捷录题**
   * **结构化 Markdown + LaTeX 导入**：支持带 YAML Frontmatter 的 `.md` 单文件或目录批量导入（一键对接个人数学知识库），自动解析 L0/L1/L2/L3 区块与内嵌 GeoGebra 脚本块或 `.ggb` 相对路径。
   * **应用内交互式录题编辑器**：左侧实时预览 KaTeX 与 GeoGebra 脚本（含语法校验与坐标框预览），右侧表单填报，支持直接粘贴 `.ggb` 文件或脚本指令。
   * **AI 辅助拍题/截图拆解接口（预留插件化 API）**：支持用户自定义配置兼容 OpenAI / Gemini / 数学 OCR（如 SimpleTex）的 Base URL 与 API Key；拍照或拖入截图 $\rightarrow$ 自动转 LaTeX $\rightarrow$ 按固定 JSON Schema 自动拆分生成 L1 题眼与 L2 思路骨架 $\rightarrow$ 人工 10 秒核验入库。
2. **数据主权与同步备份**
   * 默认全本地存储（SQLite / SwiftData），支持一键导出标准 `.mathku` 归档包（ZIP 内含结构化 JSON + Markdown 文本 + `.ggb` 资产 + 复习日志），并支持 iCloud Drive / WebDAV 增量备份，无供应商锁定。

---

## 五、核心数据模型与工程目录蓝图

### 1. 核心 Swift 数据模型（SwiftData / GRDB 通用 Schema）

```swift
struct MathProblemCard: Codable, Identifiable {
    let id: UUID
    var title: String                     // 简短母题标识，如 "米勒最大张角·隐圆相切"
    var gradeLevel: String                // "小学奥数" | "初中压轴" | "高中压轴"
    var topicTags: [String]               // ["隐圆", "米勒问题", "动态几何"]
    var sourceExam: String?               // 真题来源年份/地区

    // 四层渐进内容 (Markdown + LaTeX)
    var frontLatex: String                // L0 题干
    var hintTriggerLatex: String          // L1 题眼提示
    var hintSkeletonLatex: String         // L2 破题骨架
    var fullSolutionLatex: String         // L3 完整解析
    var personalPitfall: String           // 个人踩坑笔记

    // 动态几何资产配置 (nil 表示纯代数居中单栏模式)
    var ggbSpec: GeoGebraSpec?

    // FSRS v5 调度状态
    var fsrs: FSRSState
    var pitfallTags: [String]             // 历史错因频次统计标签
    var requiresFullWrite: Bool           // 强制完整演算徽章
    var createdAt: Date
    var updatedAt: Date
}

struct GeoGebraSpec: Codable {
    enum SourceType: String, Codable { case commands, base64Ggb, materialId }
    var sourceType: SourceType
    var payload: String                   // 指令脚本(换行分隔) 或 Base64 字符串
    var coordBounds: [Double]?            // [xmin, xmax, ymin, ymax]
    var paramConfig: ExternalParamConfig? // 外部滑块绑定参数定义
    var layerObjects: [String: [String]]  // {"L1": ["c1","O1"], "L2": ["P0","seg1"]}
    var traceObjects: [String]            // 支持轨迹开关的点名，如 ["Q"]
}

struct ExternalParamConfig: Codable {
    var varName: String                   // GeoGebra 内部数值/坐标驱动变量或动点名
    var label: String                     // 外部滑块显示名，如 "x_P" 或 "θ"
    var min: Double
    var max: Double
    var step: Double
    var initial: Double
    var metricExpressions: [String: String] // {"∠APB": "α", "PA+PB": "d_sum"}
}

struct FSRSState: Codable {
    var state: Int                        // 0:New, 1:Learning, 2:Review, 3:Relearning
    var due: Date
    var stability: Double
    var difficulty: Double
    var elapsedDays: Double
    var scheduledDays: Double
    var reps: Int
    var lapses: Int
    var lastReview: Date?
}
```

### 2. 推荐 Xcode 工程模块划分

```text
mathku/
├── App/
│   └── MathkuApp.swift                 // 入口、iPadOS 场景配置与键盘快捷键注册
├── Core/
│   ├── FSRS/                           // 纯 Swift FSRS v5 算法引擎、单元测试、防雪崩队列器
│   ├── Storage/                        // SwiftData/GRDB 持久化、Markdown/JSON 双向导入导出
│   └── Sync/                           // WebDAV / iCloud 备份适配器
├── Engines/
│   ├── GeoGebra/                       // 离线 GGB Bundle、WKURLSchemeHandler、WarmPool、JSBridge
│   ├── KaTeX/                          // 离线 KaTeX 资源包、同步公式排版渲染视图
│   └── PencilCanvas/                   // PencilKit 透明草稿层封装（PencilOnly 通道分离与快照）
├── Features/
│   ├── ReviewStage/                    // 11 英寸双栏/单栏精装卡片舞台、外置 46pt 控制条、防误触手势
│   ├── Library/                        // 题库检索、标签筛选、三模式录题编辑器
│   ├── Analytics/                      // 遗忘曲线 DSR 可视化、薄弱题型错因雷达、负荷预测图
│   └── Settings/                       // R_target 调节、每日上限、自定义 AI/OCR API 配置
└── Resources/
    ├── OfflineWeb/                     // deployggb 精简离线包 + katex 离线字体与样式
    └── SeedDeck/                       // 首批 10 道高对比度内置示范母题（几何动点 + 代数压轴）
```

---

## 六、研发里程碑与量化验收标准（WBS）

| 阶段 | 周期估算 | 核心交付物 | 量化验收标准（DoD） |
| :--- | :---: | :--- | :--- |
| **M0：底座与离线双引擎** | 第 1 周 | Xcode 工程脚手架、离线 GeoGebra + KaTeX `WKURLSchemeHandler` 加载器、WarmPool 预热池、JSBridge 通信闭环 | 断网状态下可加载 5 道动点题；切卡画布重绘耗时 **< 250ms**；连续切换 50 次不触发内存泄漏（内存峰值 **< 450MB**）；左侧工具箱出现次数 **= 0** |
| **M1：11 英寸精装复习舞台** | 第 2 周 | 横屏 `56/44` 非对称双栏与纯代数单栏自适应、外置 `46pt` 双向联动控制条、L0–L3 渐进脚手架、防误触三态滑卡 | 横/竖屏与 Split View 无裁切错位；拖动外部滑块与画布动点双向同步帧率 **>= 60fps**；滚动长解析与拖拽动点零误触翻卡；防盲滑锁与单步撤销 100% 生效 |
| **M2：FSRS 核心与 PencilKit 草稿** | 第 3 周 | 纯 Swift FSRS v5 引擎（含完整单元测试）、当日重学队列、断签防雪崩调度、PencilKit `pencilOnly` 全屏透明草稿层 | FSRS 算法输出与官方 `ts-fsrs` / `py-fsrs` 参考实现误差 **< $10^{-4}$**；Apple Pencil 书写延迟达系统原生级且不干扰手指拖点；数据持久化重启零丢失 |
| **M3：录题管线与数据可视化** | 第 4 周 | 应用内录题器（3 种 GGB 导入模式）、Markdown+LaTeX 批量导入导出、DSR 遗忘曲线与错因统计面板、自定义 AI/OCR 接口 | 支持一键导入含 50 道题的 Markdown 题库包；单题从导入到生成 L0–L3 预览耗时 **< 3 秒**（不含外部 AI 接口等待）；全流程无崩溃通过 TestFlight 真机实测 |

---

## 七、批判性评估与置信度评级

### 1. 方案优势（Pros）
* **硬件契合度拉满**：针对 iPad Pro 11 英寸的 `1210 × 834 pt` 画幅与 Apple Pencil 做原生双通道交互定制，彻底解决了纯网页端手写延迟高、手势互相打架的体验硬伤。
* **完全离线与数据主权**：离线封装 GeoGebra 与 KaTeX 配合本地数据库及 Markdown 双向互通，保障了教室/无网环境稳定运行与题库长期资产沉淀。
* **认知闭环严谨**：外置无遮挡控制条 + 渐进脚手架联动辅助线 + FSRS 防雪崩调度，将单道压轴题的复习成本压缩到极低，同时用“重演算徽章”守住实战计算底线。

### 2. 核心劣势与工程风险（Cons & Risks）
* **风险一：离线 GeoGebra 包体膨胀与内存占用**
  * **表现**：完整的 GeoGebra HTML5 离线套件体积约 30–60MB，且 `WKWebView` 渲染复杂轨迹（`setTracing`）时可能引起 WebContent 进程内存飙升甚至被 iPadOS Jetsam 强杀导致白屏。
  * **缓解**：仅打包 `web3d` 以外的 2D 精简核心包（若暂不需要 3D 立体几何）；在 Swift 端监听 `webViewWebContentProcessDidTerminate`，触发时自动无感重载当前题面与已解锁层级；限制单卡活跃对象数并在切卡时强制 `reset()` 释放轨迹缓存。
* **风险二：JSBridge 高频拖拽回传的线程阻塞**
  * **表现**：手指在 GeoGebra 画布中高速拖动动点时，若未节流直接每帧向 Swift 发送多组字符串计算表达式，会导致主线程微卡顿。
  * **缓解**：在 JS 桥接层采用 `requestAnimationFrame` 合帧节流，单次消息打包全部参数与度量数值以紧凑 JSON 传回；由 Swift 原生滑块驱动画布时，设置“反向抑制锁（Suppression Flag）”阻断 `Swift -> JS -> Swift` 回环震荡。
* **风险三：外部控制条与复杂动态几何题目的通用性边界**
  * **表现**：部分压轴题存在双独立动点（如 $P$ 在圆上、$Q$ 在直线上同时运动），单一外置滑块无法覆盖全部自由度。
  * **缓解**：数据模型中将 `paramConfig` 预留升级为数组 `paramConfigs: [ExternalParamConfig]`（MVP 优先展示主参数滑块，多参数时在控制条左侧以极简分段切换标签切选参数，不增加控制条高度）。

### 3. 关键工程判断置信度评级

| 评估维度 | 置信度评级 | 逻辑依据 |
| :--- | :---: | :--- |
| **SwiftUI + PencilKit + 离线 WKWebView 混合架构在 iPad Pro 11 英寸上可实现 60/120fps 流畅运行** | **高** | M 系列芯片单核与 WebKit 性能余量极大；通过单实例预热池与 `pencilOnly` 物理通道隔离，可彻底规避原生与 Web 视图混合的常见性能瓶颈。 |
| **4 周内完成 M0–M3 个人可用真机稳定版（TestFlight / 本机签名）** | **高** | FSRS 算法公式简洁明确、KaTeX 与 GeoGebra Classic 6 离线封装路径成熟，核心工作量集中在 JSBridge 契约打磨与手势边界调试，无未知底层技术黑盒。 |
| **完全依赖 AI 自动生成零错误的 GeoGebra 动态几何脚本** | **中** | 大模型生成常规平面几何指令准确率较高，但在涉及隐式方程、复杂分段轨迹与坐标视口精准居中时仍存在语法或几何退化概率，必须保留人工一键预览与微调入口。 |
| **单靠 GeoGebra 2D 离线包覆盖高中立体几何动态截面压轴题** | **低** | 立体几何 3D 截面旋转必须引入 GeoGebra `web3d`（WebGL）模块，会增加约 20–30MB 包体与显存开销；若需覆盖立体几何，应在 M3 之后作为独立扩展模块引入。 |