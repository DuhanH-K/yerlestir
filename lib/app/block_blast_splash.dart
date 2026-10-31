import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/widgets/game_ui.dart';

const splashDuration = Duration(milliseconds: 2500);

/// Presentation only: never creates an ad service or changes a saved session.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.onFinished,
    this.english = false,
    this.beforeStart,
  });
  final VoidCallback? onFinished;
  final bool english;
  final Future<void> Function()? beforeStart;
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final clock = AnimationController(vsync: this, duration: splashDuration);
  bool leaving = false, started = false, reduced = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    clock.addStatusListener((status) {
      if (status == AnimationStatus.completed) leave();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    if (!started) {
      started = true;
      clock.duration = reduced
          ? const Duration(milliseconds: 250)
          : splashDuration;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await widget.beforeStart?.call();
        if (mounted && !leaving) clock.forward();
      });
    }
  }

  void leave() {
    if (!mounted || leaving) return;
    leaving = true;
    clock.stop();
    if (widget.onFinished != null) {
      widget.onFinished!();
    } else {
      context.go('/');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (leaving) return;
    if (state == AppLifecycleState.resumed) {
      clock.forward();
    } else {
      clock.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xff0c1931),
    body: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          colors: [Color(0xff294c7a), Color(0xff0c1931)],
          radius: .9,
        ),
      ),
      child: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: SizedBox(
                width: math.min(
                  360,
                  math.max(0, MediaQuery.sizeOf(context).width - 32),
                ),
                height: math.min(360, MediaQuery.sizeOf(context).height * .65),
                child: RepaintBoundary(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (!reduced) CustomPaint(painter: _IntroPainter(clock)),
                      AnimatedBuilder(
                        animation: clock,
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: GameTitle('Yerleştir!', size: 62),
                        ),
                        builder: (_, child) {
                          final ms =
                              clock.value * splashDuration.inMilliseconds;
                          final enter = reduced ? 1.0 : _phase(ms, 1550, 450);
                          final exit = reduced
                              ? clock.value
                              : _phase(ms, 2100, 400);
                          return Opacity(
                            opacity: enter * (1 - exit),
                            child: Transform.scale(
                              scale: reduced
                                  ? 1
                                  : .82 +
                                        .18 *
                                            Curves.easeOutBack.transform(enter),
                              child: child,
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 8,
              right: 12,
              child: TextButton.icon(
                key: const ValueKey('splash-skip'),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white70,
                  minimumSize: const Size(64, 48),
                ),
                onPressed: leave,
                icon: const Icon(Icons.skip_next_rounded, size: 18),
                label: Text(widget.english ? 'SKIP' : 'GEÇ'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

double _phase(double ms, double start, double duration) =>
    ((ms - start) / duration).clamp(0.0, 1.0);

const _colors = [
  Color(0xff24afff),
  Color(0xffffd34d),
  Color(0xff3cdb83),
  Color(0xffb079ff),
  Color(0xffff7d7d),
];

/// Seeded geometry and bounded particles. The original logo layer above is
/// deliberately independent from this painter and retains its scale curve.
class _IntroPainter extends CustomPainter {
  _IntroPainter(this.clock) : super(repaint: clock);
  final Animation<double> clock;
  static final shards = List.generate(48, (i) {
    final random = math.Random(i * 7919 + 17);
    return (
      angle: random.nextDouble() * math.pi * 2,
      speed: .45 + random.nextDouble() * .85,
      spin: (random.nextDouble() - .5) * 7,
      radius: .025 + random.nextDouble() * .045,
    );
  });

  void tile(Canvas canvas, Rect rect, Color color, double opacity) {
    final depth = rect.width * .12;
    final body = RRect.fromRectAndRadius(
      rect,
      Radius.circular(rect.width * .12),
    );
    final paint = Paint();
    paint.color = Color.lerp(
      color,
      Colors.black,
      .55,
    )!.withValues(alpha: opacity);
    canvas.drawRRect(body.shift(Offset(depth * .4, depth)), paint);
    paint.shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0, .38, .78, 1],
      colors: [
        Color.lerp(color, Colors.white, .6)!.withValues(alpha: opacity),
        color.withValues(alpha: opacity),
        Color.lerp(color, Colors.black, .15)!.withValues(alpha: opacity),
        Color.lerp(color, Colors.black, .4)!.withValues(alpha: opacity),
      ],
    ).createShader(rect);
    canvas.drawRRect(body, paint);
    paint.shader = null;
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(.6, rect.width * .014)
      ..color = Colors.white.withValues(alpha: opacity * .7);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(rect.width * .06),
        Radius.circular(rect.width * .08),
      ),
      paint,
    );
    paint.style = PaintingStyle.fill;
    final glint = Path()
      ..moveTo(rect.left + rect.width * .12, rect.top + rect.height * .12)
      ..lineTo(rect.right - rect.width * .12, rect.top + rect.height * .12)
      ..lineTo(rect.left + rect.width * .12, rect.top + rect.height * .48)
      ..close();
    paint.color = Colors.white.withValues(alpha: opacity * .17);
    canvas.drawPath(glint, paint);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final ms = clock.value * splashDuration.inMilliseconds;
    final center = size.center(Offset.zero);
    final side = size.shortestSide * .39;
    if (side <= 0) return;
    final appear = Curves.easeOut.transform(_phase(ms, 0, 180));
    final complete = _phase(ms, 850, 250);
    final blast = _phase(ms, 1100, 550);
    final aura = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xff59d8ff)
              .withValues(alpha: (.12 + .22 * complete) * (1 - blast)),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: side * 1.25));
    canvas.drawCircle(center, side * 1.25, aura);

    if (ms < 1140) {
      final unit = side / 3;
      final origin = center - Offset(side / 2, side / 2);
      final alpha = appear * (1 - _phase(ms, 1100, 40));
      // Two small corners and a straight triple complete the 3x3.
      const pieces = [
        [(0, 0), (1, 0), (1, 1)],
        [(0, 1), (0, 2), (1, 2)],
        [(2, 0), (2, 1), (2, 2)],
      ];
      for (var piece = 0; piece < pieces.length; piece++) {
        final t = _phase(ms, piece * 260.0, 300);
        if (t == 0) continue;
        final arrival = Curves.easeOutCubic.transform(t);
        final shift = Offset(
          (piece == 1 ? -1 : 1) * (1 - arrival) * unit * .6,
          -(1 - arrival) * unit * 2.1,
        );
        for (final (row, col) in pieces[piece]) {
          final rect = Rect.fromLTWH(
            origin.dx + col * unit + 1.5 + shift.dx,
            origin.dy + row * unit + 1.5 + shift.dy,
            unit - 3,
            unit - 3,
          );
          tile(
            canvas,
            rect,
            Color.lerp(const Color(0xff24afff), Colors.white, complete * .6)!,
            alpha * _phase(ms, piece * 260.0, 130),
          );
        }
      }
      if (complete > 0) {
        final border = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xffb6f6ff)
              .withValues(alpha: math.sin(complete * math.pi) * alpha);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: center, width: side + 7, height: side + 7),
            const Radius.circular(8),
          ),
          border,
        );
        final sweepRect = Rect.fromCenter(
          center: center + Offset((complete - .5) * side * 1.5, 0),
          width: unit * 1.4,
          height: side,
        );
        final light = Paint()
          ..shader = const LinearGradient(
            colors: [Colors.transparent, Color(0x99ffffff), Colors.transparent],
          ).createShader(sweepRect);
        canvas.save();
        canvas.clipRect(
          Rect.fromCenter(center: center, width: side, height: side),
        );
        canvas.drawRect(sweepRect, light);
        canvas.restore();
      }
    }

    if (blast > 0 && ms < 1750) {
      final count = size.shortestSide < 260 ? 28 : shards.length;
      final travel = 1 - math.pow(1 - blast, 2).toDouble();
      final fade = 1 - _phase(ms, 1300, 450);
      for (var i = 0; i < count; i++) {
        final p = shards[i];
        final start = Offset(
          ((i % 7) / 6 - .5) * side * .7,
          ((i ~/ 7) / 6 - .5) * side * .7,
        );
        final velocity =
            Offset(math.cos(p.angle), math.sin(p.angle)) * side * p.speed;
        final pos =
            center +
            start +
            velocity * travel +
            Offset(0, side * .5 * blast * blast);
        canvas.save();
        canvas.translate(pos.dx, pos.dy);
        canvas.rotate(p.spin * travel);
        final radius = side * p.radius * (1 - blast * .25);
        tile(
          canvas,
          Rect.fromCenter(
            center: Offset.zero,
            width: radius * 2,
            height: radius * 1.6,
          ),
          _colors[i % 5],
          fade,
        );
        canvas.restore();
      }
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * (1 - blast)
        ..color = const Color(0xffa9efff).withValues(alpha: (1 - blast) * .7);
      canvas.drawCircle(center, side * (.22 + travel * 1.05), paint);
      for (var i = 0; i < 24; i++) {
        final angle = i * 2.39996;
        final direction = Offset(math.cos(angle), math.sin(angle));
        final position = center + direction * side * (travel * 1.3);
        paint
          ..strokeWidth = i.isEven ? 1.2 : 2
          ..color = _colors[i % 5].withValues(alpha: fade * .8);
        canvas.drawLine(
          position - direction * side * .045 * (1 - blast),
          position,
          paint,
        );
      }
      // Local flash only: the screen never flashes white.
      paint
        ..style = PaintingStyle.fill
        ..shader = RadialGradient(
          colors: [
            Colors.white.withValues(alpha: (1 - _phase(ms, 1100, 150)) * .7),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: side * .7));
      canvas.drawCircle(center, side * .7, paint);
    }
  }

  @override
  bool shouldRepaint(_IntroPainter oldDelegate) => oldDelegate.clock != clock;
}
