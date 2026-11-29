// ============================================================
// 写一枚：对照 frontends/react-ts/src/hooks/useCreateCapsule.ts
// - 草稿放内存：离开再回来接着写；封存成功只清掉提交的那份；换了账号清空
// - 开启时间上下限：> 此刻 + 61 秒，≤ 此刻往后 10 个日历年（两头各留余量）
// - AI 代笔：标题留空时连标题一起生成；打字机逐字写入，用户一动手就打断
// - 提交持锁，防重复封存
// ============================================================

import Foundation
import Observation

@MainActor @Observable
public final class CreateModel {
    public struct Preset: Identifiable, Sendable {
        public let id: String
        public let label: String
    }

    public static let presets: [Preset] = [
        .init(id: "1m", label: "1 分钟后"), .init(id: "tm", label: "明早 9 点"), .init(id: "1w", label: "一周后"),
        .init(id: "1mo", label: "一个月后"), .init(id: "1y", label: "一年后"), .init(id: "5y", label: "五年后"),
        .init(id: "10y", label: "十年后"),
    ]

    nonisolated public static func presetDate(_ key: String, now: Date = .now) -> Date {
        let cal = Calendar.current
        func nine(_ d: Date) -> Date { cal.date(bySettingHour: 9, minute: 0, second: 0, of: d)! }
        switch key {
        case "1m": return now.addingTimeInterval(125)
        case "tm": return nine(cal.date(byAdding: .day, value: 1, to: now)!)
        case "1w": return nine(cal.date(byAdding: .day, value: 7, to: now)!)
        case "1mo": return nine(cal.date(byAdding: .month, value: 1, to: now)!)
        case "1y": return nine(cal.date(byAdding: .year, value: 1, to: now)!)
        case "5y": return nine(cal.date(byAdding: .year, value: 5, to: now)!)
        default: return nine(cal.date(byAdding: .day, value: -1, to: cal.date(byAdding: .year, value: 10, to: now)!)!)
        }
    }

    nonisolated public static func minOpen(_ now: Date = .now) -> Date { now.addingTimeInterval(61) }
    nonisolated public static func maxOpen(_ now: Date = .now) -> Date { Fmt.addCalendarYears(now, 10).addingTimeInterval(-300) }

    public enum Field: String, Sendable { case title, content, openAt }

    // 草稿
    public var title = "" { didSet { if title != oldValue { userEdited(.title) } } }
    public var content = "" { didSet { if content != oldValue { userEdited(.content) } } }
    public private(set) var openAt: Date = CreateModel.presetDate("1y")
    public private(set) var preset: String? = "1y"
    public var inPlaza = true

    // 状态
    public private(set) var errors: [Field: String] = [:]
    /// 每次校验失败加一，界面据此抖一下
    public private(set) var shake = 0
    public private(set) var submitting = false
    public private(set) var recos: [CapsuleRecommendation] = []
    public private(set) var recoBusy = false
    public private(set) var aiBusy = false
    public private(set) var aiThinking = false
    public private(set) var aiNote = ""
    public var reducedMotion = false

    private let api: APIClient
    private var recoSeq = 0
    private var typeToken = 0
    /// 打字机自己写字时不算「用户编辑」
    private var typing = false

    public init(api: APIClient) { self.api = api }

    /// 进入页面：草稿里的时刻可能已过期（离开太久），顺延到合法范围；拉一次灵感
    public func onAppear() {
        if openAt < Self.minOpen() { setOpenAt(Self.presetDate("1y"), preset: "1y") }
        if recos.isEmpty { Task { await loadRecos() } }
    }

    public func onDisappear() { stopTyping() }

    public func reset() {
        stopTyping()
        typing = true
        title = ""; content = ""
        typing = false
        openAt = Self.presetDate("1y"); preset = "1y"; inPlaza = true
        errors = [:]; aiNote = ""
    }

    private func userEdited(_ f: Field) {
        guard !typing else { return }
        if aiBusy { stopTyping() }
        errors[f] = nil
    }

    public func setOpenAt(_ d: Date, preset: String? = nil) {
        if aiBusy { stopTyping() }
        errors[.openAt] = nil
        openAt = d
        self.preset = preset
    }

