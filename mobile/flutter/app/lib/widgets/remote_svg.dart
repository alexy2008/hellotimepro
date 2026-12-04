// 远程 SVG：抓字节 → SvgPicture.memory，带内存缓存与兜底（= SwiftUI RemoteSVGImage / AvatarView）。
// 头像走后端 /static/avatars/<id>.svg；缺失时回退首字母圆牌。
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;

import '../stores/providers.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

/// 广场里同一头像经常重复，复用进行中的请求和成功结果。
final _svgCache = <String, Future<Uint8List?>>{};

Future<Uint8List?> _fetchSvg(String url) =>
    _svgCache.putIfAbsent(url, () async {
      try {
        final response = await http
            .get(Uri.parse(url))
            .timeout(const Duration(seconds: 12));
        if (response.statusCode == 200) return response.bodyBytes;
      } catch (_) {
        // 暂时无法读取时使用占位，下次进入可重试。
      }
      _svgCache.remove(url);
      return null;
    });

class RemoteSvg extends StatefulWidget {
  final String url;
  final double width;
  final double height;
  final Widget Function(BuildContext)? fallback;
  final Color? tint;
  const RemoteSvg({
    super.key,
    required this.url,
    required this.width,
    required this.height,
    this.fallback,
    this.tint,
  });

  @override
  State<RemoteSvg> createState() => _RemoteSvgState();
}

class _RemoteSvgState extends State<RemoteSvg> {
  late Future<Uint8List?> _future;

  @override
  void initState() {
    super.initState();
    _future = _fetchSvg(widget.url);
  }

  @override
  void didUpdateWidget(RemoteSvg old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) _future = _fetchSvg(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: _future,
      builder: (context, snap) {
        final bytes = snap.data;
        if (bytes != null) {
          return SvgPicture.memory(
            bytes,
            width: widget.width,
            height: widget.height,
            colorFilter: widget.tint == null
                ? null
                : ColorFilter.mode(widget.tint!, BlendMode.srcIn),
          );
        }
        if (snap.connectionState == ConnectionState.done ||
            bytes == null && snap.hasError) {
          return widget.fallback?.call(context) ??
              SizedBox(width: widget.width, height: widget.height);
        }
        return SizedBox(width: widget.width, height: widget.height);
      },
    );
  }
}

/// 用户头像：远程 SVG 圆形裁剪，缺失回退首字母圆牌。
class AvatarView extends ConsumerWidget {
  final String avatarId;
  final String nickname;
  final double size;
  const AvatarView({
    super.key,
    required this.avatarId,
    required this.nickname,
    this.size = 36,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final paper = context.paper;
    final id = avatarId.isEmpty ? 'neo' : avatarId;
    final identity = avatarColors[id] ?? c.brandPrimary;
    final ink = paper
        ? (Theme.of(context).brightness == Brightness.dark
              ? c.textPrimary
              : identity)
        : Colors.white;
    final initial = nickname.trim().isEmpty
        ? '?'
        : nickname.trim().characters.first.toUpperCase();
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: paper ? BoxShape.rectangle : BoxShape.circle,
          gradient: paper
              ? null
              : LinearGradient(
                  colors: [identity.withValues(alpha: .70), identity],
                ),
        ),
        child: CustomPaint(
          painter: paper ? _Stamp(c.surface3, identity) : null,
          child: Center(
            child: RemoteSvg(
              url: ref.read(apiClientProvider).avatarUrl(id),
              tint: ink,
              width: size * .58,
              height: size * .58,
              fallback: (_) => Text(
                initial,
                style: TextStyle(
                  color: ink,
                  fontSize: size * .36,
                  fontWeight: AppFont.bold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Stamp extends CustomPainter {
  const _Stamp(this.paper, this.ink);
  final Color paper, ink;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final stamp = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(bounds);
    for (var i = 0; i < 7; i++) {
      final point = size.width * (i + .5) / 7;
      for (final center in [
        Offset(point, 0),
        Offset(point, size.height),
        Offset(0, point),
        Offset(size.width, point),
      ]) {
        stamp.addOval(Rect.fromCircle(center: center, radius: size.width / 22));
      }
    }
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawPath(stamp, Paint()..color = paper);
    final face = bounds.deflate(size.width * .13);
    canvas.drawRect(face, Paint()..color = ink.withValues(alpha: .16));
    canvas.drawRect(
      face,
      Paint()
        ..color = ink.withValues(alpha: .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Stamp old) => old.paper != paper || old.ink != ink;
}

/// 技术栈/小图标 SVG（缺失则不显示）。
class SvgIcon extends StatelessWidget {
  final String url;
  final double size;
  const SvgIcon({super.key, required this.url, this.size = 16});
  @override
  Widget build(BuildContext context) => RemoteSvg(
    url: url,
    width: size,
    height: size,
    fallback: (_) => SizedBox(width: size, height: size),
  );
}
