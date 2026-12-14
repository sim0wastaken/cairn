import { basename } from "node:path";
import { z } from "zod";
import { history, listThreads, recentMessages, row, shorten, type Thread } from "./providers.ts";
import { withReader, type Reader } from "./reader.ts";
import { digest } from "./storage.ts";

export type Machines = Record<string, string>;
type Listing = { rows: Thread[]; missing: string[]; linkedProjects?: string[] };
const project = z.object({
  id: z.string().min(1), title: z.string(), workspaceRoot: z.string(),
  archivedAt: z.string().nullish(), deletedAt: z.string().nullish(),
});
const cursor = z.int().nonnegative().nullable();
const projects = z.object({ projects: z.array(project), nextCursor: cursor });
const threads = z.object({ threads: z.array(row), nextCursor: cursor });

async function getThreads(call: Reader, environmentId: string | undefined, signal: AbortSignal) {
  const rows = new Map<string, z.infer<typeof row>>();
  let offset = 0;
  for (;;) {
    const page = threads.parse(await call("t3_thread_list", {
      environmentId, allProjects: true, settled: false, snoozed: false, limit: 100, cursor: offset,
    }, signal));
    for (const t of page.threads) rows.set(t.threadId, t);
    if (page.nextCursor === null) return [...rows.values()];
    if (page.nextCursor <= offset) throw new Error("Invalid thread cursor");
    offset = page.nextCursor;
  }
}

async function getProjects(call: Reader, environmentId: string | undefined, signal: AbortSignal) {
  const labels = new Map<string, string>();
  let offset = 0;
  for (;;) {
    const page = projects.parse(await call("t3_project_list", { environmentId, limit: 100, cursor: offset }, signal));
    for (const p of page.projects) {
      if (p.archivedAt || p.deletedAt) continue;
      labels.set(p.id, p.title.trim() || basename(p.workspaceRoot.replaceAll("\\", "/")));
    }
    if (page.nextCursor === null) return labels;
    if (page.nextCursor <= offset) throw new Error("Invalid project cursor");
    offset = page.nextCursor;
  }
}

function compact(value: string, limit: number) {
  const clean = shorten(value, limit);
  return clean.length <= limit ? clean : clean.slice(0, limit - 1).replace(/[\ud800-\udbff]$/, "") + "…";
}

export async function collect(call: Reader, paths: string[], catalog: Record<string, string>, machines: Machines) {
  const local = new Map(paths.map(path => [catalog[path], basename(path)]));
  const signal = AbortSignal.timeout(4500);
  const pending = Promise.all([getProjects(call, undefined, signal), getThreads(call, undefined, signal)]);
  const sources = Object.entries(machines);
  const remote = Promise.allSettled(sources.map(async ([id]) => {
    const signal = AbortSignal.timeout(3000);
    const [names, items] = await Promise.all([getProjects(call, id, signal), getThreads(call, id, signal)]);
    return { names, items };
  }));
  const rows: Thread[] = [];
  const missing: string[] = [];
  const [available, items] = await pending;
  for (const path of paths) {
    if (!available.has(catalog[path]!)) missing.push(path);
  }
  for (const t of items) {
    const name = local.get(t.projectId);
    if (name && available.has(t.projectId)) rows.push({ ...t, project: name });
  }
  const used = new Set(local.values());
  const linkedProjects: string[] = [];
  for (const [index, result] of (await remote).entries()) {
    const [environmentId, machine] = sources[index]!;
    if (result.status === "rejected") {
      missing.push(environmentId);
      continue;
    }
    const { names, items } = result.value;
    for (const [id, name] of names) {
      let label = compact(name, 32) + " · " + compact(machine, 16);
      if (used.has(label)) label += " " + digest([environmentId, id]).slice(0, 6);
      if (used.has(label)) throw new Error("Ambiguous project label");
      names.set(id, label);
      used.add(label);
      linkedProjects.push(label);
    }
    for (const t of items) {
      const label = names.get(t.projectId);
      if (label) rows.push({ ...t, environmentId, project: label, readOnly: true });
    }
  }
  return { rows, missing, linkedProjects: linkedProjects.sort() };
}

export async function listVisible(paths: string[], catalog?: Record<string, string>, machines?: Machines): Promise<Listing> {
  if (!machines || !Object.keys(machines).length) return listThreads(paths, catalog);
  if (catalog) {
    try {
      return await withReader(call => collect(call, paths, catalog, machines));
    } catch {
      console.warn("Cairn could not open a linked read. Falling back to local projects.");
    }
  }
  const local = await listThreads(paths, catalog);
  return { rows: local.rows, missing: [...local.missing, ...Object.keys(machines)] };
}

const detail = z.object({
  thread: z.object({
    threadId: z.string(), projectId: z.string(), archived: z.literal(false),
    settled: z.literal(false), snoozed: z.literal(false),
  }),
  items: z.array(z.object({ type: z.string(), position: z.int(), text: z.string().nullish() })),
});

export async function readHistory(t: Thread) {
  if (!t.environmentId) return history(t);
  return withReader(async call => {
    const result = detail.parse(await call("t3_thread_read", {
      environmentId: t.environmentId, threadId: t.threadId, view: "messages", limit: 6,
      maxCharsPerItem: 4000, runLimit: 1,
    }, AbortSignal.timeout(4500)));
    if (result.thread.threadId !== t.threadId || result.thread.projectId !== t.projectId) throw new Error("Thread mismatch");
    return recentMessages(result.items.sort((a, b) => a.position - b.position).map(m => ({
      role: m.type.replace(/_message$/, ""), text: m.text ?? "",
    })));
  });
}
