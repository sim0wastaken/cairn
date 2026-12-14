import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { z } from "zod";
import { configSchema } from "../bridge/providers.ts";

const age = z.int().nonnegative().nullable();
const board = z.object({
  total: z.int(), running: z.int(), waiting: z.int(),
  missingMachines: z.array(z.string()).optional(), partial: z.boolean().optional(), boardAge: age, skiAge: age,
});
const elapsed = seconds => seconds === null ? "no request since bridge startup" :
  seconds < 60 ? "just now" : Math.floor(seconds/60) + " min ago";
try {
  const config = configSchema.parse(JSON.parse(readFileSync(join(homedir(), "Library/Application Support/Cairn/config.json"), "utf8")));
  const start = Date.now();
  const response = await fetch(config.origin + "/watch", {
    method: "POST", redirect: "error", signal: AbortSignal.timeout(15000),
    headers: { authorization: "Bearer " + config.watchKey, "X-Cairn": "diagnostic", "Content-Type": "application/json" },
    body: JSON.stringify({ op: "board" }),
  });
  const result = board.safeParse(await response.json());
  if (!response.ok || !result.success) throw new Error();
  const { running, waiting, total, partial, boardAge, skiAge } = result.data;
  console.log("Mac · " + (Date.now() - start) + " ms · " + (partial ? "partial sync" : "connected"));
  console.log(running + " running · " + (partial && !waiting ? "?" : waiting) + " waiting · " + total + " visible");
  console.log("Watch via phone · " + elapsed(boardAge));
  console.log("Ski via phone · " + elapsed(skiAge));
  if (result.data.missingMachines?.length) console.log("Unavailable · " + result.data.missingMachines.join(", "));
  if (partial) process.exitCode = 2;
} catch {
  console.error("Could not read the dashboard. Check setup, Tailscale, the bridge and your T3 Code projects.");
  process.exitCode = 1;
}
