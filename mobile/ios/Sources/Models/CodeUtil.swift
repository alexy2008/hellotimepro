enum CodeUtil {
    static let missingText = "没有找到这枚胶囊，请核对胶囊码——留意 O 与 0、I 与 1"

    static func clean(_ raw: String) -> String {
        String(String.UnicodeScalarView(raw.uppercased().unicodeScalars.filter {
            (65...90).contains($0.value) || (48...57).contains($0.value)
        }))
    }

    static func normalize(_ raw: String, replacing old: String) -> String {
        let value = Array(clean(raw))
        guard value.count > 8 else { return String(value) }
        let previous = Array(old)
        var start = 0, end = 0
        while start < previous.count, value[start] == previous[start] { start += 1 }
        while end < previous.count - start, value[value.count - 1 - end] == previous[previous.count - 1 - end] { end += 1 }
        let inserted = value[start..<(value.count - end)]
        return String(inserted.count >= 8 ? inserted.prefix(8) : value.prefix(8))
    }
}
