# Getting started with Switcheroo

Switcheroo lives in the menu bar. When you click a web link in an app like Mail or Messages, it lets you choose which Safari profile opens it. You can test everything before changing your default browser.

## Install the app

1. Download **Switcheroo-2.0.0-beta.1.zip** from the [beta release](https://github.com/cdevroe/switcheroo/releases/tag/2.0.0-beta.1). The ZIP includes the Safari extension. The XML and checksum files are for updates and verification.
2. Expand the ZIP, quit any older copy of Switcheroo, and drag **Switcheroo.app** into **Applications**. Open it there. Keep one installed copy so macOS sends links to the right version.
3. Use macOS 14 or newer on an Intel or Apple silicon Mac. In **Safari → Settings → Profiles**, create at least two profiles with distinct names. Open a window in each for the first test. No setup tabs are required.

If you used Switcheroo 1.x, leave your old tabs in place until you've tested the new setup. You can then close or unpin them yourself. Switching signing teams may cause macOS to ask for permissions again.

## Let Switcheroo find your profiles

In Switcheroo, open **General → Safari profiles → Open Privacy & Security…**. The name of the pane depends on your macOS version.

### macOS 27.3 or later

1. In **System Settings → Privacy & Security → System & App Protection Override**, find Switcheroo. If it's already listed, double-click it and skip to step 3.
2. Click **+**. Select Switcheroo under **Recently Requested**, or use **Choose App…** to select it in Applications. Choose **Choose Apps** to limit access to Safari.
3. If Safari isn't listed under Switcheroo, click the second **+**, select **Safari** in Applications and click **Add**. Authenticate in System Settings if asked.
4. Choose **Always** next to Safari for ongoing access, or leave **Ask First** to approve requests individually. Click **Done**. You can leave every other app excluded.
5. Return to Switcheroo and click **Check again**. If a prompt appears, allow control of Safari. Switcheroo also checks automatically for two minutes.

### macOS 27.0 through 27.2

In **Privacy & Security → Device Control and Data Access**, enable Switcheroo. Use **+** to select it from Applications if necessary.

### macOS 14 through 26

In **Privacy & Security → Accessibility**, enable Switcheroo. Use **+** to select it from Applications if necessary. This grants broader control than the Safari-only option on newer systems. Only enable it if you trust the app.

Switcheroo uses this access to read Safari's profile menu and identify matching windows. It doesn't need Full Disk Access or access to Safari's profile database. You can revoke access in the same pane.

## Test opening a link and approve Automation

1. Click **Try a link** in General. Select one of your profiles. Confirm that example.com appears in that Safari profile.
2. macOS may ask separately whether Switcheroo can control Safari. Approve **Safari**. If you previously denied it, click **Open Automation…** or open **System Settings → Privacy & Security → Automation**. Expand **Switcheroo** and enable **Safari**. If the entry is missing, try opening a link first so macOS can register the request.
3. With **Reuse matching Safari windows** on, try a second link in the same profile. Check that Safari added a tab to the existing window. See [window reuse](guide.md#profiles-and-window-reuse) if a separate window appears.

## Enable the optional extension

Use the extension to send a page or link from inside Safari to another profile. Basic routing from other apps works without it.

1. Click **Safari Extensions…** in Switcheroo or open **Safari → Settings → Extensions**. Click the checkbox beside Switcheroo yourself. Selecting its name only shows details.
2. Review **Profiles**. If one is missing, use **Manage Profiles…**, select the profile, open **Extensions** and enable Switcheroo. Use the main Extensions pane for the default profile. Repeat for each regular profile you want to use.
3. Open example.com in that profile and click the Switcheroo toolbar button. The picker should show Safari as the source. If Safari asks for website access, you can allow just the test site. When upgrading, macOS may also ask about the previous extension's data.

The extension uses tab URLs, context menus and native messaging. It does not inject scripts into webpages. Switcheroo won't pair private windows. If a toolbar command stops working after upgrading, recheck the extension checkbox and profile list.

## Start using it

Click **Default browser…** in Switcheroo or go to **System Settings → Desktop & Dock → Default web browser** and choose Switcheroo. Try a link from Messages. You can return to Safari in the same menu at any time. Apps that use their own browser may bypass this setting.

Press **Space** for a temporary preview, **1–9** to choose a profile, or **Escape** to dismiss. Use the menu bar icon to reopen Settings. Continue to the [user guide](guide.md) for profiles, rules, history and updates.
