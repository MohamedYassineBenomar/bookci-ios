#!/usr/bin/env python3
"""Prints the id of one simulator, so that every step talks to the same one.
A Mac has the same model once per iOS version:  xcrun simctl list devices available -j | python3 tests/simulator_id.py "iPhone 17" 26.5"""
import json
import sys

name, version = sys.argv[1], sys.argv[2]
wanted = "iOS-" + version.replace(".", "-")
for runtime, devices in json.load(sys.stdin)["devices"].items():
    if runtime.endswith(wanted):
        for device in devices:
            if device["name"] == name and device.get("isAvailable", True):
                print(device["udid"])
                sys.exit(0)
sys.exit(f"no simulator {name!r} with iOS {version}")
