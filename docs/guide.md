# Switcheroo user guide

[Getting started and permissions](getting-started.md) · [Profiles](#profiles-and-window-reuse) · [Rules](#rules) · [History](#history) · [Updates](#updates)

## Profiles and window reuse

Switcheroo reads the names in Safari's File menu. Make changes in Safari → Settings → Profiles, then click **Refresh** in Switcheroo. The colored initials are Switcheroo's own. After renaming or rearranging profiles, use **Reset pairing**, review rules that use old names and send a page from each regular profile again.

| What you see | What it means |
| --- | --- |
| Window found | Switcheroo recognized a visible window from its toolbar or sidebar. It can reuse that window. |
| Extension paired | The extension confirmed a profile identifier. Switcheroo can also ask that profile to open a tab. |
| Enabled in Safari | Safari recognizes the extension. Check the individual profiles in Safari if a toolbar action is missing. |

Turn on **Reuse matching Safari windows** to open links in new tabs. If a new window appears instead, bring the intended window forward, expand its sidebar or show the toolbar, and refresh. Try the extension button from a normal webpage in that window. Only a verified match is reused. Minimized windows, some Tab Groups and localized sidebar labels can prevent detection. With multiple windows in one profile, you cannot target a particular group. Private Browsing opens a fresh window.

From Safari, use the toolbar button or **⌘⌥S** to reopen the current page elsewhere. Right-click a link to send it to the picker. **Move Tab to Another Profile** requests closure of the original after delivery is confirmed. Pinned tabs stay open. Only the URL transfers. Save unsent form edits first.

### Picker and preview

Use **↑** and **↓** then **Return**, or press **1–9**. **⌘C** copies the link in the small picker. **Space** opens a preview and **⌘P** toggles it. Use **⌘1–9** to send the current preview URL to a profile. **Escape** dismisses the link. Additional links wait in order.

Preview loads the website in a separate temporary WebKit session. The site receives a request, and your Safari logins don't carry over. Avoid previewing one-time links. For more contrast, choose **General → Appearance → Solid**. **Clear** is the most transparent. **Regular** is the default. macOS Reduce Transparency forces Solid.

## Rules

Start with a suggestion. In **Rules**, enter a domain like `example.org`, choose **Suggest profile**, choose a profile and click **Add rule**. Try a matching link from another app. You should see that profile highlighted. You can still pick another one.

- **Always ask** keeps the picker open. Put exceptions above broader rules using the up arrow.
- **Suggest profile** highlights your choice and waits.
- **Open in profile** goes straight to that profile, even in Picker first.
- **Preview** loads a matching link in the temporary browser. Adding a Preview rule in Settings selects Automatic mode.

All filled-in conditions must match. The first matching rule wins. Specify a domain, a source app ID, or both. The optional path narrows the match.

| Filter | Example | Matches |
| --- | --- | --- |
| Domain | `example.org` | The exact host, without subdomains |
| Domain | `*.example.org` | Subdomains only. Add a second rule for the bare domain. |
| Path prefix | `/team/` | Paths starting with that case-sensitive prefix |
| Source app ID | `com.apple.mail` | Only links that macOS identifies as coming from Mail |

When macOS omits the source, app-specific rules won't match. A missing destination profile causes the picker to ask. To change a rule in Settings, delete it and add its replacement, then move it into position.

**Picker first** asks about unmatched links. **Preview first** previews unmatched links. **Automatic** allows explicit Preview rules and asks about unmatched links. A Preview rule outside Automatic mode asks instead. Hold **Option** when clicking a link to bypass rules. The built-in test link, history, clipboard and Safari extension also ask directly. Common login and reset links bypass automatic actions as a precaution. This check cannot recognize every sensitive URL.

### Terminal and local AI agents

Use **Rules → Copy help command** to get the executable path. An agent with local shell access can list profiles, propose edits with `--dry-run` and use `rules test` without loading a page. Ask it to show proposed rules before saving. Avoid putting tokens or private links in shell history. See the [CLI examples](../readme.md#manage-rules-from-terminal-or-an-ai-agent).

## History

History starts **Off**. Choose **24 hours**, **7 days** or **30 days** to keep up to 500 links locally. This includes full URLs, times, sending apps and outcomes. History covers links handled by Switcheroo only. Private destinations and recognized sensitive links are skipped.

- Open **History** and start typing. Results narrow with each character. Combine terms such as `mail work` to match across a URL, app name, bundle ID, profile or outcome. Press **⌘F** to focus search and **Escape** to clear it.
- Use a row's buttons to reopen the link in the picker, copy it, start a rule from the host and app, or delete the entry.
- Enter comma-separated domains such as `example.org, example.net` to remove existing entries and exclude future links, including subdomains. Removing an exclusion won't restore old entries.
- Three consecutive matching manual choices for a host and source can suggest a profile. Saved rules take precedence. **Clear history…** clears the entire history, including results hidden by search. Turning history off also removes all entries and learned suggestions. Your saved rules remain.

## Updates

Open **Check for Updates…** in Settings or the menu bar. Switcheroo checks published GitHub releases daily while running unless you turn off **General → Automatically check for updates**. Checks contact GitHub without sending links, profile names, history or rules. You choose whether to install an offered update.

A 2.0.0 beta can receive later 2.0.0 betas and the stable release. Stable versions only receive stable updates. Keep the app in Applications and quit extra copies before updating. If a download fails, retry later or download the ZIP directly from [GitHub Releases](https://github.com/cdevroe/switcheroo/releases). If verification fails, keep your working copy and [report the problem](https://github.com/cdevroe/switcheroo/issues) with the version shown in Settings and your macOS version. Remove private links and profile names from reports.
