import '../../data/guide_client.dart';
import '../core.dart';

String? _appPlace(WFData data, CampusRef ref, [String? buildingId]) {
  if (ref.kind == CampusRefKind.map) {
    final id = ref.id == 'main-gate' ? 'outline-entrancemaingate' : ref.id;
    return data.places[id]?['shape'] != null ? id : null;
  }
  return data.places.entries.where((entry) =>
    entry.value['dbId'] == (buildingId ?? ref.id) && entry.value['shape'] != null).firstOrNull?.key;
}

List<({NavigationAction action, String to})> navigationLinks(GuideNavigation navigation, WFData data, Start? selected) {
  final id = _appPlace(data, navigation.destination, navigation.buildingId);
  if (id == null) return [];
  final place = data.places[id] as Map;
  final rooms = place['rooms'] as Map?;
  final room = navigation.indoorKind == null ? null : rooms?[navigation.destination.id] as Map?;
  if (navigation.indoorKind != null && room == null && navigation.buildingId == null) return [];
  final floor = room?['planFloor'] ?? (room == null ? navigation.floor : null);
  final hasFloorPlan = floor != null && place['plans']?['$floor'] != null;
  final query = room != null
      ? '&room=${enc(navigation.destination.id!)}'
      : hasFloorPlan
      ? '&floor=$floor'
      : '';
  final origin = navigation.origin;
  final selectedId = selected?.kind == 'named' ? selected?.id : selected?.pt != null ? selected?.kind : null;
  final start = origin?.kind == CampusRefKind.selected ? selectedId :
    origin != null && origin.kind != CampusRefKind.current ? _appPlace(data, origin, navigation.originBuildingId) : null;
  final picker = '/map/start?for=${enc(id)}$query';
  final links = {
    NavigationAction.details: '/map/place/${enc(id)}?settled=1$query',
    NavigationAction.choose_start: picker,
    NavigationAction.change_start: picker,
    NavigationAction.current_location: picker,
    if (start != null) NavigationAction.directions: '/map/route?from=${enc(start)}&to=${enc(id)}$query',
    if (hasFloorPlan)
      NavigationAction.floor_plan: '/map/floor/${enc(id)}?floor=$floor$query',
  };
  return [
    for (final action in navigation.actions)
      if (links[action] case final String to)
        (action: start == null && action == NavigationAction.change_start ? NavigationAction.choose_start : action, to: to),
  ];
}

const navigationLabels = {
  Lang.en: {
    NavigationAction.details: 'View destination details',
    NavigationAction.choose_start: 'Choose Starting Location',
    NavigationAction.directions: 'Open Navigation',
    NavigationAction.current_location: 'Use My Location',
    NavigationAction.floor_plan: 'View Floor Plan',
    NavigationAction.change_start: 'Change Starting Location',
  },
  Lang.tl: {
    NavigationAction.details: 'Tingnan ang Destinasyon',
    NavigationAction.choose_start: 'Pumili ng Panimulang Lugar',
    NavigationAction.directions: 'Buksan ang Nabigasyon',
    NavigationAction.current_location: 'Gamitin ang Lokasyon Ko',
    NavigationAction.floor_plan: 'Tingnan ang Floor Plan',
    NavigationAction.change_start: 'Palitan ang Panimulang Lugar',
  },
  Lang.hil: {
    NavigationAction.details: 'Tan-awa ang Destinasyon',
    NavigationAction.choose_start: 'Magpili sang Halinan',
    NavigationAction.directions: 'Buksan ang Nabigasyon',
    NavigationAction.current_location: 'Gamita ang Akon Lokasyon',
    NavigationAction.floor_plan: 'Tan-awa ang Floor Plan',
    NavigationAction.change_start: 'Ilisi ang Halinan',
  },
};
