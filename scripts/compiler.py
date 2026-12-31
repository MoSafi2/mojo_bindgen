"""Generate CI matrices and select a toolchain in a disposable checkout."""
import json
import re
import sys
import subprocess
from pathlib import Path

MANIFEST = Path(".github/compilers.json")
RUNNERS = {"linux-64": "ubuntu-24.04", "linux-aarch64": "ubuntu-24.04-arm", "osx-arm64": "macos-15"}


def supported():
    versions = json.loads(MANIFEST.read_text())
    if not versions or any(not re.fullmatch(r"\d+\.\d+\.\d+", v) for v in versions):
        raise ValueError("Invalid stable version list")
    if versions != sorted(set(versions), key=key) or versions[0] != "1.3.0":
        raise ValueError("Expected increasing stable versions starting at 1.3.0")
    return versions


def key(version):
    return tuple(map(int, version.split(".")))


def discover():
    available = {}
    for platform in RUNNERS:
        url = f"https://conda.modular.com/max/{platform}/repodata.json"
        data = subprocess.check_output(["curl", "-fsSL", "--retry", "3", "--max-time", "90", url])
        records = json.loads(data)["packages.conda"].values()
        baseline = min(r["timestamp"] for r in records if r["name"] == "mojo-compiler" and r["version"] == "1.3.0")
        available[platform] = {r["version"] for r in records if r["name"] == "mojo-compiler"
                               and r["timestamp"] >= baseline and re.fullmatch(r"\d+\.\d+\.\d+", r["version"])}
    common = set.intersection(*available.values())
    if "1.3.0" not in common:
        raise RuntimeError("Missing baseline in stable index")
    for version in sorted(set.union(*available.values()) - common, key=key):
        print("Waiting for", version, [p for p in RUNNERS if version not in available[p]], file=sys.stderr)
    return sorted((v for v in common if key(v) >= (1, 3, 0) and v not in supported()), key=key)


def configure(version):
    path = Path("pixi.toml")
    data = path.read_text()
    if version == "nightly":
        data = data.replace("modular.com/max/", "modular.com/max-nightly/")
        data = data.replace('mojo = "==1.3.0"', 'mojo-compiler = ">=1.3.0"')
    else:
        if not re.fullmatch(r"\d+\.\d+\.\d+", version):
            raise ValueError(version)
        data = data.replace('mojo = "==1.3.0"', f'mojo = "=={version}"')
    path.write_text(data)


if __name__ == "__main__":
    if sys.argv[1] == "matrix":
        print(json.dumps({"include": [
            {"version": v, "platform": p, "runner": r}
            for v in supported() for p, r in RUNNERS.items()
        ]}))
    elif sys.argv[1] == "discover":
        print(json.dumps(discover()))
    elif sys.argv[1] == "configure":
        configure(sys.argv[2])
    else:
        sys.exit("Expected matrix, discover or configure")
