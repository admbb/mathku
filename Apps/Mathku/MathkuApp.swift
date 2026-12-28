import SwiftUI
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
        if generation == currentGeneration { busy = false }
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

    func start(_ problem: ReviewProblem, _ focus: Focus) async {
        guard let session else { return }
        busy = true; defer { busy = false }
        do {
            await lifecycleTask?.value
            let a = try await session.start(problem: problem.id, revision: problem.revision, focus: focus)
            attempt = a; receipt = nil; pending = nil
            #if DEBUG
            if uiTesting { diagnosticElapsed = 0; diagnosticStart = active ? testTime : nil; trace("attempt_start") }
            #endif
            await session.foreground(a.id, active: active, at: now)
            message = "卡片版本 \(a.card.version)"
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
            message = "评分 \(r.command.rating.rawValue)，版本 \(r.version)"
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
        guard let session, let receipt else { return }
        busy = true; defer { busy = false }
        do {
            let a = try await session.undo(receipt, occurredMs: Int64(Date().timeIntervalSince1970 * 1000))
            self.receipt = nil; attempt = a
            #if DEBUG
            if uiTesting { diagnosticElapsed = 0; diagnosticStart = active ? testTime : nil; trace("undo_attempt_start") }
            #endif
            await session.foreground(a.id, active: active, at: now)
            message = "已撤销，版本 \(a.card.version)"
            await refreshCount()
        } catch { message = "撤销失败：\(error)" }
    }

    private func refreshCount() async {
        guard let store else { return }
        do { count = try await Task.detached { try store.effectiveCount() }.value }
        catch { message += "；统计读取失败：\(error)" }
    }
}

private struct ContentView: View {
    @StateObject private var model = ReviewModel()
    @Environment(\.scenePhase) private var phase
    @AppStorage("mathku.profile") private var profile = "learner_a"
    var body: some View {
        NavigationStack {
            List {
                Picker("档案", selection: $profile) { Text("甲").tag("learner_a"); Text("乙").tag("learner_b") }
                .pickerStyle(.segmented)
                if let catalog = model.catalog {
                    ForEach(catalog.problems, id: \.id.value) { problem in
                        Section(problem.title) {
                            Text(problem.stem)
                            Button("复习整题") { Task { await model.start(problem, .whole) } }
                            ForEach(problem.parts, id: \.id.value) { part in
                                Button("复习小问 \(part.id.value)") { Task { await model.start(problem, .part(part.id)) } }
                            }
                            ForEach(problem.solutions, id: \.id.value) { solution in
                                Button("复习解法 \(solution.label)（\(solution.id.value)）") { Task { await model.start(problem, .solution(solution.id)) } }
                            }
                        }
                    }
                }
                if let a = model.attempt {
                    Section("当前复习") {
                        Text(a.problem.stem)
                        ForEach(a.prompts, id: \.id.value) { Text($0.prompt) }
                        if let scene = a.problem.scene { Text(scene.alt) }
                        DisclosureGroup("完整解析") {
                            ForEach(a.problem.parts, id: \.id.value) { Text($0.prompt) }
                            ForEach(a.problem.solutions, id: \.id.value) { solution in
                                VStack(alignment: .leading) { Text(solution.label).bold(); Text(solution.proof); Text(solution.pitfall) }
                            }
                        }
                    }
                }
            }.disabled(model.busy).navigationTitle("mathku")
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading) {
                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                        Text("测试时钟：\(Int(model.testTime))").accessibilityIdentifier("test.clock")
                        HStack {
                            Button("测试前台加5秒") { model.advanceTestTime(5) }
                            Button("测试前台加9秒") { model.advanceTestTime(9) }
                            Button("测试前台加1秒") { model.advanceTestTime(1) }
                            Button("测试后台") { model.foreground(false) }
                            Button("测试前台") { model.foreground(true) }
                        }.buttonStyle(.bordered).disabled(model.busy)
                    }
                    #endif
                    if model.attempt != nil {
                        HStack {
                            Button("重来") { Task { await model.rate(.again) } }
                            Button("困难") { Task { await model.rate(.hard) } }
                            Button("掌握") { Task { await model.rate(.good) } }
                        }
                        .buttonStyle(.bordered)
                        .disabled(model.busy)
                    } else if model.receipt != nil {
                        Button("撤销上次评分") { Task { await model.undo() } }
                            .buttonStyle(.bordered).disabled(model.busy)
                    }
                    Text("有效评分：\(model.count)").accessibilityIdentifier("review.count")
                    Text(model.message).accessibilityIdentifier("review.status")
                }.frame(maxWidth: .infinity, alignment: .leading).padding().background(.bar)
            }
        }
        .task(id: profile) { await model.load(profile) }
        // A load can outlive a scene transition. Only the scene observer sets the live phase.
        .onChange(of: phase, initial: true) { _, value in model.foreground(value == .active) }
    }
}
