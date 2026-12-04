export const CODE_LENGTH = 8;

export function cleanCode(raw: string) {
  return raw.toUpperCase().replace(/[^A-Z0-9]/g, "");
}

export function normalizeCodeInput(raw: string, before: string) {
  const cleaned = cleanCode(raw);
  if (cleaned.length <= CODE_LENGTH) return cleaned;

  // 若在已有内容中粘贴一整枚码，优先取本次插入的部分。
  let start = 0;
  while (start < before.length && cleaned[start] === before[start]) start++;
  let end = 0;
  while (end < before.length - start && cleaned.at(-end - 1) === before.at(-end - 1)) end++;
  const inserted = cleaned.slice(start, cleaned.length - end);
  return (inserted.length >= CODE_LENGTH ? inserted : cleaned).slice(0, CODE_LENGTH);
}
