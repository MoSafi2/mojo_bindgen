"""Open one compatibility proposal per compiler, retaining maintainer changes."""
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import subprocess
import sys
import tomllib

from compiler import MANIFEST, key, supported


def run(*args):
    return subprocess.check_output(args, text=True).strip()


def due(created, now, labels):
    age = (now.date() - datetime.fromisoformat(created.replace("Z", "+00:00")).date()).days
    return "snooze" not in labels and age >= 3 and (age - 3) % 7 == 0


def propose(version, dependency):
    key(version)
    repo = os.environ["GITHUB_REPOSITORY"]
    base = "master" if dependency else "main"
    branch = f"release/mojo-{version}"
    url = f"https://github.com/{repo}/actions/runs/{os.environ['GITHUB_RUN_ID']}"
    existing = json.loads(run("gh", "pr", "list", "--state", "all", "--head", branch,
                              "--base", base, "--json", "number,state,createdAt,labels,headRepositoryOwner"))
    for pr in existing:
        if pr["headRepositoryOwner"]["login"].lower() != repo.split("/")[0].lower():
            continue
        if pr["state"] == "OPEN" and due(pr["createdAt"], datetime.now(timezone.utc),
                                         {label["name"] for label in pr["labels"]}):
            run("gh", "pr", "comment", str(pr["number"]), "--body",
                f"Mojo {version} is awaiting a release decision. [Latest checks]({url}). "
                "Add the snooze label to pause reminders or close to skip.")
        return
    versions = sorted(set(supported()) | {version}, key=key)
    if not run("git", "ls-remote", "--heads", "origin", branch):
        run("git", "switch", "-c", branch)
        MANIFEST.write_text(json.dumps(versions, indent=2) + "\n")
        run("git", "add", str(MANIFEST))
        run("git", "-c", "user.name=github-actions[bot]", "-c",
            "user.email=41898282+github-actions[bot]@users.noreply.github.com",
            "commit", "-m", f"Qualify Mojo {version}")
        run("git", "push", "origin", branch)
    package = tomllib.loads(Path("pixi.toml").read_text())["workspace"]["version"]
    note = ("The published libclang consumer failed twice. Fix compatibility, regenerate bindings "
            "and bump the dependency version before merging." if dependency else
            f"Reuse libclang_mojo after its consumer passes. Add a compiler build to v{package} "
            "if sources are unchanged. Bump the project version if including changes.")
    body = (f"Tested revision {run('git', 'rev-parse', 'origin/' + base)}. "
            f"[Native results and failure logs]({url}) for Linux x86-64, Linux ARM64 and macOS ARM64. "
            f"Result: {os.environ['RESULT']}. {note}\n\n"
            "Merging authorizes publication after final checks. Close to skip this compiler.")
    run("gh", "pr", "create", "--head", branch, "--base", base, "--title",
        f"Prepare support for Mojo {version}", "--body", body)
    run("gh", "workflow", "run", "ci.yml", "--ref", branch)


if __name__ == "__main__":
    propose(sys.argv[1], sys.argv[2] == "dependency")
