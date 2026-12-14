import { createHash, randomUUID } from "node:crypto";
import { readFileSync, renameSync, writeFileSync, rmSync } from "node:fs";
import { z } from "zod";

export function digest(data: unknown) {
  return createHash("sha256").update(JSON.stringify(data)).digest("hex");
}

export function readOptional(path: string): unknown {
  try {
    return JSON.parse(readFileSync(path, "utf8"));
  } catch (e) {
    if (e instanceof Error && "code" in e && e.code === "ENOENT") return undefined;
    throw e;
  }
}

export function saveJson(path: string, value: unknown) {
  const tmp = path + "." + randomUUID();
  try {
    writeFileSync(tmp, JSON.stringify(value, null, 2), { mode: 0o600, flag: "wx", flush: true });
    renameSync(tmp, path);
  } finally {
    rmSync(tmp, { force: true });
  }
}

const follow = z.strictObject({
  scope: z.hex().length(64),
  thread: z.hex().length(64),
  until: z.int().positive(),
});

export class Follow {
  private readonly path?: string;
  private active?: z.infer<typeof follow>;

  constructor(path?: string) {
    this.path = path;
    if (path) this.active = follow.optional().parse(readOptional(path));
  }

  set(project: string, id: string | undefined, target: string, now: number) {
    const next = { scope: digest([project, id]), thread: target, until: now + 8 * 3600000 };
    if (this.path) saveJson(this.path, next);
    this.active = next;
  }

  clear() {
    if (this.path) rmSync(this.path, { force: true });
    this.active = undefined;
  }

  target(now: number, projects: string[], catalog?: Record<string, string>) {
    const current = this.active;
    if (!current) return;
    if (current.until > now && projects.some(p => digest([p, catalog?.[p]]) === current.scope)) {
      return current.thread;
    }
    this.clear();
  }
}
