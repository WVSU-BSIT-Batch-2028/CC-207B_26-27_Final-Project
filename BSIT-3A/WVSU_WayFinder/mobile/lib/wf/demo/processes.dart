import '../../data/processes_repository.dart';

/// Adapts the prototype fixtures to the same presentation used by Live guides.
class BundledProcessRepository implements ProcessesRepository {
  BundledProcessRepository(this.records);
  final Map records;
  @override bool get isDemo => true;
  ProcessGuide guide(String id, Map record) => ProcessGuide(
    id: id, name: record['title'] as String, summary: record['intro'] as String?,
    beforeYouStart: 'Demo guide: confirm actual requirements and office order with the university.',
    documents: [], notes: ['Sample steps for demonstration. Official forms below are supplementary references.'],
    steps: [for (final (index, step) in (record['steps'] as List).indexed)
      ProcessStep(index + 1, null, step['title'] as String, [step['body'], ...(step['fields'] as List? ?? [])].whereType<String>().join('\n'))],
    isDemo: true,
  );
  @override Future<List<ProcessGuide>> list(String query) async => [for (final entry in records.entries)
    if (query.isEmpty || entry.value.toString().toLowerCase().contains(query.toLowerCase())) guide(entry.key as String, entry.value as Map)];
  @override Future<ProcessGuide?> get(String id) async => records[id] is Map ? guide(id, records[id] as Map) : null;
}
