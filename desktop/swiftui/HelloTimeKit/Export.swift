// ============================================================
// 导出胶囊：文件格式照 spec/desktop/shell.md §3.3（与五个 Web 壳同一份契约）。
// - JSON：{ exportedAt, exportedBy, capsule }，capsule 是接口返回的 CapsuleDetail「原样不改」——
//   这里用一个保序的小 JSON 解析器把响应里的 data 原封不动搬过来（键序、时间字符串都不变），
//   再按 2 空格缩进输出，与 JS 的 JSON.stringify(doc, null, 2) 一致。
// - Markdown：同一模板；页脚说明是 SwiftUI 原生端导出（不是「桌面壳」）。
// - PNG 由 app 层的 ImageRenderer 出图，不在这里。
// ============================================================

import Foundation

public enum ExportFormat: String, CaseIterable, Identifiable, Sendable {
    case json, markdown, png
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .json: "JSON"
        case .markdown: "Markdown"
        case .png: "卡片图 PNG"
        }
    }
    public var hint: String {
        switch self {
        case .json: "原样数据"
        case .markdown: "可读文本"
        case .png: "详情卡片"
        }
    }
    public var fileExtension: String {
        switch self {
        case .json: "json"
        case .markdown: "md"
        case .png: "png"
        }
    }
}

public enum CapsuleExport {
    public static let exporterName = "SwiftUI"

    /// 输入规整：转大写、去掉非字母数字、最多 8 位
    public static func normalize(_ s: String) -> String {
        String(s.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.prefix(8))
    }

    public static func isValid(_ code: String) -> Bool { code.wholeMatch(of: /[A-Z0-9]{8}/) != nil }

    /// 剪贴板预填：8 位码，或含 /capsules/<码> 的链接
    public static func code(fromClipboard text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.count == 8, isValid(t.uppercased()) { return t.uppercased() }
        if let m = t.firstMatch(of: /\/capsules\/([A-Za-z0-9]{8})(?![A-Za-z0-9])/) { return String(m.1).uppercased() }
        return nil
    }

    public static func fileName(code: String, format: ExportFormat) -> String { "capsule-\(code).\(format.fileExtension)" }

    /// 从原始响应体解出 CapsuleDetail（Markdown / 出图用）
    public static func decodeDetail(rawResponse: Data) throws -> CapsuleDetail {
        let env = try JSON.decoder.decode(Envelope<CapsuleDetail>.self, from: rawResponse)
        guard let d = env.data else { throw ApiError(status: 0, code: .internalError, message: "响应里没有胶囊数据") }
        return d
    }

    /// 从 GET /capsules/{code} 的原始响应体取出 data，原样组装导出 JSON
    public static func json(rawResponse: Data, now: Date = .now) throws -> Data {
        var p = OrderedJSON.Parser(Array(rawResponse))
        let root = try p.parse()
        guard case .object(let pairs) = root, let data = pairs.first(where: { $0.0 == "data" })?.1 else {
            throw ApiError(status: 0, code: .internalError, message: "响应里没有胶囊数据")
        }
        let doc = OrderedJSON.object([
            ("exportedAt", .string(JSON.iso(now))),
            ("exportedBy", .string(exporterName)),
            ("capsule", data),
        ])
        return Data((doc.pretty() + "\n").utf8)
    }

    private static func local(_ d: Date, iso: String? = nil) -> String { "\(Fmt.zhLocal(d))（\(iso ?? JSON.iso(d))）" }

    /// 从原始响应出 Markdown：括号里的 ISO 用接口原样返回的字符串（与 Web 壳一致）
    public static func markdown(rawResponse: Data, now: Date = .now) throws -> String {
        let d = try decodeDetail(rawResponse: rawResponse)
        var p = OrderedJSON.Parser(Array(rawResponse))
        var raw: [String: String] = [:]
        if case .object(let kv) = try p.parse(), case .object(let data)? = kv.first(where: { $0.0 == "data" })?.1 {
            for (k, v) in data { if case .string(let s) = v { raw[k] = s } }
        }
        return markdown(d, now: now, createdISO: raw["createdAt"], openISO: raw["openAt"])
    }

    public static func markdown(_ c: CapsuleDetail, now: Date = .now, createdISO: String? = nil, openISO: String? = nil) -> String {
        [
            "# \(c.title)",
            "",
            "- 胶囊码：`\(c.code)`",
            "- 创建者：\(c.creator.nickname)",
            "- 创建时间：\(local(c.createdAt, iso: createdISO))",
            "- 开启时间：\(local(c.openAt, iso: openISO))",
            "- 状态：\(c.isOpened ? "已开启" : "未开启")",
            "- 公开到广场：\(c.inPlaza ? "是" : "否")",
            "- 收藏数：\(c.favoriteCount)",
            "",
            "---",
            "",
            c.content ?? "（未到开启时间，正文尚未解封。）",
            "",
            "> 由 HelloTime Pro · \(exporterName) 原生端导出于 \(local(now))",
            "",
        ].joined(separator: "\n")
    }
}

