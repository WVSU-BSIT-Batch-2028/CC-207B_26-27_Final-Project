// Splash, intro, Google sign-in, and profile screens.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core.dart';
import 'ui.dart';

const _navyBg = RadialGradient(center: Alignment(0, -.16), radius: .9, colors: [Color(0xFF1E4497), C.navy, C.night], stops: [0, .48, 1]);
const _easeOut = Cubic(.22, 1, .36, 1);

Widget lockup({double emblem = 82, double wm = 70}) => Row(mainAxisSize: MainAxisSize.min, children: [
      Image.asset('assets/wf/emblem-white-flat.png', height: emblem),
      Container(width: 1.5, height: emblem * .78, margin: const EdgeInsets.symmetric(horizontal: 16), decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0x8CFFFFFF), Colors.transparent]))),
      Image.asset('assets/wf/logo-lockup-white.png', height: wm, semanticLabel: 'WVSU WayFinder'),
    ]);

double _seg(double v, double a, double b, [Curve curve = _easeOut]) =>
    curve.transform(((v - a) / (b - a)).clamp(0.0, 1.0));

/* ---------- 00A splash ---------- */
class SplashScreen extends StatefulWidget { const SplashScreen({super.key, this.signing = false}); final bool signing; @override State<SplashScreen> createState() => _SplashState(); }
class _SplashState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  Timer? t;
  late final AnimationController ac;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    ac = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
    if (widget.signing) {
      t = Timer(const Duration(milliseconds: 1100), () { final s = context.wfr; s.update(() { s.signed = true; if (!s.firstTime) s.saved ??= s.copySchedule(); s.toast = 'Signed in as **${s.data.wf['student']['email']}**'; }); context.go(s.profile != null ? '/home' : '/profile'); });
    } else {
      t = Timer(const Duration(milliseconds: 2300), () { if (mounted) context.go('/intro'); });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      ac.value = 1;
    } else {
      ac.forward();
    }
  }

  @override void dispose() { t?.cancel(); ac.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.night,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.signing ? null : () => context.go('/intro'),
          child: SizedBox.expand(
            child: Container(
              width: double.infinity,
              height: double.infinity,
              decoration: const BoxDecoration(gradient: _navyBg),
              child: SafeArea(
                child: AnimatedBuilder(
                  animation: ac,
                  builder: (_, __) {
                    final v = ac.value;
                    final glowScale = .6 + .4 * _seg(v, 0, 1, Curves.easeInOut);
                    final glowOpacity = v < .6 ? _seg(v, 0, .6, Curves.easeOut) : 1 - .18 * _seg(v, .6, 1, Curves.easeInOut);
                    final emb = _seg(v, .04, .42, Curves.easeOutQuart);
                    final rule = _seg(v, .27, .48);
                    final wm = _seg(v, .33, .67, Curves.easeOutQuart);
                    final uni = _seg(v, .50, .75);
                    return Stack(fit: StackFit.expand, alignment: Alignment.center, children: [
                      Center(
                        child: Transform.translate(
                          offset: const Offset(0, -48),
                          child: Opacity(
                            opacity: glowOpacity.clamp(0.0, 1.0),
                            child: Transform.scale(
                              scale: glowScale,
                              child: Container(
                                width: 420,
                                height: 420,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(colors: [Color(0x593F8FD2), Colors.transparent], stops: [0, .62]),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Opacity(
                                opacity: emb,
                                child: Transform.rotate(
                                  angle: (-8 * math.pi / 180) * (1 - emb),
                                  child: Transform.scale(
                                    scale: .72 + .28 * emb,
                                    child: Image.asset('assets/wf/emblem-white-flat.png', height: 82),
                                  ),
                                ),
                              ),
                              Transform.scale(
                                scaleY: rule,
                                child: Container(
                                  width: 1.5,
                                  height: 64,
                                  margin: const EdgeInsets.symmetric(horizontal: 16),
                                  decoration: const BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [Colors.transparent, Color(0x8CFFFFFF), Colors.transparent],
                                    ),
                                  ),
                                ),
                              ),
                              Opacity(
                                opacity: wm,
                                child: Transform.translate(
                                  offset: Offset(-14 * (1 - wm), 0),
                                  child: ClipRect(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: math.max(.001, wm),
                                      child: Image.asset('assets/wf/logo-lockup-white.png', height: 70, semanticLabel: 'WVSU WayFinder'),
                                    ),
                                  ),
                                ),
                              ),
                            ]),
                          ),
                        ),
                      ),
                      if (widget.signing)
                        Positioned(
                          left: 24,
                          right: 24,
                          bottom: 56,
                          child: const Column(mainAxisSize: MainAxisSize.min, children: [
                            SizedBox(width: 30, height: 30, child: CircularProgressIndicator(color: C.gold, strokeWidth: 3)),
                            SizedBox(height: 14),
                            Text('Signing you in', style: TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 20, color: Colors.white)),
                            Text('Checking your WVSU account…', style: TextStyle(fontFamily: T.ui, fontSize: 14, color: Color(0xB3FFFFFF))),
                          ]),
                        )
                      else
                        Positioned(
                          left: 24,
                          right: 24,
                          bottom: 32,
                          child: Center(
                            child: Opacity(
                              opacity: uni,
                              child: Transform.translate(
                                offset: Offset(0, 10 * (1 - uni)),
                                child: const Text(
                                  'WEST VISAYAS STATE UNIVERSITY',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: T.ui,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.9,
                                    color: Color(0x9EFFFFFF),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ]);
                  },
                ),
              ),
            ),
          ),
        ),
      );
}

