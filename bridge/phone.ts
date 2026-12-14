import { randomUUID } from "node:crypto";
import { readFileSync } from "node:fs";
import { saveJson } from "./storage.ts";
export { digest as revision } from "./storage.ts";
import type { ServerResponse } from "node:http";
import { z } from "zod";
import { configSchema, prompt, quick } from "./providers.ts";

export const phoneRequest = z.discriminatedUnion("op", [
  z.strictObject({ op: z.literal("load") }),
  z.strictObject({ op: z.literal("draft"), text: prompt }),
  z.strictObject({ op: z.literal("save"), revision: z.hex().length(64), quick }),
]);

export function settings(path: string) {
  function read() {
    return configSchema.parse(JSON.parse(readFileSync(path, "utf8")));
  }
  function save(current: z.infer<typeof configSchema>, actions: z.infer<typeof quick>) {
    saveJson(path, { ...current, quick: actions });
  }
  return { read, save };
}

const html = readFileSync(new URL("./phone.html", import.meta.url), "utf8");

export function editor(res: ServerResponse) {
  const nonce = randomUUID();
  res.writeHead(200, {
    "Content-Type": "text/html; charset=utf-8",
    "Cache-Control": "no-store",
    "Content-Security-Policy": [
      "default-src 'none'", "frame-ancestors 'none'", "form-action 'none'", "base-uri 'none'",
      "connect-src 'self'", "style-src 'nonce-" + nonce + "'", "script-src 'nonce-" + nonce + "'",
    ].join("; "),
    "Referrer-Policy": "same-origin",
    "X-Content-Type-Options": "nosniff",
  });
  res.end(html.replaceAll("__NONCE__", nonce));
}
