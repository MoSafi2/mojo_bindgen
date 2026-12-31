"""Exercise real Pixi resolution against synthetic compiler and CLI records."""
import json
import subprocess
import tempfile
from pathlib import Path


def solve(root, versions, constraint, expect=True):
    channel = root / ("channel-" + str(len(versions)))
    for platform in ("linux-64", "noarch"):
        directory = channel / platform
        directory.mkdir(parents=True, exist_ok=True)
        records = {}

        def add(name, version, build, *dependencies):
            records[f"{name}-{version}-{build}.conda"] = dict(
                name=name, version=version, build=build, build_number=0,
                depends=list(dependencies), subdir=platform,
            )

        if platform == "linux-64":
            add("libclang_mojo", "0.3.1", "source", "mojo-compiler >=1.3.0")
            for version in ("1.3.0", "1.4.0"):
                add("mojo-compiler", version, "release")
                add("mojo", version, "release", f"mojo-compiler =={version}")
            for version in versions:
                add("mojo-bindgen", "0.5.0", "mojo" + version.replace(".", "_"),
                    f"mojo-compiler =={version}", "libclang_mojo ==0.3.1")
        (directory / "repodata.json").write_text(json.dumps({
            "info": {"subdir": platform}, "packages.conda": records, "packages": {},
        }))
    (root / "pixi.toml").write_text(f'''[workspace]
name = "selection"
channels = ["{channel.as_uri()}"]
platforms = ["linux-64"]
[dependencies]
mojo = "{constraint}"
mojo-bindgen = "*"
''')
    result = subprocess.run(["pixi", "lock"], cwd=root, capture_output=True, text=True)
    if (result.returncode == 0) != expect:
        raise RuntimeError(result.stderr or "Unexpected solver success")
    if expect:
        lock = (root / "pixi.lock").read_text()
        version = constraint.removeprefix("==") if constraint.startswith("==") else versions[-1]
        assert f"mojo-compiler-{version}-" in lock and "mojo-bindgen-0.5.0-mojo" + version.replace(".", "_") in lock
        print(constraint, "->", version)
    else:
        assert "mojo" in result.stderr, result.stderr
        print(constraint, "blocked as expected")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        old = ["1.3.0"]
        both = old + ["1.4.0"]
        solve(root, old, "==1.3.0")
        previous = (root / "pixi.lock").read_bytes()
        solve(root, old, "==1.4.0", False)
        assert (root / "pixi.lock").read_bytes() == previous
        solve(root, old, ">=1.4.0", False)
        solve(root, old, ">=1.3.0")
        solve(root, both, "==1.3.0")
        solve(root, both, "==1.4.0")
        (root / "pixi.lock").unlink()
        solve(root, both, ">=1.3.0")
