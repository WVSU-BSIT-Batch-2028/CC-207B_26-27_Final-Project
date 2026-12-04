import type { CampusRef, GuideNavigation, NavigationAction } from "../../../supabase/functions/ai-guide/logic";
import { W, enc, type Start } from "../core";

function appPlace(ref: CampusRef, buildingId?: string) {
  if (ref.kind === "map") {
    const id = ref.id === "main-gate" ? "outline-entrancemaingate" : ref.id;
    return W.places[id]?.shape ? id : undefined;
  }
  return Object.entries(W.places).find(([, place]: [string, any]) => place.dbId === (buildingId ?? ref.id) && place.shape)?.[0];
}

export function navigationLinks(navigation: GuideNavigation, selected: Start | null) {
  const { destination, indoorKind, origin } = navigation;
  const placeId = appPlace(destination, navigation.buildingId);
  if (!placeId) return [];
  const place = W.places[placeId];
  const room = indoorKind && destination.kind === "place" ? place.rooms[destination.id] : undefined;
  // Offices catalogued on a floor use their exact place ID in the existing room resolver.
  if (indoorKind && !room) return [];
  const roomQuery = room ? `&room=${enc(destination.id)}` : "";
  const selectedId = selected?.kind === "named" ? selected.id : selected?.pt ? selected.kind : undefined;
  const start = origin?.kind === "selected" ? selectedId :
    origin && origin.kind !== "current" ? appPlace(origin, navigation.originBuildingId) : undefined;
  const picker = `/map/start?for=${enc(placeId)}${roomQuery}`;
  const links: Partial<Record<NavigationAction, string>> = {
    details: `/map/place/${enc(placeId)}?settled=1${roomQuery}`,
    choose_start: picker,
    change_start: picker,
    current_location: picker,
    ...(start && { directions: `/map/route?from=${enc(start)}&to=${enc(placeId)}${roomQuery}` }),
    ...(room && place.plans?.[room.planFloor] && { floor_plan: `/map/floor/${enc(placeId)}?floor=${room.planFloor}${roomQuery}` }),
  };
  const actions = navigation.actions.includes("directions") && !start
    ? navigation.actions.filter((action) => action !== "directions").map((action) => action === "change_start" ? "choose_start" : action)
    : navigation.actions;
  return actions.flatMap((action) => links[action] ? [{ action, to: links[action] }] : []);
}
