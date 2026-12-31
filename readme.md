<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Artwork/Switcheroo-dark.png">
  <img alt="Switcheroo" src="Artwork/Switcheroo.png" width="80" height="80">
</picture>

# Switcheroo

Choose which Safari profile opens a link from Mail, Slack, Messages, or another Mac app.

**Switcheroo 2.0 is in public beta.** Version 1.2.0 is the latest stable release.

| Download | Profile setup | Help |
| --- | --- | --- |
| [Stable 1.2.0 (ZIP)](https://github.com/cdevroe/switcheroo/releases/download/1.2.0/Switcheroo120.zip) | Keep a pinned tab in each profile | [1.2.0 instructions](https://github.com/cdevroe/switcheroo/blob/1.2.0/readme.md#instructions) |
| [2.0.0 beta 1 (ZIP)](https://github.com/cdevroe/switcheroo/releases/download/2.0.0-beta.1/Switcheroo-2.0.0-beta.1.zip) | Discover profiles automatically | [Getting Started](docs/getting-started.md) · [User Guide](docs/guide.md) · [Release notes](releases/2.0.0-beta.1.md) |

The beta checks GitHub daily while running and offers later 2.0.0 betas and the final 2.0.0 release. You choose when to install. Use **Check for Updates…** in the menu bar or Settings to check manually. See [Updates](docs/guide.md#updates) for details.

## Set up the 2.0 beta

Use macOS 14 or later on an Intel or Apple silicon Mac with at least two Safari profiles. Quit any older copy, unzip the beta and move Switcheroo to Applications. Follow [Getting Started](docs/getting-started.md) to approve Safari control, test a link, enable the optional extension and set the default browser. If you're upgrading from 1.2.0, keep your pinned tabs until you've tested the beta.

## Using the picker

- Under **Settings → General → Appearance**, choose **Clear** for more transparency, **Regular** for the default glass, or **Solid** for an opaque background. macOS Reduce Transparency overrides this setting with Solid. Use **Try a link** to compare them.
- Use ↑ and ↓ with Return, or 1–9, to open a link. Hold Option when opening the original link to bypass automatic actions. Incoming links wait in order.
- Space opens a separate, nonpersistent WebKit session. Use ⌘P to toggle it, ⌘1–9 to open the current preview URL, and Escape to dismiss. ⌘C copies the link in the compact picker. A preview contacts the website and does not inherit Safari logins.
- **Picker first** waits for a choice unless a routing rule opens or suggests a profile. **Preview first** previews unmatched links. **Automatic** previews links matched by Preview rules. Adding a Preview rule selects Automatic.
- **Rules** match a domain, case-sensitive URL path prefix and/or source app bundle ID. Use an exact host such as github.com, or *.example.org for subdomains. /organization/ matches paths beginning with that prefix. The first matching rule wins. When macOS does not report the source app, app-specific rules cannot match.
- **History** is off by default. Search as you type across links, apps, outcomes and profiles. Combine words to narrow results. If enabled, up to 500 URLs, times, source apps and outcomes are kept in local preferences for 1, 7 or 30 days. Exclusions include subdomains. Three consistent manual choices for the same host and source produce a suggestion. Turning history off clears it.
- In Safari use the toolbar button or ⌘⌥S to reopen a page in another profile. Right-click a link to send it to the picker. **Move Tab to Another Profile** on the page requests closure of the original after confirmation. Pinned tabs stay open. Moving transfers the URL only. Unsaved edits and page state cannot transfer.

## Manage rules from Terminal or an AI agent

An agent with local shell access can use the CLI built into the Mac app. No MCP server or background service is required. In **Settings → Rules**, click **Copy help command** for the installed app's full path. Open Switcheroo and click **Refresh** in General after changing Safari profiles. The CLI uses the last successful scan of regular profile names.

For an app installed in Applications, try these commands in a shell. Replace Work with a name from `profiles`.

```sh
switcheroo() { /Applications/Switcheroo.app/Contents/MacOS/Switcheroo "$@"; }
switcheroo profiles
switcheroo rules list
switcheroo rules add --domain example.org --action suggest --profile Work --dry-run
switcheroo rules add --domain example.org --action suggest --profile Work
switcheroo rules test https://example.org/news/ --app com.apple.mail
switcheroo rules --help
```

For agents running in separate shells, pass the full executable path or save this launcher as `switcheroo` in a directory on your PATH and make it executable. A symlink to the app binary can cause macOS to use a different preferences domain.

```sh
#!/bin/sh
if [ "$#" -eq 0 ]; then set -- --help; fi
exec /Applications/Switcheroo.app/Contents/MacOS/Switcheroo "$@"
```

Commands return JSON. Use `rules list` to find a rule's UUID, then `rules update UUID --profile NAME`, `rules move UUID 1` or `rules remove UUID`. All edits accept `--dry-run` and return the proposed list. An identical add is safe to repeat. Conflicting actions on the same filters require an update. Saved changes appear in Settings.

Use `--domain`, `--app` or both, optionally with `--path /prefix/`. Quote wildcards like `'*.example.org'` and add a separate rule for the bare domain. Start with `suggest` to highlight a profile and wait for a choice. `open` can send a link immediately, even in Picker first. `ask` always shows the picker. To add a `preview` rule from the CLI, first set the app to Automatic.

`rules test` simulates an incoming link without contacting the site, opening Safari or consulting history. Use example URLs, since shells can retain arguments. A local agent can read rule filters and profile names, and can change future routing. Review proposed changes before allowing it to save.

## How routing works

Switcheroo reads the File menu using macOS Accessibility. It uses the visible profile names and its own colored initials. It requires no Safari database access or Full Disk Access. It can start Safari for discovery. If discovery fails, the picker can still preview, copy, or explicitly let Safari choose.

When window reuse is on, Switcheroo looks for the chosen profile in Safari’s toolbar or the built-in default group at the top of its sidebar. It raises a matching window, verifies the profile and window identity again, and asks Safari to create a new tab there. It never matches a profile from a website title. This path does not require extension access to websites.

The extension can pair when you send a page from the Safari toolbar. Switcheroo checks that the handoff is fresh, Safari still has the same profile window selected and the active URL matches. It saves the profile name and Safari’s profile UUID. It skips ambiguous or conflicting pairings.

If Switcheroo cannot verify a window directly, it can ask a previously paired extension to open the tab. The app sends only a request ID to extension instances. The native handler checks the Safari-supplied profile UUID before releasing a URL. If the extension claims the request without confirming delivery, check Safari before retrying.

When no match is available, Switcheroo presses the corresponding New Window command. It compares Safari window IDs before and after and sends the URL as an Apple event parameter. With the extension and reuse enabled, it briefly puts a random identifier on the new blank page to try pairing the name with the extension’s Safari profile UUID. The same tab then loads the requested URL. No tab has to stay open. Pending extension messages use the local app group, expire after five minutes and are cleaned on startup and periodically while running.

### Current limitations

- Safari has no public API for opening a URL by profile name. Menu layout, localization, simultaneous window creation, extension suspension, website access and Safari changes can affect routing. Test on your Mac before enabling automatic rules. Reset pairing after renaming or rearranging profiles and review rules if names change.
- Minimized windows and windows without an identifiable profile control may require a new window. The sidebar currently recognizes English default group labels. Safari can change the identifiers on its toolbar controls between versions. Existing-window reuse chooses a normal window in the matching profile. It does not select a specific Tab Group. Private Browsing, when available, always opens a fresh window. A move that cannot be confirmed leaves the original open.
- Safari may restrict extension access on some pages. If the toolbar command does nothing, check that Switcheroo is enabled for that profile and allowed on the page.
- Private destinations skip history. Common login and reset URLs bypass automatic routing, preview and history using a heuristic. Other URLs may also contain secrets. Keep history and automatic previews off for sensitive workflows.
- Liquid Glass is used on macOS 26 and later, with a material background on older releases.

## Development

Edit [Switcheroo.icon](Switcheroo/Switcheroo.icon) in Icon Composer. Its two SVG layers share one glass group. Export the Default macOS appearance at 128 pixels for `Extension/Resources/icon.png` and Default and Dark at 160 pixels for the README. Xcode generates the app’s fallback icon for earlier macOS releases.

Use Xcode with the macOS 27.3 SDK or newer. Open Switcheroo.xcodeproj, choose a signing team for both targets and select the Switcheroo scheme. The application and extension need the same team-prefixed app group. If you change identifiers, keep the extension identifier equal to the app identifier followed by .Extension.

The app uses [Sparkle](https://sparkle-project.org/) for signed updates. Xcode resolves its pinned Swift package. See [Releasing Switcheroo](docs/releasing.md) for Developer ID signing, notarization, release notes, packaging and draft releases.

Run the fast checks from the repository root with Swift and Node.js 20 or later.

```sh
swiftc Switcheroo/Bridge.swift Switcheroo/Routing.swift Tests/main.swift -o /tmp/SwitcherooRoutingTests
/tmp/SwitcherooRoutingTests
swiftc -parse-as-library Switcheroo/{Bridge,Routing,RulesCLI}.swift Tests/RulesCLITests.swift -o /tmp/SwitcherooRulesTests
/tmp/SwitcherooRulesTests
work=$(mktemp -d)
xcodebuild -project Switcheroo.xcodeproj -scheme Switcheroo -derivedDataPath "$work" -resolvePackageDependencies
framework="$work/SourcePackages/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64"
flags=(-target "$(uname -m)-apple-macosx14.0" -parse-as-library -F "$framework" -Xlinker -rpath -Xlinker "$framework")
swiftc "${flags[@]}" Switcheroo/Updates.swift Tests/ReleaseTests.swift -o "$work/ReleaseTests"
"$work/ReleaseTests"
swiftc "${flags[@]}" Switcheroo/{AppDelegate,Bridge,FloatingPanel,KeyDownListener,Preview,ProfilePickerView,Routing,RulesCLI,SafariRouter,SettingsView,Updates}.swift Tests/ExtensionStatus.swift -o "$work/StatusTests"
"$work/StatusTests"
node --test Tests/extension.test.js
```

The extension status test simulates a background reply during a UI event. To check the fix in the app, click **Try a link**, switch to another app, then click **Preview** directly in the floating picker. Verify that example.com loads and you can hide and reopen the preview.

The JavaScript tests use a simulated Safari API. Before shipping, test with two actual profiles. Check a cold Safari launch, a closed profile, a second link after pairing, multiple windows, pinned tabs and Tab Groups, permission denial, canceled moves and a renamed profile. Verify that links never go to the last-used profile silently. Check that manual links from two apps have the expected sender and that one-time links wait for a choice.

## License

Switcheroo is distributed under [GPL v3](LICENSE).

## Contributors

- [Zhenyi Tan](https://andadinosaur.com) - [donate](https://andadinosaur.com/tip-jar)
- [Colin Devroe](https://cdevroe.com) - [donate](https://cdevroe.com/donate)

## Contributing

Report reproducible problems and feature ideas in [GitHub Issues](https://github.com/cdevroe/switcheroo/issues). Include macOS and Safari versions and redact private links and profile names.

## Version history

**2.0.0 beta 1**

- Live history search, in-app help links and signed updates from GitHub Releases

- Safari menu discovery and optional extension pairing
- Clear, Regular and Solid picker backgrounds, temporary previews and queued links
- Local CLI for listing profiles, editing rules and testing matches
- Rules, opt-in local history, profile suggestions and guarded tab moves

**1.2.0 - July 19, 2025**
- Updated Profile picker UI
- Switch to Profile feature

**1.0.1 - November 13, 2024**

- A macOS app icon
- A few fixes related to macOS Sequoia

**1.0 - March 19, 2024**

- Initial release
- Allows you to manually set up Safari Profiles
- Can be set as default browser
