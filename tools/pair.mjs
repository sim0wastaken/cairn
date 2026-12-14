import { execFileSync } from "node:child_process";
import { homedir } from "node:os";
import { join } from "node:path";
import { readFileSync } from "node:fs";
import { z } from "zod";
import { configSchema } from "../bridge/providers.ts";

const [, , role, flag] = process.argv;
if (!["watch", "ski"].includes(role) || (flag && flag !== "--revoke")) {
  throw new Error("Usage: pnpm pair watch|ski [--revoke]");
}
const config = configSchema.parse(JSON.parse(readFileSync(join(homedir(), "Library/Application Support/Cairn/config.json"), "utf8")));
const url = new URL(config.origin);
if (!url.hostname.endsWith(".ts.net") || url.port !== "8443") throw new Error("Pairing requires Tailscale Serve on 8443.");
const result = await fetch(config.origin + "/pair/" + role, {
  method: "POST",
  headers: { authorization: "Bearer " + config.watchKey, "x-cairn": flag ? "revoke" : "issue" },
  redirect: "error", signal: AbortSignal.timeout(10000),
});
if (!result.ok) throw new Error("Check that the latest bridge is running on this Mac.");
const app = role === "ski" ? "Cairn Ski" : "Cairn";
const data = await result.json();
if (flag) {
  z.object({ revoked: z.literal(true) }).parse(data);
  console.log(app + " pairing revoked.");
} else {
  const { code } = z.object({ code: z.hex().length(32) }).parse(data);
  const value = role + ":" + url.hostname.slice(0, -7) + ":" + code;
  execFileSync("/usr/bin/pbcopy", { input: value });
  console.log("Copied a private, single-use code. In Connect IQ, open " + app +
    " → Settings → Pairing code. Paste, save and open " + app + " within 10 minutes.");
}
