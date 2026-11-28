"""控制台接口的统一外壳：沿用业务 spec 的 Envelope / ErrorEnvelope。"""

from __future__ import annotations

from typing import Any

from fastapi import Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse

STATUS_BY_CODE = {
    "VALIDATION_ERROR": 422,
    "UNAUTHORIZED": 401,
    "FORBIDDEN": 403,
    "NOT_FOUND": 404,
    "CONFLICT": 409,
    "RATE_LIMITED": 429,
    "BAD_REQUEST": 400,
    "INTERNAL_ERROR": 500,
}


class ApiError(Exception):
    def __init__(self, code: str, message: str, details: list[dict] | None = None):
        super().__init__(message)
        self.code = code
        self.message = message
        self.details = details

    @property
    def status(self) -> int:
        return STATUS_BY_CODE.get(self.code, 400)


def ok(data: Any = None, message: str | None = None) -> dict:
    return {"success": True, "data": data, "message": message, "errorCode": None}


def page(items: list, page_no: int, page_size: int, total: int) -> dict:
    return {
        "items": items,
        "page": page_no,
        "pageSize": page_size,
        "total": total,
        "totalPages": (total + page_size - 1) // page_size if page_size else 0,
    }


def error_body(code: str, message: str, details: list[dict] | None = None) -> dict:
    body = {"success": False, "data": None, "message": message, "errorCode": code}
    if details is not None:
        body["details"] = details
    return body


def error_response(code: str, message: str, details: list[dict] | None = None) -> JSONResponse:
    return JSONResponse(error_body(code, message, details), status_code=STATUS_BY_CODE.get(code, 400))


async def api_error_handler(_: Request, exc: ApiError) -> JSONResponse:
    return error_response(exc.code, exc.message, exc.details)


def validation_details(exc: RequestValidationError) -> list[dict]:
    details = []
    for err in exc.errors():
        loc = [str(x) for x in err.get("loc", ()) if x not in ("body", "query", "path")]
        msg = err.get("msg", "参数不合法")
        if msg.startswith("Value error, "):
            msg = msg[len("Value error, "):]
        details.append({"field": ".".join(loc) or "body", "message": msg})
    return details
