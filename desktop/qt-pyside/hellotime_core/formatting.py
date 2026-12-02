import calendar
import json
import math
import re
from datetime import UTC, datetime, timedelta


def now():
    return datetime.now(UTC)


def parse(value):
    return datetime.fromisoformat(value)


def iso(value):
    return (
        value.astimezone(UTC).isoformat(timespec="milliseconds").replace("+00:00", "Z")
    )


def years(value, n):
    utc = value.astimezone(UTC)
    day = min(utc.day, calendar.monthrange(utc.year + n, utc.month)[1])
    return utc.replace(year=utc.year + n, day=day)


def preset(key, base):
    # 快捷项与 Web 同样预留提交时间；校验仍使用契约的实际上下限。
    if key == "1m":
        return base + timedelta(seconds=125)
    local = base.astimezone().replace(
        tzinfo=None, hour=9, minute=0, second=0, microsecond=0
    )
    if key in ("tm", "1w"):
        local += timedelta(days=1 if key == "tm" else 7)
    elif key == "1mo":
        month = local.month % 12 + 1
        local = local.replace(
            year=local.year + (month == 1), month=month, day=1
        ) + timedelta(days=local.day - 1)
    else:
        n = {"1y": 1, "5y": 5, "10y": 10}[key]
        local = local.replace(year=local.year + n, day=1) + timedelta(
            days=local.day - 1 - (n == 10)
        )
    return min(local.astimezone(UTC), years(base, 10) - timedelta(minutes=5))


def span(seconds):
    rnd = lambda n: math.floor(n + 0.5)
    m = max(0, rnd(seconds / 60))
    if m < 1:
        return "不到 1 分钟"
    if m < 60:
        return f"{m} 分钟"
    if m < 1440:
        h, rest = divmod(m, 60)
        return f"{h} 小时 {rest} 分" if h < 6 and rest else f"{rnd(m / 60)} 小时"
    days = rnd(m / 1440)
    if days < 60:
        return f"{days} 天"
    if days < 360:
        return f"{rnd(days / 30.44)} 个月"
    y = int(days / 365.25)
    mo = rnd((days - y * 365.25) / 30.44)
    if mo == 12:
        y, mo = y + 1, 0
    return f"{y} 年 {mo} 个月" if y and mo else f"{max(1, y)} 年"


def normalize(text):
    return re.sub("[^A-Za-z0-9]", "", text).upper()[:8]


def clipboard(text):
    text = text.strip()
    match = re.fullmatch("[A-Za-z0-9]{8}", text) or re.search(
        r"/capsules/([A-Za-z0-9]{8})(?![A-Za-z0-9])", text
    )
    return match.group(match.lastindex or 0).upper() if match else ""


def nickname_valid(text):
    return 2 <= len(text) <= 20 and all(
        c.isalpha() or c.isnumeric() or c in "_-" for c in text
    )


def password_valid(text):
    return len(text) >= 8 and bool(
        re.search("[A-Za-z]", text) and re.search("[0-9]", text)
    )


def export_text(c, fmt, when):
    stamp = iso(when)
    if fmt == "json":
        text = json.dumps(
            {"exportedAt": stamp, "exportedBy": "Qt / PySide", "capsule": c},
            indent=2,
            ensure_ascii=False,
            allow_nan=False,
        )
        return re.sub(r"[\ud800-\udfff]", lambda m: "\\u%04x" % ord(m[0]), text) + "\n"

    def local(raw):
        t = parse(raw).astimezone()
        return f"{t.year}/{t.month}/{t.day} {t:%H:%M:%S}（{raw}）"

    return "\n".join(
        [
            f"# {c['title']}",
            "",
            f"- 胶囊码：{chr(96)}{c['code']}{chr(96)}",
            f"- 创建者：{c['creator']['nickname']}",
            f"- 创建时间：{local(c['createdAt'])}",
            f"- 开启时间：{local(c['openAt'])}",
            f"- 状态：{'已开启' if c['isOpened'] else '未开启'}",
            f"- 公开到广场：{'是' if c['inPlaza'] else '否'}",
            f"- 收藏数：{c['favoriteCount']}",
            "",
            "---",
            "",
            c["content"]
            if c["content"] is not None
            else "（未到开启时间，正文尚未解封。）",
            "",
            f"> 由 HelloTime Pro · Qt / PySide 原生端导出于 {local(stamp)}",
            "",
        ]
    )