/* ---------- 00B–00D intro ---------- */
class IntroScreen extends StatefulWidget { const IntroScreen({super.key}); @override State<IntroScreen> createState() => _IntroState(); }
class _IntroState extends State<IntroScreen> {
  final pc = PageController(); int i = 0;
  static const slides = [
    ('Your next class, at a glance.', 'See when it starts and which room it’s in the moment you open the app.'),
    ('Walk there, turn by turn.', 'Preview the path across campus before you set off.'),
    ('Scan your timetable once.', 'WayFinder reads your WVSU schedule. You check every class before it’s saved.'),
  ];
  @override void dispose() { pc.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: C.cream,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(children: [
                SizedBox(
                  height: 60,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 22, right: 12),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: C.goldSoft,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: C.goldLine),
                        ),
                        child: Text(
                          '${i + 1} of 3',
                          style: const TextStyle(fontFamily: T.ui, fontSize: 12.5, fontWeight: FontWeight.w800, color: C.navy),
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => context.go('/login'),
                        child: const Text('Skip', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 15.5, color: C.navy2)),
                      ),
                    ]),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: pc,
                    onPageChanged: (k) => setState(() => i = k),
                    children: [
                      for (var k = 0; k < 3; k++)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(
                              child: Center(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    child: Stack(alignment: Alignment.center, children: [
                                      Container(
                                        width: 300,
                                        height: 300,
                                        decoration: const BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: RadialGradient(colors: [Color(0x38F3B53A), Color(0x1A3F8FD2), Colors.transparent], stops: [0, .55, .7]),
                                        ),
                                      ),
                                      _IntroArt(k, on: k == i),
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                            _IntroCopy(title: slides[k].$1, body: slides[k].$2, on: k == i),
                          ]),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 26),
                  child: Row(children: [
                    for (var k = 0; k < 3; k++)
                      GestureDetector(
                        onTap: () => pc.animateToPage(k, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 350),
                          width: k == i ? 26 : 8,
                          height: 8,
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(color: k == i ? C.gold : C.line2, borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                    const Spacer(),
                    Semantics(
                      button: true,
                      label: i == 2 ? 'Get started' : 'Next',
                      child: GestureDetector(
                        onTap: () => i == 2 ? context.go('/login') : pc.nextPage(duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 400),
                          curve: Curves.easeOutQuart,
                          height: 56,
                          padding: EdgeInsets.symmetric(horizontal: i == 2 ? 24 : 16),
                          decoration: BoxDecoration(
                            color: C.navy2,
                            borderRadius: BorderRadius.circular(28),
                            boxShadow: const [BoxShadow(color: Color(0x8C132D6B), blurRadius: 22, offset: Offset(0, 10), spreadRadius: -8)],
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (i == 2) ...[
                              const Text('Get started', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 16.5, color: Colors.white)),
                              const SizedBox(width: 10),
                            ],
                            const Icon(Ic.arrow, color: Colors.white),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _IntroCopy extends StatelessWidget {
  const _IntroCopy({required this.title, required this.body, required this.on});
  final String title, body;
  final bool on;
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      key: ValueKey('$title-$on'),
      tween: Tween(begin: on && !reduced ? 0 : 1, end: 1),
      duration: const Duration(milliseconds: 550),
      builder: (_, v, __) {
        final t = _seg(v, .05, .82);
        final b = _seg(v, .22, 1.0);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Opacity(opacity: t, child: Transform.translate(offset: Offset(0, 10 * (1 - t)), child: Text(title, style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 32, height: 1.06, letterSpacing: -.6, color: C.navy)))),
          const SizedBox(height: 10),
          Opacity(opacity: b, child: Transform.translate(offset: Offset(0, 10 * (1 - b)), child: Text(body, style: T.body))),
          const SizedBox(height: 4),
        ]);
      },
    );
  }
}

class _IntroArt extends StatefulWidget {
  const _IntroArt(this.k, {required this.on}); final int k; final bool on;
  @override State<_IntroArt> createState() => _IntroArtState();
}

class _IntroArtState extends State<_IntroArt> with SingleTickerProviderStateMixin {
  late final AnimationController ac;
  bool _synced = false;

  Duration get _dur => switch (widget.k) {
        0 => const Duration(milliseconds: 1550),
        1 => const Duration(milliseconds: 2850),
        _ => const Duration(milliseconds: 3050),
      };

  @override
  void initState() {
    super.initState();
    ac = AnimationController(vsync: this, duration: _dur);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_synced) {
      _synced = true;
      _sync(reset: false);
    }
  }

  @override
  void didUpdateWidget(_IntroArt old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on) _sync(reset: true);
  }

  void _sync({required bool reset}) {
    if (MediaQuery.disableAnimationsOf(context)) {
      ac.value = 1;
      return;
    }
    if (widget.on) {
      if (reset) { ac.forward(from: 0); } else { ac.forward(); }
    } else {
      ac.value = 1;
    }
  }

  @override void dispose() { ac.dispose(); super.dispose(); }

  Widget _pop(double p, Widget child) => Opacity(
    opacity: p,
    child: Transform.translate(offset: Offset(0, 14 * (1 - p)), child: Transform.scale(scale: .96 + .04 * p, child: child)),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.k == 0) {
      return AnimatedBuilder(animation: ac, builder: (_, __) {
        final v = ac.value;
        final card = _seg(v, .06, .45);
        final arc = _seg(v, .22, .98);
        final chip = _seg(v, .29, .61);
        final room = _seg(v, .39, .72);
        return SizedBox(width: 300, child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          _pop(chip, Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Color(0x59132D6B), blurRadius: 24, offset: Offset(0, 10), spreadRadius: -10)]),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [Needle(size: 14), SizedBox(width: 6), Text('Starts in 20 min', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 13.5, color: C.navy))]))),
          const SizedBox(height: 10),
          _pop(card, Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x66132D6B), blurRadius: 44, offset: Offset(0, 22), spreadRadius: -18)]),
              child: Row(children: [Dial(value: 20, frac: (.67 * arc).clamp(.01, .67), unit: 'min', size: 92), const SizedBox(width: 14), const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('CIT 213', style: TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 24, color: C.navy)), Text('Wed · 7:00–10:00 AM', style: T.small)])]))),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerRight, child: _pop(room, Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), decoration: BoxDecoration(color: C.goldSoft, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.goldLine)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const Text('ROOM', style: T.label), Text('ICT 306', style: T.room(30))])))),
        ]));
      });
    }
    if (widget.k == 1) {
      return AnimatedBuilder(animation: ac, builder: (_, __) {
        final v = ac.value;
        final pop = _seg(v, .02, .23);
        final prog = _seg(v, .09, 1.0, Curves.easeInOut);
        return _pop(pop, Container(width: 320, height: 278, decoration: BoxDecoration(borderRadius: BorderRadius.circular(26), boxShadow: const [BoxShadow(color: Color(0x59132D6B), blurRadius: 44, offset: Offset(0, 22), spreadRadius: -18)]), clipBehavior: Clip.antiAlias,
            child: MiniRoute(progress: math.max(.01, prog), head: true)));
      });
    }
    final rows = [for (final s in context.d.schedule) (s['row'] as num).toDouble()];
    return AnimatedBuilder(animation: ac, builder: (_, __) {
      final v = ac.value;
      final photo = _seg(v, .02, .21);
      final scan = _seg(v, .13, .85, Curves.easeInOut);
      final lineOpacity = (v < .13 || v > .85) ? 0.0 : (v > .79 ? (1 - (v - .79) / .06).clamp(0.0, 1.0) : 1.0);
      final count = _seg(v, .83, 1.0, Curves.easeOutBack);
      const photoH = 254.0;
      return SizedBox(width: 300, child: Column(mainAxisSize: MainAxisSize.min, children: [
        _pop(photo, Container(height: photoH, width: 300, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: const [BoxShadow(color: Color(0x59132D6B), blurRadius: 44, offset: Offset(0, 22), spreadRadius: -18)]), clipBehavior: Clip.antiAlias,
            child: Stack(children: [
              Positioned.fill(child: Image.asset('assets/wf/schedule.png', fit: BoxFit.cover, alignment: Alignment.topCenter)),
              for (var idx = 0; idx < rows.length; idx++) Builder(builder: (_) {
                final frac = rows[idx] / 245.0;
                final start = .13 + (.62 + idx * .05) * .72;
                final hit = _seg(v, start, start + .10, Curves.easeOut);
                return Positioned(left: 5, right: 5, top: photoH * frac - 6, height: 14,
                  child: Opacity(opacity: hit, child: Transform.scale(scaleX: .6 + .4 * hit,
                    child: Container(decoration: BoxDecoration(color: const Color(0x38F3B53A), borderRadius: BorderRadius.circular(4), border: Border.all(color: C.goldLine, width: 1.5))))));
              }),
              if (lineOpacity > 0) Positioned(left: 0, right: 0, top: (photoH - 3) * scan,
                child: Opacity(opacity: lineOpacity, child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Transform.translate(offset: const Offset(0, 3), child: Container(height: 44, decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0x402E6FB8), Colors.transparent])))),
                  Container(height: 3, decoration: const BoxDecoration(color: C.gold, boxShadow: [BoxShadow(color: Color(0xB3FFFFFF), spreadRadius: 1), BoxShadow(color: Color(0x99F3B53A), blurRadius: 16, offset: Offset(0, 6))])),
                ]))),
            ]))),
        Transform.translate(offset: const Offset(0, -18), child: _pop(count.clamp(0.0, 1.0), Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: C.navy, borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x99132D6B), blurRadius: 30, offset: Offset(0, 14), spreadRadius: -12)]),
            child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Ic.check, color: C.gold, size: 18), SizedBox(width: 8), Text('7 of 7 subjects read', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white))])))),
      ]));
    });
  }
}

