"""FastAPI 应用：挂载 hello-ui 老接口、控制台接口与 Web 版静态文件。"""

from __future__ import annotations

from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import FileResponse, HTMLResponse, JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

from . import REPO, VERSION, legacy
from .envelope import ApiError, api_error_handler, error_response, validation_details

API_PREFIX = "/admin/api/v1"
WEB_DIST = REPO / "admin" / "web" / "dist"


@asynccontextmanager
async def lifespan(app: FastAPI):
    from . import events, llm_stats
    events.bus.attach_loop()
    llm_stats.start()
    events.start_watcher()
    yield
    events.stop_watcher()
    llm_stats.stop()


def create_app() -> FastAPI:
    app = FastAPI(
        title="HelloTime Pro Admin",
        version=VERSION,
        docs_url=f"{API_PREFIX}/docs",
        openapi_url=f"{API_PREFIX}/openapi.json",
        redoc_url=None,
        lifespan=lifespan,
    )

    app.add_exception_handler(ApiError, api_error_handler)

    @app.exception_handler(RequestValidationError)
    async def _validation(request: Request, exc: RequestValidationError):
        if request.url.path.startswith("/admin/api/"):
            return error_response("VALIDATION_ERROR", "参数校验失败", validation_details(exc))
        return legacy.not_found()

    @app.exception_handler(StarletteHTTPException)
    async def _http(request: Request, exc: StarletteHTTPException):
        path = request.url.path
        if path.startswith("/admin/api/"):
            if exc.status_code == 404:
                return error_response("NOT_FOUND", "接口不存在")
            if exc.status_code == 405:
                return JSONResponse({"success": False, "data": None, "message": "不支持的请求方法",
                                     "errorCode": "BAD_REQUEST"}, status_code=405)
            return error_response("BAD_REQUEST", str(exc.detail))
        if path == "/admin" or path.startswith("/admin/"):
            return _spa(path)
        # hello-ui 老接口：未知路由（含方法不匹配）一律 404 {ok:false}
        return legacy.not_found()

    @app.exception_handler(Exception)
    async def _unhandled(request: Request, exc: Exception):
        if request.url.path.startswith("/admin/api/"):
            return error_response("INTERNAL_ERROR", f"服务器内部错误：{exc}")
        return JSONResponse({"ok": False, "msg": str(exc)}, status_code=500)

    app.include_router(legacy.router)

    from .routers import ROUTERS
    for r in ROUTERS:
        app.include_router(r, prefix=API_PREFIX)

    return app


def _spa(path: str):
    """`/admin/*`：有构建产物就按文件或 SPA 回退 index.html，否则给一个提示页。"""
    if WEB_DIST.exists():
        rel = path[len("/admin"):].lstrip("/")
        candidate = (WEB_DIST / rel).resolve()
        if rel and candidate.is_file() and WEB_DIST.resolve() in candidate.parents:
            return FileResponse(candidate)
        index = WEB_DIST / "index.html"
        if index.exists():
            return FileResponse(index, headers={"Cache-Control": "no-store"})
    return HTMLResponse(
        "<!doctype html><html lang='zh-CN'><head><meta charset='utf-8'><title>HelloTime Pro Admin</title></head>"
        "<body style='font-family:system-ui;padding:48px;line-height:1.6'>"
        "<h2>管理控制台 Web 版尚未构建</h2>"
        "<p>接口已就绪：<code>/admin/api/v1</code>，交互文档见 "
        "<a href='/admin/api/v1/docs'>/admin/api/v1/docs</a>。</p></body></html>",
        status_code=200,
    )


app = create_app()
