import asyncio
import json
from datetime import UTC, datetime, timedelta

import httpx
import pytest

from hellotime_core.client import ApiError, Client, Session
from hellotime_core.formatting import (
    clipboard,
    export_text,
    iso,
    nickname_valid,
    normalize,
    now,
    password_valid,
    preset,
    span,
    years,
)
from hellotime_core.stores import Catalog, MyList, Writer


def envelope(value=None, status=200):
    return httpx.Response(
        status,
        json={
            "success": status < 400,
            "data": value,
            "message": "请求失败",
            "errorCode": "UNAUTHORIZED" if status == 401 else "NOT_FOUND",
        },
    )


def exercise(handler, scenario):
    async def run():
        api = Client(Session(), transport=httpx.MockTransport(handler))
        try:
            await scenario(api)
        finally:
            await api.close()

    asyncio.run(run())


def test_envelope():
    async def scenario(api):
        assert await api.request("health") == {"status": "ok"}

    exercise(lambda r: envelope({"status": "ok"}), scenario)


def test_204():
    async def scenario(api):
        assert await api.request("me/capsules/a", "DELETE") is None

    exercise(lambda r: httpx.Response(204), scenario)


def test_bad_json():
    async def scenario(api):
        with pytest.raises(ApiError, match="解析失败"):
            await api.request("health")

    exercise(lambda r: httpx.Response(502, text="gateway"), scenario)


def test_single_flight_replays_all():
    calls = []

    async def handler(r):
        path = r.url.path.rsplit("/", 1)[-1]
        calls.append(path)
        if path == "refresh":
            await asyncio.sleep(0.01)
            return envelope({"accessToken": "rotated", "refreshToken": "next"})
        return (
            envelope("ok")
            if r.headers.get("Authorization") == "Bearer rotated"
            else envelope(status=401)
        )

    async def scenario(api):
        api.session.replace({"accessToken": "old", "refreshToken": "refresh"})
        assert (
            await asyncio.gather(*(api.request("me") for _ in range(5))) == ["ok"] * 5
        )
        assert calls.count("refresh") == 1 and calls.count("me") == 10

    exercise(handler, scenario)


def test_failed_refresh_clears_session():
    async def scenario(api):
        api.session.replace(
            {"accessToken": "old", "refreshToken": "r", "user": {"id": "A"}}
        )
        with pytest.raises(ApiError):
            await api.request("me")
        assert api.session.remember() == {} and not api.session.user

    exercise(lambda r: envelope(status=401), scenario)


def test_logout_during_refresh():
    async def scenario(api):
        api.session.replace({"refreshToken": "r"})
        task = asyncio.create_task(api.fresh_token(api.session.generation, ""))
        await asyncio.sleep(0)
        api.session.replace()
        assert await task == "" and not api.session.access

    exercise(lambda r: envelope({"accessToken": "a", "refreshToken": "b"}), scenario)


def test_boundary_page_after_removal():
    records = [{"id": str(i)} for i in range(8)]
    pages = []

    def handler(r):
        if r.method == "DELETE":
            records.pop(1)
            return httpx.Response(204)
        p = int(r.url.params["page"])
        pages.append(p)
        return envelope(
            {
                "items": records[(p - 1) * 3 : p * 3],
                "pagination": {"total": len(records)},
            }
        )

    async def scenario(api):
        store = MyList(api, "me/capsules", 3)
        await store.more()
        await store.more()
        await store.remove("1")
        await store.more()
        await store.more()
        assert pages == [1, 2, 2, 3]
        assert store.items == records and store.total == 7

    exercise(handler, scenario)


def test_plaza_out_of_range():
    def handler(r):
        if r.url.path.endswith("stats"):
            return envelope({"counts": {}})
        page = int(r.url.params["page"])
        return envelope({"items": [], "pagination": {"page": page, "totalPages": 2}})

    async def scenario(api):
        assert (await Catalog(api).plaza("%_", "new", "all", 9))["pagination"][
            "page"
        ] == 2

    exercise(handler, scenario)


def test_poll_backoff_then_open():
    waits = []

    async def scenario(api):
        async def sleep(n):
            waits.append(n)

        assert (await Catalog(api).await_open("CODE", sleep))["isOpened"]

    exercise(lambda r: envelope({"isOpened": len(waits) == 6}), scenario)
    assert waits == [1, 2, 3, 4, 5, 5]


def test_poll_stops_on_404():
    async def scenario(api):
        with pytest.raises(ApiError) as error:
            await Catalog(api).await_open("UNKNOWN")
        assert error.value.status == 404

    exercise(lambda r: envelope(status=404), scenario)


