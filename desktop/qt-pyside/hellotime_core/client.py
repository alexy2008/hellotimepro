import asyncio
from dataclasses import dataclass, field
from typing import Callable

import httpx


class ApiError(Exception):
    def __init__(self, message, status=0, code=None, details=None):
        super().__init__(message)
        self.status = status
        self.code = code
        self.details = details or []


@dataclass
class Session:
    access: str = ""
    refresh: str = ""
    user: dict = field(default_factory=dict)
    generation: int = 0
    changed: Callable = lambda: None

    def replace(self, tokens=None):
        self.generation += 1
        tokens = tokens or {}
        self.access = tokens.get("accessToken", "")
        self.refresh = tokens.get("refreshToken", "")
        self.user = tokens.get("user", {})
        self.changed()

    def remember(self):
        return {"refreshToken": self.refresh, "user": self.user} if self.refresh else {}


class Client:
    def __init__(self, session, base="http://127.0.0.1:9080", transport=None):
        self.session = session
        self.http = httpx.AsyncClient(
            base_url=base.rstrip("/") + "/api/v1/",
            transport=transport,
            trust_env=False,
            timeout=45,
        )
        self.lock = asyncio.Lock()
        self.refreshing = None

    async def send(self, method, path, token="", **kwargs):
        headers = {"Authorization": "Bearer " + token} if token else {}
        try:
            res = await self.http.request(method, path, headers=headers, **kwargs)
        except httpx.HTTPError as exc:
            raise ApiError("连接后端失败，请稍后再试") from exc
        if res.status_code == 204:
            return None
        try:
            env = res.json()
            if not isinstance(env, dict):
                raise ValueError
        except ValueError as exc:
            raise ApiError("响应解析失败", res.status_code) from exc
        if not res.is_success or not env.get("success"):
            raise ApiError(
                env.get("message") or "请求失败",
                res.status_code,
                env.get("errorCode"),
                env.get("details"),
            )
        return env.get("data")

    async def rotate(self, generation, refresh):
        s = self.session
        try:
            data = await self.send(
                "POST", "auth/refresh", json={"refreshToken": refresh}
            )
            access, rotated = data["accessToken"], data["refreshToken"]
        except (ApiError, KeyError, TypeError):
            if generation == s.generation:
                s.replace()
            return ""
        if generation != s.generation:
            return ""
        s.access, s.refresh = access, rotated
        s.changed()
        return access

    async def fresh_token(self, generation, previous):
        s = self.session
        async with self.lock:
            if generation != s.generation or not s.refresh:
                return ""
            if previous != s.access:
                return s.access
            if (
                self.refreshing is None
                or self.refreshing[0] != generation
                or self.refreshing[1].done()
            ):
                self.refreshing = (
                    generation,
                    asyncio.create_task(self.rotate(generation, s.refresh)),
                )
            task = self.refreshing[1]
        return await asyncio.shield(task)

    async def request(self, path, method="GET", auth=True, **kwargs):
        s = self.session
        generation = s.generation
        token = s.access if auth else ""
        if auth and not token and s.refresh:
            token = await self.fresh_token(generation, "")
        try:
            return await self.send(method, path, token, **kwargs)
        except ApiError as exc:
            if auth and exc.status == 401 and exc.code == "UNAUTHORIZED" and s.refresh:
                token = await self.fresh_token(generation, token)
                if token:
                    return await self.send(method, path, token, **kwargs)
            raise

    async def close(self):
        if self.refreshing is not None:
            task = self.refreshing[1]
            task.cancel()
            await asyncio.gather(task, return_exceptions=True)
        await self.http.aclose()
