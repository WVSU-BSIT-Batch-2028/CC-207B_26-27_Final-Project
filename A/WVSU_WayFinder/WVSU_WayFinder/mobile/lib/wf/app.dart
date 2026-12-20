// WVSU WayFinder (redesign): routes match the web app and the WayFinder-SVGs screens.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/mode.dart';
import 'core.dart';
import 'directory.dart';
import 'faculty.dart';
import 'processes.dart';
import 'live/student_timetable.dart';
import 'map.dart';
import 'onboarding.dart';
import 'schedule.dart';
import 'timetable_import.dart';
import 'unavailable.dart';

/// Deep links into signed-in screens act signed in, like the prototype.
Widget _signed(BuildContext c, Widget w) { final s = c.wf; if (s.demo && !s.signed) s.signed = true; return w; }

GoRouter buildWFRouter(WFState s, {String? initial}) {
  Map<String, String> q(GoRouterState st) => st.uri.queryParameters;
  Widget signIn(Widget screen) => s.demo ? screen : const UnavailableScreen('Student sign-in', 'Student sign-in is not available yet.', back: '/login');
  Widget scan(BuildContext c, Widget screen) => s.demo ? _signed(c, screen) : const LiveTimetableImport();
  Widget notifications(BuildContext c, Widget screen) => s.demo ? _signed(c, screen) : const UnavailableScreen('Notifications', 'Class reminders are not available yet.');
  return GoRouter(initialLocation: initial ?? (s.signed ? (s.needsProfileSetup ? '/profile' : '/home') : '/welcome'), routes: [
    GoRoute(path: '/', redirect: (_, __) => s.signed ? (s.needsProfileSetup ? '/profile' : '/home') : '/welcome'),
    GoRoute(path: '/welcome', builder: (_, __) => const SplashScreen()),
    GoRoute(path: '/intro', builder: (_, __) => const IntroScreen()),
    GoRoute(path: '/login', builder: (_, st) => LoginScreen(state: q(st)['state'])),
    GoRoute(path: '/google', builder: (_, __) => LoginScreen(google: s.demo)),
    GoRoute(path: '/signing-in', builder: (_, __) => signIn(const SplashScreen(signing: true))),
    GoRoute(path: '/wrong-account', builder: (_, __) => signIn(const LoginScreen(wrong: true))),
    GoRoute(path: '/settings', builder: (c, __) => const AccountProfileScreen(step: 3, edit: true)),
    GoRoute(path: '/profile', builder: (c, st) => AccountProfileScreen(key: ValueKey(st.uri.toString()), step: (int.tryParse(q(st)['step'] ?? '1') ?? 1).clamp(1, 3), edit: q(st)['edit'] != null, logout: q(st)['logout'] != null)),
    GoRoute(path: '/home', builder: (c, st) => _signed(c, HomeScreen(returning: q(st)['returning'] != null, first: q(st)['first'] != null))),
    GoRoute(path: '/notifications', builder: (c, __) => notifications(c, const NotificationsScreen())),
    GoRoute(path: '/lock', builder: (c, __) => notifications(c, const LockScreen())),
    GoRoute(path: '/scan', builder: (c, st) => s.demo ? _signed(c, const ScanScreen()) : LiveTimetableImport(replace: q(st)['replace'] == '1')),
    GoRoute(path: '/scan/reading', builder: (c, __) => scan(c, const ReadingScreen())),
    GoRoute(path: '/scan/review', builder: (c, __) => scan(c, const ReviewScreen())),
    GoRoute(path: '/manual', builder: (c, __) => _signed(c, const ManualScreen())),
    GoRoute(path: '/schedule', builder: (c, st) => _signed(c, ScheduleScreen(view: q(st)['view'], day: int.tryParse(q(st)['day'] ?? ''), saved: q(st)['saved'] != null))),
    GoRoute(path: '/class/:code/:mi', builder: (c, st) => _signed(c, ClassScreen(code: st.pathParameters['code']!, mi: int.tryParse(st.pathParameters['mi']!) ?? 0, flash: q(st)['flash'] == '1'))),
    GoRoute(path: '/map', builder: (_, st) => MapHomeScreen(key: ValueKey(st.uri.toString()), q: q(st)['q'] ?? '', guest: q(st)['guest'] != null, focus: q(st)['focus'] != null, routeFrom: q(st)['routeFrom'], routePreview: q(st)['preview'] == '1')),
    GoRoute(path: '/map/place/:id', builder: (_, st) => PlaceScreen(key: ValueKey(st.uri.toString()), id: st.pathParameters['id']!, qp: q(st))),
    GoRoute(path: '/map/floor/:id', builder: (_, st) => FloorViewScreen(id: st.pathParameters['id']!, qp: q(st))),
    GoRoute(path: '/map/blueprint/:id', builder: (_, st) => BlueprintScreen(id: st.pathParameters['id']!, qp: q(st))),
    GoRoute(path: '/map/start', builder: (_, st) => StartScreen(qp: q(st))),
    GoRoute(path: '/map/pin', builder: (_, st) => PinScreen(qp: q(st))),
    GoRoute(path: '/map/route', builder: (_, st) => RouteScreen(key: ValueKey(st.uri.toString()), qp: q(st))),
    GoRoute(path: '/map/stops', builder: (_, st) => StopsScreen(pid: q(st)['pid'])),
    GoRoute(path: '/directory', builder: (_, st) => DirectoryScreen(key: ValueKey(st.uri.toString()), tab: q(st)['tab'] ?? 'offices', q: q(st)['q'] ?? '')),
    GoRoute(path: '/directory/office/:id', builder: (_, st) => OfficeScreen(id: st.pathParameters['id']!)),
    GoRoute(path: '/directory/faculty/:id', builder: (_, st) => FacultyProfileScreen(
      key: ValueKey(st.uri.toString()), id: st.pathParameters['id']!, query: q(st)['q'] ?? '')),
    GoRoute(path: '/directory/process/:id', builder: (_, st) => s.demo ? ProcessScreen(id: st.pathParameters['id']!, step: int.tryParse(q(st)['step'] ?? '') ?? 0) : LiveProcessScreen(key: ValueKey(st.pathParameters['id']), id: st.pathParameters['id']!)),
  ]);
}

