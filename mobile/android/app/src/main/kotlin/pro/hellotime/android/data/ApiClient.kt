package pro.hellotime.android.data

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.withContext
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import okhttp3.Call
import okhttp3.Callback
import okhttp3.Response
import java.io.IOException
import kotlin.coroutines.resumeWithException
import kotlinx.serialization.json.Json
import kotlinx.serialization.Serializable
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.util.concurrent.TimeUnit

@Serializable
private data class RefreshedTokens(val accessToken: String, val refreshToken: String)

class ApiClient(
    val baseUrl: String,
    private val sessionVersion: () -> Long,
    private val getAccessToken: () -> String?,
    private val getRefreshToken: () -> String?,
    private val onTokensRefreshed: (access: String, refresh: String) -> Unit,
    private val onAuthLost: () -> Unit,
) {
    private val jsonMedia = "application/json; charset=utf-8".toMediaType()
    val json = Json { ignoreUnknownKeys = true; explicitNulls = false }
    private val http = OkHttpClient.Builder()
        .connectTimeout(10, TimeUnit.SECONDS)
        .readTimeout(60, TimeUnit.SECONDS)   // AI 生成接口可能较慢
        .build()
    private val refreshMutex = Mutex()

    fun resolveAsset(path: String): String =
        if (path.startsWith("http")) path else "$baseUrl$path"

    private data class HttpResult(val code: Int, val text: String) {
        val isSuccessful get() = code in 200..299
    }

    private suspend fun execute(request: Request): HttpResult = suspendCancellableCoroutine { continuation ->
        val call = http.newCall(request)
        continuation.invokeOnCancellation { call.cancel() }
        call.enqueue(object : Callback {
            override fun onFailure(call: Call, e: IOException) = continuation.resumeWithException(e)
            override fun onResponse(call: Call, response: Response) {
                val result = runCatching {
                    response.use { HttpResult(it.code, it.body.string()) }
                }
                continuation.resumeWith(result)
            }
        })
    }

    private fun ensureSession(version: Long) {
        if (version != sessionVersion()) throw CancellationException("会话已切换")
    }

    private suspend fun tryRefresh(prevAccess: String?, version: Long): String? = refreshMutex.withLock {
        ensureSession(version)
        val current = getAccessToken()
        if (current != null && current != prevAccess) return current
        val token = getRefreshToken() ?: return null
        // 旋转完成后必须保存新令牌，即使触发请求的页面已经离开。
        withContext(NonCancellable) {
            val body = json.encodeToString(RefreshRequest(token))
            val result = execute(Request.Builder().url("$baseUrl/api/v1/auth/refresh")
                .post(body.toRequestBody(jsonMedia)).build())
            ensureSession(version)
            val env = json.decodeFromString<Envelope<RefreshedTokens>>(result.text)
            if (result.isSuccessful && env.success && env.data != null) {
                onTokensRefreshed(env.data.accessToken, env.data.refreshToken)
                env.data.accessToken
            } else if (result.code == 401 || env.errorCode == "UNAUTHORIZED") {
                onAuthLost()
                null
            } else {
                throw ApiException(env.message ?: "无法刷新会话", result.code, env.errorCode)
            }
        }
    }

    // ---------- 通用请求 ----------
    suspend inline fun <reified T> request(
        path: String,
        method: String = "GET",
        body: String? = null,
        auth: Boolean = true,
    ): T = requestInternal(path, method, body, auth, retry = false, version = requestVersion()) { text ->
        json.decodeFromString<Envelope<T>>(text)
    }.let { it as T }

    @PublishedApi
    internal fun requestVersion() = sessionVersion()

    @PublishedApi
    internal suspend fun <T> requestInternal(
        path: String,
        method: String,
        body: String?,
        auth: Boolean,
        retry: Boolean,
        version: Long,
        decode: (String) -> Envelope<T>,
    ): Any? {
        val usedAccess = if (auth) (getAccessToken() ?: tryRefresh(null, version)) else null

        if (auth && usedAccess != null) ensureSession(version)
        val builder = Request.Builder().url("$baseUrl$path").header("Accept", "application/json")
        if (usedAccess != null) builder.header("Authorization", "Bearer $usedAccess")
        when (method) {
            "GET" -> builder.get()
            "DELETE" -> if (body != null) builder.delete(body.toRequestBody(jsonMedia)) else builder.delete()
            else -> builder.method(method, (body ?: "{}").toRequestBody(jsonMedia))
        }

        val res = execute(builder.build())
        if (auth) ensureSession(version)
        if (res.code == 204) return Unit

        val env = try {
            decode(res.text)
        } catch (_: Exception) {
            throw ApiException("响应解析失败", res.code, "INTERNAL_ERROR")
        }

        if (!res.isSuccessful || !env.success) {
            // 401 → 自动 refresh + 重放一次（覆盖 access 过期 / 缺失 / 无效）。
            if (res.code == 401 && env.errorCode == "UNAUTHORIZED" && auth && !retry && getRefreshToken() != null) {
                val newAt = tryRefresh(usedAccess, version)
                if (newAt != null) return requestInternal(path, method, body, auth, retry = true, version, decode)
            }
            throw ApiException(env.message ?: "请求失败", res.code, env.errorCode, env.details)
        }
        return env.data
    }

    // ---------- 端点封装（= react-ts api.*） ----------
    suspend fun health(): HealthData = request("/api/v1/health", auth = false)

    suspend fun suggestCapsule(req: CapsuleSuggestionRequest): CapsuleSuggestion =
        request("/api/v1/capsule-suggestion", "POST", json.encodeToString(req), auth = false)

    suspend fun capsuleRecommendations(count: Int? = null, locale: String? = null): CapsuleRecommendationList {
        val qs = buildList {
            count?.let { add("count=$it") }
            locale?.let { add("locale=$it") }
        }.joinToString("&")
        return request("/api/v1/capsule-recommendations${if (qs.isEmpty()) "" else "?$qs"}", auth = false)
    }

    suspend fun avatars(): List<Avatar> = request("/api/v1/avatars", auth = false)

    // ---- 鉴权
    suspend fun register(req: RegisterRequest): AuthTokens =
        request("/api/v1/auth/register", "POST", json.encodeToString(req), auth = false)

    suspend fun login(req: LoginRequest): AuthTokens =
        request("/api/v1/auth/login", "POST", json.encodeToString(req), auth = false)

    suspend fun logout(refreshToken: String?) {
        request<Unit>(
            "/api/v1/auth/logout", "POST",
            if (refreshToken != null) json.encodeToString(LogoutRequest(refreshToken)) else "{}",
            auth = false,
        )
    }

    // ---- 当前用户
    suspend fun myStats(): MyStats = request("/api/v1/me/stats")

    suspend fun me(): User = request("/api/v1/me")
    suspend fun updateProfile(req: UpdateProfileRequest): User =
        request("/api/v1/me", "PATCH", json.encodeToString(req))
    suspend fun changePassword(req: ChangePasswordRequest) {
        request<Unit>("/api/v1/me/password", "POST", json.encodeToString(req))
    }

    // ---- 胶囊
    suspend fun createCapsule(req: CreateCapsuleRequest): CapsuleDetail =
        request("/api/v1/capsules", "POST", json.encodeToString(req))

    suspend fun capsuleByCode(code: String): CapsuleDetail =
        request("/api/v1/capsules/${java.net.URLEncoder.encode(code, "UTF-8")}")

    // ---- 广场
    suspend fun plazaStats(query: String): PlazaStats = request(
        "/api/v1/plaza/stats?q=${java.net.URLEncoder.encode(query, "UTF-8")}", auth = false,
    )

    suspend fun plaza(
        sort: String = "new", filter: String = "all", q: String = "",
        page: Int = 1, pageSize: Int = 15,
    ): PaginatedCapsules {
        val params = buildList {
            add("sort=$sort"); add("filter=$filter")
            if (q.isNotBlank()) add("q=${java.net.URLEncoder.encode(q, "UTF-8")}")
            add("page=$page"); add("pageSize=$pageSize")
        }.joinToString("&")
        return request("/api/v1/plaza/capsules?$params")
    }

    // ---- 我创建的
    suspend fun myCapsules(page: Int = 1, pageSize: Int = 20): PaginatedCapsules =
        request("/api/v1/me/capsules?page=$page&pageSize=$pageSize")

    suspend fun deleteMyCapsule(id: String) {
        request<Unit>("/api/v1/me/capsules/${java.net.URLEncoder.encode(id, "UTF-8")}", "DELETE")
    }

    // ---- 收藏
    suspend fun myFavorites(page: Int = 1, pageSize: Int = 20): PaginatedCapsules =
        request("/api/v1/me/favorites?page=$page&pageSize=$pageSize")

    suspend fun favorite(capsuleId: String): FavoriteResult =
        request("/api/v1/me/favorites", "POST", """{"capsuleId":${json.encodeToString(capsuleId)}}""")

    suspend fun unfavorite(capsuleId: String) {
        request<Unit>("/api/v1/me/favorites/${java.net.URLEncoder.encode(capsuleId, "UTF-8")}", "DELETE")
    }
}

@Serializable
data class FavoriteResult(val capsuleId: String, val favoriteCount: Int, val favoritedAt: String)
