import assert from "node:assert/strict";
import { test } from "node:test";
import { addCalendarYears, calendarDay, clampOpen, MINUTE, openBounds } from "../src/utils/openTime.ts";

test("UTC 闰日加十个日历年回退到二月末，保留时刻", () => {
  const time = Date.parse("2028-02-29T20:15:19.250Z");
  assert.equal(new Date(addCalendarYears(time, 10)).toISOString(), "2038-02-28T20:15:19.250Z");
});

test("跨闰年的十年上限以 UTC 日历年计算", () => {
  const time = Date.parse("2027-03-01T00:00:00Z");
  assert.equal(addCalendarYears(time, 10), Date.parse("2037-03-01T00:00:00Z"));
});

test("选时限制在服务端接受的范围内", () => {
  const now = Date.parse("2026-12-02T12:00:00Z");
  const { min, max } = openBounds(now);
  assert.ok(min > now + MINUTE);
  assert.ok(max <= addCalendarYears(now, 10));
  assert.equal(clampOpen(now, now), min);
  assert.equal(clampOpen(addCalendarYears(now, 11), now), max);
});

test("本地日历选月时回退到月末，保留时分", () => {
  const date = new Date(2026, 0, 31, 18, 24);
  const result = new Date(calendarDay(date, 2026, 1, 31));
  assert.equal(result.getDate(), 28);
  assert.equal(result.getHours(), 18);
  assert.equal(result.getMinutes(), 24);
});
