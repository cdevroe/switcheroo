# Releasing Switcheroo

A GitHub release is the update channel. Each published release carries its own signed Sparkle feed and the exact ZIP that it describes. There is no separate web server or feed branch. Keep the previous releases available.

## Version checklist

- Set both targets' marketing versions and the extension manifest to the numeric version, for example `2.0.0`. In Switcheroo/Info.plist set `SwitcherooBeta` to the beta number, or **0** for stable.
- Increment both targets' numeric build numbers on **every** release. Beta 1 is 2001. Beta 2 could be 2002. The final build must exceed every beta build. Sparkle compares build numbers.
- Use GitHub tags exactly like `2.0.0-beta.2` for a prerelease or `2.0.0` for stable, without a leading v. Add `releases/<tag>.md` with absolute links. This is the source for both GitHub and the embedded HTML notes.
- Commit and review the source, run the [checks](../readme.md#development), and verify help links resolve on main before publishing. Use the same Developer ID team, bundle identifiers and Sparkle signing key as the previous version. Back up the signing key in secure storage. Never commit credentials or the private key.

## Build, sign and notarize

Use a Mac with Xcode, Python 3, the GitHub CLI and the release signing identities. Set TEAM and IDENTITY for Developer ID signing. Set NOTARY_PROFILE to an existing notarytool Keychain profile. The Sparkle tools use the Keychain account `com.andadinosaur.Switcheroo`. Only the initial release needs key generation. Do not create a replacement if you lose access to the original key.

From the repository root, use a fresh staging directory.

```sh
set -e
work=$(mktemp -d)
xcodebuild -project Switcheroo.xcodeproj -scheme Switcheroo -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath "$work/DD" \
  -disableAutomaticPackageResolution DEVELOPMENT_TEAM="$TEAM" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
  ONLY_ACTIVE_ARCH=NO 'ARCHS=arm64 x86_64' OTHER_CODE_SIGN_FLAGS=--timestamp \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO install DSTROOT="$work/stage" SKIP_INSTALL=NO
app="$work/stage/Applications/Switcheroo.app"
sparkle="$work/DD/SourcePackages/artifacts/sparkle/Sparkle"
scripts/sign-release.sh "$app" "$IDENTITY"
ditto -c -k --sequesterRsrc --keepParent "$app" "$work/submission.zip"
xcrun notarytool submit "$work/submission.zip" --keychain-profile "$NOTARY_PROFILE" --wait
```

Continue only when Apple reports **Accepted**. Review the notarization log on failure, including the nested Sparkle helpers. Never ship the submission archive.

```sh
xcrun stapler staple "$app"
scripts/package-release.py "$app" "$sparkle" "$work/release"
(cd "$work/release" && shasum -a 256 -c SHA256SUMS.txt)
ditto -x -k "$work"/release/Switcheroo-*.zip "$work/verify"
codesign --verify --deep --strict "$work/verify/Switcheroo.app"
xcrun stapler validate "$work/verify/Switcheroo.app"
spctl --assess --type execute -vv "$work/verify/Switcheroo.app"
```

The packaging script sends the release Markdown to GitHub's Markdown API, embeds the rendered HTML in appcast.xml and signs the ZIP and feed locally. It verifies both signatures. Review the generated notes, version and download URL. If anything changes, package again into a **new** directory and replace all three draft assets together. Editing the GitHub description alone does not change the signed update notes.

## Draft and review

Set TAG to the exact version tag and TITLE to its human-readable name. For a beta use the following command. Omit `--prerelease` for stable. Pin the target to the commit used for the build.

```sh
gh release create "$TAG" --repo cdevroe/switcheroo --target "$(git rev-parse HEAD)" \
  --draft --prerelease --title "$TITLE" --notes-file "releases/$TAG.md" \
  "$work/release/Switcheroo-$TAG.zip" "$work/release/appcast.xml" "$work/release/SHA256SUMS.txt"
```

Download the draft assets and compare their hashes with the local originals. Check the ZIP on a test Mac, including Safari permissions. Review the PR, merge it and publish the draft only when ready.

## Update behavior

Each check queries the newest 100 GitHub releases without credentials. Drafts are ignored. A release needs both `Switcheroo-<tag>.zip` and `appcast.xml`. Beta clients consider higher beta numbers for the same numeric version and prefer the final or newer stable releases. Stable clients ignore all prereleases. The signed feed binds the update to the app's bundle identifier. Sparkle validates the download before extraction.

After publication, test **Check for Updates…** from a previous build on a test machine. Confirm the notes and offered build, install, relaunch and check Safari extension settings. Check again to verify the installed build is current. A draft cannot exercise GitHub's public download path. Don't publish a dummy version just to test the updater.
