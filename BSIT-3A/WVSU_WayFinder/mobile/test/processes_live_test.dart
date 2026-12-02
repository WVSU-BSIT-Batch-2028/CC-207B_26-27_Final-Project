import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/config.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/guide_client.dart';
import 'package:wvsu_wayfinder/data/processes_repository.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'package:wvsu_wayfinder/wf/live/navigation_actions.dart';
import 'package:wvsu_wayfinder/wf/process_resources.dart';
import 'package:wvsu_wayfinder/wf/processes.dart';
import 'package:wvsu_wayfinder/wf/ui.dart' show FloorPlan;
import 'wf_smoke_test.dart' show loadFonts;

const guide = ProcessGuide(id: 'loa', name: 'Leave of Absence', summary: 'Request a temporary leave.', beforeYouStart: 'Prepare a signed petition.',
  documents: ['Signed petition'], notes: ['Confirm current deadlines.'], steps: [ProcessStep(1, null, 'Submit petition', 'Submit it to the Registrar.')], isDemo: false);
class Repository implements ProcessesRepository {
  bool fail = false;
  int calls = 0;
  @override bool get isDemo => false;
  @override Future<List<ProcessGuide>> list(String query) async { calls++; if (fail) throw Exception('offline'); return [guide]; }
  @override Future<ProcessGuide?> get(String id) async => id == guide.id ? guide : null;
}
void main() {
  setUpAll(loadFonts);
  test('Supabase process search includes requirements and sorts nested steps', () async {
    final repository = LiveProcessesRepository(const AppConfig(supabaseUrl: 'https://example.test', supabasePublishableKey: 'public'), client: MockClient((request) async {
      expect(request.url.queryParameters['is_published'], 'eq.true');
      expect(request.url.queryParameters['status'], 'eq.verified');
      expect(request.url.queryParameters['limit'], '500');
      return http.Response(jsonEncode([{'id': 'loa', 'name': 'Leave', 'source': 'University source', 'process_requirements': [{'position': 1, 'kind': 'document', 'text': 'Signed petition'}], 'process_steps': [
        {'position': 2, 'title': 'Submit', 'action': 'Submit petition'}, {'position': 1, 'title': 'Prepare', 'action': 'Prepare petition'}]}]), 200);
    }));
    final results = await repository.list('signed petition');
    expect(results.single.documents, ['Signed petition']);
    expect(results.single.steps.first.title, 'Prepare');
    expect(results.single.source, 'University source');
    expect(matchesProcess(guide, 'registrar'), isTrue);
  });
  test('official forms and Registrar destinations resolve without fabricated room locations', () async {
    final data = await WFData.load();
    final offices = processDestinations(data, guide.steps.single);
    expect(offices.single.id, 'office-administration-f1-registrar');
    expect(offices.single.floor, 1);
    expect(offices.single.route, contains('room=office-administration-f1-registrar'));
    expect(processDestinations(data, const ProcessStep(1, null, 'Ask your instructor', 'Ask your instructor for approval.')), isEmpty);
    const leave = ProcessGuide(id: 'leave_of_absence', name: 'LOA', documents: [], notes: [], steps: [], isDemo: false);
    expect(processResources(leave).first.url, 'https://wvsu.edu.ph/files/pdf/downloads/registrar/WVSU-REG-SOI-02-F07.pdf');
  });
  testWidgets('live processes load, filter, open details, and track completion', (t) async {
    SharedPreferences.setMockInitialValues({});
    final data = await t.runAsync(WFData.load);
    final repository = Repository();
    final state = WFState(data!, mode: AppMode.live, processesRepository: repository);
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/directory?tab=processes'));
    await t.pumpAndSettle();
    expect(find.text('Leave of Absence'), findsOneWidget);
    expect(find.text('Academic requests (1)'), findsOneWidget);
    expect(find.text('Get an Activity Design approved'), findsOneWidget);
    expect(find.text('Student activities (1)'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'unknown'); await t.pumpAndSettle();
    expect(find.text('No matching guides'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'signed petition'); await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Leave of Absence'), 180, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last); await t.pumpAndSettle();
    await t.tap(find.text('Leave of Absence')); await t.pumpAndSettle();
    expect(find.text('Before you start'), findsOneWidget);
    await t.scrollUntilVisible(find.text('Mark completed'), 180, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last); await t.pumpAndSettle();
    await t.tap(find.text('Mark completed')); await t.pumpAndSettle();
    expect(state.procDone['loa'], [1]);
    expect(find.text('Registrar · map'), findsOneWidget);
    expect(find.text('Where to go'), findsOneWidget);
    expect(find.text('Browse official WVSU downloads'), findsOneWidget);
    await t.ensureVisible(find.text('Registrar · map')); await t.pumpAndSettle();
    await t.tap(find.text('Registrar · map')); await t.pumpAndSettle();
    expect(find.byType(FloorPlan), findsOneWidget);
    expect(t.widget<FloorPlan>(find.byType(FloorPlan)).hlLabel!.toLowerCase(), contains('registrar'));
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('failed live request offers retry without bundled process entries', (t) async {
    final data = await t.runAsync(WFData.load);
    final repository = Repository()..fail = true;
    await t.pumpWidget(WFApp(state: WFState(data!, mode: AppMode.live, processesRepository: repository), initial: '/directory?tab=processes'));
    await t.pumpAndSettle();
    expect(find.text('Couldn’t load process guides.'), findsOneWidget);
    repository.fail = false;
    await t.tap(find.text('Retry')); await t.pumpAndSettle();
    expect(find.text('Leave of Absence'), findsOneWidget);
    expect(repository.calls, 2);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('offices tab shows bundled and live process services offered at each office', (t) async {
    SharedPreferences.setMockInitialValues({});
    final data = await t.runAsync(WFData.load);
    final state = WFState(data!, mode: AppMode.live, processesRepository: Repository());
    await t.pumpWidget(WFApp(state: state, initial: '/directory'));
    await t.pumpAndSettle();
    expect(find.text('Registrar’s Office'), findsOneWidget);
    expect(find.text('Leave of Absence'), findsWidgets);
    await t.scrollUntilVisible(
      find.text('Office of Student Affairs (OSA)'),
      220,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
    );
    expect(find.text('Office of Student Affairs (OSA)'), findsOneWidget);
    expect(find.text('Get an Activity Design approved'), findsWidgets);
    await t.tap(find.text('Leave of Absence').first);
    await t.pumpAndSettle();
    expect(find.text('Before you start'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('verified and directory process flows share progress, resources, and resolve Supabase-only offices', (t) async {
    SharedPreferences.setMockInitialValues({});
    final data = await t.runAsync(WFData.load);
    final nav = const GuideNavigation(
      destination: CampusRef(CampusRefKind.place, 'office-supabase-only'),
      destinationLabel: 'New CICT Dean Office',
      buildingId: 'bldg-quezon-hall',
      indoorKind: 'office',
      floor: 1,
      actions: [NavigationAction.details, NavigationAction.floor_plan],
    );
    final links = navigationLinks(nav, data!, null);
    expect(links.map((l) => l.action), [NavigationAction.details, NavigationAction.floor_plan]);
    expect(links.first.to, '/map/place/quezon-hall?settled=1&floor=1');

    final state = WFState(data, mode: AppMode.live, processesRepository: Repository());
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(WFApp(state: state, initial: '/directory/process/loa'));
    await t.pumpAndSettle();

    await t.ensureVisible(find.text('Mark completed'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mark completed'));
    await t.pumpAndSettle();
    expect(state.procDone['loa'], [1]);

    // Opening the Ask WayFinder (?verified=1) route reflects the same completed step & shows official forms.
    await t.pumpWidget(WFApp(key: UniqueKey(), state: state, initial: '/directory/process/loa?verified=1'));
    await t.pumpAndSettle();
    expect(find.text('1 of 1 steps completed'), findsOneWidget);
    expect(find.text('Browse official WVSU downloads'), findsOneWidget);

    await t.ensureVisible(find.text('Mark not done'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mark not done'));
    await t.pumpAndSettle();
    expect(find.text('Mark step complete'), findsOneWidget);
    expect(state.procDone['loa'], isNull);
    await t.drag(find.byType(ListView), const Offset(0, 600));
    await t.pumpAndSettle();
    expect(find.text('0 of 1 steps completed'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
