import assert from "node:assert/strict";
import { test } from "node:test";
import { normalizeCodeInput } from "../src/utils/code.ts";

test("保留半截码，接受逐位补齐并标准化小写和分隔符", () => {
  assert.equal(normalizeCodeInput("plaz", ""), "PLAZ");
  assert.equal(normalizeCodeInput("plaz-a430", "PLAZ"), "PLAZA430");
});

test("粘贴完整胶囊码时替换旧内容，包括在半截码中间粘贴", () => {
  assert.equal(normalizeCodeInput("OLD-CODE abcd1234", "OLDCODE"), "ABCD1234");
  assert.equal(normalizeCodeInput("ABwxyz2468CD", "ABCD"), "WXYZ2468");
});

test("填满后额外的单键输入保留当前胶囊码", () => {
  assert.equal(normalizeCodeInput("ABCD1234X", "ABCD1234"), "ABCD1234");
});