/// 保序 JSON：只为「原样搬运」服务的最小实现
public indirect enum OrderedJSON: Equatable, Sendable {
    case object([(String, OrderedJSON)])
    case array([OrderedJSON])
    case string(String)
    case number(String)   // 保留原始字面量
    case bool(Bool)
    case null

    public static func == (a: OrderedJSON, b: OrderedJSON) -> Bool { a.pretty() == b.pretty() }

    public func pretty(_ indent: Int = 0) -> String {
        let pad = String(repeating: "  ", count: indent), inner = String(repeating: "  ", count: indent + 1)
        switch self {
        case .object(let kv):
            if kv.isEmpty { return "{}" }
            return "{\n" + kv.map { "\(inner)\(Self.quote($0.0)): \($0.1.pretty(indent + 1))" }.joined(separator: ",\n") + "\n\(pad)}"
        case .array(let xs):
            if xs.isEmpty { return "[]" }
            return "[\n" + xs.map { inner + $0.pretty(indent + 1) }.joined(separator: ",\n") + "\n\(pad)]"
        case .string(let s): return Self.quote(s)
        case .number(let n): return n
        case .bool(let b): return b ? "true" : "false"
        case .null: return "null"
        }
    }

    /// 与 JSON.stringify 相同的转义规则
    static func quote(_ s: String) -> String {
        var out = "\""
        for u in s.unicodeScalars {
            switch u {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
            }
        }
        return out + "\""
    }

    struct Parser {
        let b: [UInt8]
        var i = 0
        init(_ b: [UInt8]) { self.b = b }

        struct Bad: Error {}

        mutating func ws() { while i < b.count, [0x20, 0x0A, 0x0D, 0x09].contains(b[i]) { i += 1 } }
        mutating func parse() throws -> OrderedJSON { ws(); let v = try value(); ws(); return v }

        mutating func value() throws -> OrderedJSON {
            ws()
            guard i < b.count else { throw Bad() }
            switch b[i] {
            case UInt8(ascii: "{"):
                i += 1; ws()
                var kv: [(String, OrderedJSON)] = []
                if b[i] == UInt8(ascii: "}") { i += 1; return .object(kv) }
                while true {
                    ws(); let k = try str(); ws()
                    guard b[i] == UInt8(ascii: ":") else { throw Bad() }
                    i += 1
                    kv.append((k, try value())); ws()
                    if b[i] == UInt8(ascii: ",") { i += 1; continue }
                    guard b[i] == UInt8(ascii: "}") else { throw Bad() }
                    i += 1; return .object(kv)
                }
            case UInt8(ascii: "["):
                i += 1; ws()
                var xs: [OrderedJSON] = []
                if b[i] == UInt8(ascii: "]") { i += 1; return .array(xs) }
                while true {
                    xs.append(try value()); ws()
                    if b[i] == UInt8(ascii: ",") { i += 1; continue }
                    guard b[i] == UInt8(ascii: "]") else { throw Bad() }
                    i += 1; return .array(xs)
                }
            case UInt8(ascii: "\""): return .string(try str())
            case UInt8(ascii: "t"): i += 4; return .bool(true)
            case UInt8(ascii: "f"): i += 5; return .bool(false)
            case UInt8(ascii: "n"): i += 4; return .null
            default:
                let s = i
                while i < b.count, "+-0123456789.eE".utf8.contains(b[i]) { i += 1 }
                guard i > s else { throw Bad() }
                return .number(String(decoding: b[s..<i], as: UTF8.self))
            }
        }

        mutating func str() throws -> String {
            guard b[i] == UInt8(ascii: "\"") else { throw Bad() }
            i += 1
            var bytes: [UInt8] = []
            var scalars = ""
            func flush() { scalars += String(decoding: bytes, as: UTF8.self); bytes.removeAll() }
            while i < b.count {
                let c = b[i]
                if c == UInt8(ascii: "\"") { i += 1; flush(); return scalars }
                if c == UInt8(ascii: "\\") {
                    flush()
                    let e = b[i + 1]; i += 2
                    switch e {
                    case UInt8(ascii: "n"): scalars += "\n"
                    case UInt8(ascii: "r"): scalars += "\r"
                    case UInt8(ascii: "t"): scalars += "\t"
                    case UInt8(ascii: "b"): scalars += "\u{08}"
                    case UInt8(ascii: "f"): scalars += "\u{0C}"
                    case UInt8(ascii: "u"):
                        var code = UInt32(String(decoding: b[i..<i + 4], as: UTF8.self), radix: 16) ?? 0xFFFD
                        i += 4
                        // 代理对
                        if (0xD800...0xDBFF).contains(code), i + 6 <= b.count, b[i] == UInt8(ascii: "\\"), b[i + 1] == UInt8(ascii: "u"),
                           let lo = UInt32(String(decoding: b[i + 2..<i + 6], as: UTF8.self), radix: 16), (0xDC00...0xDFFF).contains(lo) {
                            code = 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00)
                            i += 6
                        }
                        scalars.unicodeScalars.append(Unicode.Scalar(code) ?? "\u{FFFD}")
                    default: scalars.unicodeScalars.append(Unicode.Scalar(e))
                    }
                    continue
                }
                bytes.append(c); i += 1
            }
            throw Bad()
        }
    }
}
