#!/usr/bin/env python3
"""Write the build settings file used by build_apple_framework.py.

Derived from tools/ci_build/github/apple/default_full_ios_framework_build_settings.json
of the ORT source tree, with these differences:
  - --no_telemetry (telemetry client compiled out)
  - deployment target 16.0
  - no Mac Catalyst slice
  - XNNPACK optional (--xnnpack true|false)
"""
import argparse
import json

p = argparse.ArgumentParser()
p.add_argument("--xnnpack", choices=["true", "false"], required=True)
p.add_argument("--deploy-target", default="16.0")
p.add_argument("--out", required=True)
a = p.parse_args()

device = ["--ios", "--use_xcode"]
sim = ["--ios", "--use_xcode"]
if a.xnnpack == "true":
    device.append("--use_xnnpack")
    sim.append("--use_xnnpack")
device.append(f"--apple_deploy_target={a.deploy_target}")
sim.append(f"--apple_deploy_target={a.deploy_target}")

settings = {
    "build_osx_archs": {
        "iphoneos": ["arm64"],
        "iphonesimulator": ["arm64", "x86_64"],
    },
    "build_params": {
        "base": [
            "--parallel",
            "--build_apple_framework",
            "--use_coreml",
            "--no_telemetry",
            "--skip_tests",
            "--no_kleidiai",
            "--cmake_extra_defines=onnxruntime_BUILD_UNIT_TESTS=OFF",
        ],
        "iphoneos": device,
        "iphonesimulator": sim,
    },
}
with open(a.out, "w") as f:
    json.dump(settings, f, indent=2)
print(json.dumps(settings, indent=2))
