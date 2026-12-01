import 'dart:math' as math;

import 'package:flutter/material.dart';

/// TARA ILOILO animated logo intro (plays once, on app launch, 5 seconds).
///
/// HOW IT WORKS
/// Your logo pieces are cropped PNGs taken from the 512 x 512 logo. Each one
/// is placed by its pixel box inside that 512 space (see [_boxes]), so the
/// pieces line up exactly like the original logo at any screen size.
/// If you re-export the pieces at 2x / 3x (same framing, just more pixels),
/// nothing here needs to change - the images simply look sharper.
///
/// All images live in `assets/images/` (already declared in pubspec).
/// A missing file is skipped, so the intro still runs.
///
/// TOTAL LENGTH = [kLogoIntroDuration]. [onDone] fires when it ends.

const Duration kLogoIntroDuration = Duration(milliseconds: 5000);

/// Opening size: the logo canvas width as a fraction of screen width.
/// (The art only fills ~62% of the canvas, so 1.25 = art about 78% of width.)
const double kLogoBigFactor = 1.25;
const double kLogoMinWidth = 300;
const double kLogoMaxWidth = 560;

/// Share of the 5 s spent drawing the letters; the rest (14% = 0.7 s) is the
/// shrink into the login logo's spot while the login page fades in.
const double _kShrinkAt = 0.86;

/// Where the logo lands if the login logo can't be measured.
const double _kFallbackSmallFactor = 0.38;

/// The logo art lives in this square space (units = pixels of logo.png).
const double _kCanvas = 512;

/// Clock hands are drawn in code (crisp at any size) from the clock centre.
/// Final pose = exactly your original logo: the long hand straight up, the
/// short hand pointing right-down. Units are canvas pixels.
const Offset kClockPivot = Offset(186.5, 88.3);
const double kClockLongLen = 7.3; //  long hand (spins ~2 turns)
const double kClockShortLen = 5.8; // short hand (turns 1/12 as much)
const double kClockShortAngle = 113.5; // degrees clockwise from 12 o'clock
const double kClockStroke = 1.15;
const Color kClockColor = Color(0xFF111111);

/// Lantern / window glow centres (violet A), in canvas units.
const List<Offset> kLamps = [
  Offset(263, 407), // left lantern
  Offset(378, 407), // right lantern
  Offset(321, 322), // tower window
];
const double kLampGlowRadius = 24; // canvas units
const Color kLampGlowColor = Color(0xFFFFD98A);

/// File name -> (x, y, width, height) inside the 512 canvas.
const Map<String, Rect> _boxes = {
  'logo_t': Rect.fromLTWH(98, 63, 211, 184),
  'logo_a_green': Rect.fromLTWH(228, 65, 187, 184),
  'logo_noodles': Rect.fromLTWH(282, 100, 76, 50),
  'logo_bowl': Rect.fromLTWH(279, 132, 87, 41),
  'logo_steam_1': Rect.fromLTWH(291, 87, 9, 26),
  'logo_steam_2': Rect.fromLTWH(303, 78, 9, 26),
  'logo_r_lattice': Rect.fromLTWH(127, 263, 40, 184),
  'logo_r_body': Rect.fromLTWH(127, 263, 153, 186),
  'logo_bridge_base': Rect.fromLTWH(246, 368, 154, 78),
  'logo_bridge_arch': Rect.fromLTWH(274, 378, 99, 70),
  'logo_bridge_rail': Rect.fromLTWH(291, 340, 61, 19),
  'logo_a_violet': Rect.fromLTWH(245, 262, 171, 184),
  'logo_a_details': Rect.fromLTWH(252, 288, 139, 132),
};

String _path(String name) => 'assets/images/$name.png';

/// Batchoy toppings reuse the sprites from your login animation.
/// x / y = centre in canvas units, w = width in canvas units,
/// rot = degrees, aspect = PNG height / width,
/// (start, end) = when it rises into the bowl, in seconds.
class _Sprite {
  const _Sprite(this.name, this.x, this.y, this.w, this.rot, this.aspect,
      this.start, this.end);
  final String name;
  final double x, y, w, rot, aspect;
  final double start, end;
}

const List<_Sprite> _sprites = [
  _Sprite('pork2', 299, 126, 17, 20, 66 / 60, 2.00, 2.45),
  _Sprite('pork3', 338, 127, 20, 0, 25 / 74, 2.08, 2.50),
  _Sprite('chicharon', 325, 116, 15, -10, 67 / 59, 2.16, 2.55),
  _Sprite('celery', 311, 117, 15, 25, 66 / 68, 2.22, 2.60),
  _Sprite('celery', 347, 125, 15, -20, 66 / 68, 2.28, 2.65),
];

