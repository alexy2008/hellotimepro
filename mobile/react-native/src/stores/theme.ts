import { create } from "zustand";
import AsyncStorage from "@react-native-async-storage/async-storage";

export type Theme = "dark" | "light";
export type Skin = "paper" | "amber";
const MODE_KEY = "hellotime.theme";
const SKIN_KEY = "hellotime.skin";

interface ThemeState {
  mode: Theme;
  skin: Skin;
  hydrated: boolean;
  hydrate: () => Promise<void>;
  toggle: () => void;
  setSkin: (skin: Skin) => void;
}

export const useTheme = create<ThemeState>()((set, get) => ({
  mode: "light",
  skin: "paper",
  hydrated: false,
  hydrate: async () => {
    try {
      const [mode, skin] = await Promise.all([AsyncStorage.getItem(MODE_KEY), AsyncStorage.getItem(SKIN_KEY)]);
      set({ mode: mode === "dark" ? "dark" : "light", skin: skin === "amber" ? "amber" : "paper" });
    } catch {
      // 读取失败时使用默认外观。
    } finally {
      set({ hydrated: true });
    }
  },
  toggle: () => {
    const mode = get().mode === "dark" ? "light" : "dark";
    set({ mode });
    void AsyncStorage.setItem(MODE_KEY, mode).catch(() => {});
  },
  setSkin: (skin) => {
    set({ skin });
    void AsyncStorage.setItem(SKIN_KEY, skin).catch(() => {});
  },
}));
