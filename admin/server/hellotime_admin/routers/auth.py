"""认证与管理员账号。"""

from __future__ import annotations

from fastapi import APIRouter, Depends, Request

from hellocore import admindb

from .. import auth
from ..envelope import ApiError, ok
from ..schemas import Admin, AdminCreate, AdminPatch, Envelope, LoginRequest, LoginResult, PasswordChange

router = APIRouter(tags=["认证与管理员"])


def _admin_error(e: admindb.AdminError) -> ApiError:
    return ApiError(e.code, str(e))


@router.post("/auth/login", response_model=Envelope[LoginResult])
def login(body: LoginRequest, request: Request):
    auth.check_rate_limit(body.email)
    admin = admindb.authenticate(body.email, body.password)
    if not admin:
        auth.note_failure(body.email)
        admindb.record_audit("auth.login", target_type="admin", target_label=body.email.strip().lower(),
                             ok=False, message="邮箱或密码错误",
                             actor=admindb.Actor("admin", body.email.strip().lower()))
        raise ApiError("UNAUTHORIZED", "邮箱或密码错误")
    actor = admindb.Actor("admin", admin["email"], admin["id"])
    if admin["disabled"]:
        admindb.record_audit("auth.login", target_type="admin", target_id=admin["id"], target_label=admin["email"],
                             ok=False, message="账号已停用", actor=actor)
        raise ApiError("FORBIDDEN", "账号已停用")
    auth.clear_failures(body.email)
    token, expires = admindb.create_session(admin["id"], request.headers.get("user-agent"))
    admindb.record_audit("auth.login", target_type="admin", target_id=admin["id"], target_label=admin["email"],
                         message="登录成功", actor=actor)
    return ok({"token": token, "expiresAt": expires, "admin": admindb.get_admin(admin["id"])})


@router.post("/auth/logout", response_model=Envelope[None])
def logout(request: Request, admin: dict = Depends(auth.require_admin)):
    admindb.delete_session(request.state.token)
    admindb.record_audit("auth.logout", target_type="admin", target_id=admin["id"], target_label=admin["email"])
    return ok(None, "已退出登录")


@router.get("/auth/me", response_model=Envelope[Admin])
def me(admin: dict = Depends(auth.require_admin)):
    return ok(admin)


@router.post("/auth/password", response_model=Envelope[None])
def change_password(body: PasswordChange, request: Request, admin: dict = Depends(auth.require_admin)):
    if not admindb.check_password(admin["id"], body.currentPassword):
        raise ApiError("VALIDATION_ERROR", "当前密码不正确",
                       [{"field": "currentPassword", "message": "当前密码不正确"}])
    try:
        admindb.set_password(admin["id"], body.newPassword)
    except admindb.AdminError as e:
        raise _admin_error(e)
    # 改密后其他会话全部失效，只保留当前这个
    conn = admindb.connect()
    try:
        conn.execute("DELETE FROM admin_sessions WHERE admin_id = ? AND token_hash != ?",
                     (admin["id"], admindb._token_hash(request.state.token)))
        conn.commit()
    finally:
        conn.close()
    admindb.record_audit("admin.password", target_type="admin", target_id=admin["id"], target_label=admin["email"],
                         message="修改了自己的密码")
    return ok(None, "密码已修改，其他设备需要重新登录")


@router.get("/admins", response_model=Envelope[list[Admin]])
def list_admins(_: dict = Depends(auth.require_admin)):
    return ok(admindb.list_admins())


@router.post("/admins", response_model=Envelope[Admin], status_code=201)
def create_admin(body: AdminCreate, _: dict = Depends(auth.require_admin)):
    try:
        created = admindb.create_admin(body.email, body.password, body.displayName)
    except admindb.AdminError as e:
        raise _admin_error(e)
    admindb.record_audit("admin.create", target_type="admin", target_id=created["id"], target_label=created["email"])
    return ok(created, "已添加管理员")


@router.patch("/admins/{id}", response_model=Envelope[Admin])
def patch_admin(id: str, body: AdminPatch, admin: dict = Depends(auth.require_admin)):
    if body.disabled is True and id == admin["id"]:
        raise ApiError("CONFLICT", "不能停用自己")
    try:
        updated = admindb.update_admin(id, display_name=body.displayName, disabled=body.disabled)
    except admindb.AdminError as e:
        raise _admin_error(e)
    action = "admin.disable" if body.disabled is True else "admin.enable" if body.disabled is False else "admin.update"
    admindb.record_audit(action, target_type="admin", target_id=updated["id"], target_label=updated["email"],
                         params=body.model_dump(exclude_none=True))
    return ok(updated)
