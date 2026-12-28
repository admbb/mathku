import SwiftUI
import WebKit
import Model
import Study
import FileExchange
import SQLiteStore

@main
struct MathkuApp: App {
    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--ui-test-reset-profile") {
            UserDefaults.standard.set("learner_a", forKey: "mathku.profile")
        }
        #endif
    }
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

@MainActor private final class ReviewModel: ObservableObject {
    @Published var catalog: ReviewCatalog?
    @Published var attempt: Attempt?
    @Published var receipt: Receipt?
    @Published var message = "正在加载题库"
    @Published var count: Int64 = 0
    @Published var busy = false
    private var store: SQLiteStudyStore?
    private var session: ReviewSession?
    private var pending: (rating: Rating, id: StableID, ms: Int64)?
    private var active = false
    private var generation = 0
    private var lifecycleTask: Task<Void, Never>?
    #if DEBUG
    private let uiTesting = ProcessInfo.processInfo.arguments.contains("--ui-testing")
    @Published private(set) var testTime: Double = 100
    private var diagnosticElapsed: Double = 0
    private var diagnosticStart: Double?
    private var diagnosticSequence = 0
    private func trace(_ event: String) {
        guard uiTesting else { return }
        diagnosticSequence += 1
        let elapsed = diagnosticElapsed + (diagnosticStart.map { max(0, testTime - $0) } ?? 0)
        print("MATHKU_UI_DIAG seq=\(diagnosticSequence) event=\(event) monotonic=\(testTime) foregroundElapsedMirror=\(elapsed) active=\(active) countCached=\(count)")
    }
    func advanceTestTime(_ seconds: Double) { if uiTesting { testTime += seconds; trace("clock_advance") } }
    #endif
    private var now: Double {
        #if DEBUG
        if uiTesting { return testTime }
        #endif
        return ProcessInfo.processInfo.systemUptime
    }

    func load(_ profile: String) async {
        generation += 1
        let currentGeneration = generation
        busy = true; catalog = nil; attempt = nil; receipt = nil; pending = nil; session = nil; store = nil
        do {
            #if DEBUG
            let testName = uiTesting ? ProcessInfo.processInfo.environment["MATHKU_TEST_DB"] : nil
            #else
            let testName: String? = nil
            #endif
            let result = try await Task.detached { () throws -> (ReviewCatalog, SQLiteStudyStore, Int64) in
                let catalog = try SeedDeck.load()
                let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let store = try SQLiteStudyStore(url: dir.appendingPathComponent(testName.map { "ui-test-\($0).sqlite" } ?? "review-v1.sqlite"), profile: StableID(profile)!)
                return (catalog, store, try store.effectiveCount())
            }.value
            guard generation == currentGeneration else { return }
            catalog = result.0; store = result.1; count = result.2
            session = ReviewSession(catalog: result.0, store: result.1)
            message = "请选择题目和复习范围"
        } catch { if generation == currentGeneration { message = "加载失败：\(error)" } }
        if generation == currentGeneration {
            busy = false
            if let first = catalog?.problems.first { await start(first, .whole) }
        }
    }

    func foreground(_ value: Bool) {
        active = value
        #if DEBUG
        if uiTesting, attempt != nil {
            if value && diagnosticStart == nil { diagnosticStart = testTime }
            else if !value, let start = diagnosticStart, testTime >= start {
                diagnosticElapsed += testTime - start; diagnosticStart = nil
            }
            trace(value ? "foreground_enter_requested" : "foreground_leave_requested")
        }
        #endif
        guard let session, let attempt else { return }
        let instant = now
        let previous = lifecycleTask
        lifecycleTask = Task {
            await previous?.value
            await session.foreground(attempt.id, active: value, at: instant)
        }
    }

    @Published private(set) var remaining = 15

    func observeCountdown(_ id: StableID) async {
        guard let session else { return }
        while !Task.isCancelled, attempt?.id == id {
            await lifecycleTask?.value
            guard let seconds = await session.remaining(id, at: now),
                  !Task.isCancelled, attempt?.id == id else { return }
            let next = Int(ceil(seconds))
            if remaining != next { remaining = next }
            if next == 0 { return }
            do { try await Task.sleep(for: .milliseconds(300)) }
            catch { return }
        }
    }

    func start(_ problem: ReviewProblem, _ focus: Focus) async {
        guard let session, !busy else { return }
        busy = true; defer { busy = false }
        do {
            await lifecycleTask?.value
            let a = try await session.start(problem: problem.id, revision: problem.revision, focus: focus)
            remaining = 15; attempt = a; pending = nil
            #if DEBUG
            if uiTesting { diagnosticElapsed = 0; diagnosticStart = active ? testTime : nil; trace("attempt_start") }
            #endif
            await session.foreground(a.id, active: active, at: now)
            message = "正在复习"
        } catch { message = "无法开始：\(error)" }
    }