List<String> get _allPaths => [
  ..._boxes.keys,
  ..._sprites.map((e) => e.name),
  'logo', // the full logo tile the animation settles into
].map(_path).toList();

// ------------------------------------------------------------ timeline ----
// Seconds on the 5 s clock: (start, end).
const _tIn = (0.00, 0.45); //        T appears
const _tClock = (0.20, 1.30); //     clock hands spin, slow down, stop
const _gIn = (1.25, 1.55); //        green A appears
const _bowlFall = (1.40, 1.95); //   bowl drops in
const _ingNoodles = (1.85, 2.35);
const _steamStart = 2.45; //         steam fades in, then keeps drifting
const _rLattice = (2.50, 3.05); //   orange lattice drawn bottom -> top
const _rBody = (2.85, 3.30); //      orange R body sweeps in
const _bridgeBase = (3.10, 3.50); // supports rise
const _bridgeArch = (3.35, 3.75); // arch forms from the supports
const _bridgeRail = (3.65, 3.95); // railings
const _rSweep = (3.45, 4.25); //     slow light sweep over R + bridge
const _vIn = (3.80, 4.15); //        violet A appears
const _vDetails = (4.00, 4.40); //   details (window, pillars, lanterns)
const _lampStart = 4.10; //          lamps light one after another
const _lampGap = 0.22;
const _lampLen = 0.45;
const _finalSweep = (4.25, 5.00); // slow final sweep over the full logo

class AnimatedLogoIntro extends StatefulWidget {
  const AnimatedLogoIntro({
    super.key,
    required this.onDone,
    this.targetKey,
    this.underlay,
  });

  /// Called once the 5 s animation has finished.
  final VoidCallback onDone;

  /// Key on the login screen's logo slot. The animated logo shrinks and moves
  /// to exactly this spot.
  final GlobalKey? targetKey;

  /// The login screen, laid out invisibly underneath. It fades in while the
  /// logo shrinks, so the swap to the real screen is seamless.
  final Widget? underlay;

  @override
  State<AnimatedLogoIntro> createState() => _AnimatedLogoIntroState();
}

