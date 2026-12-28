#!/bin/bash
# Points a copy of the app at the stand-in server, for the tests only (run by the workflow, never committed).
set -euo pipefail
cd "$(dirname "$0")/.."
python3 - <<'PY'
import json, plistlib
page = open("www/index.html").read()
assert page.count("var BASE = 'https://bookci.app';") == 1
open("www/index.html", "w").write(page.replace("var BASE = 'https://bookci.app';", "var BASE = 'https://127.0.0.1:8099';"))
page = open("www/offline.html").read()
assert page.count("var BASE = 'https://bookci.app';") == 1
open("www/offline.html", "w").write(page.replace("var BASE = 'https://bookci.app';", "var BASE = 'https://127.0.0.1:8099';"))
config = json.load(open("capacitor.config.json"))
config["server"]["allowNavigation"].append("127.0.0.1")
json.dump(config, open("capacitor.config.json", "w"), indent=2)
name = "ios/App/App/Info.plist"
info = plistlib.load(open(name, "rb"))
info["NSAppTransportSecurity"] = {"NSAllowsArbitraryLoads": True}
plistlib.dump(info, open(name, "wb"))
PY
