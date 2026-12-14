# Cairn privacy notice

Cairn runs on your watch and your Mac. The project operates no hosted service for your conversations and includes no analytics or advertising SDK. You control the projects, the phone allowed to connect and the providers you use in T3 Code.

**What travels.** The Connect IQ app settings carry a temporary code that includes your Mac's Tailscale hostname. Garmin Connect relays requests from your watch to your private HTTPS address. Tailscale provides network access and identity. The bridge checks the login, client address and app credential. Pairing codes expire after ten minutes or one use. The resulting device keys have separate permissions.

**Cairn** can display project names, thread titles, recent messages, status, model information, drafts and links. Confirmed prompts go through your local T3 Code CLI under your existing permissions. Your model provider may process prompts and charge for them. The optional Ask Cairn Siri shortcut sends its question to Claude. Enabled watch alerts may display a project name. Opening a linked thread on the phone gives its URL to Garmin Connect.

**Linked machines.** If you opt in, the Mac stores the selected T3 Code machine IDs and names. It reads projects, thread status and requested messages over the links you already use in T3 Code. The temporary read credential stays on the Mac and expires in 90 seconds. Cairn requests revocation after each read. A project label on the watch or in an alert can include the machine name.

**Cairn Ski** receives counts, coverage and the state of the thread you follow. It cannot read messages, project names or send prompts. Cairn reads no GPS, health, sensor or activity recording data. Garmin handles activity recording separately.

**Storage.** The watch keeps pairing information, unread and sync state, the last chat reference and drafts. Drafts are available for 24 hours. An unanswered delivery check can retain a ticket for 15 minutes. The Mac stores configuration, shortcuts, paired-key fingerprints, hashed thread references and delivery records under `~/Library/Application Support/Cairn`. The bridge keeps phone drafts in memory for 15 minutes and optional voice context for 30 minutes. A follow lasts up to eight hours. Delivery fingerprints contain no message text. They block repeats for three minutes and support receipts for 15 minutes. Expired entries can remain until the next write or access. Other data stays until replaced or removed. T3 Code and providers retain their own histories under their settings.

**Your controls.** Mute alerts on the watch, revoke individual paired apps from your Mac, stop the bridge and uninstall the watch apps to end use. You can clear the codes in Connect IQ settings. For permanent removal, stop the service and remove the Cairn support directory and its login agent after preserving any developer signing key or backup you need. Private USB builds contain credentials and need separate rotation if lost. Avoid sharing the installer, watch binaries, clipboard codes and settings files.

For privacy questions, email [Simone Bova](mailto:simone@yempik.ai). Keep pairing codes and private logs out of your email. The project has no remote access to your Mac's local records. Direct requests about data retained by Garmin, Tailscale or your model provider to that service.