/* ---------- 01–04 sign-in ---------- */
class _Trail extends CustomPainter {
  _Trail(this.t); final double t;
  static const pts = [[-0.05, 0.86], [0.15, 0.86], [0.24, 0.69], [0.39, 0.71], [0.55, 0.74], [0.61, 0.95], [0.77, 0.83], [0.92, 0.73], [0.86, 0.48], [0.93, 0.30]];
  @override
  void paint(Canvas c, Size s) {
    Offset p(int i) => Offset(pts[i][0] * s.width, pts[i][1] * s.height);
    final path = Path()..moveTo(p(0).dx, p(0).dy)..cubicTo(p(1).dx, p(1).dy, p(2).dx, p(2).dy, p(3).dx, p(3).dy)..cubicTo(p(4).dx, p(4).dy, p(5).dx, p(5).dy, p(6).dx, p(6).dy)..cubicTo(p(7).dx, p(7).dy, p(8).dx, p(8).dy, p(9).dx, p(9).dy);
    final m = path.computeMetrics().first;
    for (var d = 0.0; d < m.length; d += 9) { c.drawPath(m.extractPath(d, d + 2), Paint()..color = const Color(0x1AFFFFFF)..strokeWidth = 2..style = PaintingStyle.stroke..strokeCap = StrokeCap.round); }
    c.drawPath(m.extractPath(0, m.length * t), Paint()..color = C.gold..strokeWidth = 2.5..style = PaintingStyle.stroke..strokeCap = StrokeCap.round);
    final tan = m.getTangentForOffset(math.max(.01, m.length * t)); if (tan == null) return;
    c.save(); c.translate(tan.position.dx, tan.position.dy); c.rotate(-tan.angle);
    c.drawPath(Path()..moveTo(15, 0)..lineTo(-14, -13)..lineTo(-7, 0)..close(), Paint()..color = Colors.white);
    c.drawPath(Path()..moveTo(15, 0)..lineTo(-7, 0)..lineTo(-14, 13)..close(), Paint()..color = C.gold); c.restore();
  }
  @override bool shouldRepaint(_Trail o) => o.t != t;
}
class _Hero extends StatelessWidget {
  const _Hero({required this.v}); final double v;
  @override
  Widget build(BuildContext context) {
    final trail = _seg(v, .20, 1.0, Curves.easeOutCubic);
    final brand = _seg(v, .03, .38);
    return SizedBox.expand(
      child: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -.2),
            radius: .85,
            colors: [Color(0xFF1E4497), C.navy, C.night],
            stops: [0, .5, 1],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Stack(fit: StackFit.expand, children: [
            CustomPaint(painter: _Trail(math.max(.001, trail))),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 16, 28, 26),
              child: Center(
                child: Opacity(
                  opacity: brand,
                  child: Transform.translate(
                    offset: Offset(0, 10 * (1 - brand)),
                    child: FittedBox(fit: BoxFit.scaleDown, child: lockup(emblem: 74, wm: 64)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 20});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _GoogleGPainter()));
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 48, size.height / 48);
    final red = Path()
      ..moveTo(24, 9.5)
      ..cubicTo(27.5, 9.5, 30.6, 10.7, 33.0, 13.0)
      ..lineTo(39.7, 6.3)
      ..cubicTo(35.6, 2.4, 30.2, 0, 24, 0)
      ..cubicTo(14.6, 0, 6.6, 5.4, 2.6, 13.2)
      ..lineTo(10.4, 19.3)
      ..cubicTo(12.3, 13.6, 17.6, 9.5, 24, 9.5)
      ..close();
    final blue = Path()
      ..moveTo(46.1, 24.5)
      ..cubicTo(46.1, 22.9, 46.0, 21.4, 45.7, 20.0)
      ..lineTo(24, 20.0)
      ..lineTo(24, 29.0)
      ..lineTo(36.4, 29.0)
      ..cubicTo(35.9, 31.9, 34.2, 34.3, 31.8, 35.9)
      ..lineTo(39.3, 41.7)
      ..cubicTo(43.7, 37.7, 46.1, 31.7, 46.1, 24.5)
      ..close();
    final yellow = Path()
      ..moveTo(10.4, 28.7)
      ..cubicTo(9.9, 27.3, 9.6, 25.7, 9.6, 24.0)
      ..cubicTo(9.6, 22.3, 9.9, 20.7, 10.4, 19.3)
      ..lineTo(2.6, 13.2)
      ..cubicTo(0.9, 16.5, 0, 20.1, 0, 24)
      ..cubicTo(0, 27.9, 0.9, 31.5, 2.6, 34.8)
      ..lineTo(10.4, 28.7)
      ..close();
    final green = Path()
      ..moveTo(24, 48)
      ..cubicTo(30.5, 48, 35.9, 45.9, 39.9, 42.2)
      ..lineTo(32.4, 36.4)
      ..cubicTo(30.3, 37.8, 27.5, 38.7, 24, 38.7)
      ..cubicTo(17.6, 38.7, 12.3, 34.6, 10.4, 28.9)
      ..lineTo(2.6, 35.0)
      ..cubicTo(6.6, 42.6, 14.6, 48, 24, 48)
      ..close();
    canvas.drawPath(red, Paint()..color = const Color(0xFFEA4335));
    canvas.drawPath(blue, Paint()..color = const Color(0xFF4285F4));
    canvas.drawPath(yellow, Paint()..color = const Color(0xFFFBBC05));
    canvas.drawPath(green, Paint()..color = const Color(0xFF34A853));
    canvas.restore();
  }
  @override bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class LoginScreen extends StatefulWidget { const LoginScreen({super.key, this.google = false, this.wrong = false, this.state}); final bool google, wrong; final String? state; @override State<LoginScreen> createState() => _LoginState(); }
class _LoginState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  Timer? t; late final bool play;
  late final AnimationController ac;
  bool _started = false;
  @override
  void initState() {
    super.initState(); final s = context.wfr; play = !s.introPlayed && !widget.google && !widget.wrong; if (!s.introPlayed) s.introPlayed = true;
    ac = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
    if (widget.google) t = Timer(const Duration(milliseconds: 1600), () { if (mounted) context.go('/signing-in'); });
  }
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!play || MediaQuery.disableAnimationsOf(context)) { ac.value = 1; } else { ac.forward(); }
  }
  @override void dispose() { t?.cancel(); ac.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final s = context.wf, d = s.data, demo = s.demo, auth = s.studentAuth;
    final out = GoRouterState.of(context).uri.queryParameters['out'] != null;
    if (!demo && s.signed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && context.wfr.signed && GoRouterState.of(context).uri.path == '/login') {
          context.go(context.wfr.needsProfileSetup ? '/profile' : '/home');
        }
      });
    }
    final googleBtn = Btn(widget.wrong ? 'Choose another account' : auth?.pending == true ? 'Connecting to Google…' : 'Continue with Google',
        kind: BK.google, wide: true, onTap: demo ? () => context.go('/google') : auth?.pending == false ? auth?.signIn : null,
        leading: Container(width: 36, height: 36, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle), alignment: Alignment.center, child: const GoogleLogo(size: 20)));
    final or = Row(children: [const Expanded(child: Divider(color: C.line)), const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Text('or', style: TextStyle(fontFamily: T.ui, fontSize: 13, fontWeight: FontWeight.w600, color: C.muted))), const Expanded(child: Divider(color: C.line))]);
    Widget rise(double p, Widget child) => Opacity(opacity: p, child: Transform.translate(offset: Offset(0, 10 * (1 - p)), child: child));
    return AnimatedBuilder(animation: ac, builder: (_, __) {
      final v = ac.value;
      final sheetUp = _seg(v, .06, .42);
      final titleP = _seg(v, .16, .48);
      final bodyP = _seg(v, .20, .52);
      final actP = _seg(v, .24, .58);
      final fineP = _seg(v, .28, .62);
      final sheet = Opacity(
        opacity: (.4 + .6 * sheetUp).clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, 28 * (1 - sheetUp)),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            decoration: const BoxDecoration(
              color: C.cream,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              boxShadow: [BoxShadow(color: Color(0x59050E28), blurRadius: 30, offset: Offset(0, -12))],
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  if (out) ...[const Row(children: [Icon(Ic.check, color: C.ok, size: 18), SizedBox(width: 6), Text('You’re logged out.', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, color: C.ok))]), const SizedBox(height: 10)],
                  if (widget.wrong) ...[const Tag('Not a WVSU account', gold: true, icon: Ic.user), const SizedBox(height: 12)],
                  rise(titleP, Text(widget.wrong ? 'Use your WVSU account' : 'Find your next class.', style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 32, height: 1.05, letterSpacing: -.6, color: C.navy))),
                  const SizedBox(height: 10),
                  rise(bodyP, !demo && auth == null ? const Text('Google sign-in requires a Supabase connection.', style: T.body)
                    : widget.wrong ? rich('**${d.wf['student']['personal']}** is a personal Google account. WayFinder works with your **@wvsu.edu.ph** account.') : rich('Use your **@wvsu.edu.ph** account to see your schedule and find your room.')),
                  const SizedBox(height: 22),
                  rise(actP, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (demo || auth != null) googleBtn,
                    if (!demo) ...[if (auth != null) const SizedBox(height: 8), const Btn('Continue as guest', wide: true, to: '/home')],
                    if (auth?.error case final message?) ...[const SizedBox(height: 8), NoteBox(Text(message), kind: NK.warn)],
                    if (demo && widget.state == 'cancelled') ...[const SizedBox(height: 8), const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(Ic.alert, color: C.err, size: 18), SizedBox(width: 8), Expanded(child: Text('Sign-in cancelled. Nothing changed. You can try again.', style: TextStyle(fontFamily: T.ui, fontSize: 14, fontWeight: FontWeight.w600, color: C.err)))])],
                    const SizedBox(height: 12), or, const SizedBox(height: 12),
                    Btn('Explore campus map', kind: BK.outline, icon: Ic.map, wide: true, onTap: () => context.go('/map?guest=1')),
                  ])),
                  const SizedBox(height: 14),
                  if (widget.wrong) Center(child: LinkBtn('Back to start', onTap: () => context.go('/login')))
                  else if (demo) rise(fineP, const Center(child: Text('Only WVSU Google accounts can sign in. WayFinder never posts to your account.', textAlign: TextAlign.center, style: TextStyle(fontFamily: T.ui, fontSize: 12.5, height: 1.4, color: C.muted)))),
                ]),
              ),
            ),
          ),
        ),
      );
      return Scaffold(backgroundColor: C.night, body: Stack(children: [
        LayoutBuilder(builder: (_, constraints) {
          final sheetMax = math.min(
            constraints.maxHeight * .76,
            math.max(240.0, constraints.maxHeight - 170),
          );
          return Column(children: [
            Expanded(child: _Hero(v: v)),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: sheetMax),
              child: SingleChildScrollView(child: sheet),
            ),
          ]);
        }),
        if (widget.google) ...[
          const Positioned.fill(child: ColoredBox(color: Color(0x6B131728))),
          Positioned(left: 0, right: 0, bottom: 0, child: Container(padding: const EdgeInsets.fromLTRB(20, 10, 20, 24), decoration: const BoxDecoration(color: C.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
            child: Column(mainAxisSize: MainAxisSize.min, children: [const Grab(), const SizedBox(width: 40, height: 40, child: CircularProgressIndicator(color: C.navy2, backgroundColor: C.blueSoft, strokeWidth: 4)), const SizedBox(height: 12),
              const Text('Continue in Google', style: T.h2), const SizedBox(height: 6), rich('Choose your **@wvsu.edu.ph** account in the Google window.'), const SizedBox(height: 18),
              Btn('Cancel', kind: BK.outline, wide: true, onTap: () => context.go('/login?state=cancelled'))]))),
        ],
      ]));
    });
  }
}

