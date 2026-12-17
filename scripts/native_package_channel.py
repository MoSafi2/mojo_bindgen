"""Prepare the checksum-pinned upstream release channel for native package builds."""

from __future__ import annotations

import hashlib
import io
import tarfile
import urllib.request
from pathlib import Path

ARCHIVE = "libclang_mojo-0.3.0-conda-channel.tar.gz"
URL = f"https://github.com/MoSafi2/mojo_libclang/releases/download/v0.3.0/{ARCHIVE}"
SHA256 = "550dc29ecf7b3ff6a4e9a2b354863741d192468db105ceeb72a83bb63cccc148"


def main() -> None:
    directory = Path(__file__).resolve().parents[1] / "mojo/build/upstream-channel" / SHA256
    marker = directory / ".sha256"
    if not marker.exists() or marker.read_text() != SHA256:
        with urllib.request.urlopen(URL, timeout=60) as response:
            data = response.read()
        if hashlib.sha256(data).hexdigest() != SHA256:
            raise ValueError("mojo_libclang release channel checksum mismatch")
        directory.mkdir(parents=True, exist_ok=True)
        with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as archive:
            archive.extractall(directory, filter="data")
        marker.write_text(SHA256)
    channels = sorted(path.parent for path in directory.rglob("channeldata.json"))
    if not channels:
        channels = sorted({path.parent.parent for path in directory.rglob("repodata.json")})
    if len(channels) != 1:
        raise ValueError(f"expected one upstream channel, found {len(channels)}")
    print(channels[0].as_uri())


if __name__ == "__main__":
    main()