    func rate(_ rating: Rating) async {
        guard let session, let attempt, !busy else { return }
        #if DEBUG
        trace("rating_requested_\(rating.rawValue)")
        #endif
        guard active else {
            #if DEBUG
            trace("rating_rejected_inactive")
            #endif
            message = "窗口未激活或尚未达到前台 15 秒"; return
        }
        busy = true; defer { busy = false }
        let op = pending ?? (rating, StableID("op_" + UUID().uuidString.lowercased())!, Int64(Date().timeIntervalSince1970 * 1000))
        guard op.rating == rating else { message = "请重试上次评分"; return }
        pending = op
        do {
            await lifecycleTask?.value
            #if DEBUG
            if uiTesting { let permitted = await session.permits(attempt.id, rating, at: now); trace(permitted ? "session_permits_true" : "session_permits_false") }
            #endif
            let r = try await session.rate(attempt.id, rating, at: now, occurredMs: op.ms, opId: op.id)
            receipt = r; self.attempt = nil; pending = nil
            let label = rating == .again ? "重来" : (rating == .hard ? "困难" : "掌握")
            message = "已记录 · " + label
            await refreshCount()
            #if DEBUG
            trace("rating_committed_count_refreshed")
            #endif
        } catch {
            #if DEBUG
            if let e = error as? ReviewError { trace("rating_error_\(String(describing: e))") }
            else { trace("rating_error_other") }
            #endif
            if let e = error as? ReviewError, e == .locked { pending = nil; message = "窗口未激活或尚未达到前台 15 秒" }
            else if let e = error as? ReviewError, e == .staleVersion { pending = nil; self.attempt = nil; message = "进度已更新，请重新开始" }
            else { message = "评分失败，请重试：\(error)" }
        }
    }

    func undo() async {
        guard let session, let receipt, !busy else { return }
        busy = true; defer { busy = false }
        do {
            let a = try await session.undo(receipt, occurredMs: Int64(Date().timeIntervalSince1970 * 1000))
            self.receipt = nil; pending = nil; remaining = 15; attempt = a
            #if DEBUG
            if uiTesting { diagnosticElapsed = 0; diagnosticStart = active ? testTime : nil; trace("undo_attempt_start") }
            #endif
            await session.foreground(a.id, active: active, at: now)
            message = "已撤销，继续复习"
            await refreshCount()
        } catch { message = "撤销失败：\(error)" }
    }

    private func refreshCount() async {
        guard let store else { return }
        do { count = try await Task.detached { try store.effectiveCount() }.value }
        catch { message += "；统计读取失败：\(error)" }
    }
}

private struct StudyDesk: UIViewRepresentable {
    let attempt: Attempt?
    let onSwipe: (String, Int) -> Void
    @Binding var ready: Bool

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        var parent: StudyDesk
        var loaded = false
        var displayedID: String?
        init(_ parent: StudyDesk) { self.parent = parent }

        func update(_ view: WKWebView) {
            let id = parent.attempt?.id.value ?? ""
            guard loaded, displayedID != id else { return }
            displayedID = id
            let focus: String
            switch parent.attempt?.card.target.focus {
            case .part(let key), .solution(let key): focus = key.value
            default: focus = "whole"
            }
            view.callAsyncJavaScript("study(focus,id)", arguments: ["focus": focus, "id": id],
                                     in: nil, in: .page, completionHandler: nil)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let view = message.webView,
                  view.url?.isFileURL == true, view.url?.lastPathComponent == "index.html" else { return }
            if message.body as? String == "ready" {
                loaded = true
                update(view)
                parent.ready = true
            } else if let body = message.body as? [String: Any], let id = body["id"] as? String,
                      let rating = body["rating"] as? Int, rating == 1 || rating == 3 {
                parent.onSwipe(id, rating)
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            parent.ready = false
            loaded = false
            displayedID = nil
            webView.reload()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(context.coordinator, name: "study")
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.scrollView.isScrollEnabled = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Desk") {
            view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.update(view)
    }
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.configuration.userContentController.removeScriptMessageHandler(forName: "study")
    }
}

private struct ContentView: View {
    @StateObject private var model = ReviewModel()
    @Environment(\.scenePhase) private var phase
    @AppStorage("mathku.profile") private var profile = "learner_a"
    @State private var ready = false
    private let green = Color(red: 0.07, green: 0.42, blue: 0.37)