class LiveAccountScreen extends StatelessWidget {
  const LiveAccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    final auth = state.studentAuth;
    final timetable = state.timetable;
    final email = timetable?.email ?? auth?.email;
    return Screen(child: Column(children: [
      const TopBar(title: 'Settings', back: '/home'),
      Expanded(child: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('Account', style: T.h2),
        const SizedBox(height: 12),
        if (email == null) ...[
          const Btn('Go to sign-in', to: '/login', wide: true),
          const SizedBox(height: 20),
          if (timetable == null) const NotificationSettingsCard(),
        ]
        else ...[
          Text('Signed in as $email', style: T.body),
          const SizedBox(height: 16),
          Btn('Sign out', wide: true, kind: BK.danger, onTap: () async {
            try {
              if (timetable != null) {
                await timetable.signOut();
              } else if (!await auth!.signOut()) {
                return;
              }
              if (context.mounted) context.go('/login?out=1');
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Couldn’t sign out. Try again.')),
                );
              }
            }
          }),
        ],
        if (auth?.error case final message?) ...[const SizedBox(height: 8), NoteBox(Text(message), kind: NK.warn)],
      ])),
    ]));
  }
}

/* ---------- 02B–02F profile setup: three short steps ---------- */
class AccountProfileScreen extends StatelessWidget {
  const AccountProfileScreen({super.key, required this.step, this.edit = false, this.logout = false});
  final int step;
  final bool edit, logout;
  @override
  Widget build(BuildContext context) {
    final state = context.wf;
    if (!state.demo && !state.signed) return const LiveAccountScreen();
    if (!state.demo && state.timetable != null && edit && state.profile?.consent != true) {
      return ProfileScreen(key: ValueKey(state.timetable?.userId), step: 1);
    }
    return ProfileScreen(key: ValueKey((state.timetable?.userId, state.profile)), step: step, edit: edit, logout: logout);
  }
}

