"""Points bucket/bblr.json at the installer of a published release.

Version, URL and hash come from the release itself: its
`Bloodborne-Legendary-Run-X.Y.Z-windows-setup.exe` asset, under the SHA-256 digest GitHub
publishes for it. The manifest never goes back: a release no newer than the manifest writes
nothing. The write goes through the contents API with the blob SHA that was read, so a manifest
changed in the meantime is refused, never overwritten."""

import argparse
import base64
import copy
import json
import os
import re
import subprocess
import sys
import time

MANIFEST = "bucket/bblr.json"
BRANCH = "main"
ARCHITECTURE = "64bit"
TAG = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")
DIGEST = re.compile(r"sha256:([0-9a-f]{64})")
# The release is published with its installer attached; the retries only absorb a late asset.
INSTALLER_ATTEMPTS = 10
INSTALLER_RETRY_SECONDS = 30


class MissingInstaller(ValueError):
    """The release does not show its installer yet."""


def github(method, endpoint, payload=None):
    command = ["gh", "api", "--method", method,
               f"repos/{os.environ['GITHUB_REPOSITORY']}/{endpoint}"]
    if payload is not None:
        command += ["--input", "-"]
    result = subprocess.run(command, input=None if payload is None else json.dumps(payload),
                            capture_output=True, text=True, encoding="utf-8", check=False)
    if result.returncode:
        raise ValueError(f"GitHub refused {method} {endpoint}: {result.stderr.strip()}")
    return json.loads(result.stdout)


def version_key(tag):
    match = TAG.fullmatch(tag)
    if not match:
        raise ValueError(f"{tag} is not a vX.Y.Z tag.")
    return tuple(int(part) for part in match.groups())


def installer_of(release):
    """URL and SHA-256 of the installer of a published release."""
    tag = release.get("tag_name", "")
    version_key(tag)
    if release.get("draft") or release.get("prerelease"):
        raise ValueError(f"{tag} is not a published release.")
    name = f"Bloodborne-Legendary-Run-{tag[1:]}-windows-setup.exe"
    found = [asset for asset in release.get("assets", [])
             if asset.get("name") == name and asset.get("state") == "uploaded"]
    if len(found) != 1:
        raise MissingInstaller(f"{tag} does not carry exactly one {name}.")
    digest = DIGEST.fullmatch(found[0].get("digest") or "")
    if not digest:
        raise MissingInstaller(f"GitHub publishes no SHA-256 digest for {name}.")
    return found[0]["browser_download_url"], digest.group(1)


def release_installer(tag):
    for attempt in range(1, INSTALLER_ATTEMPTS + 1):
        try:
            return installer_of(github("GET", f"releases/tags/{tag}"))
        except MissingInstaller:
            if attempt == INSTALLER_ATTEMPTS:
                raise
            time.sleep(INSTALLER_RETRY_SECONDS)


def bumped(manifest, tag, url, digest):
    """The manifest pointed at the release, or None if it already holds a version as new."""
    if version_key(f"v{manifest['version']}") >= version_key(tag):
        return None
    version = tag[1:]
    followed = manifest["autoupdate"]["architecture"][ARCHITECTURE]["url"]
    if url != followed.replace("$version", version):
        raise ValueError(f"The installer is not where the manifest expects it: {url}.")
    result = copy.deepcopy(manifest)
    result["version"] = version
    result["architecture"][ARCHITECTURE].update(url=url, hash=digest)
    return result


def render(manifest):
    return json.dumps(manifest, indent=4, ensure_ascii=False) + "\n"


def bump(tag, is_dry_run):
    url, digest = release_installer(tag)
    current = github("GET", f"contents/{MANIFEST}?ref={BRANCH}")
    manifest = json.loads(base64.b64decode(current["content"]).decode("utf-8"))
    result = bumped(manifest, tag, url, digest)
    if result is None:
        print(f"{MANIFEST} already holds {manifest['version']}: nothing to bump.")
        return
    if is_dry_run:
        print(render(result), end="")
        return
    github("PUT", f"contents/{MANIFEST}", {
        "message": f"chore: relever le manifeste Scoop en {result['version']}",
        "content": base64.b64encode(render(result).encode("utf-8")).decode("ascii"),
        "sha": current["sha"], "branch": BRANCH})
    print(f"{MANIFEST} bumped to {result['version']} ({digest}).")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tag", help="tag of a published release, vX.Y.Z")
    parser.add_argument("--dry-run", action="store_true", help="print, write nothing")
    args = parser.parse_args(argv)
    try:
        bump(args.tag, args.dry_run)
        return 0
    except (KeyError, ValueError) as error:
        print(f"Scoop manifest not bumped: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
