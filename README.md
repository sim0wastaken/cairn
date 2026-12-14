# Cairn

**Does your agent need you, or can you do another set?**

Cairn is a free Garmin watch app for [T3 Code](https://t3.codes/). Glance at **Running** to see how many coding threads are working. **Waiting** tells you how many need an answer. Open a thread to read the latest message or pick up a linked conversation on your phone.

Between sets at the gym, back on the mat at the climbing wall, or ashore after kayaking, you can leave your phone in your bag until you have a reason to take it out.

<p align="center">
  <img src="docs/images/demo.png" width="245" alt="Cairn watch demo showing an API question that needs a decision">
  <img src="docs/images/ski.png" width="245" alt="Optional Cairn Ski data field showing two running and zero waiting">
</p>

## Start here

**[Find your Garmin](docs/devices.md)** · 121 watch profiles and 69 optional Ski profiles. The original hardware test was on a fēnix 8 AMOLED 43 mm. Live updates also need a nearby iPhone, Garmin Connect, Tailscale and an awake Apple silicon Mac running T3 Code and the free bridge.

1. **Start with [Cairn](https://apps.garmin.com/apps/3aaab306-6fca-4ed6-86fb-d0936b726ed2).** Choose **Try demo** before pairing. You can try it without a Mac or an activity.
2. **[Connect your Mac](docs/setup.md).** Pair once to see your own threads. You choose which projects can receive prompts. Work on other linked machines stays read-only.
3. **Skiing?** [Cairn Ski](https://apps.garmin.com/apps/a4905ef4-3990-4920-87dd-ee742ebf6e9f) is a separate, optional data field for the Ski activity. You can skip it entirely.

Garmin opens each Store link after approval. If a listing is unavailable, you can [build a private copy over USB](#build-and-install). The [Mac download](https://github.com/sim0wastaken/cairn/releases/latest) contains the bridge only.

Free under [MIT](LICENSE). Your model provider may charge for usage. [Privacy](docs/privacy.md) · [The story](https://simonebova.com/en/writing/cairn-garmin-t3-code) · [Report a bug](https://github.com/sim0wastaken/cairn/issues) · [Yempik fork](https://github.com/yempik-ai/cairn)

Keep pairing codes, local settings, private builds and screenshots of real conversations out of issue reports. Include your watch model, firmware, app version and a minimal example.

## Your first glance

1. Open **Cairn → Threads**. Questions come first, then the thread you follow, then unread results on the current page. Pick **Follow 8h** on one thread. Pick another to switch, or choose **Unfollow** to go back to totals.
2. Tap a waiting card to preview the latest agent message. The full question may only appear on your phone. Tap its heading for actions or **Open phone** for a linked thread. Tap the [Garmin Connect notification](https://developer.garmin.com/connect-iq/api-docs/Toybox/Communications.html#openWebPage-instance_function) to continue in T3 Code.

### Optional Ski screen

Start a Ski activity with **Cairn Ski** on a data screen. The first number is running and the second is waiting. The full page also shows the followed thread’s status. Tap the field to refresh if touch is enabled for Ski.

Cairn Ski leaves recording to Garmin. It reads no location, sensor or activity data. While visible, it checks about every two minutes. Taps can request a refresh every ten seconds. An amber age warns you after five minutes. At 15 minutes, the numbers disappear.

### Choose what gets your attention

- Background alerts are off by default. Choose **More → Alerts** for two or eight hours and **Mute alerts** to stop early. Garmin controls scheduling and delivery. Expect roughly five minutes between checks. Do Not Disturb silences them. An alert can show the project name when a thread needs input.
- With a follow active, a new question in any enabled project can still get through. Routine completions elsewhere stay in the inbox. The first unfiltered sync sets a baseline for up to 40 priority threads. Opening a thread clears its unread marker.
- The dashboard shows the last sync time and checks again every 30 seconds while open, even when everything is idle. Tap the peak to refresh. **More → Projects** filters the dashboard. The Ski page always covers the full selection. **Partial sync** means a project couldn't be read, so the counts cover only the projects that responded. A question mark replaces a zero waiting count during a partial sync. The glance and offline dashboard keep the last complete counts for up to 15 minutes.

## Quick chat

Open **More → Quick chat**. Choose **Default model** to use T3 Code’s own selection, or pick **Opus 5.5** or **GPT-6.2 Sol**. Write your question and review it before sending. A confirmed chat starts a real T3 Code session in **No project** with the permissions of that workspace. Use **Open chat** after sending, or **Last chat** to return later. The same conversation is available on your phone.

If Quick chat says the workspace is missing, refresh the project catalog on the Mac including the built-in scratch project. Cairn only lists its own chats from that workspace.

## Send a short reply

**UP/DOWN** moves, **START** selects and **BACK** returns. With touch, tap a card to open it, swipe vertically to browse and swipe right to go back. In the keyboard, use the back chevron and the cursor arrows.

1. Choose **Reply** on an idle thread. Running threads are read-only on the watch. **+ New** starts a thread in a writable project with its default model or your choice of Opus 5.5 or GPT-6.2 Sol at high effort. Project permissions can include full access.
2. Press **START** on an empty keyboard for **Shortcuts**. Pick **Keep going**, **Check the diff** or **What needs me?** and edit the text. You can also type up to 500 characters, hold a vowel for an accent or hold backspace to delete a word.
3. Press **OK** and read the destination, permissions and prompt. **BACK** returns to the editor. **Review** opens a separate confirmation with **Cancel** selected. Choose **Send** to dispatch.

**Messages** shows up to four recent messages, newest first, with up to 700 characters each. Tap **Next** or swipe left to turn the page. Tap the blue heading to jump straight to thread actions. Use the phone for questions, approvals and longer reviews. The bridge checks the thread and turn again just before dispatch. The CLI can treat a message as an answer if a question arrives between that check and delivery.

Each confirmation is single-use and expires after three minutes. If a response goes missing, return home to check the receipt. Cairn checks delivery without resending the message. The bridge blocks repeat text to the same destination for three minutes and can confirm a ticket for 15 minutes, even across a restart. **Check the thread before trying again** if delivery stays uncertain. A restart clears staged drafts, voice context, unused pairing codes and phone sync times. A follow keeps its original expiry.

### Change shortcuts from your phone

Open the private HTTPS address printed by the bridge on your iPhone. Save it to the Home Screen as **Cairn**. Tap a shortcut, edit it and choose **Save shortcut**. Tap the peak on the watch, then check sync on the phone. The timestamp records when the bridge served your shortcuts through the phone. The Mac app’s **Shortcuts** tab edits the same three prompts. Private builds still need USB for native updates.

| When you want to… | Use |
| --- | --- |
| Dictate a prompt | **Draft for your watch** on the phone or the **Draft for Cairn** Siri shortcut. Each replaces the previous phone draft for 15 minutes. Refresh Cairn and pick **Shortcuts → Phone draft**. |
| Save an idea offline | **More → Watch draft** saves one note. **Resume draft** recovers your last unsent thread prompt. Both last 24 hours. Reconnecting never sends them. |
| Hear a status check | **Cairn Status** reads counts without thread titles. |
| Ask Siri a separate question | **Ask Cairn** sends the question directly to Claude with tools disabled. Use Quick chat on the watch for a conversation that appears in T3 Code. Provider charges may apply. |

## Build and install

Use Node 24 from Homebrew, pnpm, Apple Command Line Tools, libmtp, Java and the Connect IQ SDK 9.3.1 with your [watch profile](docs/devices.md). Sign into Tailscale on both devices and enable MagicDNS. Check that the signed-in `t3` CLI can list your project’s threads. The separate assistant uses the `claude` CLI. Keep Garmin Connect and Bluetooth enabled on the iPhone.

```sh
pnpm install --frozen-lockfile
# First setup only. Pass writable project paths with distinct folder names.
pnpm check
pnpm bridge:setup "$HOME/code/my-project"
# Optional. Enable Quick chat and load the project catalog.
pnpm catalog
pnpm bridge:status
# Pass your profile ID. The default is fenix843mm.
bash tools/installer.sh fenix843mm
# Optional signed Siri shortcuts
pnpm voice
```

For another watch, replace `fenix843mm` with its exact profile ID. For example, `bash tools/installer.sh fr965` creates `dist/targets/fr965/Cairn.app`. Open that bundle in step 1. Each installer checks the connected model before transferring anything. It includes the Ski field only where supported. The USB installer requires MTP. For a watch that mounts as a disk, `pnpm watch:build fr965` builds private PRG files in the same profile directory. Use your own profile. To keep the same app IDs and filenames across upgrades, copy `CAIRN.PRG` as `GARMIN/APPS/SIMO.PRG` and, if included, `CAIRNSKI.PRG` as `GARMIN/APPS/SIMOSKI.PRG`. Eject the watch.

**Upgrading an existing installation?** For a USB build use `pnpm bridge:setup --upgrade` in place of first setup. It reuses the previous support directory, projects, credentials and signing key. Keep the original directory in place. Earlier Siri shortcuts continue to work. Import the new ones from `~/Library/Application Support/Cairn` to use the English names.

The local login service listens on loopback. Tailscale Serve forwards private HTTPS on TCP 8443. Allow the paired iPhone to reach that port on this Mac. Setup includes this Mac and one iPhone under the same login. If there are multiple iOS devices, set `CAIRN_PHONE` to the paired phone’s Tailscale IP for setup. Restart the bridge after changing clients. Local processes on the Mac are trusted. Keep the bridge private.

1. Open `dist/Cairn.app`. Quit Garmin Express, connect the watch in MTP mode and choose **Install or update**. The installer checks the model and app identities, backs up recognized files before replacing them and reads each upload back. If interrupted, reconnect and run it again.
2. Unplug the watch. Open **Cairn**. If your model supports the optional field, in the Ski activity’s [data screen settings](https://www8.garmin.com/manuals/webhelp/GUID-EECCAC99-90D6-4AB1-9A3A-EC433D3365E2/EN-GB/GUID-638CD68D-11B0-4D9C-B8B7-E28D15EC4566.html), add **Connect IQ → Cairn Ski**. Choose a single field for the full mountain view. Check this page after an upgrade.
3. Test on cellular before leaving home. **Keep Mac awake for 8 hours** prevents idle sleep while the Mac app stays open. Keep the lid open and the Mac powered. **Test connection** in the Mac app shows Mac reachability and the last dashboard and Ski requests through the phone separately. If you see **Retry**, open the private address on the phone first. Check Tailscale, DNS and port 8443, then Garmin Connect, Bluetooth and the Mac’s sleep settings.

### Projects and development

In **Projects** on the Mac, **Show all projects** lets you read every project in the catalog. The switches below it control where you can reply or start work. The watch includes open, unsnoozed user threads, user forks and work launched from the watch. Background subagents stay hidden.

Run `pnpm catalog` to refresh the default local T3 Code environment. This queries project IDs and workspace roots in read-only mode. The local database format can change. If needed, pipe the T3 Code project list as JSON with a single `projects` array of `id` and `workspaceRoot` pairs into `node tools/configure.mjs --catalog`. Include the built-in `~/.t3/scratch` workspace and all enabled projects with their existing IDs. Reopen **Projects** and tap the peak on the watch. New projects appear after you refresh the catalog.

### One watch, several machines

Run `pnpm machines` to see the machines linked to this Mac in T3 Code. After `pnpm catalog`, use `pnpm machines all` for the current list or `pnpm machines studio laptop` to pick by name. This turns on **Show all projects** and saves the selected machine IDs. Re-run the command when linking another computer. To stop including linked machines, use `pnpm machines off`. Your local project settings stay in place. Turning off **Show all projects** also hides linked work.

The watch labels a remote project with its machine name. You can filter it, read messages, follow a thread and open its phone link. Sends and Quick chat stay on the Mac that runs the bridge. A missing machine triggers **Partial sync**. Use `pnpm bridge:status` to identify it. The bridge uses a temporary read-only session with T3 Code’s local MCP endpoint. Each machine answers through T3 Code’s existing links. No extra agents or network rules are needed.

### Check the real watch layout

With the SDK and a private build set up, run these from the checkout.

| Command | What it checks |
| --- | --- |
| `pnpm test:live` | Compares the configured T3 Code listings with each page of the live HTTPS board, Ski totals and a sample history per active machine. It prints counts and timings. If work starts or finishes between requests, the snapshots can disagree. |
| `pnpm watch:live` | Defaults to fēnix 8 43 mm. Try `pnpm watch:live watch fr965` for another profile. Open a card, tap its heading for actions, then choose **Messages**. |
| `pnpm watch:live ski` | Runs the actual data field in the same simulator. Check the full page and smaller layouts under **Data Fields**. |
| `bash tools/keyboard-test.sh` | Runs offline watch tests in the open simulator. Append a profile ID to change the device. |

The two live simulator commands use separate Mac-only read credentials. You can read real messages, but the bridge refuses changes and keeps the phone sync timestamps separate. The Mac app’s **Preview watch** button uses the full private build and can start real work. Keep captures private. The simulator tests the screen and bridge. Only a physical watch can verify Bluetooth, Garmin Connect on cellular, and recording during a ski day.

**Keep USB builds private.** The Mac installer and private watch binaries embed credentials. The separate Store and Mac bridge packages exclude them. The Ski credential can read counts and the followed state only. The Mac retains hashed identifiers for watch launches and the current follow. Watch storage holds drafts, unread markers and cached status. If the watch is lost, run `bash tools/service.sh stop`, replace `watchKey` in the private configuration with 32 fresh random bytes encoded in hex, rebuild and reinstall before restarting.