class ProfileScreen extends StatefulWidget { const ProfileScreen({super.key, required this.step, this.edit = false, this.logout = false}); final int step; final bool edit, logout; @override State<ProfileScreen> createState() => _ProfileState(); }
class _ProfileState extends State<ProfileScreen> {
  late final Profile x;
  Map<String, String> err = {};
  bool signingOut = false, saving = false;
  late final Map<String, TextEditingController> tc;
  @override
  void initState() {
    super.initState();
    final s = context.wfr;
    s.profileDraft ??= s.me.copy();
    x = s.profileDraft!;
    if (s.demo && x.campus.isEmpty) x.campus = (s.data.wf['campuses'] as List).first as String;
    tc = {for (final k in ['first', 'mi', 'last', 'id', 'section']) k: TextEditingController(text: (x.toJson()[k] ?? '') as String)};
  }
  void keep() { x.first = tc['first']!.text; x.mi = tc['mi']!.text; x.last = tc['last']!.text; x.id = tc['id']!.text; x.section = tc['section']!.text; }
  Map<String, String> check(int step) {
    final e = <String, String>{};
    if (step == 1) {
      if (x.first.trim().isEmpty) e['first'] = 'Enter your first name.';
      if (x.last.trim().isEmpty) e['last'] = 'Enter your last name.';
      if (x.id.trim().isEmpty) { e['id'] = x.role == 'student' ? 'Enter your student number. It’s on your WVSU ID.' : 'Enter your employee number.'; }
      else if (!RegExp(r'^[A-Za-z0-9-]{6,14}$').hasMatch(x.id.trim())) { e['id'] = 'Use 6 to 14 letters, numbers or hyphens, as printed on your ID.'; }
    }
    if (step == 2) {
      if (x.campus.isEmpty) e['campus'] = 'Choose your campus.';
      if (x.college.isEmpty) e['college'] = 'Choose your college.';
      if (x.role == 'student') { if (x.program.isEmpty) e['program'] = 'Choose your course.'; if (x.year.isEmpty) e['year'] = 'Choose your year level.'; if (x.section.trim().isEmpty) e['section'] = 'Enter your section, for example B.'; }
    }
    if (step == 3 && !x.consent) e['consent'] = 'Tick the box to agree before you finish.';
    return e;
  }
  Future<void> next() async {
    if (saving) return;
    keep(); final e = check(widget.edit && widget.step == 3 ? 0 : widget.step);
    if (e.isNotEmpty) { setState(() => err = e); return; }
    final q = widget.edit ? '&edit=1' : '';
    if (widget.step < 3) { context.push('/profile?step=${widget.step + 1}$q'); return; }
    if (!context.wfr.demo) {
      for (final previous in [1, 2]) {
        if (check(previous).isNotEmpty) {
          context.push('/profile?step=$previous$q');
          return;
        }
      }
    }
    final s = context.wfr, p = x;
    setState(() => saving = true);
    try {
      await s.saveProfile(p);
      if (!mounted) return;
      s.showToast(widget.edit ? 'Profile saved' : 'Welcome, **${p.first}**. Your profile is set up.');
      context.go(widget.edit ? '/settings' : '/home');
    } catch (_) {
      if (mounted) {
        setState(() => saving = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save your profile. Check your connection and try again.')));
      }
    }
  }

  @override
  void dispose() {
    for (final controller in tc.values) { controller.dispose(); }
    super.dispose();
  }

  Future<void> signOut() async {
    setState(() => signingOut = true);
    try {
      final router = GoRouter.of(context);
      await context.wfr.signOut();
      router.go('/login?out=1');
    } catch (_) {
      if (mounted) {
        setState(() => signingOut = false);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not sign out. Please try again.')));
      }
    }
  }

  Widget detailRow(String label, String value, int step, {String? sub}) => InkWell(
    onTap: () => context.push('/profile?step=$step${widget.edit ? '&edit=1' : ''}'),
    child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: T.label), const SizedBox(height: 6),
        Text(value.isEmpty ? 'Add your details' : value, style: T.h3),
        if (sub != null) ...[const SizedBox(height: 6), Text(sub, style: T.small)],
      ])),
      const SizedBox(width: 12),
      const Text('Edit', style: TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w700, fontSize: 15, color: C.navy2)),
    ])),
  );

  Widget field(String k, String label, {String? hint, String? ph}) => Padding(padding: const EdgeInsets.only(bottom: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: T.label), if (hint != null) Text(hint, style: const TextStyle(fontFamily: T.ui, fontSize: 12.5, color: C.muted)), const SizedBox(height: 6),
        TextField(controller: tc[k], decoration: fieldDeco(ph ?? '', error: err[k]), style: const TextStyle(fontFamily: T.ui, fontSize: 16.5, color: C.ink), onChanged: (_) { if (err.containsKey(k)) setState(() => err.remove(k)); })]));
  Widget select(String label, String value, List<(String, String)> opts, String ph, ValueChanged<String> on, String k) => Padding(padding: const EdgeInsets.only(bottom: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: T.label), const SizedBox(height: 6),
        DropdownButtonFormField<String>(initialValue: opts.any((option) => option.$1 == value) ? value : null, isExpanded: true, decoration: fieldDeco(ph, error: err[k]), hint: Text(ph), items: [for (final o in opts) DropdownMenuItem(value: o.$1, child: Text(o.$2, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() { on(v ?? ''); err.remove(k); }))]));
  @override
  Widget build(BuildContext context) {
    final d = context.d, step = widget.step, stu = x.role == 'student', edit = widget.edit;
    final colleges = d.wf['colleges'] as List, col = colleges.where((c) => c['id'] == x.college).firstOrNull;
    final titles = ['About you', stu ? 'Your course' : x.role == 'faculty' ? 'Where you teach' : 'Where you work', edit ? 'Settings' : 'Check your details'];
    final subs = ['Your account details appear here. Add or correct any missing information.', stu ? 'WayFinder uses this to suggest your rooms and your college’s offices.' : 'WayFinder uses this to point you to your building and offices.', edit ? 'This is what WayFinder knows about you.' : 'Make sure everything is right before you start.'];
    final body = <Widget>[];
    if (step == 1) {
      body.addAll([
        const Text('I am a', style: T.label), const SizedBox(height: 6),
        Seg(const ['Student', 'Faculty', 'Staff'], selected: ['student', 'faculty', 'staff'].indexOf(x.role), onTap: (i) => setState(() => x.role = ['student', 'faculty', 'staff'][i])), const SizedBox(height: 16),
        field('first', 'First name'),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 110, child: field('mi', 'M.I. (optional)')), const SizedBox(width: 10), Expanded(child: field('last', 'Last name'))]),
        field('id', stu ? 'Student number' : 'Employee number', hint: 'As printed on your WVSU ID', ph: 'e.g. 2023M0482'),
        const Text('WVSU email', style: T.label), const SizedBox(height: 6),
        Container(height: 52, padding: const EdgeInsets.symmetric(horizontal: 16), decoration: BoxDecoration(color: C.sand, borderRadius: BorderRadius.circular(16), border: Border.all(color: C.line2, width: 1.5)),
            child: Row(children: [const GoogleLogo(size: 18), const SizedBox(width: 10), Expanded(child: Text(context.wf.email.isEmpty ? 'No account connected' : context.wf.email, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: T.ui, fontSize: 16, color: C.body)))])),
      ]);
    } else if (step == 2) {
      body.addAll([
        select('College', x.college, [for (final c in colleges) (c['id'] as String, '${c['name']} (${c['short']})')], 'Choose your college', (v) { x.college = v; x.program = ''; }, 'college'),
        if (stu) ...[
          select('Course', x.program, [for (final p in (col?['programs'] as List? ?? [])) (p as String, p)], col != null ? 'Choose your course' : 'Choose your college first', (v) => x.program = v, 'program'),
          const Text('Year level', style: T.label), const SizedBox(height: 6),
          Seg(const ['1st', '2nd', '3rd', '4th', '5th'], selected: ['1st', '2nd', '3rd', '4th', '5th'].indexOf(x.year), onTap: (i) => setState(() { x.year = ['1st', '2nd', '3rd', '4th', '5th'][i]; err.remove('year'); })),
          if (err['year'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err['year']!, style: const TextStyle(color: C.err, fontSize: 13))),
          const SizedBox(height: 16),
          field('section', 'Section', hint: 'The letter or number after your year, like 3-B', ph: 'e.g. B'),
        ],
        select('Campus', x.campus, [for (final c in d.wf['campuses'] as List) (c as String, c)], 'Choose your campus', (v) => x.campus = v, 'campus'),
      ]);
    } else {
      body.addAll([
        _IdCard(x), const SizedBox(height: 16),
        ListBox([
          detailRow('Name and ${stu ? 'student' : 'employee'} number', [x.name, x.id].where((v) => v.isNotEmpty).join(' · '), 1),
          detailRow(stu ? 'Course, year and section' : 'College and campus', x.line, 2, sub: x.campus),
        ]),
        if (!edit) ...[const SizedBox(height: 16), CardBox(border: err['consent'] != null ? C.err : C.line, pad: const EdgeInsets.all(14), onTap: () => setState(() { x.consent = !x.consent; err.remove('consent'); }),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Checkbox(value: x.consent, activeColor: C.navy2, onChanged: (v) => setState(() { x.consent = v == true; err.remove('consent'); })), const SizedBox(width: 6),
            const Expanded(child: Text('I agree that WayFinder may save these details to your profile to show my schedule and directions, as allowed by the Data Privacy Act of 2012. I can change them anytime.', style: TextStyle(fontFamily: T.ui, fontSize: 14, height: 1.45, color: C.body)))])),
          if (err['consent'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err['consent']!, style: const TextStyle(color: C.err, fontSize: 13)))],
      ]);
    }
    final label = step < 3 ? 'Continue' : edit ? 'Save changes' : 'Finish setup';
    return Scaffold(backgroundColor: C.cream, body: SafeArea(child: Stack(children: [Column(children: [
      Container(
        decoration: const BoxDecoration(
          color: C.paper,
          border: Border(bottom: BorderSide(color: C.line)),
          boxShadow: [BoxShadow(color: Color(0x0D132D6B), blurRadius: 12, offset: Offset(0, 3), spreadRadius: -4)],
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 62),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                child: Row(children: [
                  if (step > 1 || edit)
                    BackPill(
                      label: 'Back',
                      onTap: () {
                        if (edit && step == 3) context.wfr.profileDraft = null;
                        goBack(context, '/home');
                      },
                    )
                  else
                    const Expanded(child: Align(alignment: Alignment.centerLeft, child: BrandEmblem(subtitle: 'STUDENT SETUP', size: 38))),
                  if (step > 1 || edit) const Spacer(),
                  if (!edit)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: C.goldSoft,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: C.goldLine),
                      ),
                      child: Text(
                        'Step $step of 3',
                        style: const TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w800, fontSize: 12.5, color: C.navy),
                      ),
                    )
                  else
                    EmblemCrest(
                      size: 34,
                      radius: 10,
                      onTap: () {
                        if (edit) context.wfr.profileDraft = null;
                        context.go('/home');
                      },
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
      if (!edit) Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Row(children: [for (var n = 1; n <= 3; n++) Expanded(child: Container(height: 5, margin: const EdgeInsets.symmetric(horizontal: 3), decoration: BoxDecoration(color: n < step ? C.navy2 : n == step ? C.gold : C.line, borderRadius: BorderRadius.circular(3))))])),
      Expanded(child: ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 28), children: [
        Text(titles[step - 1], style: T.h1(32)), const SizedBox(height: 6), Text(subs[step - 1], style: T.body), const SizedBox(height: 20),
        ...body, const SizedBox(height: 20),
        Btn(saving ? 'Saving…' : label, wide: true, icon: step < 3 ? null : Ic.check, onTap: saving ? null : next),
        if (step == 1 && !edit) Center(child: LinkBtn('Not you? Use another account', onTap: () { if (context.wfr.demo) { context.wfr.profileDraft = null; context.go('/login'); } else { signOut(); } })),
        if (edit && step == 3) ...[
          const SizedBox(height: 24),
          const Text('NOTIFICATIONS', style: T.label), const SizedBox(height: 10),
          const NotificationSettingsCard(), const SizedBox(height: 20),
          Btn('Sign out', kind: BK.danger, icon: Ic.logout, wide: true, onTap: () => context.push('/profile?step=3&edit=1&logout=1')),
        ],
      ])),
    ]),
      if (widget.logout) ...[
        Positioned.fill(child: GestureDetector(onTap: signingOut ? null : () => context.pop(), child: const ColoredBox(color: Color(0x6B131728)))),
        Positioned(left: 0, right: 0, bottom: 0, child: Container(padding: const EdgeInsets.fromLTRB(20, 10, 20, 24), decoration: const BoxDecoration(color: C.cream, borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [const Grab(), const Text('Sign out of WayFinder?', style: T.h2), const SizedBox(height: 6), const Text('Your profile and timetable will be removed from this device. Timetables saved to your account stay in your account.', style: T.body), const SizedBox(height: 18),
            Btn(signingOut ? 'Signing out…' : 'Sign out', kind: BK.danger, wide: true, onTap: signingOut ? null : signOut), const SizedBox(height: 8),
            Btn('Cancel', kind: BK.outline, wide: true, onTap: signingOut ? null : () => context.pop())]))),
      ],
    ])));
  }
}
class _IdCard extends StatelessWidget {
  const _IdCard(this.x); final Profile x;
  @override
  Widget build(BuildContext context) {
    final col = (context.d.wf['colleges'] as List).where((c) => c['id'] == x.college).firstOrNull;
    const w = TextStyle(fontFamily: T.ui, color: Colors.white);
    return Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [C.navy2, C.navy, C.night]),
        border: const Border(bottom: BorderSide(color: C.gold, width: 4)), boxShadow: const [BoxShadow(color: Color(0x66132D6B), blurRadius: 30, offset: Offset(0, 14), spreadRadius: -12)]),
      padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [Image.asset('assets/wf/emblem-white-flat.png', width: 30), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('West Visayas State University', style: w.copyWith(fontWeight: FontWeight.w700, fontSize: 13)), Text(x.campus.isEmpty ? 'Campus not provided' : x.campus, style: w.copyWith(fontSize: 11.5, color: const Color(0xB3FFFFFF)))]))]),
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 66, height: 78, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(10)), child: Text(x.initials, style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 22, color: C.gold))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: C.gold, borderRadius: BorderRadius.circular(6)), child: Text(x.role[0].toUpperCase() + x.role.substring(1), style: const TextStyle(fontFamily: T.ui, fontWeight: FontWeight.w800, fontSize: 11, color: C.navy))),
            const SizedBox(height: 4), Text(x.name.isEmpty ? 'Name not provided' : x.name, style: const TextStyle(fontFamily: T.display, fontWeight: FontWeight.w700, fontSize: 20, color: Colors.white)),
            Text(x.line.isEmpty ? 'Course not provided' : x.line, style: w.copyWith(fontWeight: FontWeight.w700, fontSize: 13.5)),
            if (col != null) Text(col['name'] as String, style: w.copyWith(fontSize: 12, color: const Color(0xCCFFFFFF))),
          ])),
        ]),
        const SizedBox(height: 18),
        const Divider(color: Color(0x33FFFFFF), height: 1),
        const SizedBox(height: 14),
        Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(x.role == 'student' ? 'Student no.' : 'Employee no.', style: w.copyWith(fontSize: 11, color: const Color(0xB3FFFFFF))), Text(x.id.isEmpty ? '—' : x.id, style: w.copyWith(fontWeight: FontWeight.w700, fontSize: 16, letterSpacing: 1))]),
          Text(context.wf.email, style: w.copyWith(fontSize: 11.5, color: const Color(0xCCFFFFFF))),
        ]),
      ]));
  }
}

