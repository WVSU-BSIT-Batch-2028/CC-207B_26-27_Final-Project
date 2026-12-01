import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wvsu_wayfinder/core/config.dart';
import 'package:wvsu_wayfinder/core/mode.dart';
import 'package:wvsu_wayfinder/data/processes_repository.dart';
import 'package:wvsu_wayfinder/wf/app.dart';
import 'package:wvsu_wayfinder/wf/core.dart';
import 'wf_smoke_test.dart' show loadFonts;

const guide = ProcessGuide(id: 'loa', name: 'Leave of Absence', summary: 'Request a temporary leave.', beforeYouStart: 'Prepare a signed petition.',
  documents: ['Signed petition'], notes: ['Confirm current deadlines.'], steps: [ProcessStep(1, null, 'Submit petition', 'Submit it to the Registrar.')], isDemo: false);
class Repository implements ProcessesRepository {
  bool fail = false;
  int calls = 0;
  @override bool get isDemo => false;
  @override Future<List<ProcessGuide>> list(String query) async { calls++; if (fail) throw Exception('offline'); return query.isEmpty || query == 'signed petition' ? [guide] : []; }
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
    await t.enterText(find.byType(TextField), 'unknown');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(find.text('No verified process guides found.'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'signed petition');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    await t.scrollUntilVisible(find.text('Leave of Absence'), 180, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last); await t.pumpAndSettle();
    await t.tap(find.text('Leave of Absence')); await t.pumpAndSettle();
    expect(find.text('BEFORE YOU START'), findsOneWidget);
    final toggle = find.text('Mark step complete').first;
    await t.scrollUntilVisible(toggle, 180, scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last);
    await t.ensureVisible(toggle);
    await t.pumpAndSettle();
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(find.text('Mark not done'), findsOneWidget);
    expect(find.text('Office location unconfirmed'), findsOneWidget);
    expect(find.text('Registrar · map'), findsNothing);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('failed live request offers retry without bundled process entries', (t) async {
    final data = await t.runAsync(WFData.load);
    final repository = Repository()..fail = true;
    await t.pumpWidget(WFApp(state: WFState(data!, mode: AppMode.live, processesRepository: repository), initial: '/directory?tab=processes'));
    await t.pumpAndSettle();
    expect(find.textContaining('Couldn’t load process guides'), findsOneWidget);
    repository.fail = false;
    await t.tap(find.text('Retry')); await t.pumpAndSettle();
    expect(find.text('Leave of Absence'), findsOneWidget);
    expect(repository.calls, 2);
    await t.pumpWidget(const SizedBox());
  });
}
