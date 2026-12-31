#!/usr/bin/env python3
"""Prepare a fresh set of GitHub assets from a stapled Switcheroo.app."""
import argparse
import base64
import hashlib
import html
import plistlib
import re
import shutil
import subprocess
import tempfile
from email.utils import formatdate
from pathlib import Path

REPO = "cdevroe/switcheroo"
ACCOUNT = "com.andadinosaur.Switcheroo"
ROOT = Path(__file__).resolve().parents[1]


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def run(*args):
    subprocess.run(args, check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("app", "sparkle", "destination"):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    app, sparkle, dest = (p.resolve() for p in (args.app, args.sparkle, args.destination))
    info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
    version, beta = info["CFBundleShortVersionString"], info["SwitcherooBeta"]
    build = info["CFBundleVersion"]
    if (not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version) or not build.isdecimal()
            or type(beta) is not int or beta < 0 or app.name != "Switcheroo.app"
            or info["CFBundleIdentifier"] != ACCOUNT):
        raise ValueError("Check the release version, build and bundle identity.")
    tag = version + (f"-beta.{beta}" if beta else "")
    display = version + (f" beta {beta}" if beta else "")
    notes = ROOT / "releases" / f"{tag}.md"
    run("codesign", "--verify", "--strict", "--deep", app)
    run("xcrun", "stapler", "validate", app)
    run("spctl", "--assess", "--type", "execute", app)
    if output(sparkle / "bin/generate_keys", "--account", ACCOUNT, "-p") != info["SUPublicEDKey"]:
        raise ValueError("Keychain key does not match the update key in this build.")
    # Only submit the release notes to GitHub's Markdown renderer.
    rendered = output("gh", "api", "markdown", "-f", "mode=gfm", "-f", f"context={REPO}",
                      "-f", "text=" + notes.read_text())
    if not rendered or "]]>" in rendered or "<script" in rendered.lower():
        raise ValueError("Review the rendered release notes.")
    dest.mkdir(parents=True, exist_ok=False)
    archive = dest / f"Switcheroo-{tag}.zip"
    with tempfile.TemporaryDirectory() as tmp:
        shutil.copyfile(ROOT / "LICENSE", Path(tmp) / "LICENSE")
        shutil.copyfile(sparkle / "LICENSE", Path(tmp) / "Sparkle-LICENSE.txt")
        run("ditto", app, Path(tmp) / app.name)
        run("ditto", "-c", "-k", "--sequesterRsrc", tmp, archive)
    sign = [sparkle / "bin/sign_update", "--account", ACCOUNT]
    signature = output(*sign, "-p", archive)
    if len(base64.b64decode(signature, validate=True)) != 64:
        raise ValueError("Unexpected signature format.")
    run(*sign, "--verify", archive, signature)
    feed = dest / "appcast.xml"
    url = f"https://github.com/{REPO}/releases/download/{tag}/{archive.name}"
    feed.write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Switcheroo</title>
    <sparkle:bundleIdentifier>{ACCOUNT}</sparkle:bundleIdentifier>
    <item>
      <title>Switcheroo {display}</title>
      <pubDate>{formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{display}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{html.escape(info["LSMinimumSystemVersion"])}</sparkle:minimumSystemVersion>
      <description><![CDATA[{rendered}]]></description>
      <enclosure url="{url}" length="{archive.stat().st_size}" type="application/octet-stream" sparkle:edSignature="{signature}"/>
    </item>
  </channel>
</rss>
''')
    run(*sign, feed)
    run(*sign, "--verify", feed)
    (dest / "SHA256SUMS.txt").write_text("".join(
        f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.name}\n" for p in (archive, feed)))
    print(f"Prepared {tag} (build {build}) in {dest}")


if __name__ == "__main__":
    main()