class NotificationSettingsCard extends StatefulWidget {
  const NotificationSettingsCard({super.key});
  @override
  State<NotificationSettingsCard> createState() => _NotificationSettingsCardState();
}

class _NotificationSettingsCardState extends State<NotificationSettingsCard>
    with WidgetsBindingObserver {
  bool busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final app = context.wfr;
      app.syncClassReminders();
    }
  }

  Future<void> change(bool enabled) async {
    setState(() => busy = true);
    final app = context.wfr;
    try {
      if (enabled) {
        await app.enableNotifications();
      } else {
        await app.disableNotifications();
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.wf;
    return ListenableBuilder(listenable: app.notifications, builder: (context, _) {
      final service = app.notifications;
      final enabled = app.notificationsWanted && service.enabled;
      return CardBox(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: C.blueSoft, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Ic.bell, color: C.navy2)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Class reminders', style: T.h3), const SizedBox(height: 3),
            Text(enabled ? 'Notifications enabled' : '15 minutes before each class', style: T.small),
          ])),
        ]),
        const SizedBox(height: 12),
        Text(service.supported
          ? service.error ?? (enabled ? service.statusText : 'Get a reminder with your room and class details.')
          : 'Phone notifications are available on Android and iOS. Open WayFinder on your phone to enable them.', style: T.small),
        const SizedBox(height: 14),
        Btn(busy ? 'Updating…' : enabled ? 'Turn off notifications' : 'Enable notifications',
          icon: enabled ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
          kind: enabled ? BK.outline : BK.primary, wide: true,
          onTap: busy ? null : () async {
            if (!service.supported) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Open WayFinder on Android or iOS to enable phone notifications.')));
              return;
            }
            await change(!enabled);
            if (context.mounted && !enabled && !service.enabled) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(service.statusText)));
            }
          }),
      ]));
    });
  }
}
