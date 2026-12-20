"""Rebuild the shared Route preview graph from the team's 1500 px red-line map.

Pixel registration uses Football Field and Commercial Building outline corners. Entrances
snap to red segments for previews only. No gap is drawn as a walking connection.
Run from the WayFinder project root.
"""
import csv
import json
import math
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / 'mobile/assets/wf'
SCALE = 4.12
OFFSET_X, OFFSET_Y = -32, -418
METRES_PER_PIXEL = 0.39
MAX_PREVIEW_GAP_M = 15

# Outline locations and shared junctions digitized from the supplied red marks.
TRACE_BRANCHES = [
    [(284,1167),(321,1123),(368,1068),(470,948),(513,899),(637,754),(707,675),(721,657),(962,519),(1054,465),(1138,417)],
    [(124,721),(470,948)],
    [(295,1117),(321,1123)],
    [(368,1068),(388,1069)],
    [(513,899),(548,936)],
    [(637,754),(671,782),(632,832),(651,843)],
    [(707,675),(832,886),(841,901),(893,986),(1138,832),(1320,720)],
    [(777,924),(832,886)],
    [(841,901),(1088,746)],
    [(899,400),(962,519),(1088,746),(1138,832),(1320,1146),(1398,1105)],
    [(1038,439),(1054,465)],
]
TRACE_EDGES = list(edge for branch in TRACE_BRANCHES for edge in zip(branch, branch[1:]))

APP_IDS = {
    'qh-entrance-main': 'quezon-hall',
    'hometel-entrance-main': 'hometel',
    'cop-entrance-main': 'cop',
    'supply-office-entrance-main': 'supply',
    'cod-entrance-main': 'cod',
    'cbm-entrance-main': 'cbm',
    'alumni-entrance-main': 'rotc-alumni',
    'cte-entrance-main': 'cte',
    'coe-entrance-main': 'coe',
    'nab-entrance-main': 'nab',
    'com-annex1-entrance-main': 'com-annex1',
    'com-annex2-entrance-main': 'com-roxas',
    'com-annex3-entrance-main': 'com-annex3',
    'com-gymn-entrance-main': 'com-gym',
    'minifo-entrance-main': 'outline-miniforest',
    'wellness-park-entrance-main': 'outline-wellnesspark',
    'parking-lot-2-entrance-main': 'outline-parkinglot2',
    'parking-lot-1-entrance-main': 'outline-parkinglot',
    'football-field-entrance-main': 'outline-footballfield',
    'grand-stand-entrance-main': 'grand-stand',
    'cultural-center-entrance-main': 'cultural-center',
    'audio-visual-hall-entrance-main': 'audio-visual-hall',
    'coc-entrance-main': 'coc',
    'admin-entrance-main': 'administration',
    'library-entrance-main': 'library',
    'rizal-hall-entrance-main': 'rizal-hall',
    'con-entrance-main': 'nursing',
    'motorpool-entrance-main': 'motorpool',
    'recovery-facility-entrance-main': 'recovery',
    'manufacturing-office-entrance-main': 'manufacturing',
    'gso-office-entrance-main': 'gso',
    'womens-dorm-entrance-main': 'womens-dorm',
    'research-building-2-entrance-main': 'rb2',
    'research-building-1-entrance-main': 'rb1',
    'binhi-entrance-main': 'binhi',
    'commercial-building-entrance-main': 'commercial',
    'coop-entrance-main': 'coop',
    'cict-entrance-main': 'cict-building',
}

def map_pixel(lat, lng, projection):
    (a, b, c), (d, e, f) = projection
    determinant = a * e - b * d
    x = ((lng - c) * e - (lat - f) * b) / determinant
    y = ((lat - f) * a - (lng - c) * d) / determinant
    return x * SCALE + OFFSET_X, y * SCALE + OFFSET_Y


