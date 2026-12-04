import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/models.dart';
import '../stores/auth.dart';
import '../stores/providers.dart';
import '../theme/app_theme.dart';
import '../theme/components.dart';
import '../theme/tokens.dart';
import '../utils/format.dart';
import 'mobile_shell.dart';

class CapsuleCodeFormatter extends TextInputFormatter {
  const CapsuleCodeFormatter();
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.composing.isValid && !newValue.composing.isCollapsed) {
      return newValue;
    }
    final old = oldValue.text;
    final raw = newValue.text;
    var prefix = 0;
    while (prefix < old.length &&
        prefix < raw.length &&
        old[prefix] == raw[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < old.length - prefix &&
        suffix < raw.length - prefix &&
        old[old.length - 1 - suffix] == raw[raw.length - 1 - suffix]) {
      suffix++;
    }
    final inserted = normalizeCapsuleCode(
      raw.substring(prefix, raw.length - suffix),
    );
    final paste = inserted.length == 8;
    final code = paste ? inserted : normalizeCapsuleCode(raw);
    if (code == raw) return newValue;
    final offset = newValue.selection.extentOffset.clamp(0, raw.length);
    final cursor = paste
        ? 8
        : normalizeCapsuleCode(raw.substring(0, offset)).length;
    return TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: cursor),
    );
  }
}

class CapsuleCodeInput extends ConsumerStatefulWidget {
  const CapsuleCodeInput({super.key});
  @override
  ConsumerState<CapsuleCodeInput> createState() => _CapsuleCodeInputState();
}

class _CapsuleCodeInputState extends ConsumerState<CapsuleCodeInput>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String _code = '';
  String? _error;
  int _request = 0;
  bool _busy = false;

  @override
  void dispose() {
    _request++;
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _search(String code) async {
    if (code == _code) return;
    final id = ++_request;
    setState(() {
      _code = code;
      _error = null;
      _busy = code.length == 8;
    });
    if (!_busy) return;
    final revision = ref.read(authProvider).revision;
    try {
      final cap = await ref.read(apiClientProvider).capsuleByCode(code);
      if (!mounted ||
          id != _request ||
          revision != ref.read(authProvider).revision ||
          ModalRoute.isCurrentOf(context) == false ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      _focus.unfocus();
      context.push(
        detailLocation(context, cap.code),
        extra: (capsule: cap, revision: revision),
      );
    } catch (e) {
      if (mounted &&
          id == _request &&
          revision == ref.read(authProvider).revision) {
        setState(
          () => _error = e is ApiException && e.status == 404
              ? '查无此码，请核对后重试。'
              : '暂时无法查询，请重试。',
        );
      }
    } finally {
      if (mounted && id == _request) setState(() => _busy = false);
    }
  }

  void _replace(String text) {
    final code = normalizeCapsuleCode(text);
    _ctrl.value = TextEditingValue(
      text: code,
      selection: TextSelection.collapsed(offset: code.length),
    );
    _search(code);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = context.colors;
    final radius = BorderRadius.circular(c.radiusSm);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        SizedBox(
          height: 43,
          child: Stack(
            children: [
              ExcludeSemantics(
                child: Row(
                  spacing: 4,
                  children: [
                    for (var i = 0; i < 8; i++) ...[
                      if (i == 4) const SizedBox(width: 3),
                      Expanded(
                        child: Container(
                          alignment: Alignment.center,
                          height: 43,
                          decoration: BoxDecoration(
                            color: c.surface3,
                            borderRadius: radius,
                            border: Border.all(
                              color: i == _code.length
                                  ? c.signalPrimary
                                  : c.borderDefault,
                            ),
                          ),
                          child: Text(
                            i < _code.length ? _code[i] : '·',
                            style: TextStyle(
                              color: i < _code.length
                                  ? c.signalPrimary
                                  : c.textMuted,
                              fontSize: 19,
                              fontWeight: FontWeight.w600,
                              fontFamilyFallback: AppFont.mono,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Positioned.fill(
                child: Semantics(
                  identifier: 'code-input',
                  label: '八位胶囊码',
                  child: TextField(
                    key: const ValueKey('code-input'),
                    controller: _ctrl,
                    focusNode: _focus,
                    keyboardType: TextInputType.visiblePassword,
                    autocorrect: false,
                    enableSuggestions: false,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: const [CapsuleCodeFormatter()],
                    style: const TextStyle(
                      color: Colors.transparent,
                      fontSize: 16,
                    ),
                    cursorColor: Colors.transparent,
                    decoration: const InputDecoration(border: InputBorder.none),
                    onChanged: (text) => _search(normalizeCapsuleCode(text)),
                  ),
                ),
              ),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            HtButton(
              label: '粘贴胶囊码',
              size: HtSize.sm,
              variant: HtVariant.ghost,
              onPressed: () async {
                final clip = await Clipboard.getData(Clipboard.kTextPlain);
                if (mounted && clip?.text != null) _replace(clip!.text!);
              },
            ),
            if (_code.isNotEmpty)
              HtButton(
                label: '清空',
                size: HtSize.sm,
                variant: HtVariant.ghost,
                onPressed: () => _replace(''),
              ),
            if (_busy) const Text('查找中…'),
          ],
        ),
        if (_error != null) ...[
          Semantics(
            identifier: 'open-error',
            child: Text(_error!, style: TextStyle(color: c.dangerFg)),
          ),
          HtButton(
            label: '重试查询',
            variant: HtVariant.ghost,
            size: HtSize.sm,
            onPressed: () {
              final code = _code;
              _code = '';
              _search(code);
            },
          ),
        ],
      ],
    );
  }
}
