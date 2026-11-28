"""请求 / 响应模型。字段直接用 camelCase，与业务 spec 一致；响应统一包在 Envelope 里。"""

from __future__ import annotations

from typing import Any, Generic, Literal, Optional, TypeVar

from pydantic import BaseModel, ConfigDict, Field

T = TypeVar("T")

ErrorCode = Literal["VALIDATION_ERROR", "UNAUTHORIZED", "FORBIDDEN", "NOT_FOUND", "CONFLICT",
                    "RATE_LIMITED", "BAD_REQUEST", "INTERNAL_ERROR"]


class Envelope(BaseModel, Generic[T]):
    success: bool
    data: Optional[T] = None
    message: Optional[str] = None
    errorCode: Optional[ErrorCode] = None


class Page(BaseModel, Generic[T]):
    items: list[T]
    page: int
    pageSize: int
    total: int
    totalPages: int


class Strict(BaseModel):
    model_config = ConfigDict(extra="forbid")


# ---------------- 认证与管理员 ----------------
class LoginRequest(Strict):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=128)


class Admin(BaseModel):
    id: str
    email: str
    displayName: str
    createdAt: str
    lastLoginAt: Optional[str]
    disabled: bool
    disabledAt: Optional[str]


class LoginResult(BaseModel):
    token: str
    expiresAt: str
    admin: Admin


class PasswordChange(Strict):
    currentPassword: str = Field(min_length=1, max_length=128)
    newPassword: str = Field(min_length=8, max_length=128)


class AdminCreate(Strict):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=8, max_length=128)
    displayName: Optional[str] = Field(default=None, max_length=40)


class AdminPatch(Strict):
    displayName: Optional[str] = Field(default=None, min_length=1, max_length=40)
    disabled: Optional[bool] = None


# ---------------- 业务数据 ----------------
class OwnerBrief(BaseModel):
    id: str
    nickname: str
    avatarId: str
    email: str


class UserListItem(BaseModel):
    id: str
    email: str
    nickname: str
    avatarId: str
    createdAt: str
    capsuleCount: int
    favoriteCount: int
    activeSessionCount: int


class UserStats(BaseModel):
    capsules: int
    sealed: int
    opened: int
    inPlaza: int
    favoritesGiven: int
    favoritesReceived: int


class UserDetail(UserListItem):
    updatedAt: Optional[str]
    stats: UserStats


class Session(BaseModel):
    id: str
    familyId: Optional[str]
    createdAt: Optional[str]
    expiresAt: Optional[str]
    revokedAt: Optional[str]
    active: bool


class CapsuleListItem(BaseModel):
    id: str
    code: str
    title: str
    contentPreview: Optional[str]
    contentLength: int
    owner: OwnerBrief
    openAt: str
    createdAt: str
    inPlaza: bool
    favoriteCount: int
    isOpened: bool


class FavoritedCapsule(CapsuleListItem):
    favoritedAt: Optional[str]


class CapsuleDetail(CapsuleListItem):
    content: str
    updatedAt: Optional[str]


class Favoriter(BaseModel):
    id: str
    email: str
    nickname: str
    avatarId: str
    favoritedAt: Optional[str]


class CapsulePatch(Strict):
    inPlaza: bool


class CapsuleBatch(Strict):
    ids: list[str] = Field(min_length=1, max_length=100)
    action: Literal["hide", "show", "delete"]


class BatchResult(BaseModel):
    action: str
    affected: int
    notFound: list[str]
    invalid: list[str]


class RevokeResult(BaseModel):
    revoked: int


class UserDeleteResult(BaseModel):
    deletedCapsules: int
    deletedFavorites: int
    deletedSessions: int


class CapsuleDeleteResult(BaseModel):
    deletedFavorites: int


# ---------------- 总览与统计 ----------------
class ServiceCounts(BaseModel):
    total: int
    implemented: int
    running: int
    ready: int
    external: int


class ProxyBrief(BaseModel):
    target: Optional[str]
    ok: bool


class DbBrief(BaseModel):
    driver: str
    name: str
    reachable: bool
    error: Optional[str]


class SystemOverview(BaseModel):
    services: ServiceCounts
    proxy: ProxyBrief
    database: DbBrief
    adminDb: dict


class BusinessOverview(BaseModel):
    users: int
    capsules: int
    sealed: int
    opened: int
    inPlaza: int
    favorites: int
    todayUsers: int
    todayCapsules: int


class LlmSummary(BaseModel):
    calls: int
    ok: int
    errors: int
    successRate: Optional[float]
    p50Ms: Optional[int]
    p95Ms: Optional[int]
    tokens: int


class Overview(BaseModel):
    generatedAt: str
    timezone: str
    system: SystemOverview
    business: Optional[BusinessOverview]
    businessError: Optional[str]
    llm24h: LlmSummary


class TrendPoint(BaseModel):
    date: str
    users: int
    capsules: int


class Trends(BaseModel):
    timezone: str
    days: list[TrendPoint]


class DayCount(BaseModel):
    date: str
    count: int


class UpcomingOpenings(BaseModel):
    timezone: str
    days: list[DayCount]


# ---------------- 服务 ----------------
class Service(BaseModel):
    name: str
    kind: str
    port: Optional[int]
    runtime: str
    dir: str
    implemented: bool
    manageable: bool
    status: Literal["ready", "starting", "external", "stopped"]
    running: bool
    portOpen: bool
    pid: Optional[int]
    startedAt: Optional[str]
    uptimeSeconds: int
    cpuPercent: Optional[float]
    memoryRssKb: Optional[int]
    processCount: int


