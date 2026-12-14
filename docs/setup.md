# Start with Cairn on your Garmin

**You only need [Cairn](https://apps.garmin.com/apps/3aaab306-6fca-4ed6-86fb-d0936b726ed2) to check your T3 Code threads.** [Find your watch](https://github.com/sim0wastaken/cairn/blob/main/docs/devices.md), then open the app and select **Try demo** before pairing. The sample threads run offline. On button watches, use UP and DOWN to move, START to choose and BACK to return. Nothing gets sent. You can skip the separate Ski field.

Garmin makes each listing visible after approval. If you cannot open the listing yet, the [USB developer install](https://github.com/sim0wastaken/cairn#build-and-install) is a separate option. The steps below are for the Connect IQ Store version.

## 1. Check what you need

- **iPhone** paired with your watch through Garmin Connect. Install the Connect IQ Store app to manage Cairn.
- **Apple silicon Mac** with Node 24 or newer, Python 3 and the signed-in T3 Code command line tool. Keep the Mac awake while you're away.
- **Tailscale** on the Mac and iPhone, signed into the same account. Enable MagicDNS and HTTPS. Your iPhone needs private access to TCP 8443 on this Mac. Keep the bridge off the public internet.

## 2. Connect one project

Download [Cairn-Mac.zip](https://github.com/sim0wastaken/cairn/releases/latest/download/Cairn-Mac.zip) and [SHA256SUMS](https://github.com/sim0wastaken/cairn/releases/latest/download/SHA256SUMS) into Downloads. Keep the ZIP intact for verification. If Safari expands it automatically, use **Download Linked File As** or download it again with automatic opening turned off. In Terminal, run the check below. Stop if it fails.

```sh
cd "$HOME/Downloads" && shasum -a 256 -c SHA256SUMS
```

When you see **Cairn-Mac.zip: OK**, unzip it. In Terminal, type `cd ` with a space, drag the extracted **Cairn** folder into the window and press Return. Keep that folder for future commands.

For first setup, type `./cairn setup ` with a space, drag in a project folder already open in T3 Code and press Return. This grants permission to start work and reply in that project. Pick a test project first. Your project permissions and model charges apply.

Find the private address ending in `.ts.net:8443` in the Tailscale output. Open that HTTPS address on your iPhone. Save it for editing shortcuts, drafting a prompt or checking phone sync. If the page won't load, check Tailscale and port 8443 before pairing.

## 3. Pair the watch

Run this in the same Terminal window.

```sh
./cairn pair watch
```

The Mac copies a private, single-use code. On your iPhone, open **Connect IQ → Cairn → Settings → Pairing code**. Paste using Universal Clipboard and save. Open Cairn on the watch within ten minutes. Look for **Synced** and a time.

**Check it works away from home.** With Wi-Fi off on the phone and Tailscale connected, tap the peak in Cairn. Run `./cairn check`. A recent **Watch via phone** time confirms the bridge served your watch request. **Mac** checks the bridge itself. You can ignore **Ski via phone** unless you installed the field.

You're ready. Open **Threads**, pick one and choose **Follow 8h**. Without starting an activity you can read the latest messages or hand off a linked thread to your phone.

## Optional extras

- **Quick chat** · Run `./cairn catalog` to discover the local project list and enable Quick chat if T3 Code has a **No project** workspace. This reads project IDs and paths from the local database and keeps your existing write permissions.
- **Other machines** · After `./cairn catalog`, run `./cairn machines` to see your links. Use `./cairn machines all` for all local catalog projects and current links, or specify names like `./cairn machines studio laptop`. Repeat when adding machines. Linked threads are read-only. Use `./cairn machines off` to remove them and keep the local catalog.
- **Keep the Mac awake** · Leave it powered and open. Run `./cairn ski` in Terminal to prevent idle sleep for up to eight hours, whatever your plans. Press Control-C to end early. Closing the lid can still put the Mac to sleep.
- **[Cairn Ski](https://apps.garmin.com/apps/a4905ef4-3990-4920-87dd-ee742ebf6e9f)** · To see counts during a Ski recording, install the field separately. Run `./cairn pair ski`, paste the new code into **Connect IQ → Cairn Ski → Settings → Pairing code** and save. Add **Connect IQ → Cairn Ski** to a Ski data screen and open it before recording. Use one field for the full mountain view. The field checks about every two minutes while visible. A question mark flags an uncertain zero. Counts expire after 15 minutes.

## If something looks off

| What you see | What to check |
| --- | --- |
| Setup finds more than one iOS device | Prefix the setup command with `CAIRN_PHONE=100.x.y.z`, using your paired iPhone’s Tailscale IP. |
| No recent watch request | Check Bluetooth, Garmin Connect, Tailscale and the private page on your iPhone. Keep the phone nearby. A phone left in a distant locker cannot relay requests. |
| Pairing code expired | Rerun the command for that app, paste the new code and reopen the watch app or Ski activity. Pairing another watch replaces the previous pairing for that app. |
| Partial sync | Run `./cairn check` to find an unavailable machine. A missing machine may have a waiting thread. |

## Updates and support

After unzipping a newer bridge, run `./cairn start` from its folder. It keeps your credentials and starts at login. To revoke a Store pairing use `./cairn pair watch --revoke` or `./cairn pair ski --revoke`. To stop the bridge and remove its private 8443 route, use `./cairn stop`.

For help use **Contact Developer** on the app's Connect IQ listing. Include the watch model, firmware, app name and error text. Keep codes, private addresses and project contents out of reports. [Read the privacy notice](privacy.md).
