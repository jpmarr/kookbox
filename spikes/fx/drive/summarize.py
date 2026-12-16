import json, statistics, sys, glob, os

LEVELS = ["off", "shader", "lite", "full", "stress"]
for path in sorted(glob.glob(os.path.join(sys.argv[1], "*.json"))):
    d = json.load(open(path))
    if "windows" not in d:
        continue
    print(f"\n## {d['label']}  {d['build']} threads={d['skwasmThreads']} coi={d['crossOriginIsolated']} "
          f"dpr={d['dpr']} viewport={d['viewport']} cadence={d['cadenceMs']:.2f}ms")
    print(f"   UA: {d['userAgent']}")
    print("   level   fps   ivl-p95  miss60%  maxrun  gaps  build-p95  raster-p95  hidden")
    for lvl in LEVELS:
        ws = [w for w in d["windows"] if w["level"] == lvl]
        if not ws:
            continue
        med = lambda k: statistics.median(w[k] for w in ws)
        print(f"   {lvl:7} {med('fps'):5.1f}  {med('p95'):7.2f}  {max(w['missedPctVs60'] for w in ws):6.2f}  "
              f"{max(w['maxMissedRunVs60'] for w in ws):6}  {sum(w['frameGaps'] for w in ws):4}  "
              f"{med('buildP95'):9.2f}  {med('rasterP95'):10.2f}  {any(w['hidden'] for w in ws)}")
