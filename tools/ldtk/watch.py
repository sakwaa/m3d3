"""Watches the map design project and rebuilds what changed, fast: save in LDtk ->
  1. import (tools/ldtk/import_ldtk.py): the plan JSONs of the maps whose content changed
  2. those maps' plan pictures (<plan>_plan.png) and isometric drafts (<plan>_iso.png) with the
     visibility check's warnings - a few seconds
  3. those maps rebuilt in the game (setup_market_tactics MAP=<map>, headless, ~20 s each) - no
     light bake: the zone builds its light when it loads (~15 s); bake for real with
     tests/zones/build_store.tscn or Build & Play when happy
  python3 tools/ldtk/watch.py              watch (Ctrl+C stops)
  python3 tools/ldtk/watch.py --once       one pass now
  python3 tools/ldtk/watch.py --no-build   plans and pictures only (no Godot)
"""
import os, subprocess, sys, time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import catalog as C
import import_ldtk
import preview

BUILDER_MAPS = None


def builder_maps():
    """Maps the builder knows (setup_market_tactics.gd MAPS) - new LDtk maps need adding there."""
    global BUILDER_MAPS
    if BUILDER_MAPS is None:
        src = open(os.path.join(C.ROOT, "tests/pixel/setup_market_tactics.gd")).read()
        line = next(l for l in src.splitlines() if l.startswith("const MAPS :="))
        BUILDER_MAPS = [x.strip().strip('"') for x in line.split("[", 1)[1].rsplit("]", 1)[0].split(",")]
    return BUILDER_MAPS


def notify(msg):
    try:
        subprocess.run(["osascript", "-e", 'display notification "%s" with title "Map design"' % msg.replace('"', "'")], timeout=5)
    except Exception:
        pass


def one_pass(build=True):
    changed = import_ldtk.main(["import"])
    if not changed:
        return
    for m in changed:
        set_ = C.MAPS[m][0] if m in C.MAPS else None
        path = C.plan_path(m, set_)
        subprocess.run([sys.executable, os.path.join(C.ROOT, "tools/zone_plan/plan_tactics.py"), path, path[:-5] + "_plan.png"],
                       stdout=subprocess.DEVNULL)
        print(m, "draft:", preview.run(m)[0])
    if not build:
        notify("plans updated: " + ", ".join(changed))
        return
    known = [m for m in changed if m in builder_maps()]
    for m in changed:
        if m not in known:
            print("%s: not in the builder's MAPS yet (tests/pixel/setup_market_tactics.gd) - plan written, not built" % m)
    for m in known:
        t = time.time()
        r = subprocess.run([os.path.join(C.ROOT, "tools/godot_run.sh"), "--headless", "--path", C.ROOT, "tests/pixel/setup_market_tactics.tscn"],
                           env=dict(os.environ, MAP=m, TIMEOUT="600"), capture_output=True, text=True)
        ok = any(l.startswith("market tactics %s: OK" % m) for l in r.stdout.splitlines())
        print("%s: %s (%.0f s)" % (m, "built" if ok else "BUILD FAILED\n" + r.stdout[-2000:], time.time() - t))
    notify("rebuilt: " + ", ".join(known) if known else "plans updated")


def main(argv):
    # (retired 2026-12-03: the maps are edited in the Godot Map tab now - addons/n64_map_editor -
    # and an import would overwrite those plans; FORCE=1 to run it anyway)
    if not os.environ.get("FORCE"):
        sys.exit("LDtk import retired: maps are edited in the Godot Map tab (FORCE=1 to overwrite the plans anyway)")
    build = "--no-build" not in argv
    if "--once" in argv:
        one_pass(build)
        return
    print("watching", C.LDTK)
    last = os.path.getmtime(C.LDTK)
    while True:
        time.sleep(0.5)
        try:
            mt = os.path.getmtime(C.LDTK)
        except FileNotFoundError:
            continue
        if mt != last:
            time.sleep(0.4)  # (LDtk finishing its write)
            last = os.path.getmtime(C.LDTK)
            try:
                one_pass(build)
            except Exception as e:
                print("error:", e)
                notify("import failed: %s" % e)


if __name__ == "__main__":
    main(sys.argv)
