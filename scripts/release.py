"""Publish only the tested, immutable builds missing from a release."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tomllib

from compiler import RUNNERS, supported


def run(*args):
    return subprocess.check_output(args, text=True).strip()


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def manifest(version, compiler, files):
    platforms = ['"osx-arm64"', '{name="linux-x64", subdir="linux-64", glibc="2.35"}',
                 '{name="linux-arm", subdir="linux-aarch64", glibc="2.35"}']
    lines = ['[workspace]', 'name = "bindings"',
             'channels = ["https://forge.mojolang.org", "https://conda.modular.com/max", "conda-forge"]',
             'platforms = [' + ', '.join(platforms) + ']', '[dependencies]', f'mojo = "=={compiler}"']
    for platform, path in files.items():
        url = f"https://github.com/MoSafi2/mojo_bindgen/releases/download/v{version}/{path.name}"
        lines.extend([f"[target.{platform}.dependencies]",
                      f'mojo-bindgen = {{ url = "{url}", sha256 = "{digest(path)}" }}'])
    return "\n".join(lines) + "\n"


def approved(event, repo, version):
    pr = event["pull_request"]
    return (pr["merged"] and pr["base"]["ref"] == "main" and
            pr["head"]["repo"]["full_name"] == repo and
            (pr["head"]["ref"] == f"release/v{version}" or
             pr["head"]["ref"] in {f"release/mojo-{v}" for v in supported()}))


def publish():
    version = tomllib.loads(Path("pixi.toml").read_text())["workspace"]["version"]
    event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text())
    sha = run("git", "rev-parse", "HEAD")
    if not approved(event, os.environ["GITHUB_REPOSITORY"], version) or sha != event["pull_request"]["merge_commit_sha"]:
        raise RuntimeError("Expected the designated merged release revision")
    tag = "v" + version
    if run("git", "tag", "--list", tag):
        run("git", "diff", "--exit-code", tag, sha, "--", "src", "packaging", "scripts/native_build.sh", "pixi.toml")
    else:
        run("git", "push", "origin", f"{sha}:refs/tags/{tag}")
    release = Path("dist/release")
    original = Path("dist/previous")
    original.mkdir(parents=True, exist_ok=True)
    if subprocess.run(["gh", "release", "view", tag]).returncode:
        run("gh", "release", "create", tag, "--verify-tag", "--draft", "--generate-notes")
    if json.loads(run("gh", "release", "view", tag, "--json", "assets"))["assets"]:
        run("gh", "release", "download", tag, "-D", original)
    for compiler in supported():
        files = {}
        for platform in RUNNERS:
            name = f"mojo-bindgen-{version}-mojo{compiler.replace('.', '_')}_{platform.replace('-', '_')}_0.conda"
            path = release / name
            if not path.is_file():
                raise RuntimeError(f"Missing native check artifact {name}")
            files[platform] = path
        config = release / f"pixi-{compiler}.toml"
        sums = release / f"SHA256SUMS-{compiler}"
        previous = original / sums.name
        if previous.exists():
            # Rebuilds can differ. Use the original verified assets on retries.
            subprocess.run(
                ["sha256sum", "--check", previous.name], cwd=original, check=True)
            files = {p: original / f.name for p, f in files.items()}
            if (original / config.name).read_text() != manifest(version, compiler, files):
                raise RuntimeError("Published manifest does not match package hashes")
        else:
            config.write_text(manifest(version, compiler, files))
            assets = [*files.values(), config]
            sums.write_text("".join(f"{digest(p)}  {p.name}\n" for p in assets))
            for path in [*assets, sums]:
                old = original / path.name
                if old.exists():
                    if digest(old) != digest(path):
                        raise RuntimeError(f"Partial release conflict for {path.name}")
                else:
                    run("gh", "release", "upload", tag, str(path))
        for platform, path in files.items():
            # Cached indexes can lag successful uploads. Verify package bytes directly.
            run("pixi", "upload", "prefix", "--channel", "mojo-forge",
                "--generate-attestation", "--skip-existing", str(path))
            url = f"https://forge.mojolang.org/{platform}/{path.name}"
            downloaded = Path("dist/verified.conda")
            run("curl", "-fsSL", "--retry", "8", "--retry-all-errors",
                "--retry-delay", "10", url, "-o", str(downloaded))
            if digest(downloaded) != digest(path):
                raise RuntimeError(f"Forge checksum conflict for {path.name}")
    run("gh", "release", "edit", tag, "--draft=false")


if __name__ == "__main__":
    publish()
