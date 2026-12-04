import { Platform } from "react-native";

const port = process.env.EXPO_PUBLIC_API_PORT || "9080";
const host = Platform.OS === "android" ? "10.0.2.2" : "127.0.0.1";
export const API_BASE = (process.env.EXPO_PUBLIC_API_BASE || `http://${host}:${port}`).replace(/\/$/, "");
export const WEB_BASE = (process.env.EXPO_PUBLIC_WEB_BASE || `http://${host}:7173`).replace(/\/$/, "");

export function capsuleLink(code: string) {
  return `${WEB_BASE}/capsules/${encodeURIComponent(code)}`;
}
