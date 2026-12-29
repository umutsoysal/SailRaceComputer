"""Local Race Maite release helper. Run inside SailRaceComputer/app."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile

VERSION = Path("app_version.json")
IOS_ID = "com.sailrace.sailracecomputer"
TEAM = "M4L85LPPKG"
ARCHIVE = Path("build/ios/archive/Runner.xcarchive")
FLUTTER = "./tool/flutterw.sh"


def require(condition, message):
    if not condition:
        raise ValueError(message)


def run(*args):
    subprocess.run(args, check=True)


def output(*args):
    return subprocess.check_output(args, text=True, stderr=subprocess.STDOUT).strip()


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def gradle_jar(group, name, prefix):
    cache = Path(os.environ.get("GRADLE_USER_HOME", Path.home() / ".gradle"))
    folder = cache / "caches/modules-2/files-2.1" / group / name
    jars = [p for p in folder.glob(prefix + "*/*/*.jar")
            if p.name == f"{name}-{p.parent.parent.name}.jar"]
    require(jars, f"Missing {name} in Gradle cache. Check the Android build and Gradle version.")
    return max(jars, key=lambda p: tuple(map(int, re.findall(r"\d+", p.parent.parent.name))))


def verify_android(path, version, number):
    settings = Path("android/settings.gradle.kts").read_text()
    match = re.search(r'id\("com.android.application"\) version "([\d.]+)"', settings)
    require(match, "Check Android Gradle Plugin version in settings.gradle.kts.")
    jars = [gradle_jar("com.android.tools.build", "aapt2-proto", match[1] + "-"),
            gradle_jar("com.google.protobuf", "protobuf-java", "3.")]
    run("java", "-cp", os.pathsep.join(map(str, jars)),
        Path(__file__).with_name("VerifyBundle.java"), path, version, number)


def verify_ios(path, version, number):
    with tempfile.TemporaryDirectory() as tmp:
        run("ditto", "-x", "-k", path, tmp)
        apps = list((Path(tmp) / "Payload").glob("*.app"))
        require(len(apps) == 1, "Expected one exported iOS app")
        app = apps[0]
        info = plistlib.loads((app / "Info.plist").read_bytes())
        for key, expected in {"CFBundleIdentifier": IOS_ID, "CFBundleShortVersionString": version,
                              "CFBundleVersion": number}.items():
            require(info.get(key) == expected, f"Wrong {key}, expected {expected}")
        run("codesign", "--verify", "--deep", "--strict", app)
        details = output("codesign", "-dv", "--verbose=4", app)
        require(f"TeamIdentifier={TEAM}" in details.splitlines() and
                "Authority=Apple Distribution:" in details, "Unexpected distribution signing identity")
        print("Verified iOS identity, version, signature and team. Display name:", info.get("CFBundleDisplayName"))
        require(info.get("CFBundleDisplayName") == "Race Maite", "Resolve the iOS display name before release")


def plan(platform, state):
    version, number = state["marketing"], str(state[platform + "_build"])
    folder = Path("../releases") / f"{platform}-{version}-{number}"
    args = ["--build-name", version, "--build-number", number]
    if platform == "ios":
        target = "ipa"
        args.append("--export-options-plist=ios/ExportOptions.plist")
    else:
        target = "appbundle"
    cmd = [FLUTTER, "build", target, "--release", "--no-pub", *args]
    print(" ".join(cmd), "->", folder, "(already exists)" if folder.exists() else "", flush=True)
    return platform, version, number, folder, cmd


def build(state, platform, version, number, folder, cmd):
    old_exports = {p: p.stat().st_mtime_ns for p in Path("build/ios/ipa").glob("*.ipa")} if platform == "ios" else {}
    run(*cmd)
    if platform == "ios":
        packages = [p for p in Path("build/ios/ipa").glob("*.ipa")
                    if p.stat().st_mtime_ns != old_exports.get(p)]
        require(len(packages) == 1, "Check for stale IPA files in build/ios/ipa")
        source = packages[0]
        verify_ios(source, version, number)
        props = plistlib.loads((ARCHIVE / "Info.plist").read_bytes())["ApplicationProperties"]
        require((props["CFBundleIdentifier"], props["CFBundleShortVersionString"], props["CFBundleVersion"])
                == (IOS_ID, version, number), "Archive and IPA disagree")
    else:
        source = Path("build/app/outputs/bundle/release/app-release.aab")
        verify_android(source, version, number)
    require(json.loads(VERSION.read_text()) == state, "Version changed while building")
    commit = output("git", "rev-parse", "HEAD")
    dirty = bool(output("git", "status", "--porcelain"))
    folder.mkdir(parents=True, exist_ok=False)
    artifact = folder / f"race-maite-{version}-{number}{source.suffix}"
    shutil.copy2(source, artifact)
    shutil.copy2(VERSION, folder)
    if platform == "ios":
        shutil.copytree(ARCHIVE, folder / ARCHIVE.name, symlinks=True)
    receipt = folder / "build.md"
    receipt.write_text(f"# Race Maite {platform} {version} ({number})\n\n"
                       f"Local build only. Base commit `{commit}`. Working tree dirty: {dirty}.\n"
                       "Flutter analysis, tests and package identity/signature checks passed.\n")
    files = [artifact, folder / VERSION, receipt]
    (folder / "SHA256SUMS.txt").write_text("".join(f"{sha256(p)}  {p.name}\n" for p in files))
    print("Saved", artifact.resolve(), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=["android", "ios", "both"])
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--build", action="store_true", help="Test, build, verify and archive locally")
    mode.add_argument("--verify", type=Path, help="Check one trusted local AAB or IPA against current metadata")
    args = parser.parse_args()
    require(Path("tool/version.dart").is_file(), "Run from the Race Maite app directory")
    state = json.loads(VERSION.read_text())
    require(re.fullmatch(r"\d+\.\d+\.\d+", state["marketing"]), "Invalid marketing version")
    builds = [state[k] for k in ("android_build", "ios_build")]
    require(all(type(n) is int and n > 0 for n in builds), "Invalid build number")
    spec = Path("pubspec.yaml").read_text().splitlines()
    require("name: sail_race_computer" in spec, "Wrong Flutter project")
    require(f'version: {state["marketing"]}+{max(builds)}' in spec,
            "Check version sync with make version-check")
    platforms = ["android", "ios"] if args.platform == "both" else [args.platform]
    if args.verify:
        require(len(platforms) == 1, "Verify one platform at a time")
        verify = verify_android if args.platform == "android" else verify_ios
        verify(args.verify, state["marketing"], str(state[args.platform + "_build"]))
        print("SHA-256", sha256(args.verify))
        return
    plans = [plan(p, state) for p in platforms]
    if "ios" in platforms:
        name = plistlib.loads(Path("ios/Runner/Info.plist").read_bytes())["CFBundleDisplayName"]
        print("iOS launcher name:", name, flush=True)
        if name != "Race Maite":
            print("Check the iOS name and matching IPA filename in Makefile before building.", flush=True)
    if not args.build:
        return
    for entry in plans:
        require(not entry[3].exists(), f"Release already exists at {entry[3]}. Resume or choose a new build.")
    if "ios" in platforms:
        require(name == "Race Maite", "Resolve the iOS display name before building")
        options = plistlib.loads(Path("ios/ExportOptions.plist").read_bytes())
        require(options.get("destination", "export") == "export" and options["teamID"] == TEAM
                and options["method"] == "app-store-connect" and options["manageAppVersionAndBuildNumber"] is False,
                "Check local App Store export options and team")
    run("make", "version-check")
    run(FLUTTER, "pub", "get", "--enforce-lockfile")
    run(FLUTTER, "analyze", "--no-pub")
    run(FLUTTER, "test", "--no-pub")
    for entry in plans:
        build(state, *entry)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError) as error:
        sys.exit(str(error))