    public func pick(_ key: String) { setOpenAt(Self.presetDate(key), preset: key) }

    public var showRecos: Bool { title.trimmingCharacters(in: .whitespaces).isEmpty && !recos.isEmpty }

    public func loadRecos() async {
        recoSeq += 1
        let my = recoSeq
        recoBusy = true
        defer { if my == recoSeq { recoBusy = false } }
        // LLM 不可用时返回空数组：静默，不覆盖已有推荐
        if let r = try? await api.recommendations(count: 4), my == recoSeq, !r.items.isEmpty { recos = r.items }
    }

    public func stopTyping() {
        typeToken += 1
        aiBusy = false
        aiThinking = false
    }

    private func typeInto(_ field: Field, _ text: String, token: Int) async -> Bool {
        func put(_ s: String) {
            typing = true
            if field == .title { title = s } else { content = s }
            typing = false
        }
        if reducedMotion { put(text); return true }
        let chars = Array(text)
        let step = field == .title ? 1 : 3
        var i = 0
        while i <= chars.count {
            guard token == typeToken else { return false }
            put(String(chars[0..<i]))
            let last = i > 0 ? chars[i - 1] : " "
            try? await Task.sleep(for: .milliseconds("，。？！、—…：\n".contains(last) ? 50 : 14))
            i += step
        }
        guard token == typeToken else { return false }
        put(text)
        return true
    }

    /// AI 代笔：forcedTitle 来自点选的推荐主题
    public func aiWrite(forcedTitle: String? = nil) async -> String? {
        guard !aiBusy else { return nil }
        typeToken += 1
        let token = typeToken
        let typed = (forcedTitle ?? title).trimmingCharacters(in: .whitespaces)
        let auto = typed.isEmpty
        aiBusy = true; aiThinking = true; aiNote = ""; errors = [:]
        if let forcedTitle { typing = true; title = forcedTitle; typing = false }
        defer { if token == typeToken { aiBusy = false; aiThinking = false } }
        do {
            let s = try await api.suggest(title: auto ? nil : typed)
            guard token == typeToken else { return nil }
            aiThinking = false
            if auto, !(await typeInto(.title, s.title ?? typed, token: token)) { return nil }
            typing = true; content = ""; typing = false
            let lo = Self.minOpen().addingTimeInterval(30), hi = Self.maxOpen()
            openAt = min(max(s.openAt, lo), hi); preset = nil
            guard await typeInto(.content, s.content, token: token) else { return nil }
            let source = s.generatedBy == "local-template" ? "本地模板（LLM 未启用）" : s.generatedBy
            aiNote = "\(auto ? "标题与正文均由 AI 代笔" : "已为你代笔")，建议 \(Fmt.num(s.openInDays)) 天后开启 · 来源 \(source)"
            return nil
        } catch {
            return token == typeToken ? ((error as? ApiError)?.message ?? "AI 暂时没有回应，请稍后再试") : nil
        }
    }

    public func validate() -> Bool {
        if aiBusy { stopTyping() }
        func fail(_ f: Field, _ m: String) -> Bool { errors[f] = m; shake += 1; return false }
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return fail(.title, "先给这枚胶囊起个标题") }
        if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return fail(.content, "还没写内容呢，写点什么吧") }
        if openAt < Self.minOpen() { return fail(.openAt, "开启时间至少要在 1 分钟之后") }
        if openAt > Self.maxOpen() { return fail(.openAt, "开启时间不能超过 10 年") }
        return true
    }

    /// 封存：成功返回胶囊；失败返回错误文案
    public func submit() async -> Result<CapsuleDetail, ApiError>? {
        guard !submitting, validate() else { return nil }
        submitting = true
        defer { submitting = false }
        let snapshot = (title, content, openAt)
        do {
            let c = try await api.create(title: title.trimmingCharacters(in: .whitespacesAndNewlines), content: content, openAt: openAt, inPlaza: inPlaza)
            // 只清掉提交的那份草稿：提交期间用户又改了，就保留改动
            if (title, content, openAt) == snapshot { reset() }
            return .success(c)
        } catch let e as ApiError {
            return .failure(e)
        } catch {
            return .failure(ApiError(status: 0, code: nil, message: "封存失败，请稍后再试"))
        }
    }
}
