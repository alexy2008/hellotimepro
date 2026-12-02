import 'dart:math' as math;
import 'api.dart';

typedef CatalogData = ({
  Json stats,
  List<Capsule> items,
  Capsule? featured,
  int pages,
  int current,
});

Future<CatalogData> catalog(
  Api api, {
  required bool home,
  required String sort,
  required String filter,
  required String q,
  required int page,
}) async {
  final query = {'q': q, 'sort': sort, 'filter': filter};
  final size = home ? 3 : 12;
  var current = page;
  final results = await Future.wait([
    api.list('/plaza/capsules', current, size, filters: query),
    api.call('/plaza/stats', auth: false, query: {'q': q}),
    if (home)
      api.list(
        '/plaza/capsules',
        1,
        1,
        filters: {'sort': 'hot', 'filter': 'unopened'},
      ),
  ]);
  Json list = results.first;
  final total = list['pagination']['totalPages'] as int;
  if (current > math.max(1, total)) {
    current = math.max(1, total);
    list = await api.list('/plaza/capsules', current, size, filters: query);
  }
  final items = (list['items'] as List).cast<Json>().map(Capsule.new).toList();
  final featured = home
      ? (results.last['items'] as List)
            .cast<Json>()
            .map(Capsule.new)
            .firstOrNull
      : null;
  return (
    items: items,
    stats: results[1] as Json,
    featured: featured,
    pages: total,
    current: current,
  );
}
