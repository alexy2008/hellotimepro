import { create } from "zustand";
import { api } from "@/api/client";
import { useAuth } from "@/stores/auth";
import { usePlaza } from "@/stores/plaza";
import type { CapsuleListItem, MyStats } from "@/types";

const PAGE_SIZE = 15;
type ListKind = "mine" | "favorites";

interface ListSlice {
  items: CapsuleListItem[];
  total: number;
  loading: boolean;
  error: string | null;
  next: number;
}

const empty = (): ListSlice => ({ items: [], total: 0, loading: true, error: null, next: 1 });

interface CapsuleState {
  mine: ListSlice;
  favorites: ListSlice;
  stats: MyStats | null;
  statsError: boolean;
  fetchList: (kind: ListKind, mode?: "reset" | "more" | "repair") => Promise<void>;
  fetchStats: () => Promise<void>;
  deleteCapsule: (id: string) => Promise<void>;
  favoriteChanged: (id: string, favorited: boolean, count: number) => void;
}

const versions = { mine: 0, favorites: 0 };
let statsVersion = 0;

export const useCapsule = create<CapsuleState>()((set, get) => ({
  mine: empty(), favorites: empty(), stats: null, statsError: false,

  fetchList: async (kind, mode = "reset") => {
    if (!useAuth.getState().user) return;
    const slice = get()[kind];
    if (mode === "more" && (slice.loading || slice.items.length >= slice.total)) return;
    const request = ++versions[kind];
    const page = mode === "reset" ? 1 : mode === "more" ? slice.next : Math.floor(slice.items.length / PAGE_SIZE) + 1;
    set({ [kind]: { ...slice, loading: true, error: null } });
    try {
      const fetch = kind === "mine" ? api.myCapsules : api.myFavorites;
      const data = await fetch(page, PAGE_SIZE);
      if (versions[kind] !== request) return;
      const head = slice.items.slice(0, (page - 1) * PAGE_SIZE);
      const byId = new Map([...head, ...data.items].map((item) => [item.id, item]));
      const items = [...byId.values()].slice(0, data.pagination.total);
      if (page > 1 && page > data.pagination.totalPages && items.length < data.pagination.total) {
        await get().fetchList(kind, "reset");
        return;
      }
      set({ [kind]: { items, total: data.pagination.total, loading: false, error: null, next: page + 1 } });
    } catch {
      if (versions[kind] === request) set({ [kind]: { ...get()[kind], loading: false, error: "列表加载失败，请重试" } });
    }
  },

  fetchStats: async () => {
    if (!useAuth.getState().user) return;
    const request = ++statsVersion;
    try {
      const stats = await api.myStats();
      if (statsVersion === request) set({ stats, statsError: false });
    } catch {
      if (statsVersion === request) set({ statsError: true });
    }
  },

  deleteCapsule: async (id) => {
    const owner = useAuth.getState().user?.id;
    await api.deleteMyCapsule(id);
    if (!owner || useAuth.getState().user?.id !== owner) return;
    const { mine, favorites } = get();
    const drop = (slice: ListSlice) => {
      const items = slice.items.filter((c) => c.id !== id);
      return { ...slice, items, total: Math.max(0, slice.total - (slice.items.length - items.length)) };
    };
    set({ mine: drop(mine), favorites: drop(favorites) });
    void get().fetchList("mine", "repair");
    if (favorites.items.some((item) => item.id === id)) void get().fetchList("favorites", "repair");
    void get().fetchStats();
    void usePlaza.getState().fetch();
  },

  favoriteChanged: (id, favorited, count) => {
    const { favorites, mine } = get();
    const patch = (item: CapsuleListItem) => item.id === id ? { ...item, favoritedByMe: favorited, favoriteCount: count } : item;
    usePlaza.getState().patchFavorited(id, favorited, count);
    set({ mine: { ...mine, items: mine.items.map(patch) } });
    if (!favorited && favorites.items.some((c) => c.id === id)) {
      set({ favorites: { ...favorites, items: favorites.items.filter((c) => c.id !== id), total: Math.max(0, favorites.total - 1) } });
      void get().fetchList("favorites", "repair");
    }
    void get().fetchStats();
  },
}));

useAuth.subscribe((state, previous) => {
  if (state.user?.id === previous.user?.id) return;
  versions.mine++;
  versions.favorites++;
  statsVersion++;
  useCapsule.setState({ mine: empty(), favorites: empty(), stats: null, statsError: false });
});
