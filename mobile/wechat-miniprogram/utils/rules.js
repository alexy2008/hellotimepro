const { isoToLocalInput } = require("./format");

const length = (value) => [...value].length;
const truncate = (value, max) => [...value].slice(0, max).join("");
const validNickname = (value) => length(value) >= 2 && length(value) <= 20 && /^[\p{L}\p{N}_-]+$/u.test(value);
const validPassword = (value) => length(value) >= 8 && length(value) <= 128 && /[a-z]/i.test(value) && /[0-9]/.test(value);
const codeOf = (value) => String(value || "").toUpperCase().replace(/[^A-Z0-9]/g, "").slice(0, 8);

function addCalendarYears(timestamp, years) {
  const date = new Date(timestamp);
  const day = date.getUTCDate();
  date.setUTCDate(1);
  date.setUTCFullYear(date.getUTCFullYear() + years);
  const end = new Date(date);
  end.setUTCMonth(date.getUTCMonth() + 1, 0);
  date.setUTCDate(Math.min(day, end.getUTCDate()));
  return date.getTime();
}

function localTimestamp(value) {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})$/.exec(value);
  if (!m) return NaN;
  const [year, month, day, hour, minute] = m.slice(1).map(Number);
  const date = new Date(year, month - 1, day, hour, minute);
  return isoToLocalInput(date.toISOString()) === value ? date.getTime() : NaN;
}

function timeRange(now = Date.now()) {
  const minute = 60000;
  return { min: (Math.floor((now + 62000) / minute) + 1) * minute, max: Math.floor(addCalendarYears(now - 2000, 10) / minute) * minute };
}
module.exports = { length, truncate, validNickname, validPassword, codeOf, addCalendarYears, localTimestamp, timeRange };
