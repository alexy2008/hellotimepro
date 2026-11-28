"""业务数据：用户、胶囊、导出。"""

from __future__ import annotations

import csv
import io
import uuid
from datetime import datetime
from typing import Literal, Optional

from fastapi import APIRouter, Depends, Query
from fastapi.responses import Response

from hellocore import admindb

from .. import auth, bizdb
from ..envelope import ApiError, ok, page
from ..schemas import (
    BatchResult,
    CapsuleBatch,
    CapsuleDeleteResult,
    CapsuleDetail,
    CapsuleListItem,
    CapsulePatch,
    Envelope,
    FavoritedCapsule,
    Favoriter,
    Page,
    RevokeResult,
    Session,
    UserDeleteResult,
    UserDetail,
    UserListItem,
)

router = APIRouter(tags=["业务数据"], dependencies=[Depends(auth.require_admin)])

PageNo = Query(1, ge=1)
PageSize = Query(20, ge=1, le=100)
EXPORT_LIMIT = 10000


# ---------------- 用户 ----------------
@router.get("/users", response_model=Envelope[Page[UserListItem]])
def list_users(q: Optional[str] = Query(None, max_length=100),
               sort: Literal["createdAt", "email", "nickname", "capsuleCount", "favoriteCount"] = "createdAt",
               order: Literal["asc", "desc"] = "desc", page_no: int = Query(1, ge=1, alias="page"),
               pageSize: int = PageSize):
    with bizdb.session() as db:
        items, total = bizdb.list_users(db, q=q, sort=sort, order=order, page=page_no, page_size=pageSize)
    return ok(page(items, page_no, pageSize, total))


@router.get("/users/{id}", response_model=Envelope[UserDetail])
def get_user(id: uuid.UUID):
    with bizdb.session() as db:
        return ok(bizdb.get_user(db, id))


@router.get("/users/{id}/capsules", response_model=Envelope[Page[CapsuleListItem]])
def user_capsules(id: uuid.UUID, page_no: int = Query(1, ge=1, alias="page"), pageSize: int = PageSize):
    with bizdb.session() as db:
        bizdb.find_user_raw_id(db, id)
        items, total = bizdb.list_capsules(db, owner_id=id, page=page_no, page_size=pageSize)
    return ok(page(items, page_no, pageSize, total))


@router.get("/users/{id}/favorites", response_model=Envelope[Page[FavoritedCapsule]])
def user_favorites(id: uuid.UUID, page_no: int = Query(1, ge=1, alias="page"), pageSize: int = PageSize):
    with bizdb.session() as db:
        items, total = bizdb.user_favorites(db, id, page_no, pageSize)
    return ok(page(items, page_no, pageSize, total))


@router.get("/users/{id}/sessions", response_model=Envelope[Page[Session]])
def user_sessions(id: uuid.UUID, page_no: int = Query(1, ge=1, alias="page"), pageSize: int = PageSize):
    with bizdb.session() as db:
        items, total = bizdb.user_sessions(db, id, page_no, pageSize)
    return ok(page(items, page_no, pageSize, total))


@router.post("/users/{id}/revoke-sessions", response_model=Envelope[RevokeResult])
def revoke_sessions(id: uuid.UUID):
    with bizdb.session(write=True) as db:
        email = db.scalar(f"SELECT email FROM users WHERE {db.id_eq('id', 'uid')}", uid=db.id_val(id))
        n = bizdb.revoke_sessions(db, id)
    admindb.record_audit("user.revoke_sessions", target_type="user", target_id=str(id), target_label=email,
                         params={"revoked": n}, message=f"吊销 {n} 个会话")
    return ok({"revoked": n}, f"已吊销 {n} 个会话；已签发的 access token 在过期前仍然有效")


@router.delete("/users/{id}", response_model=Envelope[UserDeleteResult])
def delete_user(id: uuid.UUID):
    with bizdb.session(write=True) as db:
        res = bizdb.delete_user(db, id)
    email = res.pop("email")
    admindb.record_audit("user.delete", target_type="user", target_id=str(id), target_label=email, params=res,
                         message=f"删除用户及其 {res['deletedCapsules']} 个胶囊")
    return ok(res, "已删除用户")


# ---------------- 胶囊 ----------------
CapsuleSort = Literal["createdAt", "openAt", "favoriteCount", "title"]


@router.get("/capsules", response_model=Envelope[Page[CapsuleListItem]])
def list_capsules(q: Optional[str] = Query(None, max_length=100),
                  status: Optional[Literal["sealed", "opened"]] = None,
                  inPlaza: Optional[bool] = None, ownerId: Optional[uuid.UUID] = None,
                  sort: CapsuleSort = "createdAt", order: Literal["asc", "desc"] = "desc",
                  page_no: int = Query(1, ge=1, alias="page"), pageSize: int = PageSize):
    with bizdb.session() as db:
        items, total = bizdb.list_capsules(db, q=q, status=status, in_plaza=inPlaza, owner_id=ownerId,
                                           sort=sort, order=order, page=page_no, page_size=pageSize)
    return ok(page(items, page_no, pageSize, total))


@router.get("/capsules/{id}", response_model=Envelope[CapsuleDetail])
def get_capsule(id: uuid.UUID):
    with bizdb.session() as db:
        cap = bizdb.get_capsule(db, id)
    if not cap["isOpened"]:
        # 监管要求管理员可看未开启胶囊的全文，但每次查看都留痕
        admindb.record_audit("capsule.view_sealed", target_type="capsule", target_id=cap["id"],
                             target_label=f"{cap['code']} {cap['title']}", message="查看未开启胶囊全文")
    return ok(cap)