class WFApp extends StatefulWidget {
  const WFApp({super.key, required this.state, this.initial, this.localPreview = false});
  final WFState state; final String? initial; final bool localPreview;
  /// Loads the design data and the saved state, then runs the app.
  static Future<Widget> boot({String? initial, bool persist = true, bool localPreview = false, AppMode mode = appMode, StudentTimetable? timetable}) async {
    final data = await WFData.load();
    final prefs = persist ? await SharedPreferences.getInstance() : null;
    return WFApp(state: WFState(data, prefs: prefs, mode: mode, timetable: mode == AppMode.live ? timetable : null), initial: initial, localPreview: localPreview);
  }
  @override State<WFApp> createState() => _WFAppState();
}
class _WFAppState extends State<WFApp> {
  late final router = buildWFRouter(widget.state, initial: widget.initial);
  late bool wasSigned = widget.state.signed;
  void accountChanged() {
    final state = widget.state;
    final newlySignedIn = state.signed && !wasSigned;
    wasSigned = state.signed;
    if (!state.demo && newlySignedIn) {
      final path = router.routeInformationProvider.value.uri.path;
      if (['/login', '/google', '/welcome', '/intro', '/'].contains(path)) {
        router.go(state.needsProfileSetup ? '/profile' : '/home');
      }
    }
  }
  @override void initState() { super.initState(); registerAsk(); widget.state.addListener(accountChanged); widget.state.startScheduleSync(); }
  @override void dispose() { widget.state.removeListener(accountChanged); widget.state.stopScheduleSync(); router.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => WF(state: widget.state, child: MaterialApp.router(
        title: 'WayFinder — WVSU', debugShowCheckedModeBanner: false, theme: wfTheme(), routerConfig: router,
        builder: (context, child) {
          final content = Stack(children: [
            child ?? const SizedBox(),
            if (widget.localPreview)
              const Positioned(top: 4, right: 10, child: IgnorePointer(child: Material(
                color: Color(0xFFFFF8E8),
                child: Padding(padding: EdgeInsets.all(4), child: Text('Local campus preview', style: TextStyle(fontSize: 11))),
              ))),
          ]);
          if (!widget.state.demo) return content;
          return ColoredBox(color: C.goldSoft, child: SafeArea(bottom: false, child: Column(children: [
            const SizedBox(height: 24, child: Center(child: Text('Demo Mode', style: TextStyle(color: C.navy, fontSize: 12, fontWeight: FontWeight.bold)))),
            // The reminder sits above the navigator and needs an Overlay for tooltips.
            Expanded(child: Overlay(initialEntries: [
              OverlayEntry(builder: (_) => PushHost(go: (to) => router.push(to), child: content)),
            ])),
          ])));
        },
      ));
}