    private func target(_ p: ReviewProblem, _ focus: Focus, _ title: String, _ label: String) -> some View {
        Button(title) { Task { await model.start(p, focus) } }
            .buttonStyle(.bordered)
            .tint(model.attempt?.card.target.focus == focus ? green : .secondary)
            .accessibilityLabel(Text(label))
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack {
                Image(systemName: "square.stack.3d.up.fill").foregroundStyle(green)
                Text("压轴题斩").font(.title3.bold())
                Spacer()
                Text("有效评分：\(model.count)").font(.subheadline).accessibilityIdentifier("review.count")
                Picker("档案", selection: $profile) {
                    Text("甲").tag("learner_a")
                    Text("乙").tag("learner_b")
                }.pickerStyle(.segmented).frame(width: 104)
            }
            if let p = model.catalog?.problems.first {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        target(p, .whole, "整题", "复习整题")
                        ForEach(p.parts, id: \.id.value) { part in
                            target(p, .part(part.id), "第" + String(part.id.value.dropFirst()) + "问", "复习小问 " + part.id.value)
                        }
                        ForEach(p.solutions, id: \.id.value) { sol in
                            target(p, .solution(sol.id), ["distance":"距离公式", "mirror":"轴对称", "square":"代数法"][sol.id.value] ?? sol.label,
                                   "复习解法 " + sol.label + "（" + sol.id.value + "）")
                        }
                    }
                }
            }
        }.padding(.horizontal, 22).padding(.top, 8).disabled(model.busy)
    }

    private var undoButton: some View {
        Button("撤销上次评分") { Task { await model.undo() } }
            .keyboardShortcut("z", modifiers: .command)
            .tint(.secondary)
    }

    private var controls: some View {
        VStack(spacing: 6) {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                HStack {
                    Text("测试时钟：\(Int(model.testTime))").accessibilityIdentifier("test.clock")
                    Button("测试前台加5秒") { model.advanceTestTime(5) }
                    Button("测试前台加9秒") { model.advanceTestTime(9) }
                    Button("测试前台加1秒") { model.advanceTestTime(1) }
                    Button("测试后台") { model.foreground(false) }
                    Button("测试前台") { model.foreground(true) }
                }.font(.caption).buttonStyle(.bordered)
            }
            #endif
            HStack(spacing: 12) {
                Text(model.message).accessibilityIdentifier("review.status")
                if model.attempt != nil {
                    Text(model.remaining > 0 ? "掌握还需 \(model.remaining) 秒" : "可判掌握")
                        .monospacedDigit().foregroundStyle(green)
                }
            }.font(.footnote).foregroundStyle(.secondary)
            if model.attempt != nil && model.receipt != nil {
                undoButton.font(.footnote)
            }
            HStack(spacing: 14) {
                if model.attempt != nil {
                    Button("重来") { Task { await model.rate(.again) } }.tint(.red)
                    Button("困难") { Task { await model.rate(.hard) } }.tint(.orange)
                    Button("掌握") { Task { await model.rate(.good) } }.tint(green)
                } else if model.receipt != nil {
                    undoButton
                    if let p = model.catalog?.problems.first {
                        Button("下一张") { Task { await model.start(p, nextFocus(p)) } }.tint(green)
                    }
                }
            }.buttonStyle(.borderedProminent).controlSize(.large)
        }.padding(.bottom, 8).disabled(model.busy || !ready)
    }

    @State private var lastFocus = Focus.whole
    private func nextFocus(_ p: ReviewProblem) -> Focus {
        let choices: [Focus] = [.whole] + p.parts.map { .part($0.id) } + p.solutions.map { .solution($0.id) }
        return choices[((choices.firstIndex(of: lastFocus) ?? 0) + 1) % choices.count]
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            StudyDesk(attempt: model.attempt, onSwipe: { id, value in
                guard ready, model.attempt?.id.value == id, !model.busy else { return }
                Task { if model.attempt?.id.value == id { await model.rate(value == 1 ? .again : .good) } }
            }, ready: $ready)
            .overlay { if !ready { ProgressView("正在排版") } }
            controls
        }
        .background(Color(red: 0.973, green: 0.969, blue: 0.957).ignoresSafeArea())
        .task(id: profile) { await model.load(profile) }
        .task(id: model.attempt?.id) {
            if let id = model.attempt?.id { await model.observeCountdown(id) }
        }
        .onChange(of: model.attempt?.card.target.focus) { _, value in
            if let value { lastFocus = value }
        }
        .onChange(of: ready && phase == .active, initial: true) { _, value in model.foreground(value) }
    }
}
