const { create } = require("../utils/store");
const { api } = require("../utils/api");
const { useAuth } = require("./auth");

let querySeq = 0;
let overviewSeq = 0;

const usePlaza = create((set, get) => ({
  sort: "new", filter: "all", q: "", page: 1, pageSize: 9,
  items: [], loading: false, pagination: null, error: "", counts: null,
  overview: null, featured: null, overviewError: "",

  change(change) {
    querySeq++;
    set({ page: 1, items: [], pagination: null, loading: true, error: "", ...(Object.prototype.hasOwnProperty.call(change, "q") ? { counts: null } : {}), ...change });
  },

  async fetch() {
    const seq = ++querySeq;
    const { sort, filter, q, page, pageSize } = get();
    set({ loading: true, error: "" });
    const search = q.trim();
    await Promise.all([
      api.plaza({ sort, filter, q: search, page, pageSize }).then((data) => {
        if (seq === querySeq) set({ items: data.items, pagination: data.pagination, loading: false });
      }).catch((error) => {
        if (seq === querySeq) set({ items: [], pagination: null, loading: false, error: error.message });
      }),
      api.plazaStats(search).then(({ counts }) => {
        if (seq === querySeq) set({ counts });
      }).catch(() => { if (seq === querySeq) set({ counts: null }); }),
    ]);
  },

  async refreshAll() {
    const seq = ++overviewSeq;
    await Promise.all([
      get().fetch(),
      api.plazaStats().then((overview) => {
        if (seq === overviewSeq) set({ overview, overviewError: "" });
      }).catch(() => { if (seq === overviewSeq) set({ overviewError: "统计暂不可用" }); }),
      api.plaza({ sort: "hot", filter: "unopened", page: 1, pageSize: 1 }).then(({ items }) => {
        if (seq === overviewSeq) set({ featured: items[0] || null });
      }).catch(() => { if (seq === overviewSeq) set({ featured: null }); }),
    ]);
  },

  patchFavorite(id, favorited, count) {
    const patch = (item) => item.id === id ? { ...item, favoritedByMe: favorited, favoriteCount: count == null ? Math.max(0, item.favoriteCount - 1) : count } : item;
    set(({ items, featured }) => ({ items: items.map(patch), featured: featured ? patch(featured) : null }));
  },
}));

let epoch = useAuth.getState().epoch;
useAuth.subscribe((session) => {
  if (epoch === session.epoch) return;
  epoch = session.epoch;
  querySeq++;
  overviewSeq++;
  usePlaza.setState({ items: [], featured: null, pagination: null, error: "", loading: false });
});
module.exports = { usePlaza };
