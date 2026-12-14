import { createHmac, randomBytes, timingSafeEqual } from "node:crypto";
import { z } from "zod";
import { readOptional, saveJson } from "./storage.ts";

type Role = "watch" | "ski";
const devices = z.strictObject({
  watch: z.hex().length(64).optional(),
  ski: z.hex().length(64).optional(),
});

export function matches(value: string, expected: string) {
  const bytes = Buffer.from(value);
  const target = Buffer.from(expected);
  return bytes.length === target.length && timingSafeEqual(bytes, target);
}

export class Pairing {
  private readonly file?: string;
  private readonly master: string;
  private active: z.infer<typeof devices>;
  private pending: Partial<Record<Role, { code: string; until: number }>> = {};

  constructor(master: string, file?: string) {
    this.master = master;
    this.file = file;
    this.active = file ? devices.parse(readOptional(file) ?? {}) : {};
  }

  private fingerprint(role: Role, token: string) {
    return createHmac("sha256", this.master).update(role + "/" + token).digest("hex");
  }

  private replace(role: Role, key?: string) {
    const next = { ...this.active, [role]: key && this.fingerprint(role, key) };
    if (this.file) saveJson(this.file, next);
    this.active = next;
    delete this.pending[role];
  }

  accepts(role: Role, header: string) {
    const hash = this.active[role];
    return !!hash && /^Bearer [a-f0-9]{64}$/.test(header) &&
      matches(this.fingerprint(role, header.slice(7)), hash);
  }

  exchange(role: Role, header: string, action: string | undefined, local: boolean, now: number) {
    if (local && matches(header, "Bearer " + this.master)) {
      if (action === "revoke") {
        this.replace(role);
        return { revoked: true };
      }
      if (action === "issue") {
        const code = randomBytes(16).toString("hex");
        this.pending[role] = { code, until: now + 600_000 };
        return { code };
      }
    }
    const challenge = this.pending[role];
    if (!challenge || challenge.until <= now || !matches(header, "Pair " + challenge.code)) return;
    const key = randomBytes(32).toString("hex");
    this.replace(role, key);
    return { key };
  }
}
