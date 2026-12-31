<picture>
  <source media="(prefers-color-scheme: dark)" srcset="Artwork/Switcheroo-dark.png">
  <img alt="Switcheroo" src="Artwork/Switcheroo.png" width="80" height="80">
</picture>

# Switcheroo

Choose which Safari profile gets a link from Mail, Slack, Messages, or another Mac app. Press Space to read a page in a temporary window. Press Escape to dismiss it.

This branch contains the **1.3.0 development build**, modified December 31, 2026. It replaces the pinned-tab setup with Safari menu discovery and an optional Safari Web Extension. The original project and these changes are distributed under [GPL v3](LICENSE).

## Set up

1. Use macOS 14 or later with at least two Safari profiles. Open Switcheroo from Applications. Its menu bar icon opens settings, history, or a link from the clipboard.
2. Click **Open Privacy & Security…** in Switcheroo. On macOS 27.3 or later, Switcheroo requests control of Safari only and opens **System & App Protection Override**.
   - If Switcheroo is missing, click **+** and select **Switcheroo** under **Recently Requested**. You can also use **Choose App…** and select Switcheroo in Applications. Click **Choose Apps** to limit access to Safari.
   - If Switcheroo is already listed, double-click its row to see the apps it can control.
   - If Safari is missing, click the second **+**, select **Safari** from Applications and click **Add**. Authenticate in System Settings when prompted.
   - Next to Safari, keep **Ask First** for temporary approval or choose **Always** for ongoing use. Click **Done**. Switcheroo checks for approval for two minutes and tries again when you return. Click **Check again** to request a fresh menu read. If macOS prompts, approve control of Safari.
   - On macOS 27.0–27.2, look for **Device Control and Data Access**. On older systems, look for **Accessibility**. Enable Switcheroo there. Earlier macOS versions offer broader access than the Safari-only option in 27.3.
3. Click **Try a link** and choose a profile. The first time Switcheroo needs to control a Safari window, macOS may ask separately for **Automation**. Allow Safari. If previously denied, click **Open Automation…**, expand Switcheroo, enable Safari, and try that profile again. Confirm that example.com lands in the expected window.
4. **Optional.** To send tabs and links from within Safari, click **Safari Extensions…** in Switcheroo. The extension uses tabs, context menus and native messaging. It does not inject page scripts.
   - In Safari → Settings → Extensions, click the checkbox beside **Switcheroo** with your mouse or trackpad. Selecting the name only shows details. Safari can reject clicks made by automation.
   - Check the **Profiles** section of the extension details. If a regular profile is missing, click **Manage Profiles…**, select the profile and check **Switcheroo** in its **Extensions** tab. Use the main Extensions pane for the default profile.
   - To check the extension, open example.com in Safari and click the Switcheroo toolbar button. The picker should show Safari as the source. If Safari asks for website access, you can allow just the test site for one day. When upgrading from a version signed by a different developer, macOS may request permission to use the previous extension’s data.
5. Choose Switcheroo as your default web browser in System Settings → Desktop & Dock when ready. Some apps open links directly or use an embedded browser and bypass this setting.

To test **Reuse matching Safari windows**, use **Try a link** twice with the same profile. The second link should open in a new tab in the same window. **Window found** means Switcheroo identified a visible Safari window. **Extension paired** means the extension confirmed its profile identifier. The picker can reuse a verified window even if the extension is off.

Upgrading from 1.2 does not modify the old profile settings or close old pinned tabs. Verify routing before removing your own pins. Switching signing teams can require macOS to ask for access again.

## Using the picker

- Under **Settings → General → Appearance**, choose **Clear** for more transparency, **Regular** for the default glass, or **Solid** for an opaque background. macOS Reduce Transparency overrides this setting with Solid. Use **Try a link** to compare them.
- Use ↑ and ↓ with Return, or 1–9, to open a link. Hold Option when opening the original link to bypass automatic actions. Incoming links wait in order.
- Space opens a separate, nonpersistent WebKit session. Use ⌘P to toggle it, ⌘1–9 to open the current preview URL, and Escape to dismiss. ⌘C copies the link in the compact picker. A preview contacts the website and does not inherit Safari logins.
- **Picker first** waits for a choice unless a routing rule opens or suggests a profile. **Preview first** previews unmatched links. **Automatic** previews links matched by Preview rules. Adding a Preview rule selects Automatic.
- **Rules** match a domain, case-sensitive URL path prefix and/or source app bundle ID. Use an exact host such as github.com, or *.example.org for subdomains. /organization/ matches paths beginning with that prefix. The first matching rule wins. When macOS does not report the source app, app-specific rules cannot match.
- **History** is off by default. If enabled, up to 500 URLs, times, source apps and outcomes are kept in local preferences for 1, 7 or 30 days. Exclusions include subdomains. Three consistent manual choices for the same host and source produce a suggestion. Turning history off clears it.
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

For local testing with Developer ID, sign both targets with the hardened runtime and secure timestamps. Submit the zipped app to Apple with `xcrun notarytool submit`, wait for acceptance, then run `xcrun stapler staple` on the app before installing it. Verify that the notarization log includes both the app and the embedded extension. Launch the installed copy and check Safari → Settings → Extensions. A listing in `pluginkit` alone does not confirm that Safari offers the extension.

Run the fast checks from the repository root with Swift and Node.js 20 or later.

```sh
swiftc Switcheroo/Bridge.swift Switcheroo/Routing.swift Tests/main.swift -o /tmp/SwitcherooRoutingTests
/tmp/SwitcherooRoutingTests
swiftc -parse-as-library Switcheroo/{Bridge,Routing,RulesCLI}.swift Tests/RulesCLITests.swift -o /tmp/SwitcherooRulesTests
/tmp/SwitcherooRulesTests
swiftc -target "$(uname -m)-apple-macosx14.0" -parse-as-library Switcheroo/{AppDelegate,Bridge,FloatingPanel,KeyDownListener,Preview,ProfilePickerView,Routing,RulesCLI,SafariRouter,SettingsView}.swift Tests/ExtensionStatus.swift -o /tmp/SwitcherooStatusTests
/tmp/SwitcherooStatusTests
node --test Tests/extension.test.js
```

The extension status test simulates a background reply during a UI event. To check the fix in the app, click **Try a link**, switch to another app, then click **Preview** directly in the floating picker. Verify that example.com loads and you can hide and reopen the preview.

The JavaScript tests use a simulated Safari API. Before shipping, test with two actual profiles. Check a cold Safari launch, a closed profile, a second link after pairing, multiple windows, pinned tabs and Tab Groups, permission denial, canceled moves and a renamed profile. Verify that links never go to the last-used profile silently. Check that manual links from two apps have the expected sender and that one-time links wait for a choice.

## Contributors

- [Zhenyi Tan](https://andadinosaur.com) - [donate](https://andadinosaur.com/tip-jar)
- [Colin Devroe](https://cdevroe.com) - [donate](https://cdevroe.com/donate)

## Contributing

Report reproducible problems and feature ideas in [GitHub Issues](https://github.com/cdevroe/switcheroo/issues). Include macOS and Safari versions and redact private links and profile names.

## Version history

**1.3.0 — development**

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
