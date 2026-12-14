import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { identity, Launches } from "../bridge/launches.ts";
import { configSchema, previewKey, skiKey } from "../bridge/providers.ts";
import { withReader } from "../bridge/reader.ts";

const root = join(homedir(), "Library/Application Support/Cairn");
const config = configSchema.parse(JSON.parse(readFileSync(join(root, "config.json"))));
const launches = new Launches(join(root, "launches.json"));
const machines = config.browseAll ? config.machines ?? {} : {};
const paths = config.browseAll ? Object.keys(config.catalog ?? {}) : config.projects;
const allowed = new Set(paths.map(p => config.catalog?.[p]));

class Mismatch extends Error {}
function check(condition, message) {
  if (!condition) throw new Mismatch(message);
}

// Use T3 listings directly so a dropped machine or a bad board filter cannot validate itself.
async function reference() {
  check(config.catalog, "Run pnpm catalog first.");
  return withReader(async call => {
    const expected = new Map();
    await Promise.all([undefined, ...Object.keys(machines)].map(async environmentId => {
      const signal = AbortSignal.timeout(10000);
      const ids = new Set();
      if (environmentId) {
        let cursor = 0;
        do {
          const page = await call("t3_project_list", { environmentId, cursor, limit: 100 }, signal);
          for (const p of page.projects) {
            if (!p.deletedAt && !p.archivedAt) ids.add(p.id);
          }
          cursor = page.nextCursor;
        } while (cursor != null);
      }
      let cursor = 0;
      const source = environmentId ? machines[environmentId] : "local";
      let total = 0, running = 0, waiting = 0;
      do {
        const page = await call("t3_thread_list", {
          environmentId, cursor, allProjects: true, limit: 100, settled: false, snoozed: false,
        }, signal);
        for (const t of page.threads) {
          if (t.relationshipToParent === "subagent" || (t.parentThreadId && t.relationshipToParent !== "fork")) continue;
          const ours = !environmentId && launches.includes(t);
          if (t.createdBy !== "user" && !ours) continue;
          if (environmentId ? !ids.has(t.projectId) : !allowed.has(t.projectId) && !(ours && t.projectId === config.chatProjectId)) continue;
          const id = environmentId ? "linked:" + identity({ ...t, environmentId }) : t.threadId;
          const state = t.waitingForInput || t.status === "waiting" ? "waiting" :
            ["running", "preparing", "queued", "starting"].includes(t.status) ? "running" : "other";
          if (state === "waiting") waiting++;
          if (state === "running") running++;
          total++;
          expected.set(id, { state, environmentId, threadId: t.threadId });
        }
        cursor = page.nextCursor;
      } while (cursor != null);
      console.log(source + " · " + running + " running · " + waiting + " waiting · " + total + " visible");
    }));
    return expected;
  });
}

async function request(op, params = {}) {
  const ski = op === "ski";
  const start = Date.now();
  const response = await fetch(config.origin + (ski ? "/ski" : "/watch"), {
    method: "POST", redirect: "error", signal: AbortSignal.timeout(15000),
    headers: {
      "Content-Type": "application/json",
      authorization: "Bearer " + (ski ? skiKey : previewKey)(config.watchKey),
    },
    body: JSON.stringify({ op, ...params }),
  });
  const raw = await response.text();
  check(response.ok, op + " returned HTTP " + response.status);
  const data = JSON.parse(raw);
  check(!data.partial, op + " returned a partial sync.");
  console.log(op + " · " + (Date.now() - start) + " ms · " + Buffer.byteLength(raw) + " bytes");
  return data;
}

async function verify() {
  const links = JSON.parse(execFileSync("t3", ["environment", "list", "--json"], { timeout: 15000 }));
  const extra = links.filter(l => !machines[l.environmentId]);
  if (extra.length) console.log(extra.length + " linked machines outside the selected scope.");
  const [expected, board, ski] = await Promise.all([reference(), request("board"), request("ski")]);
  const counts = [...expected.values()].map(v => v.state);
  for (const data of [board, ski]) {
    check(data.total === expected.size && data.running === counts.filter(x => x === "running").length &&
      data.waiting === counts.filter(x => x === "waiting").length,
      "Totals differ between T3 Code, the watch and Ski. Check for a live status change.");
  }
  check(Object.keys(ski).every(k => ["total", "running", "waiting", "focus"].includes(k)), "Unexpected data in Ski.");
  check(board.focus === ski.focus, "The followed thread changed.");
  const seen = new Set(), samples = new Map();
  for (let offset = 0; offset < Math.max(board.total, 1); offset += 10) {
    const page = offset ? await request("board", { offset }) : board;
    check(page.offset === offset && page.total === board.total, "The list changed during paging.");
    for (const item of page.items) {
      const source = expected.get(item.id);
      check(source && !seen.has(item.id), "Unexpected or repeated thread. Check for a live ordering change.");
      const state = item.state === "waiting" ? "waiting" : ["starting", "running"].includes(item.state) ? "running" : "other";
      check(state === source.state, "Thread state differs from T3 Code.");
      seen.add(item.id);
      if (!samples.has(source.environmentId)) samples.set(source.environmentId, item);
    }
  }
  check(seen.size === expected.size, "Some T3 Code threads are missing.");
  for (const [environmentId, { id, project }] of samples) {
    const data = await request("history", { id, project });
    check(data.detail?.id === id && data.detail.project === project && Array.isArray(data.messages), "History mismatch.");
    check(!environmentId || !data.writable, "Linked thread exposed a reply action.");
    check(data.messages.every(m => m.text && Array.from(m.text).length <= 700), "Invalid message length.");
    const source = expected.get(id);
    if (environmentId && data.link) {
      check(data.link === "https://app.t3.codes/threads/" + environmentId + "/" + encodeURIComponent(source.threadId),
        "Wrong phone destination.");
    }
    const card = samples.get(environmentId);
    if (data.detail.stamp !== card.stamp) console.log("The thread advanced since the dashboard read.");
  }
  console.log("Matched " + seen.size + " thread identities and states. Checked Ski totals and " + samples.size + " histories.");
}
verify().catch(error => {
  console.error(error instanceof Mismatch ? error.message : "The live check could not read T3 Code or the private bridge.");
  process.exitCode = 1;
});
