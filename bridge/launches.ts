import { digest, readOptional, saveJson } from "./storage.ts";
import { z } from "zod";

export type Launch = { projectId: string; threadId: string; environmentId?: string };

export function identity(t: Launch) {
  return digest(t.environmentId ? [t.environmentId, t.projectId, t.threadId] : [t.projectId, t.threadId]);
}

// T3 labels CLI launches as agent work. Retain the identity of our own launches only.
export class Launches {
  private readonly file?: string;
  private readonly ids = new Set<string>();

  constructor(file?: string) {
    this.file = file;
    if (!file) return;
    const entries = z.array(z.hex().length(64)).optional().parse(readOptional(file));
    for (const id of entries ?? []) this.ids.add(id);
  }

  includes(thread: Launch) {
    return this.ids.has(identity(thread));
  }

  add(thread: Launch) {
    this.ids.add(identity(thread));
    if (this.file) saveJson(this.file, [...this.ids]);
  }
}
