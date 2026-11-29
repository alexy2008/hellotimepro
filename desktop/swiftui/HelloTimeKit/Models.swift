// ============================================================
// 数据模型：与 spec/api/openapi.yaml（2.0）对齐，字段名逐字照搬。
// 对照 frontends/react-ts/src/types —— 同一份契约在 Swift 里的样子。
// ============================================================

import Foundation

public enum ErrorCode: String, Codable, Sendable {
    case validation = "VALIDATION_ERROR"
    case unauthorized = "UNAUTHORIZED"
    case forbidden = "FORBIDDEN"
    case notFound = "NOT_FOUND"
    case conflict = "CONFLICT"
    case rateLimited = "RATE_LIMITED"
    case badRequest = "BAD_REQUEST"
    case internalError = "INTERNAL_ERROR"
}

public struct FieldDetail: Codable, Sendable, Equatable {
    public let field: String
    public let message: String
}

/// 统一响应信封 { success, data, message, errorCode, details }
struct Envelope<T: Decodable>: Decodable {
    let success: Bool
    let data: T?
    let message: String?
    let errorCode: String?
    let details: [FieldDetail]?
}

/// 接口错误：status 为 HTTP 状态码，网络不可达时为 0
public struct ApiError: Error, Sendable, Equatable, LocalizedError {
    public let status: Int
    public let code: ErrorCode?
    public let message: String
    public let details: [FieldDetail]

    public init(status: Int, code: ErrorCode?, message: String, details: [FieldDetail] = []) {
        self.status = status
        self.code = code
        self.message = message
        self.details = details
    }

    public var errorDescription: String? { message }
    public var isNotFound: Bool { status == 404 }
    public var isNetwork: Bool { status == 0 }

    static let network = ApiError(status: 0, code: nil, message: "网络异常，请确认后端已启动")
}

/// 无数据体的成功响应（204 或 data: null）
public struct Empty: Decodable, Sendable {}

public struct Pagination: Codable, Sendable, Equatable {
    public let page: Int
    public let pageSize: Int
    public let total: Int
    public let totalPages: Int
}

public struct Avatar: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let name: String
    public let primaryColor: String
}

public struct User: Codable, Sendable, Equatable {
    public let id: String
    public let email: String
    public let nickname: String
    public let avatarId: String
    public let createdAt: Date
}

public struct UserBrief: Codable, Sendable, Equatable, Hashable {
    public let nickname: String
    public let avatarId: String
}

/// 列表项（广场、我创建的、我收藏的）
public struct CapsuleListItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let code: String
    public let title: String
    public let creator: UserBrief
    public let openAt: Date
    public let createdAt: Date
    public let inPlaza: Bool
    public var favoriteCount: Int
    public let isOpened: Bool
    public var favoritedByMe: Bool
    public let favoritedAt: Date?
    public let contentPreview: String?
}

/// 详情：content 在开启前为 null
public struct CapsuleDetail: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let code: String
    public let title: String
    public let creator: UserBrief
    public let openAt: Date
    public let createdAt: Date
    public let inPlaza: Bool
    public var favoriteCount: Int
    public let isOpened: Bool
    public let content: String?
    public var favoritedByMe: Bool
}

public struct PlazaCounts: Codable, Sendable, Equatable {
    public let all: Int
    public let opened: Int
    public let unopened: Int
}

/// GET /plaza/stats：counts 与列表同口径（受 q 影响），两个时刻不受 q 影响
public struct PlazaStats: Codable, Sendable, Equatable {
    public let counts: PlazaCounts
    public let farthestOpenAt: Date?
    public let nextOpenAt: Date?
}

public struct MyStats: Codable, Sendable, Equatable {
    public let created: Int
    public let opened: Int
    public let unopened: Int
    public let inPlaza: Int
    public let favoritesReceived: Int
    public let favoritesGiven: Int
}

public struct AuthTokens: Codable, Sendable {
    public let accessToken: String
    public let refreshToken: String
    public let accessTokenExpiresIn: Int
    public let user: User
}

struct RefreshedTokens: Decodable {
    let accessToken: String
    let refreshToken: String
}

public struct StackItem: Codable, Sendable, Equatable, Hashable {
    public let role: String
    public let name: String
    public let version: String?
    public let iconUrl: String?

    public init(role: String, name: String, version: String?, iconUrl: String? = nil) {
        self.role = role
        self.name = name
        self.version = version
        self.iconUrl = iconUrl
    }
}

public struct HealthStack: Codable, Sendable, Equatable {
    public let kind: String
    public let summary: String
    public let items: [StackItem]
}

public struct HealthData: Codable, Sendable, Equatable {
    public let status: String
    public let service: String
    public let version: String
    public let uptimeSeconds: Int
    public let stack: HealthStack
}

public struct CapsuleSuggestion: Codable, Sendable {
    public let title: String?
    public let content: String
    public let openInDays: Int
    public let openAt: Date
    public let generatedBy: String
    public let cached: Bool
}

public struct CapsuleRecommendation: Codable, Sendable, Equatable, Hashable {
    public let title: String
    public let hint: String
    public let openInDays: Int
}

public struct CapsuleRecommendationList: Codable, Sendable {
    public let items: [CapsuleRecommendation]
    public let generatedBy: String
    public let cached: Bool
}

public enum PlazaSort: String, Sendable, CaseIterable { case new, hot }
public enum PlazaFilter: String, Sendable, CaseIterable { case all, unopened, opened }

public struct PaginatedCapsules: Codable, Sendable {
    public let items: [CapsuleListItem]
    public let pagination: Pagination
}

public struct FavoriteResult: Codable, Sendable {
    public let capsuleId: String
    public let favoriteCount: Int
}

// MARK: - JSON 编解码（ISO 8601，兼容带 / 不带毫秒）

enum JSON {
    private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parse(_ s: String) -> Date? {
        withFraction.date(from: s) ?? plain.date(from: s)
    }

    static func iso(_ d: Date) -> String { withFraction.string(from: d) }

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            let s = try c.decode(String.self)
            guard let date = parse(s) else {
                throw DecodingError.dataCorruptedError(in: c, debugDescription: "不是 ISO 8601 时间：\(s)")
            }
            return date
        }
        return d
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, enc in
            var c = enc.singleValueContainer()
            try c.encode(iso(date))
        }
        return e
    }()
}

// 这几个模型的解码器有时会在 MainActor 外被调用（URLSession 回调），全部是值类型，标注为线程安全
extension ISO8601DateFormatter: @unchecked @retroactive Sendable {}
