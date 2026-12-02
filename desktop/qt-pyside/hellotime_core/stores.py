import asyncio
from dataclasses import dataclass, field, replace
from datetime import datetime, timedelta

from .client import ApiError
from .formatting import iso, now, parse, preset, years


class Catalog:
    def __init__(self, api):
        self.api = api

    async def home(self):
        req = self.api.request
        latest, hot, stats = await asyncio.gather(
            req("plaza/capsules", params={"sort": "new", "pageSize": 3}),
            req(
                "plaza/capsules",
                params={"sort": "hot", "filter": "unopened", "pageSize": 1},
            ),
            req("plaza/stats", auth=False),
        )
        return dict(
            items=latest["items"], featured=next(iter(hot["items"]), {}), stats=stats
        )

    async def plaza(self, q, sort, status, page):
        params = dict(q=q, sort=sort, filter=status, page=page, pageSize=9)
        data, stats = await asyncio.gather(
            self.api.request("plaza/capsules", params=params),
            self.api.request("plaza/stats", params={"q": q}, auth=False),
        )
        last = max(1, data["pagination"]["totalPages"])
        if page > last:
            data = await self.api.request(
                "plaza/capsules", params={**params, "page": last}
            )
        return {**data, "stats": stats}

    async def capsule(self, code):
        return await self.api.request("capsules/" + code)

    async def by_input(self, code):
        try:
            return await self.capsule(code)
        except ApiError as exc:
            if exc.status == 404:
                raise ValueError(
                    "没有找到这枚胶囊，请核对胶囊码——留意 O 与 0、I 与 1"
                ) from exc
            raise

    async def await_open(self, code, sleep=asyncio.sleep):
        delay = 1
        while True:
            try:
                c = await self.capsule(code)
                if c["isOpened"]:
                    return c
            except ApiError as exc:
                if exc.status == 404:
                    raise
            await sleep(delay)
            delay = min(5, delay + 1)

    async def health(self):
        return await self.api.request("health", auth=False)


class MyList:
    def __init__(self, api, path, size=20):
        self.api, self.path, self.size = api, path, size
        self.items, self.total = [], 0
        self.lock = asyncio.Lock()

    async def more(self):
        async with self.lock:
            page = len(self.items) // self.size + 1
            result = await self.api.request(
                self.path, params={"page": page, "pageSize": self.size}
            )
            self.total = result["pagination"]["total"]
            by_id = {c["id"]: c for c in self.items}
            by_id.update((c["id"], c) for c in result["items"])
            self.items = list(by_id.values())

    async def remove(self, capsule_id):
        async with self.lock:
            await self.api.request(self.path + "/" + capsule_id, "DELETE")
            self.items = [c for c in self.items if c["id"] != capsule_id]
            self.total = max(0, self.total - 1)


@dataclass(frozen=True)
class Draft:
    title: str = ""
    content: str = ""
    at: datetime = field(default_factory=lambda: preset("1y", now()))
    in_plaza: bool = True


class Writer:
    def __init__(self, api, changed=lambda: None):
        self.api, self.changed = api, changed
        self.draft = Draft()
        self.revision = 0
        self.submitting = False

    def edit(self, **values):
        self.revision += 1
        self.draft = replace(self.draft, **values)
        self.changed()

    async def suggest(self, reduced):
        self.revision += 1
        rev = self.revision
        draft = self.draft
        title = draft.title.strip()
        result = await self.api.request(
            "capsule-suggestion",
            "POST",
            auth=False,
            json={"title": title} if title else {},
        )
        fields = {"content": result["content"]}
        if not title:
            fields = {"title": result["title"], **fields}
        for key, value in fields.items():
            for count in (
                [len(value)] if reduced else [*range(0, len(value), 3), len(value)]
            ):
                if rev != self.revision:
                    return
                self.draft = replace(self.draft, **{key: value[:count]})
                self.changed()
                if not reduced:
                    await asyncio.sleep(0.018)
        if rev == self.revision:
            at = max(
                now() + timedelta(seconds=91),
                min(years(now(), 10), parse(result["openAt"])),
            )
            self.edit(at=at)
            return result

    async def submit(self):
        if self.submitting:
            return None
        self.revision += 1
        draft = self.draft
        if not draft.title.strip() or len(draft.title) > 60:
            raise ValueError("先给这枚胶囊起个标题（最多 60 个字符）")
        if not draft.content.strip() or len(draft.content) > 5000:
            raise ValueError("正文需要 1–5000 个字符")
        t = now()
        if draft.at < t + timedelta(seconds=60):
            raise ValueError("开启时间至少要在 1 分钟之后")
        if draft.at > years(t, 10):
            raise ValueError("开启时间不能超过 10 年")
        self.submitting = True
        try:
            capsule = await self.api.request(
                "capsules",
                "POST",
                json={
                    "title": draft.title.strip(),
                    "content": draft.content,
                    "openAt": iso(draft.at),
                    "inPlaza": draft.in_plaza,
                },
            )
            if self.draft is draft:
                self.draft = Draft()
            return capsule
        finally:
            self.submitting = False
            self.changed()