def test_ai_omits_empty_title():
    def handler(r):
        assert json.loads(r.content) == {}
        return envelope(
            {
                "title": "标题",
                "content": "正文",
                "openAt": iso(now() + timedelta(days=1)),
            }
        )

    async def scenario(api):
        w = Writer(api)
        await w.suggest(True)
        assert (w.draft.title, w.draft.content) == ("标题", "正文")

    exercise(handler, scenario)


def test_edit_interrupts_ai():
    async def handler(r):
        await asyncio.sleep(0.02)
        return envelope(
            {
                "title": "自动",
                "content": "自动正文",
                "openAt": iso(now() + timedelta(days=1)),
            }
        )

    async def scenario(api):
        w = Writer(api)
        task = asyncio.create_task(w.suggest(False))
        await asyncio.sleep(0)
        w.edit(content="手写")
        await task
        assert w.draft.content == "手写" and not w.draft.title

    exercise(handler, scenario)


def test_submit_once_keep_new_draft():
    posts = []

    async def handler(r):
        posts.append(json.loads(r.content))
        await asyncio.sleep(0.02)
        return envelope({"code": "12345678"}, 201)

    async def scenario(api):
        w = Writer(api)
        w.edit(title="旧标题", content="原文")
        task = asyncio.create_task(w.submit())
        await asyncio.sleep(0)
        w.edit(title="下一封")
        assert await w.submit() is None
        assert (await task)["code"] == "12345678" and len(posts) == 1
        assert w.draft.title == "下一封"

    exercise(handler, scenario)


def test_early_time_rejected():
    async def scenario(api):
        w = Writer(api)
        w.edit(title="标题", content="内容", at=now() + timedelta(seconds=50))
        with pytest.raises(ValueError, match="1 分钟"):
            await w.submit()

    exercise(lambda r: pytest.fail("校验前发出了请求"), scenario)


def test_json_exact_order_and_escapes():
    t = datetime(2026, 1, 1, tzinfo=UTC)
    c = {"z": '花\n\t"\\<>🌱', "a": 1}
    assert export_text(c, "json", t) == (
        '{\n  "exportedAt": "2026-01-01T00:00:00.000Z",\n'
        '  "exportedBy": "Qt / PySide",\n  "capsule": {\n    "z": "花\\n\\t\\"\\\\<>🌱",\n    "a": 1\n  }\n}\n'
    )


def test_markdown_preserves_iso_and_seal():
    c = dict(
        title="花期",
        code="AAAA1234",
        creator={"nickname": "作者"},
        content=None,
        createdAt="2026-01-02T08:00:00+08:00",
        openAt="2028-01-01T00:00:00Z",
        isOpened=False,
        inPlaza=False,
        favoriteCount=0,
    )
    text = export_text(c, "md", now())
    assert text.startswith("# 花期\n\n- 胶囊码：")
    assert "（" + c["createdAt"] + "）" in text
    assert "\n---\n\n（未到开启时间，正文尚未解封。）\n" in text


def test_code_normalization():
    assert normalize(" ab-c 1234Dextra") == "ABC1234D"


def test_clipboard():
    assert clipboard("  abc1234d\n") == "ABC1234D"
    assert clipboard("https://test/capsules/abc1234d?q=1") == "ABC1234D"
    assert not clipboard("/capsules/XXXXXXXXX")


@pytest.mark.parametrize(
    "seconds,expected",
    [(29, "不到 1 分钟"), (61, "1 分钟"), (3660, "1 小时 1 分"), (86400 * 730, "2 年")],
)
def test_duration(seconds, expected):
    assert span(seconds) == expected


def test_leap_year():
    assert years(datetime(2024, 2, 29, 13, tzinfo=UTC), 10) == datetime(
        2034, 2, 28, 13, tzinfo=UTC
    )


@pytest.mark.parametrize("key", ["1m", "tm", "1w", "1mo", "1y", "5y", "10y"])
def test_presets_within_contract(key):
    for t in (
        datetime(2024, 2, 29, tzinfo=UTC),
        datetime(2026, 12, 31, 23, tzinfo=UTC),
    ):
        assert t + timedelta(seconds=60) <= preset(key, t) <= years(t, 10)


def test_profile_validation():
    assert nickname_valid("花_期-2") and not nickname_valid("花🌱")
    assert not nickname_valid("花") and not nickname_valid("花" * 21)
    assert password_valid("x" * 7 + "2") and not password_valid("x" * 8)
