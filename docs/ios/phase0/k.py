#!/usr/bin/env python3
"""Phase 0 capture helper: drives the KEPT Android app over adb.
  k.py ls                 list visible texts / descriptions with centre coordinates
  k.py tap "<text>" [n]   tap the n-th node whose text or content-desc contains <text>
  k.py xy X Y             tap raw coordinates
  k.py shot <name>        screenshot to shots/<name>.png (+ a 360px preview in /tmp)
  k.py rec <name> <secs>  screenrecord to clips/<name>.mp4 (blocking)
"""
import os, re, subprocess, sys, time, xml.etree.ElementTree as ET
HERE = os.path.dirname(os.path.abspath(__file__))
ADB = os.path.expanduser(os.environ.get("ANDROID_HOME", "~/Library/Android/sdk")) + "/platform-tools/adb"
PREV = os.environ.get("K_PREVIEW", os.path.join(HERE, ".preview"))
def adb(*a, **k): return subprocess.run([ADB, *a], capture_output=True, **k)
def nodes():
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    xml = adb("exec-out", "cat", "/sdcard/ui.xml").stdout.decode("utf8", "replace")
    out = []
    for n in ET.fromstring(xml).iter("node"):
        label = n.get("text") or n.get("content-desc") or ""
        rid = n.get("resource-id") or ""
        if not label and not rid: continue
        x1, y1, x2, y2 = map(int, re.findall(r"\d+", n.get("bounds")))
        out.append((label, rid, (x1 + x2) // 2, (y1 + y2) // 2, n.get("clickable"), n.get("enabled")))
    return out
def main():
    c = sys.argv[1]
    if c == "ls":
        for l, r, x, y, cl, en in nodes(): print(f"{x:5d} {y:5d} {'C' if cl=='true' else ' '}{'' if en=='true' else 'x'} {l!r} {r}")
    elif c == "tap":
        want, idx = sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 0
        ns = nodes()
        hits = [n for n in ns if want == n[0] or want == n[1]] or [n for n in ns if want in n[0]]
        if len(hits) <= idx: sys.exit(f"no node for {want!r}")
        adb("shell", "input", "tap", str(hits[idx][2]), str(hits[idx][3])); print("tap", hits[idx][:4])
    elif c == "xy": adb("shell", "input", "tap", sys.argv[2], sys.argv[3])
    elif c == "shot":
        p = f"{HERE}/shots/{sys.argv[2]}.png"
        open(p, "wb").write(adb("exec-out", "screencap", "-p").stdout)
        os.makedirs(PREV, exist_ok=True)
        subprocess.run(["sips", "-Z", "800", p, "--out", f"{PREV}/{sys.argv[2]}.png"], capture_output=True)
        print(f"{PREV}/{sys.argv[2]}.png")
    elif c == "rec":
        name, secs = sys.argv[2], sys.argv[3]
        adb("shell", "screenrecord", "--time-limit", secs, "--bit-rate", "6000000", "--size", "720x1600", f"/sdcard/{name}.mp4")
        time.sleep(1)
        adb("pull", f"/sdcard/{name}.mp4", f"{HERE}/clips/{name}.mp4"); adb("shell", "rm", f"/sdcard/{name}.mp4")
        print(f"{HERE}/clips/{name}.mp4")
main()
