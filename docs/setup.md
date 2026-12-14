# Your first lift with Cairn

The Connect IQ packages are pre-release. These steps are for people with access to the watch app or data field through Garmin. Try **Cairn → Try demo** for three sample chairlift rides without connecting a Mac. The demo never sends a message.

## Before you pair

You'll need a fēnix 8 AMOLED 43 mm, an iPhone paired through Garmin Connect, and an Apple silicon Mac with Node 24 or newer, Python 3, Tailscale and the signed-in T3 Code CLI (`t3`). Connect both devices to Tailscale under the same account. Enable MagicDNS and HTTPS for your tailnet. Your iPhone needs private access to TCP 8443 on this Mac. Keep the service off the public internet.

1. Download the free [Mac bridge and checksum](https://github.com/sim0wastaken/cairn/releases/latest). In the download folder, run `shasum -a 256 -c SHA256SUMS` before unzipping Cairn-Mac.zip. In Terminal, change to the extracted Cairn directory. Keep this folder for updates and pairing.
2. Run `./cairn setup "$HOME/code/my-project"` with the full path of a project already in T3 Code. Each path you supply allows the watch to start work and reply. Project permissions and provider charges apply. Use a disposable project for your first test. If you have multiple iOS devices, put `CAIRN_PHONE=100.x.y.z` before the command, using your iPhone's Tailscale IP.
3. Save the private address printed by setup on your iPhone. The page lets you edit shortcuts, stage a draft or check the last watch request. Try it on cellular.
4. Optionally run `./cairn catalog` to enable Quick chat when T3 Code has a **No project** workspace. This reads active project IDs and paths from the local default T3 Code database. Existing project permissions stay in place.

## Bring your other machines

Run `./cairn machines` to see the machines already linked in T3 Code. After `./cairn catalog`, run `./cairn machines all` to show all local catalog projects and the current linked machines. For a smaller selection, use names such as `./cairn machines studio laptop`. The selection uses machine IDs. Run the command again when you link a new machine.

Linked sessions are read-only on the watch. Pick a thread to read it, follow it or open it on your phone. If a machine stops answering, the dashboard shows **Partial sync**. Run `./cairn check` to see which machine is missing. To return to local projects, run `./cairn machines off`. The local catalog stays visible. Only your original writable projects and Quick chat can start work.

## One code per app

Run **one command at a time**. Each copies a private, single-use code to your Mac clipboard. Use Universal Clipboard to paste on your iPhone. Keep the code private and pair within ten minutes.

| Run on Mac | In Connect IQ on your iPhone | Then on the watch |
| --- | --- | --- |
| `./cairn pair watch` | Cairn → Settings → Pairing code. Paste and save. | Open or reopen Cairn. Look for **Synced** and a time. |
| `./cairn pair ski` | Cairn Ski → Settings → Pairing code. Paste and save. | Add **Connect IQ → Cairn Ski** to a Ski data screen. Open that screen before recording. Use one field for the full mountain view. |

For a new code, rerun the matching command. Reopen the watch app or the Ski activity after saving. Pairing another watch replaces the previous pairing for that app. To revoke access without replacing it, run `./cairn pair watch --revoke` or `./cairn pair ski --revoke`. These commands apply to Connect IQ pairings only.

## Check it before leaving

Run `./cairn check` with Wi-Fi off on the phone and Tailscale connected. The Mac line confirms the local CLI and private HTTPS route. The other lines show the last successful dashboard and Ski requests through the phone since the bridge started. A Mac test cannot update those two lines. If either is missing, check Bluetooth, Garmin Connect, the pairing code and the private address from your phone.

Choose **Threads → Follow 8h** on a thread. Garmin records your Ski activity as usual. While visible, the field checks every couple of minutes. **?** means a partial read with no known waiting threads. After 15 minutes without a fresh reading the numbers disappear.

Leave the Mac powered, connected and open. Run `./cairn ski` in a Terminal window to prevent idle system sleep for up to eight hours. Press Control-C to end early. Closing the lid can still put the Mac to sleep.

## Updates and support

After unzipping a newer bridge, run `./cairn start` from its folder. It keeps your credentials. The bridge starts at login. To disable it and remove its private 8443 route, use `./cairn stop`. Check [what stays on each device](privacy.md) before sharing diagnostics. For help, use **Contact Developer** on the app's Connect IQ listing when available. Include your watch model, firmware, app name and error text. Keep codes, private addresses and project contents out of reports.
