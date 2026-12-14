#!/usr/bin/env python3
"""Builds BenchKit's MingCute.xcassets: one custom SF Symbol per MingCute icon
named in BenchKit/Sources/BenchKit/UI/BenchSymbol.swift. Run it after changing
that table. Needs npm and SwiftDraw (brew install swiftdraw). The output is
committed, so building the app needs neither.

The icons come from the @iconify-json/mingcute package, pinned below, which
carries MingCute's SVGs unchanged (Apache 2.0, see licenses/MingCute-LICENSE.txt)."""
import json, os, re, shutil, subprocess, sys, tempfile

PACKAGE = "@iconify-json/mingcute@1.2.10"
# MingCute draws on a 24-point grid with room around each icon. Trimming 3
# points top and bottom lines the icons up with the text's cap height about
# as SF Symbols do; the sides are trimmed to each icon's own width.
VERTICAL_INSET = 3

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
table = os.path.join(root, "BenchKit", "Sources", "BenchKit", "UI", "BenchSymbol.swift")
catalog = os.path.join(root, "BenchKit", "Sources", "BenchKit", "Resources", "MingCute.xcassets")

if not shutil.which("swiftdraw"):
    sys.exit("swiftdraw not found: brew install swiftdraw")

with open(table) as f:
    names = sorted(set(re.findall(r'^\s*"[^"]+": "([a-z0-9-]+)",', f.read(), re.M)))
if not names:
    sys.exit(f"no icon names found in {table}")

work = tempfile.mkdtemp()
subprocess.run(["npm", "pack", PACKAGE, "--silent"], cwd=work, check=True, stdout=subprocess.DEVNULL)
tarball = next(n for n in os.listdir(work) if n.endswith(".tgz"))
subprocess.run(["tar", "xzf", tarball], cwd=work, check=True)
with open(os.path.join(work, "package", "icons.json")) as f:
    data = json.load(f)
icons, size = data["icons"], data.get("width", 24)

missing = [n for n in names if n not in icons]
if missing:
    sys.exit("not in MingCute: " + ", ".join(missing))

shutil.rmtree(catalog, ignore_errors=True)
os.makedirs(catalog)
with open(os.path.join(catalog, "Contents.json"), "w") as f:
    json.dump({"info": {"author": "xcode", "version": 1}}, f, indent=2)

for name in names:
    body = icons[name]["body"].replace("currentColor", "#000")
    svg = os.path.join(work, f"{name}.svg")
    with open(svg, "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" viewBox="0 0 {size} {size}">{body}</svg>')

    # Ask SwiftDraw for the icon's own bounds, then keep its sides and use
    # the fixed grid inset for top and bottom.
    probe = subprocess.run(["swiftdraw", svg, "--format", "sfsymbol", "--insets", "auto", "--output", svg + ".probe"],
                           capture_output=True, text=True, check=True)
    probe = probe.stdout + probe.stderr
    auto = re.search(r"--insets (-?[\d.]+),(-?[\d.]+),(-?[\d.]+),(-?[\d.]+)", probe)
    left, right = auto.group(2), auto.group(4)
    insets = f"{VERTICAL_INSET},{left},{VERTICAL_INSET},{right}"

    asset = f"mingcute.{name}"
    folder = os.path.join(catalog, f"{asset}.symbolset")
    os.makedirs(folder)
    subprocess.run(["swiftdraw", svg, "--format", "sfsymbol", "--insets", insets, "--quiet",
                    "--output", os.path.join(folder, f"{asset}.svg")], check=True)
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump({"info": {"author": "xcode", "version": 1},
                   "symbols": [{"filename": f"{asset}.svg", "idiom": "universal"}]}, f, indent=2)

shutil.rmtree(work)
print(f"wrote {len(names)} symbols to {os.path.relpath(catalog, root)}")