def project(point, segment):
    (x, y), ((ax, ay), (bx, by)) = point, segment
    dx, dy = bx - ax, by - ay
    fraction = max(0, min(1, ((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy)))
    nearest = ax + dx * fraction, ay + dy * fraction
    return math.dist(point, nearest), fraction, nearest


def inside(point, polygon):
    x, y = point
    contained = False
    for (ax, ay), (bx, by) in zip(polygon, polygon[1:] + polygon[:1]):
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            contained = not contained
    return contained


def build():
    shapes = json.loads((ASSETS / 'wayfinder.json').read_text())['CAMPUS']['shapes']
    projection = json.loads((ASSETS / 'map-catalog.json').read_text())['projection']
    open_areas = ('Field', 'Stand', 'Park', 'Forest', 'Scintilla', 'Gate')
    footprints = [
        [(float(x) * SCALE + OFFSET_X, float(y) * SCALE + OFFSET_Y)
         for x, y in re.findall(r'[ML] *([\d.]+) +([\d.]+)', shape['d'])]
        for shape in shapes if not shape['line'] and not any(word in shape['name'] for word in open_areas)
    ]
    nodes, edge_rows, endpoints = {}, [], {}
    splits = defaultdict(dict)

    def node(point):
        x, y = point
        key = f'p-{x:g}-{y:g}'
        nodes[key] = {'id': key, 'lng': round((x - OFFSET_X) / SCALE, 5), 'lat': round((y - OFFSET_Y) / SCALE, 5)}
        return key

    with (ROOT / 'data-intake/entrance-map-estimates.csv').open() as file:
        estimates = list(csv.DictReader(file))
    if {row['entrance_id'] for row in estimates} != APP_IDS.keys():
        raise ValueError('Update the app mapping for each entrance in the CSV.')

    for row in estimates:
        place = APP_IDS[row['entrance_id']]
        point = map_pixel(float(row['latitude']), float(row['longitude']), projection)
        candidates = [(*project(point, segment), index) for index, segment in enumerate(TRACE_EDGES, 1)]
        distance, fraction, nearest, edge_id = min(candidates, key=lambda item: (item[0], item[3]))
        if place == 'cict-building':
            # Use the end of the red spur so the preview includes both zigzag bends.
            edge_id = TRACE_EDGES.index(((632, 832), (651, 843))) + 1
            fraction, nearest = 1, TRACE_EDGES[edge_id - 1][1]
            distance = math.dist(point, nearest)
        gap = round(distance * METRES_PER_PIXEL, 1)
        samples = [(point[0] + (nearest[0] - point[0]) * i / 40,
                    point[1] + (nearest[1] - point[1]) * i / 40) for i in range(3, 39)]
        endpoint = {
            'entranceId': row['entrance_id'], 'name': row['destination'], 'gapM': gap,
            'doorUnconfirmed': any(inside(sample, footprint) for footprint in footprints for sample in samples),
        }
        if gap <= MAX_PREVIEW_GAP_M:
            if fraction in (0, 1):
                access_point = TRACE_EDGES[edge_id - 1][int(fraction)]
            else:
                access_point = splits[edge_id].setdefault(round(fraction, 7), tuple(round(v, 3) for v in nearest))
            endpoint['nodeId'] = node(access_point)
        endpoints[place] = endpoint

    for place, gate, point in [
        ('outline-entrancemaingate', 'Main Gate', (1138, 417)),
        ('outline-entrancesecondgate', 'Second Gate', (1320, 720)),
        ('outline-entrancebackgate', 'Back Gate', (284, 1167)),
    ]:
        endpoints[place] = {'entranceId': place, 'name': gate, 'nodeId': node(point), 'doorUnconfirmed': True}
    endpoints['main-gate'] = endpoints['outline-entrancemaingate']

    for index, (start, end) in enumerate(TRACE_EDGES, 1):
        points = [start, *[p for _, p in sorted(splits[index].items())], end]
        for subedge, (a, b) in enumerate(zip(points, points[1:])):
            if a != b:
                edge_rows.append({'id': f'red-{index}-{subedge}', 'from': node(a), 'to': node(b),
                                  'lengthM': round(math.dist(a, b) * METRES_PER_PIXEL, 5)})
    return {'source': 'Team red-line campus map, 1500 × 1500 px',
            'nodes': list(nodes.values()), 'edges': edge_rows, 'access': endpoints}


if __name__ == '__main__':
    data = build()
    (ASSETS / 'red-walkways.json').write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n')
    print(f"{len(data['nodes'])} graph nodes, {len(data['edges'])} edges")