class Health(BaseModel):
    ok: bool
    latencyMs: Optional[int] = None
    version: Optional[str] = None
    data: Any = None
    error: Optional[str] = None


class ServiceDetail(Service):
    health: Optional[Health]
    logFile: str
    logSizeBytes: int


class ServiceActionResult(BaseModel):
    name: str
    message: str
    pid: Optional[int] = None
    port: Optional[int] = None
    ready: Optional[bool] = None
    already: bool = False


class ServiceBulkResult(BaseModel):
    message: str
    results: list[dict]


class Logs(BaseModel):
    name: str
    lines: int
    content: str
    sizeBytes: int


class Proxy(BaseModel):
    target: Optional[str]
    targetPort: Optional[int]
    targetPortOpen: bool
    port: int
    portOpen: bool
    pid: Optional[int]
    pidAlive: bool
    ok: bool


class ProxyPut(Strict):
    target: str = Field(min_length=1, max_length=40)


class ProxySwitchResult(Proxy):
    message: str


# ---------------- 数据库 ----------------
class TableCount(BaseModel):
    name: str
    rows: int


class DatabaseStatus(BaseModel):
    driver: str
    url: str
    name: str
    source: Literal["env", "state"]
    backend: Optional[str]
    reachable: bool
    error: Optional[str]
    latencyMs: Optional[int]
    schemaPresent: bool
    tables: list[TableCount]
    sizeBytes: Optional[int]


class ConnectionTest(Strict):
    driver: Optional[Literal["postgres", "sqlite"]] = None
    pgHost: Optional[str] = Field(default=None, max_length=255)
    pgPort: Optional[int] = Field(default=None, ge=1, le=65535)
    pgDb: Optional[str] = Field(default=None, max_length=63)
    pgUser: Optional[str] = Field(default=None, max_length=63)
    pgPass: Optional[str] = Field(default=None, max_length=256)
    sqlitePath: Optional[str] = Field(default=None, max_length=1024)


class ConnectionTestResult(BaseModel):
    ok: bool
    driver: str
    url: str
    latencyMs: Optional[int]
    schemaPresent: bool
    error: Optional[str]


class ResetRequest(Strict):
    confirm: str = Field(min_length=1, max_length=255)
    seed: bool = True


class SeedRequest(Strict):
    force: bool = False


class Task(BaseModel):
    id: str
    kind: str
    group: str
    label: str
    status: Literal["running", "succeeded", "failed"]
    startedAt: str
    finishedAt: Optional[str]
    log: list[str]
    result: Any = None
    error: Optional[str]


# ---------------- 配置 ----------------
class DatabaseConfig(BaseModel):
    driver: Literal["postgres", "sqlite"]
    pgHost: str
    pgPort: int
    pgDb: str
    pgUser: str
    pgPassConfigured: bool
    sqlitePath: str


class LlmConfig(BaseModel):
    enabled: bool
    provider: str
    baseUrl: str
    model: str
    timeoutMs: int
    userAgent: str
    apiKeyConfigured: bool


class Config(BaseModel):
    database: DatabaseConfig
    llm: LlmConfig
    envOverrides: list[str]


class DatabaseConfigPut(Strict):
    driver: Optional[Literal["postgres", "sqlite"]] = None
    pgHost: Optional[str] = Field(default=None, min_length=1, max_length=255)
    pgPort: Optional[int] = Field(default=None, ge=1, le=65535)
    pgDb: Optional[str] = Field(default=None, min_length=1, max_length=63)
    pgUser: Optional[str] = Field(default=None, min_length=1, max_length=63)
    pgPass: Optional[str] = Field(default=None, max_length=256)
    clearPgPass: bool = False
    sqlitePath: Optional[str] = Field(default=None, min_length=1, max_length=1024)


class LlmConfigPut(Strict):
    enabled: Optional[bool] = None
    provider: Optional[str] = Field(default=None, min_length=1, max_length=40)
    baseUrl: Optional[str] = Field(default=None, min_length=1, max_length=500)
    model: Optional[str] = Field(default=None, min_length=1, max_length=120)
    apiKey: Optional[str] = Field(default=None, max_length=500)
    clearApiKey: bool = False
    timeoutMs: Optional[int] = Field(default=None, ge=1000, le=60000)
    userAgent: Optional[str] = Field(default=None, max_length=200)


class ConfigSaveResult(BaseModel):
    config: Config
    message: str
    restartRequired: list[str]


class LlmTestResult(BaseModel):
    ok: bool
    model: str
    url: str
    status: Optional[int]
    latencyMs: int
    tokens: Optional[int]
    reply: Optional[str]
    error: Optional[str]


# ---------------- 日志 ----------------
class AuditEntry(BaseModel):
    id: int
    at: str
    actorType: str
    actorId: Optional[str]
    actorLabel: str
    action: str
    targetType: Optional[str]
    targetId: Optional[str]
    targetLabel: Optional[str]
    params: Any
    result: Literal["ok", "error"]
    message: Optional[str]


class LlmGroup(LlmSummary):
    service: Optional[str] = None
    model: Optional[str] = None


class LlmStats(BaseModel):
    hours: int
    service: Optional[str]
    totals: LlmSummary
    byService: list[LlmGroup]
    byModel: list[LlmGroup]


class LlmCall(BaseModel):
    service: str
    kind: Literal["response", "error"]
    at: str
    model: Optional[str]
    url: Optional[str]
    elapsedMs: Optional[int]
    tokens: Optional[int]
    status: Optional[int]
    error: Optional[str]
