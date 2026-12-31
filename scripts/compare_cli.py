"""Measure installed CLI options in disposable projects with the same headers."""
import json
import os
from pathlib import Path
import shutil
import statistics
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
CHANNEL = os.environ.get("BINDGEN_CHANNEL", "https://forge.mojolang.org")
VERSION = os.environ.get("MOJO_VERSION", "1.3.0")
PACKAGE, = (ROOT / "dist/release").glob(f"mojo-bindgen-*-mojo{VERSION.replace('.', '_')}_*.conda")
PLATFORM = {"Linux-x86_64": "linux-64", "Linux-aarch64": "linux-aarch64",
            "Darwin-arm64": "osx-arm64"}[os.uname().sysname + "-" + os.uname().machine]


def install(directory, dependencies):
    directory.mkdir()
    platform = '"osx-arm64"' if PLATFORM == "osx-arm64" else (
        f'{{name="native",subdir="{PLATFORM}",glibc="2.35"}}')
    (directory / "pixi.toml").write_text(f'''[workspace]
name = "bench"
platforms = [{platform}]
channels = ["{CHANNEL}", "https://conda.modular.com/max", "conda-forge"]
[dependencies]
mojo = "=={VERSION}"
{dependencies}
''')
    subprocess.run(["pixi", "install"], cwd=directory, check=True)
    return directory / ".pixi/envs/default"


def trial(directory, mode):
    start = time.monotonic()
    binary = f'mojo-bindgen = {{url="{PACKAGE.as_uri()}"}}'
    deps = {"source": 'libclang_mojo = "==0.3.1"\nclang = "18.*"', "combined": binary, "isolated": ""}
    app = directory / "app"
    project = install(app, 'libsqlite = "*"\nzlib = "*"\n' + deps[mode])
    sdk = install(directory / "cli", binary) if mode == "isolated" else project
    elapsed = time.monotonic() - start
    paths = [project] if project == sdk else [project, sdk]
    records = [json.loads(p.read_text()) for prefix in paths for p in (prefix / "conda-meta").glob("*.json")]
    sizes = {r["url"]: r.get("size", 0) for r in records}
    if mode != "source":
        sizes[str(PACKAGE)] = PACKAGE.stat().st_size
    print(mode, "install_s", elapsed, "unique_archive_bytes", sum(sizes.values()),
          "disk_KiB", subprocess.check_output(["du", "-sk", directory], text=True).split()[0], flush=True)
    executable = sdk / "bin/mojo-bindgen"
    installed = time.monotonic()
    if mode == "source":
        executable = directory / "cached"
        subprocess.run(["pixi", "run", "--locked", "mojo", "build", "-O3", "-I", ROOT / "src",
                        ROOT / "src/main.mojo", "-o", executable], cwd=app, check=True)
    env = dict(os.environ, CONDA_PREFIX=str(sdk), LD_LIBRARY_PATH=str(sdk / "lib"),
               MODULAR_HOME=str(sdk / "share/max"), PATH=str(sdk / "bin") + ":" + os.environ["PATH"])
    times = []
    for i in range(11):
        for header, symbol, lib, module in [("zlib", "compressBound", "z", "z"),
                                            ("sqlite3", "sqlite3_libversion_number", "sqlite3", "sqlite")]:
            subprocess.run([executable, project / f"include/{header}.h", "--allow", symbol,
                            "--link", "dynamic", "--library", lib, "-o", f"{module}_api.mojo"],
                           cwd=app, env=env, check=True)
        times.append(time.monotonic() - installed)
        installed = time.monotonic()
    shutil.copy(ROOT / "packaging/conda/test_libraries.mojo", app)
    for command in [["mojo", "build", "test_libraries.mojo", "-o", "verify"], ["./verify"]]:
        subprocess.run(["pixi", "run", "--locked", *command], cwd=app, check=True)
    return elapsed, times[0], times[1:], time.monotonic() - installed


if __name__ == "__main__":
    for candidate in ("combined", "isolated", "source"):
        results = {"install": [], "first": [], "warm": [], "compile_and_run": []}
        for _ in range(3):
            with tempfile.TemporaryDirectory() as work:
                elapsed, first, warm, compiled = trial(Path(work), candidate)
                results["install"].append(elapsed)
                results["first"].append(first)
                results["warm"].extend(warm)
                results["compile_and_run"].append(compiled)
        for label, values in results.items():
            print(candidate, label, statistics.median(values), min(values), max(values), flush=True)
