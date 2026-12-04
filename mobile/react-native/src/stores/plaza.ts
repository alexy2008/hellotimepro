import { create } from "zustand";
import { api } from "@/api/client";
import { useAuth } from "./auth";
import type { CapsuleListItem, Pagination, PlazaFilter, PlazaSort, PlazaStats } from "@/types";

interface PlazaState {
  sort: PlazaSort;
  filter: PlazaFilter;
  q: string;
  page: number;
  items: CapsuleListItem[];
  featured: CapsuleListItem | null;
  stats: PlazaStats | null;
  pagination: Pagination | null;
  loading: boolean;
  error: string | null;
  setSort: (sort: PlazaSort) => void;
  setFilter: (filter: PlazaFilter) => void;
  setQ: (q: string) => void;
  setPage: (page: number) => void;
  fetch: () => Promise<void>;
  patchFavorited: (id: string, favorited: boolean, count: number) => void;
}

let generation = 0;
let summaryQuery: string | undefined;
let featuredSession: number | undefined;
export const usePlaza = create<PlazaState>()((set, get) => ({
  sort: "new", filter: "all", q: "", page: 1,
  items: [], featured: null, stats: null, pagination: null, loading: true, error: null,
  setSort: (sort) => { set({ sort, page: 1 }); void get().fetch(); },
  setFilter: (filter) => { set({ filter, page: 1 }); void get().fetch(); },
  setQ: (q) => { set({ q, page: 1 }); void get().fetch(); },
  setPage: (page) => { set({ page }); void get().fetch(); },
  fetch: async () => {
    const request = ++generation;
    const { sort, filter, page, q: query } = get();
    const q = query.trim();
    const session = useAuth.getState().session;
    set((previous) => ({
      loading: true, error: null, items: [], pagination: null,
      featured: featuredSession === session ? previous.featured : null,
      stats: summaryQuery === q ? previous.stats : null,
    }));
    try {
      const [list, stats, hot] = await Promise.all([
        api.plaza({ sort, filter, q, page, pageSize: 15 }),
        api.plazaStats(q),
        api.plaza({ sort: "hot", filter: "unopened", pageSize: 1 }).catch(() => null),
      ]);
      if (request !== generation || useAuth.getState().session !== session) return;
      if (page > 1 && page > list.pagination.totalPages) {
        set({ page: Math.max(1, list.pagination.totalPages) });
        await get().fetch();
        return;
      }
      summaryQuery = q;
      featuredSession = session;
      set({ items: list.items, stats, featured: hot?.items[0] ?? null, pagination: list.pagination, loading: false });
    } catch {
      if (request === generation && useAuth.getState().session === session) set({ loading: false, error: "广场加载失败，请稍后再试" });
    }
  },
  patchFavorited: (id, favorited, count) => {
    const patch = (item: CapsuleListItem) => item.id === id
      ? { ...item, favoritedByMe: favorited, favoriteCount: count }
      : item;
    set((s) => ({ items: s.items.map(patch), featured: s.featured ? patch(s.featured) : null }));
  },
}));