class _AnimatedLogoIntroState extends State<AnimatedLogoIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: kLogoIntroDuration,
  );
  late final Animation<double> _reveal = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.90, 1.0, curve: Curves.easeOut),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _precacheThenPlay();
  }

  /// Decode every layer first so the animation never stutters.
  Future<void> _precacheThenPlay() async {
    try {
      await Future.wait(
        _allPaths.map(
          (p) => precacheImage(AssetImage(p), context).catchError((_) {}),
        ),
      ).timeout(const Duration(milliseconds: 1500));
    } catch (_) {}
    if (!mounted) return;
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Rect of the login logo slot, in this widget's own coordinates.
  Rect? _measureTarget() {
    try {
      final slot = widget.targetKey?.currentContext?.findRenderObject();
      final me = context.findRenderObject();
      if (slot is! RenderBox || me is! RenderBox) return null;
      if (!slot.attached || !slot.hasSize || !me.hasSize) return null;
      final topLeft = me.globalToLocal(slot.localToGlobal(Offset.zero));
      return topLeft & slot.size;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'TARA ILOILO',
      child: LayoutBuilder(
        builder: (context, box) {
          final area = box.biggest;
          final center = Offset(area.width / 2, area.height / 2);
          final big = (area.width * kLogoBigFactor)
              .clamp(kLogoMinWidth, kLogoMaxWidth)
              .toDouble();
          final bigRect = Rect.fromCenter(center: center, width: big, height: big);
          final smallW = (area.width * _kFallbackSmallFactor)
              .clamp(170.0, 260.0)
              .toDouble();
          final fallback =
              Rect.fromCenter(center: center, width: smallW, height: smallW);

          return AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              final v = _c.value;
              final sec = math.min(v, _kShrinkAt) / _kShrinkAt * 5.0;
              final sp = ((v - _kShrinkAt) / (1 - _kShrinkAt)).clamp(0.0, 1.0);

              var rect = bigRect;
              if (sp > 0) {
                final target = _measureTarget() ?? fallback;
                rect = Rect.lerp(
                  bigRect,
                  target,
                  Curves.easeInOutCubic.transform(sp),
                )!;
              }
              // Full logo tile fades in, then the animated pieces fade out.
              final tileO = ((sp - 0.35) / 0.4).clamp(0.0, 1.0);
              final piecesO = 1 - ((sp - 0.75) / 0.25).clamp(0.0, 1.0);

              Widget pieces = _LogoFrame(sec: sec, size: rect.width);
              if (piecesO < 1) {
                pieces = piecesO <= 0
                    ? const SizedBox.shrink()
                    : Opacity(opacity: piecesO, child: pieces);
              }

              return Stack(
                clipBehavior: Clip.none,
                children: [
                  if (widget.underlay != null)
                    Positioned.fill(
                      child: FadeTransition(
                        opacity: _reveal,
                        child: widget.underlay,
                      ),
                    ),
                  Positioned.fromRect(
                    rect: rect,
                    child: RepaintBoundary(
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.none,
                        children: [
                          if (tileO > 0)
                            Opacity(
                              opacity: tileO,
                              child: Image.asset(
                                _path('logo'),
                                fit: BoxFit.fill,
                                filterQuality: FilterQuality.high,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox.shrink(),
                              ),
                            ),
                          pieces,
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

// ------------------------------------------------------------- helpers ----

double _p(double sec, (double, double) seg, [Curve curve = Curves.linear]) {
  final v = ((sec - seg.$1) / (seg.$2 - seg.$1)).clamp(0.0, 1.0);
  return curve.transform(v);
}

/// Remaining distance (1 -> 0) with one small settle bounce at the end.
/// [bounce] > 0 : rebounds back toward the start (bowl landing).
/// [bounce] < 0 : overshoots past the target (ingredients rising).
double _settle(double p, Curve curve, double bounce) {
  const split = 0.72;
  if (p < split) return 1 - curve.transform(p / split);
  final q = (p - split) / (1 - split);
  return bounce * math.sin(q * math.pi);
}

/// A flicker that calms down: brightness 0 -> 1 with a fading wobble.
double _flicker(double p) {
  if (p <= 0) return 0;
  final base = Curves.easeOut.transform(p);
  final wobble = 0.5 + 0.5 * math.sin(p * 34);
  return (base * (1 - 0.28 * (1 - p) * wobble)).clamp(0.0, 1.0);
}

enum _Reveal { bottomUp, leftToRight, centerOutX }

class _RevealClip extends CustomClipper<Rect> {
  _RevealClip(this.p, this.mode);
  final double p;
  final _Reveal mode;

  @override
  Rect getClip(Size s) => switch (mode) {
    _Reveal.bottomUp => Rect.fromLTRB(0, s.height * (1 - p), s.width, s.height),
    _Reveal.leftToRight => Rect.fromLTRB(0, 0, s.width * p, s.height),
    _Reveal.centerOutX => Rect.fromCenter(
      center: Offset(s.width / 2, s.height / 2),
      width: s.width * p,
      height: s.height,
    ),
  };

  @override
  bool shouldReclip(_RevealClip o) => o.p != p || o.mode != mode;
}

/// Soft light band that moves across [child], only where [child] has pixels.
Widget _sweep(double p, Widget child) {
  if (p <= 0 || p >= 1) return child;
  // The band is on screen for most of [p] (it starts just off the left edge
  // and ends just off the right), so a longer segment = a slower sweep.
  final x = -0.3 + 1.6 * p;
  const half = 0.24; // wide, soft band
  return ShaderMask(
    blendMode: BlendMode.srcATop,
    shaderCallback: (r) => LinearGradient(
      begin: const Alignment(-1, -0.6),
      end: const Alignment(1, 0.6),
      colors: const [Color(0x00FFFFFF), Color(0x52FFFFFF), Color(0x00FFFFFF)],
      stops: [
        (x - half).clamp(0.0, 1.0),
        x.clamp(0.0, 1.0),
        (x + half).clamp(0.0, 1.0),
      ],
    ).createShader(r),
    child: child,
  );
}

Widget _group(List<Widget> children) =>
    Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: children);

// --------------------------------------------------------------- frame ----

class _LogoFrame extends StatelessWidget {
  const _LogoFrame({required this.sec, required this.size});
  final double sec;
  final double size;

  double get _k => size / _kCanvas; // canvas units -> pixels

  /// One logo piece, positioned by its box. Must be a direct Stack child.
  Positioned piece(
    String name, {
    double opacity = 1,
    Offset shift = Offset.zero, // canvas units
    _Reveal? reveal,
    double revealP = 1,
    double rotate = 0, // radians
    Offset? pivot, // canvas units (for rotate)
  }) {
    final b = _boxes[name]!;
    Widget w = Image.asset(
      _path(name),
      fit: BoxFit.fill,
      gaplessPlayback: true,
      filterQuality: FilterQuality.high,
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
    if (reveal != null && revealP < 1) {
      w = ClipRect(clipper: _RevealClip(revealP, reveal), child: w);
    }
    if (rotate != 0 && pivot != null) {
      w = Transform.rotate(
        angle: rotate,
        origin: Offset((pivot.dx - b.left) * _k, (pivot.dy - b.top) * _k),
        child: w,
      );
    }
    if (shift != Offset.zero) {
      w = Transform.translate(offset: shift * _k, child: w);
    }
    if (opacity < 1) w = Opacity(opacity: opacity.clamp(0.0, 1.0), child: w);
    return Positioned(
      left: b.left * _k,
      top: b.top * _k,
      width: b.width * _k,
      height: b.height * _k,
      child: opacity <= 0 || (reveal != null && revealP <= 0)
          ? const SizedBox.shrink()
          : w,
    );
  }

  /// Both clock hands, drawn from the clock centre. Must be a Stack child.
  Positioned clockHands({
    required double opacity,
    required Offset shift,
    required double longTurns,
    required double shortTurns,
  }) {
    const box = 28.0; // canvas units around the pivot
    final c = kClockPivot + shift;
    return Positioned(
      left: (c.dx - box / 2) * _k,
      top: (c.dy - box / 2) * _k,
      width: box * _k,
      height: box * _k,
      child: opacity <= 0
          ? const SizedBox.shrink()
          : Opacity(
              opacity: opacity.clamp(0.0, 1.0),
              child: CustomPaint(
                painter: _ClockHandsPainter(
                  k: _k,
                  longAngle: longTurns * 2 * math.pi,
                  shortAngle:
                      kClockShortAngle * math.pi / 180 + shortTurns * 2 * math.pi,
                ),
              ),
            ),
    );
  }

  Positioned sprite(_Sprite sp) {
    final p = _p(sec, (sp.start, sp.end));
    final r = _settle(p, Curves.easeOutCubic, -0.12);
    final w = sp.w * _k;
    final h = w * sp.aspect;
    final o = Curves.easeOut.transform((p / 0.45).clamp(0.0, 1.0));
    return Positioned(
      left: sp.x * _k - w / 2,
      top: sp.y * _k - h / 2 + r * 100 * _k, // rises ~100 units
      width: w,
      height: h,
      child: o <= 0
          ? const SizedBox.shrink()
          : Opacity(
              opacity: o,
              child: Transform.rotate(
                angle: sp.rot * math.pi / 180 + (1 - p) * 0.5, // tiny tumble
                child: Image.asset(
                  _path(sp.name),
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
    );
  }

  Positioned steam(String name, double phase) {
    final env = _p(sec, (_steamStart, _steamStart + 0.5));
    final loop = (((sec - _steamStart) * 0.55) + phase) % 1.0;
    final o = env <= 0 ? 0.0 : math.sin(loop * math.pi) * 0.9 * env;
    return piece(
      name,
      opacity: o,
      shift: Offset(math.sin(loop * math.pi * 2 + phase * 6) * 4, -loop * 30),
    );
  }

  Positioned lamp(Offset at, double brightness) {
    final r = kLampGlowRadius * _k;
    return Positioned(
      left: at.dx * _k - r,
      top: at.dy * _k - r,
      width: r * 2,
      height: r * 2,
      child: brightness <= 0
          ? const SizedBox.shrink()
          : IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      kLampGlowColor.withValues(alpha: 0.75 * brightness),
                      kLampGlowColor.withValues(alpha: 0.25 * brightness),
                      kLampGlowColor.withValues(alpha: 0),
                    ],
                    stops: const [0.0, 0.45, 1.0],
                  ),
                ),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // ---------- 1. T + clock ----------
    final tIn = _p(sec, _tIn, Curves.easeOutCubic);
    // Picks up speed quickly, then eases out for a long, gentle stop.
    final clockP = _p(sec, _tClock, const Cubic(0.30, 0.0, 0.15, 1.0));
    final spin = 1 - clockP; // 1 -> 0, hands end at the logo's original pose
    final tShift = Offset(0, (1 - tIn) * 8);

    final tGroup = _group([
      piece('logo_t', opacity: tIn, shift: tShift),
      clockHands(
        opacity: tIn,
        shift: tShift,
        longTurns: 2.0 * spin, //  long hand: 2 turns
        shortTurns: spin * 2.0 / 12, // short hand turns 1/12 as much
      ),
    ]);

    // ---------- 2. Green A + Batchoy ----------
    final gIn = _p(sec, _gIn, Curves.easeOut);
    final bowlP = _p(sec, _bowlFall);
    final bowlR = _settle(bowlP, Curves.easeInQuad, 0.045);
    final noodleP = _p(sec, _ingNoodles);
    final noodleR = _settle(noodleP, Curves.easeOutCubic, -0.05);

    final greenGroup = _group([
      piece('logo_a_green', opacity: gIn),
      // toppings sit BEHIND the bowl so they rise into it
      piece(
        'logo_noodles',
        opacity: Curves.easeOut.transform((noodleP / 0.45).clamp(0.0, 1.0)),
        shift: Offset(0, noodleR * 60),
      ),
      for (final sp in _sprites) sprite(sp),
      piece(
        'logo_bowl',
        opacity: _p(sec, (_bowlFall.$1, _bowlFall.$1 + 0.15)),
        shift: Offset(0, -bowlR * 200),
      ),
      steam('logo_steam_1', 0.0),
      steam('logo_steam_2', 0.45),
    ]);

    // ---------- 3. R + bridge ----------
    final latticeP = _p(sec, _rLattice, Curves.easeInOutCubic);
    final bodyP = _p(sec, _rBody, Curves.easeOutCubic);
    final baseP = _p(sec, _bridgeBase, Curves.easeOutCubic);
    final archP = _p(sec, _bridgeArch, Curves.easeInOutCubic);
    final railP = _p(sec, _bridgeRail, Curves.easeOut);
    final sweepP = _p(sec, _rSweep, Curves.easeInOutSine);

    final rGroup = _sweep(
      sweepP,
      _group([
        piece('logo_r_body',
            opacity: bodyP, reveal: _Reveal.leftToRight, revealP: bodyP),
        piece('logo_r_lattice',
            reveal: _Reveal.bottomUp, revealP: latticeP),
      ]),
    );

    // ---------- 4. Violet A + lamps ----------
    final vIn = _p(sec, _vIn, Curves.easeOut);
    final vDet = _p(sec, _vDetails, Curves.easeOut);

    final violetBody = _group([piece('logo_a_violet', opacity: vIn)]);

    final bridgeGroup = _sweep(
      sweepP,
      _group([
        piece('logo_bridge_base',
            reveal: _Reveal.bottomUp, revealP: baseP),
        piece('logo_bridge_arch',
            reveal: _Reveal.centerOutX, revealP: archP),
      ]),
    );

    final topGroup = _group([
      piece('logo_a_details', opacity: vDet),
      // railing sits above the window, so it is drawn after the details
      piece('logo_bridge_rail',
          reveal: _Reveal.leftToRight, revealP: railP),
      for (var i = 0; i < kLamps.length; i++)
        lamp(
          kLamps[i],
          _flicker(
            ((sec - (_lampStart + i * _lampGap)) / _lampLen).clamp(0.0, 1.0),
          ),
        ),
    ]);

    // ---------- Assemble + final light sweep ----------
    return _sweep(
      _p(sec, _finalSweep, Curves.easeInOutSine),
      _group([tGroup, greenGroup, rGroup, violetBody, bridgeGroup, topGroup]),
    );
  }
}

/// Draws the two clock hands. Angles are clockwise from 12 o'clock, radians.
class _ClockHandsPainter extends CustomPainter {
  _ClockHandsPainter({
    required this.k,
    required this.longAngle,
    required this.shortAngle,
  });
  final double k;
  final double longAngle;
  final double shortAngle;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = kClockColor
      ..strokeWidth = kClockStroke * k
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    Offset tip(double angle, double len) =>
        c + Offset(math.sin(angle), -math.cos(angle)) * (len * k);
    canvas.drawLine(c, tip(shortAngle, kClockShortLen), paint);
    canvas.drawLine(c, tip(longAngle, kClockLongLen), paint);
    canvas.drawCircle(c, kClockStroke * 0.6 * k, paint..style = PaintingStyle.fill);
  }

  @override
  bool shouldRepaint(_ClockHandsPainter o) =>
      o.k != k || o.longAngle != longAngle || o.shortAngle != shortAngle;
}