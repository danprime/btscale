#!/usr/bin/env python3
# script: ciq
# does: Check the Garmin (Connect IQ) tools are installed, then build, test or preview the watch app
# usage: python3 garmin/ciq.py check | build [device ...] | test [device] | preview [device]
# tags: garmin, connect iq, monkey c, build, setup, dependencies, signing key
"""Finds Java, the Connect IQ SDK and the signing key by itself, so nothing has to be on the PATH.

  check              say what is installed, what is missing and how to get it
  build [device ...] signed apps for real watches, in garmin/bin/ (default: fenix6pro fr955)
  test [device]      the library's unit tests, in the simulator (default: fenix6pro)
  preview [device]   the app with a pretend scale, in the simulator; runs until the app closes

The signing key is $CIQ_KEY, or ~/.garmin/developer_key.der. This script never prints or copies it.
Python standard library only.
"""
import argparse
import glob
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
BIN = HERE / "bin"
APP = HERE / "brew-scale-demo"
BARREL = HERE / "bookoo-scale"
WATCHES_IN_USE = ["fenix6pro", "fr955"]
EXE = ".exe" if os.name == "nt" else ""
if os.name == "nt":
    CIQ_HOME = Path(os.environ.get("APPDATA", "")) / "Garmin" / "ConnectIQ"
elif sys.platform == "darwin":
    CIQ_HOME = Path.home() / "Library" / "Application Support" / "Garmin" / "ConnectIQ"
else:
    CIQ_HOME = Path.home() / ".Garmin" / "ConnectIQ"


def supported_devices():
    return re.findall(r'<iq:product id="(\w+)"', (APP / "manifest.xml").read_text(encoding="utf-8"))


def java_version(java):
    try:
        run = subprocess.run([java, "-version"], capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return run.stderr.splitlines()[0] if run.returncode == 0 and run.stderr else None


def find_java():
    """Also looks where installers put Java without adding it to the PATH."""
    found = [shutil.which("java")]
    if os.environ.get("JAVA_HOME"):
        found.append(str(Path(os.environ["JAVA_HOME"]) / "bin" / ("java" + EXE)))
    for pattern in (r"C:\Program Files\Eclipse Adoptium\*\bin\java.exe", r"C:\Program Files\Java\*\bin\java.exe",
                    "/Library/Java/JavaVirtualMachines/*/Contents/Home/bin/java"):
        found += sorted(glob.glob(pattern), reverse=True)
    return next((java for java in found if java and java_version(java)), None)


def find_sdk():
    config = CIQ_HOME / "current-sdk.cfg"
    if config.is_file():
        sdk = Path(config.read_text(encoding="utf-8").strip())
        if (sdk / "bin" / "monkeybrains.jar").is_file():
            return sdk
    return None


def key_path():
    return Path(os.environ.get("CIQ_KEY") or Path.home() / ".garmin" / "developer_key.der").expanduser()


def key_problem():
    path = key_path()
    if not path.is_file():
        return f"not found at {path}"
    with path.open("rb") as file:
        if file.read(1) != b"\x30":  # every DER key starts with this byte
            return f"{path} is not a binary DER file (saved as text or base64 by mistake?)"
    return None


def check(devices):
    java, sdk, key = find_java(), find_sdk(), key_problem()
    missing = [d for d in devices if not (CIQ_HOME / "Devices" / d / "compiler.json").is_file()]
    results = [
        ("Java", java and f"{java_version(java)} at {java}", "Install a JDK (21 is known to work): https://adoptium.net"),
        ("Connect IQ SDK", sdk and sdk.name,
         "Install it with Garmin's SDK Manager: https://developer.garmin.com/connect-iq/sdk/"),
        ("Device files", not missing and ", ".join(devices),
         f"Missing {', '.join(missing)}: download them in the SDK Manager's Devices tab"),
        ("Signing key", not key and str(key_path()),
         f"{key}. The owner restores it from their secrets manager: see garmin/README.md. Don't make a new one"),
    ]
    for name, good, fix in results:
        print(f"{'ok     ' if good else 'MISSING'} {name}: {good or fix}")
    return all(good for _, good, _ in results)


def java_tool(main_class, *args, **kwargs):
    jar = find_sdk() / "bin" / "monkeybrains.jar"
    command = [find_java(), "-Dfile.encoding=UTF-8", "-Dapple.awt.UIElement=true", "-classpath", str(jar),
               "com.garmin.monkeybrains." + main_class, *map(str, args)]
    return subprocess.run(command, cwd=BIN, **kwargs)


def compile_to(output, jungle, device, *extra, tool="Monkeybrains"):
    result = java_tool(tool, "-o", output, "-f", jungle, "-d", device, "-y", key_path(), "-l", "3", *extra)
    if result.returncode != 0:
        sys.exit(f"Build failed for {device}")


def start_simulator():
    if os.name == "nt":
        listing = subprocess.run(["tasklist", "/fi", "imagename eq simulator.exe"], capture_output=True, text=True)
        running = "simulator.exe" in listing.stdout
    else:
        running = subprocess.run(["pgrep", "-if", "ConnectIQ.app|bin/simulator"], capture_output=True).returncode == 0
    if running:
        return
    folder = find_sdk() / "bin"
    if sys.platform == "darwin":
        subprocess.Popen(["open", "-a", str(folder / "ConnectIQ.app")])
    else:
        subprocess.Popen([str(folder / ("simulator" + EXE))], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(5)


def run_in_simulator(app, device, *extra, **kwargs):
    start_simulator()
    shell = find_sdk() / "bin" / ("shell" + EXE)
    return java_tool("monkeydodeux.MonkeyDoDeux", "-f", app, "-d", device, "-s", shell, *extra, **kwargs)


def build(device):
    # The 6 Pro keeps its first name, so a new copy replaces the one on the watch.
    output = BIN / ("BrewScale.prg" if device == "fenix6pro" else f"BrewScale-{device}.prg")
    compile_to(output, APP / "monkey.jungle", device, "-w", "-r")
    print(f"{device}: {output}")


def test(device):
    compile_to(BIN / "tests.prg", BARREL / "monkey.jungle", device, tool="MonkeyBarrelRunNoEvil")
    try:
        run = run_in_simulator(BIN / "tests.prg", device, "-t", capture_output=True, text=True, timeout=90)
    except subprocess.TimeoutExpired:
        sys.exit("The simulator didn't answer in 90 seconds. Close it and try again.")
    print(run.stdout[run.stdout.find("RESULTS"):] if "RESULTS" in run.stdout else run.stdout + run.stderr)
    if "PASSED (" not in run.stdout:
        sys.exit("Tests failed")


def preview(device):
    compile_to(BIN / "mock.prg", APP / "mock.jungle", device)
    run_in_simulator(BIN / "mock.prg", device)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check", "build", "test", "preview"])
    parser.add_argument("devices", nargs="*", metavar="device")
    args = parser.parse_args()
    devices = args.devices or (WATCHES_IN_USE if args.command in ("check", "build") else WATCHES_IN_USE[:1])
    unknown = set(devices) - set(supported_devices())
    if unknown:
        parser.error(f"not in the manifest: {', '.join(unknown)}. Choose from {', '.join(supported_devices())}")
    if args.command in ("test", "preview") and len(devices) > 1:
        parser.error(f"{args.command} takes one device")
    if not check(devices):
        sys.exit(1)
    BIN.mkdir(exist_ok=True)
    if args.command != "check":
        for device in devices:
            {"build": build, "test": test, "preview": preview}[args.command](device)


if __name__ == "__main__":
    main()