@router.get("/capsules/{id}/favorites", response_model=Envelope[Page[Favoriter]])
def capsule_favorites(id: uuid.UUID, page_no: int = Query(1, ge=1, alias="page"), pageSize: int = PageSize):
    with bizdb.session() as db:
        items, total = bizdb.capsule_favorites(db, id, page_no, pageSize)
    return ok(page(items, page_no, pageSize, total))


@router.patch("/capsules/{id}", response_model=Envelope[CapsuleDetail])
def patch_capsule(id: uuid.UUID, body: CapsulePatch):
    with bizdb.session(write=True) as db:
        cap = bizdb.set_in_plaza(db, id, body.inPlaza)
    admindb.record_audit("capsule.show" if body.inPlaza else "capsule.hide", target_type="capsule",
                         target_id=cap["id"], target_label=f"{cap['code']} {cap['title']}",
                         message="恢复到广场" if body.inPlaza else "移出广场")
    return ok(cap, "已恢复到广场" if body.inPlaza else "已移出广场")


@router.delete("/capsules/{id}", response_model=Envelope[CapsuleDeleteResult])
def delete_capsule(id: uuid.UUID):
    with bizdb.session(write=True) as db:
        res = bizdb.delete_capsule(db, id)
    admindb.record_audit("capsule.delete", target_type="capsule", target_id=str(id),
                         target_label=f"{res['code']} {res['title']}", params={"deletedFavorites": res["deletedFavorites"]})
    return ok({"deletedFavorites": res["deletedFavorites"]}, "已删除胶囊")


@router.post("/capsules/batch", response_model=Envelope[BatchResult])
def batch_capsules(body: CapsuleBatch):
    invalid, ids = [], []
    for raw in body.ids:
        try:
            ids.append(uuid.UUID(raw))
        except ValueError:
            invalid.append(raw)
    if invalid and not ids:
        raise ApiError("VALIDATION_ERROR", "ids 中没有合法的 UUID", [{"field": "ids", "message": "需要 UUID"}])
    done, not_found = [], []
    with bizdb.session(write=True) as db:
        for cid in dict.fromkeys(ids):
            try:
                if body.action == "delete":
                    res = bizdb.delete_capsule(db, cid)
                    label = f"{res['code']} {res['title']}"
                else:
                    cap = bizdb.set_in_plaza(db, cid, body.action == "show")
                    label = f"{cap['code']} {cap['title']}"
                done.append((str(cid), label))
            except ApiError as e:
                if e.code != "NOT_FOUND":
                    raise
                not_found.append(str(cid))
    action = {"hide": "capsule.hide", "show": "capsule.show", "delete": "capsule.delete"}[body.action]
    for cid, label in done:
        admindb.record_audit(action, target_type="capsule", target_id=cid, target_label=label, params={"batch": True})
    return ok({"action": body.action, "affected": len(done), "notFound": not_found, "invalid": invalid},
              f"已处理 {len(done)} 个胶囊")


# ---------------- 导出 ----------------
def _csv(name: str, header: list[str], rows: list[list]) -> Response:
    buf = io.StringIO()
    buf.write("﻿")  # BOM：Excel 打开中文不乱码
    w = csv.writer(buf)
    w.writerow(header)
    w.writerows(rows)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    return Response(buf.getvalue().encode("utf-8"), media_type="text/csv; charset=utf-8",
                    headers={"Content-Disposition": f'attachment; filename="hellotime-{name}-{stamp}.csv"',
                             "Cache-Control": "no-store"})


@router.get("/exports/users.csv", response_class=Response,
            responses={200: {"content": {"text/csv": {}}, "description": "CSV（UTF-8 带 BOM），最多 10000 行"}})
def export_users(q: Optional[str] = Query(None, max_length=100),
                 sort: Literal["createdAt", "email", "nickname", "capsuleCount", "favoriteCount"] = "createdAt",
                 order: Literal["asc", "desc"] = "desc"):
    with bizdb.session() as db:
        items, total = bizdb.list_users(db, q=q, sort=sort, order=order, page=1, page_size=1, limit_all=EXPORT_LIMIT)
    admindb.record_audit("export.users", target_type="export", params={"q": q, "rows": len(items), "total": total})
    return _csv("users", ["id", "email", "nickname", "avatarId", "createdAt", "capsuleCount", "favoriteCount",
                          "activeSessionCount"],
                [[u["id"], u["email"], u["nickname"], u["avatarId"], u["createdAt"], u["capsuleCount"],
                  u["favoriteCount"], u["activeSessionCount"]] for u in items])


@router.get("/exports/capsules.csv", response_class=Response,
            responses={200: {"content": {"text/csv": {}}, "description": "CSV（UTF-8 带 BOM），最多 10000 行"}})
def export_capsules(q: Optional[str] = Query(None, max_length=100),
                    status: Optional[Literal["sealed", "opened"]] = None,
                    inPlaza: Optional[bool] = None, ownerId: Optional[uuid.UUID] = None,
                    sort: CapsuleSort = "createdAt", order: Literal["asc", "desc"] = "desc"):
    with bizdb.session() as db:
        items, total = bizdb.list_capsules(db, q=q, status=status, in_plaza=inPlaza, owner_id=ownerId, sort=sort,
                                           order=order, limit_all=EXPORT_LIMIT)
    admindb.record_audit("export.capsules", target_type="export",
                         params={"q": q, "status": status, "inPlaza": inPlaza, "rows": len(items), "total": total})
    return _csv("capsules", ["id", "code", "title", "ownerEmail", "ownerNickname", "openAt", "createdAt", "isOpened",
                             "inPlaza", "favoriteCount", "contentLength"],
                [[c["id"], c["code"], c["title"], c["owner"]["email"], c["owner"]["nickname"], c["openAt"],
                  c["createdAt"], c["isOpened"], c["inPlaza"], c["favoriteCount"], c["contentLength"]]
                 for c in items])
