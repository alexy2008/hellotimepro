import type { CapsuleDetail } from "@/types";

let checked: { capsule: CapsuleDetail; session: number; expires: number } | null = null;

export function rememberCheckedCapsule(capsule: CapsuleDetail, session: number) {
  checked = { capsule, session, expires: Date.now() + 5000 };
}

export function takeCheckedCapsule(code: string, session: number): CapsuleDetail | null {
  const result = checked;
  checked = null;
  if (!result || result.session !== session || result.expires < Date.now() || result.capsule.code !== code.toUpperCase()) return null;
  return result.capsule;
}
