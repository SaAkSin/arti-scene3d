"""Shows where the answers of shapes.rb and ShapeCases, or of lengths.rb, are different.

python3 -I compare.py <of SketchUp> <ours>
"""
import json
import sys

NEAR = 0.06


def same(a, b):
    return all(abs(x - y) < NEAR for x, y in zip(a, b))


def same_edge(a, b):
    (p, q), (r, s) = a[0], b[0]
    return same(p, r) and same(q, s) or same(p, s) and same(q, r)


def same_face(a, b):
    if abs(a[0] - b[0]) > max(1, a[0] * 0.001) or a[2] != b[2] or len(a[3]) != len(b[3]):
        return False
    turned = [-v for v in a[1]]
    return (same(a[1], b[1]) or same(turned, b[1])) and \
        all(any(same(p, q) for q in b[3]) for p in a[3])


def same_face_and_way(a, b):
    return same_face(a, b) and same(a[1], b[1])


def rest(first, second, equal):
    """What each one has alone, and the pairs"""
    left, alone, pairs = list(second), [], []
    for item in first:
        for other in left:
            if equal(item, other):
                left.remove(other)
                pairs.append((item, other))
                break
        else:
            alone.append(item)
    return alone, left, pairs


def compare_shapes(theirs, ours):
    good = 0
    for a, b in zip(theirs, ours):
        notes = []
        if 'error' in a or 'error' in b:
            if ('error' in a) != ('error' in b):
                notes.append('error: %s | %s' % (a.get('error'), b.get('error')))
        else:
            edges = rest(a['edges'], b['edges'], same_edge)
            # Those that look the same way belong together first.
            alone, left, same_way = rest(a['faces'], b['faces'], same_face_and_way)
            faces = rest(alone, left, same_face)
            faces[2].extend(same_way)
            for name, (alone, left, _) in (('edge', edges), ('face', faces)):
                notes += ['%s only in SketchUp: %s' % (name, json.dumps(x)) for x in alone]
                notes += ['%s only in ours: %s' % (name, json.dumps(x)) for x in left]
            notes += ['edge %s is "%s", ours "%s"' % (json.dumps(x[0]), x[1], y[1])
                      for x, y in edges[2] if x[1] != y[1]]
            turned = sum(not same(x[1], y[1]) for x, y in faces[2])
            if turned:
                notes.append('%d of %d faces look the other way' % (turned, len(faces[2])))
            # The same area and the same names, whichever side is the front
            paints = [sorted(str([round(f[0] / 10), sorted(f[2:])]) for f in x['paints'])
                      for x in (a, b)]
            if paints[0] != paints[1]:
                notes.append('paints: %s | %s' % (json.dumps(a['paints']), json.dumps(b['paints'])))
            if a['groups'] != b['groups']:
                notes.append('groups: %s | %s' % (a['groups'], b['groups']))
            # The volumes and materials of groups. Their names are in the language of the app.
            parts = [sorted([round(p[1], 1), p[2]] for p in x.get('parts', [])) for x in (a, b)]
            if parts[0] != parts[1]:
                notes.append('parts: %s | %s' % (json.dumps(a['parts']), json.dumps(b['parts'])))
        good += not notes
        if notes:
            print('== ' + a['case'])
            print('\n'.join('   ' + n for n in notes[:14]))
            if len(notes) > 14:
                print('   and %d more' % (len(notes) - 14))
    print('%d of %d are the same' % (good, len(ours)))


def compare_lengths(theirs, ours):
    count = 0
    for a, b in zip(theirs, ours):
        if a[:4] != b[:4]:
            print('other settings', a[:4], b[:4])
        elif isinstance(a[4], str):
            print(a[:4], a[4])
        else:
            pairs = [(x, y) for x, y in zip(a[4], b[4]) if x != y]
            count += len(pairs)
            if pairs:
                print(a[:4], '; '.join('%s | %s' % p for p in pairs))
    print('%d texts are different' % count)


files = [[json.loads(line) for line in open(name, encoding='utf-8')] for name in sys.argv[1:3]]
if isinstance(files[1][0], dict):
    compare_shapes(*files)
else:
    compare_lengths(*files)
