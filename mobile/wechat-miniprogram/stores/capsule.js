const { create } = require("../utils/store");
const { api } = require("../utils/api");
const { usePlaza } = require("./plaza");
const { useAuth } = require("./auth");

const PAGE_SIZE = 15;
const empty = () => ({ items: [], total: 0, pages: 0, loading: false, error: "" });
const seq = { mine: 0, favorites: 0, stats: 0 };
const locks = new Map();

const useCapsule = create((set, get) => ({
  mine: empty(), favorites: empty(), stats: null, statsError: false,
  async load(kind, { append = false, retain = false } = {}) {
    const current = get()[kind];
    if (!useAuth.getState().user || (append && (current.loading || current.items.length >= current.total))) return;
    const id = ++seq[kind];
    const loadPage = kind === "mine" ? api.myCapsules : api.myFavorites;
    const first = append ? Math.floor(current.items.length / PAGE_SIZE) + 1 : 1;
    const last = retain ? Math.max(1, current.pages) : first;
    set({ [kind]: { ...current, loading: true, error: "" } });
    try {
      const items = new Map((append ? current.items : []).map((item) => [item.id, item]));
      let page = first;
      let total = 0;
      for (; page <= last; page++) {
        const result = await loadPage(page, PAGE_SIZE);
        if (id !== seq[kind]) return;
        total = result.pagination.total;
        result.items.forEach((item) => items.set(item.id, item));
        if (page >= result.pagination.totalPages || !result.items.length) break;
      }
      set({ [kind]: { items: [...items.values()], pages: Math.min(page, last), total, error: "", loading: false } });
    } catch (error) {
      if (id === seq[kind]) set((state) => ({ [kind]: { ...state[kind], loading: false, error: error.message } }));
    }
  },

  async refreshStats() {
    if (!useAuth.getState().user) return;
    const id = ++seq.stats;
    set({ statsError: false });
    try {
      const stats = await api.meStats();
      if (id === seq.stats) set({ stats });
    } catch (_) {
      if (id === seq.stats) set({ stats: null, statsError: true });
    }
  },

  async toggle(id, favorited, count) {
    const epoch = useAuth.getState().epoch;
    const key = `${epoch}:${id}`;
    if (locks.has(key)) return null;
    locks.set(key, true);
    try {
      const result = favorited ? await api.unfavorite(id) : await api.favorite(id);
      if (epoch !== useAuth.getState().epoch) return null;
      const favoriteCount = favorited ? (count == null ? null : Math.max(0, count - 1)) : result.favoriteCount;
      usePlaza.getState().patchFavorite(id, !favorited, favoriteCount);
      const patch = (item) => item.id === id ? { ...item, favoritedByMe: !favorited, favoriteCount: favoriteCount == null ? Math.max(0, item.favoriteCount - 1) : favoriteCount } : item;
      set(({ mine, favorites }) => ({ mine: { ...mine, items: mine.items.map(patch) }, favorites: { ...favorites, items: favorites.items.map(patch).filter((item) => item.favoritedByMe) } }));
      if (get().favorites.pages) void get().load("favorites", { retain: true });
      void get().refreshStats();
      return { favoritedByMe: !favorited, favoriteCount };
    } finally {
      locks.delete(key);
    }
  },

  async remove(id) {
    await api.deleteMyCapsule(id);
    set(({ mine, favorites }) => ({
      mine: { ...mine, items: mine.items.filter((item) => item.id !== id) },
      favorites: { ...favorites, items: favorites.items.filter((item) => item.id !== id) },
    }));
    await Promise.all([get().load("mine", { retain: true }), get().load("favorites", { retain: true }), get().refreshStats()]);
  },
}));

let epoch = useAuth.getState().epoch;
useAuth.subscribe((session) => {
  if (epoch === session.epoch) return;
  epoch = session.epoch;
  seq.mine++;
  seq.favorites++;
  seq.stats++;
  useCapsule.setState({ mine: empty(), favorites: empty(), stats: null, statsError: false });
});
module.exports = { useCapsule };
