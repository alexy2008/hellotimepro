export const MINUTE = 60_000;
export const DAY = 24 * 60 * MINUTE;

export function addCalendarYears(time: number, years: number) {
  const d = new Date(time);
  const month = d.getUTCMonth();
  d.setUTCFullYear(d.getUTCFullYear() + years);
  if (d.getUTCMonth() !== month) d.setUTCDate(0);
  return d.getTime();
}

export function openBounds(now = Date.now()) {
  return { min: now + MINUTE + 1000, max: addCalendarYears(now, 10) - 5000 };
}

export function clampOpen(time: number, now = Date.now()) {
  const { min, max } = openBounds(now);
  return Math.max(min, Math.min(max, time));
}

export function calendarDay(date: Date, year: number, month: number, day: number) {
  const next = new Date(date);
  const last = new Date(year, month + 1, 0).getDate();
  next.setFullYear(year, month, Math.min(day, last));
  return next.getTime();
}

function atNine(days: number, months = 0) {
  const next = new Date();
  next.setDate(next.getDate() + days);
  const time = calendarDay(next, next.getFullYear(), next.getMonth() + months, next.getDate());
  return new Date(time).setHours(9, 0, 0, 0);
}

export const PRESETS = [
  { key: "1m", label: "约 2 分钟", at: () => Date.now() + 125_000 },
  { key: "tm", label: "明天 9:00", at: () => atNine(1) },
  { key: "1w", label: "一周后", at: () => atNine(7) },
  { key: "1mo", label: "一月后", at: () => atNine(0, 1) },
  { key: "1y", label: "一年后", at: () => atNine(0, 12) },
  { key: "5y", label: "五年后", at: () => atNine(0, 60) },
  { key: "10y", label: "十年后", at: () => openBounds().max },
] as const;
