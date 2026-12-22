"""Build the offline star field from an unmodified HYG v4.1 CSV."""
import csv
import json
from math import radians, sin, cos
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[1] / "Sources/BehindClock.xcassets/CastleStars.dataset"
root.mkdir(exist_ok=True)
filename = "CastleStars.csv"
(root / "Contents.json").write_text(json.dumps({
    "data": [{"filename": filename, "idiom": "tv"}],
    "info": {"author": "xcode", "version": 1}
}, indent=2) + "\n")
with open(sys.argv[1]) as catalog, (root / filename).open("w") as out:
    print("# HYG v4.1 by David Nash, https://github.com/astronexus/HYG-Database", file=out)
    print("# Cropped and projected J2000 coordinates and V magnitudes, CC BY-SA 4.0 https://creativecommons.org/licenses/by-sa/4.0/", file=out)
    for star in csv.DictReader(catalog):
        mag = float(star["mag"])
        if mag > 5.7 or star["id"] == "0":
            continue
        # Tangent plane at RA 5h36m, Dec 0, east left and north up.
        a = radians(15 * (float(star["ra"]) - 5.6))
        d = radians(float(star["dec"]))
        z = cos(d) * cos(a)
        if z <= 0:
            continue
        x = 600 - 765 * cos(d) * sin(a) / z
        y = 163 - 765 * sin(d) / z
        if 0 <= x <= 1200 and 0 <= y <= 520:
            print(f"{x:.2f},{y:.2f},{mag:.2f}", file=out)
