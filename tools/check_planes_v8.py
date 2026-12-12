"""Check a CheckGraphicsV8 export with Python 3.9+.

Use axis-aligned boxes only. Include hidden intersections. Plane tolerance
is 0.5 mm, with 2 mm of overlap required on each of the other two axes.
"""
import collections
import csv
import math
import sys


def check(path):
    boxes = []
    with open(path, newline="", encoding="utf-8") as stream:
        for lot, material, *values in csv.reader(stream):
            x, y, z, w, h, d = map(float, values)
            boxes.append((lot, material, (x-w/2, y-h/2, z-d/2), (x+w/2, y+h/2, z+d/2)))
    if not boxes:
        sys.exit("Empty geometry export")
    total = different = 0
    per_pair = collections.Counter()
    for axis in range(3):
        u, v = (axis + 1) % 3, (axis + 2) % 3
        for face in (2, 3):
            bins = collections.defaultdict(list)
            for a in boxes:
                plane = a[face][axis]
                key = math.floor(plane * 100)
                for bucket in (key-1, key, key+1):
                    for b in bins.get(bucket, ()):
                        if abs(plane - b[face][axis]) > 0.0005:
                            continue
                        if min(a[3][u], b[3][u])-max(a[2][u], b[2][u]) < 0.002:
                            continue
                        if min(a[3][v], b[3][v])-max(a[2][v], b[2][v]) < 0.002:
                            continue
                        total += 1
                        per_pair[tuple(sorted((a[0], b[0])))] += 1
                        if a[1] != b[1]:
                            different += 1
                bins[key].append(a)
    print(f"boxes={len(boxes)} pairs={total} different={different} same={total-different}")
    for lots, count in per_pair.most_common(10):
        print("lots", *lots, "pairs", count)
    return int(total > 0)


if __name__ == "__main__":
    sys.exit(check(sys.argv[1] if len(sys.argv) > 1 else "graphics_boxes.tmp"))
