import assert from "node:assert/strict";
import { test } from "node:test";
import { rememberCheckedCapsule, takeCheckedCapsule } from "../src/api/capsuleHandoff.ts";

const capsule = { code: "ABCD1234" };

test("同一会话凭码进入详情时，可消费一次已取得的胶囊", () => {
  rememberCheckedCapsule(capsule, 1);
  assert.equal(takeCheckedCapsule("abcd1234", 1), capsule);
  assert.equal(takeCheckedCapsule(capsule.code, 1), null);
});

test("胶囊码或会话发生变化时不复用旧结果", () => {
  rememberCheckedCapsule(capsule, 1);
  assert.equal(takeCheckedCapsule("ZYXW1234", 1), null);
  rememberCheckedCapsule(capsule, 1);
  assert.equal(takeCheckedCapsule(capsule.code, 2), null);
});
