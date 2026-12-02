import 'api.dart';
import 'format.dart';

class Draft {
  final String title, content;
  final DateTime at;
  final bool public;
  Draft({this.title = '', this.content = '', DateTime? at, this.public = true})
    : at = at ?? preset(4, DateTime.now());
  Draft withValues({
    String? title,
    String? content,
    DateTime? at,
    bool? public,
  }) => Draft(
    title: title ?? this.title,
    content: content ?? this.content,
    at: at ?? this.at,
    public: public ?? this.public,
  );
  String? validate(DateTime now) {
    if (title.trim().isEmpty || title.runes.length > 60) return '请填写 1–60 字的标题';
    if (content.trim().isEmpty || content.runes.length > 5000) {
      return '请填写 1–5000 字的正文';
    }
    if (at.difference(now) < const Duration(minutes: 1)) {
      return '开启时间至少要在 1 分钟之后';
    }
    if (at.isAfter(years(now, 10))) return '开启时间不能超过 10 年';
    return null;
  }
}

class Writer {
  final Api api;
  Draft draft = Draft();
  int _epoch = 0;
  bool thinking = false, submitting = false;
  String note = '';
  Writer(this.api);
  void interrupt() {
    _epoch++;
    thinking = false;
  }

  void edit(Draft value) {
    interrupt();
    draft = value;
  }

  Future<void> suggest(
    void Function() changed, {
    bool reduced = false,
    String? topic,
  }) async {
    if (thinking) return;
    if (topic != null) draft = draft.withValues(title: topic);
    final epoch = ++_epoch;
    thinking = true;
    note = '';
    changed();
    try {
      final s = await api.suggest(draft.title);
      if (epoch != _epoch) return;
      Future<void> type(String text, bool title) async {
        final chars = text.runes.toList();
        for (int end = 0; end < chars.length;) {
          end =
              (end +
                      (reduced
                          ? chars.length
                          : title
                          ? 1
                          : 3))
                  .clamp(0, chars.length);
          if (epoch != _epoch) return;
          final value = String.fromCharCodes(chars.take(end));
          draft = title
              ? draft.withValues(title: value)
              : draft.withValues(content: value);
          changed();
          if (!reduced) {
            await Future<void>.delayed(const Duration(milliseconds: 18));
          }
        }
      }

      if (draft.title.trim().isEmpty) await type(s['title'] ?? '', true);
      if (epoch != _epoch) return;
      final now = DateTime.now();
      final at = DateTime.parse(s['openAt']).toLocal();
      draft = draft.withValues(
        at: DateTime.fromMillisecondsSinceEpoch(
          at.millisecondsSinceEpoch.clamp(
            now.add(const Duration(seconds: 91)).millisecondsSinceEpoch,
            years(now, 10).millisecondsSinceEpoch,
          ),
        ),
      );
      await type(s['content'], false);
      if (epoch == _epoch) {
        note =
            '建议 ${s["openInDays"]} 天后开启 · ${s["generatedBy"] == "local-template" ? "本地模板（LLM 未启用）" : s["generatedBy"]}';
      }
    } finally {
      if (epoch == _epoch) {
        thinking = false;
        changed();
      }
    }
  }

  Future<Capsule?> submit() async {
    if (submitting) return null;
    interrupt();
    final snapshot = draft;
    final err = snapshot.validate(DateTime.now());
    if (err != null) throw ApiError(422, err);
    submitting = true;
    try {
      final c = Capsule(
        await api.call(
          '/capsules',
          method: 'POST',
          body: {
            'title': snapshot.title.trim(),
            'content': snapshot.content,
            'openAt': iso(snapshot.at),
            'inPlaza': snapshot.public,
          },
        ),
      );
      if (identical(draft, snapshot)) draft = Draft();
      return c;
    } finally {
      submitting = false;
    }
  }
}
