import { execFile } from "node:child_process";
import { readFile } from "node:fs/promises";
import { homedir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";
import { z } from "zod";

const exec = promisify(execFile);
const protocol = "2025-06-18";
const runtime = z.object({ origin: z.string().regex(/^http:\/\/127\.0\.0\.1:\d+$/) });
const credential = z.object({
  token: z.string().min(1), sessionId: z.string().min(1), subject: z.literal("mcp-client"),
  scopes: z.tuple([z.literal("orchestration:read")]),
});
const response = z.object({
  result: z.object({ isError: z.literal(false).optional(), structuredContent: z.unknown() }),
});
type Tool = "t3_project_list" | "t3_thread_list" | "t3_thread_read";
export type Reader = (name: Tool, args: Record<string, unknown>, signal: AbortSignal) => Promise<unknown>;

// T3's local MCP endpoint is the same one used by the desktop CLI. One scoped
// session covers a whole read, including all pages on all selected machines.
export async function withReader<T>(read: (call: Reader) => Promise<T>): Promise<T> {
  const file = join(homedir(), ".t3/userdata/server-runtime.json");
  const { origin } = runtime.parse(JSON.parse(await readFile(file, "utf8")));
  const { stdout } = await exec("t3", [
    "auth", "session", "issue", "--subject", "mcp-client", "--scope", "orchestration:read",
    "--ttl", "90s", "--label", "Cairn reader", "--json",
  ], { timeout: 2500 });
  const session = credential.parse(JSON.parse(stdout));
  const headers = new Headers({
    authorization: "Bearer " + session.token, "content-type": "application/json",
    accept: "application/json, text/event-stream", "mcp-protocol-version": protocol,
  });
  const endpoint = origin + "/mcp";
  let id = 0;
  async function rpc(method: string, params: object, signal: AbortSignal, notify = false) {
    const result = await fetch(endpoint, {
      method: "POST", headers, redirect: "error", signal,
      body: JSON.stringify({ jsonrpc: "2.0", ...(!notify && { id: ++id }), method, params }),
    });
    if (!result.ok) throw new Error("T3 Code could not read this request");
    return result;
  }
  try {
    const init = await rpc("initialize", {
      protocolVersion: protocol, capabilities: {}, clientInfo: { name: "Cairn", version: "1" },
    }, AbortSignal.timeout(1200));
    const sid = init.headers.get("mcp-session-id");
    if (!sid || (await init.json()).result?.protocolVersion !== protocol) throw new Error("Unsupported T3 Code session");
    headers.set("mcp-session-id", sid);
    await rpc("notifications/initialized", {}, AbortSignal.timeout(1200), true);
    return await read(async (name, args, signal) => {
      const result = await rpc("tools/call", { name, arguments: args }, signal);
      return response.parse(await result.json()).result.structuredContent;
    });
  } finally {
    await Promise.allSettled([
      headers.has("mcp-session-id") && fetch(endpoint, { method: "DELETE", redirect: "error", headers, signal: AbortSignal.timeout(750) }),
      exec("t3", ["auth", "session", "revoke", session.sessionId], { timeout: 2000 }),
    ]);
  }
}
