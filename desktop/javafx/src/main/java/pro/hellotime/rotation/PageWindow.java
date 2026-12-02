package pro.hellotime.rotation;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;

/** Keeps the loaded prefix aligned with the service after a local deletion. */
final class PageWindow {
    private final int size;
    private final List<Capsule> rows = new ArrayList<>();
    private int total;

    PageWindow(int size) { this.size = size; }

    List<Capsule> rows() { return List.copyOf(rows); }
    int page() { return rows.size() / size + 1; }
    boolean hasMore() { return rows.size() < total; }
    int total() { return total; }

    void remove(String id) {
        if (rows.removeIf(capsule -> capsule.id().equals(id))) total = Math.max(0, total - 1);
    }

    void merge(int requested, Capsule.Page incoming) {
        int prefix = Math.min(rows.size(), (requested - 1) * size);
        var distinct = new LinkedHashMap<String, Capsule>();
        for (int i = 0; i < prefix; i++) distinct.put(rows.get(i).id(), rows.get(i));
        for (var capsule : incoming.items()) distinct.put(capsule.id(), capsule);
        total = incoming.total();
        rows.clear();
        distinct.values().stream().limit(total).forEach(rows::add);
    }
}
