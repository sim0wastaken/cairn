import { z } from "zod";
import { digest, readOptional, saveJson } from "./storage.ts";

const record = z.strictObject({
  ticket: z.hex().length(64),
  message: z.hex().length(64),
  at: z.int(),
  outcome: z.enum(["unknown", "started", "sent", "queued", "answered"]),
});
type Delivery = z.infer<typeof record>;

export const checkDelivery = {
  title: "Check delivery",
  text: "Check the thread on your phone. Cairn blocks repeats for three minutes.",
};

export class Deliveries {
  private readonly file?: string;
  private entries: Delivery[];

  constructor(file?: string) {
    this.file = file;
    this.entries = file ? record.array().parse(readOptional(file) ?? []) : [];
  }

  private write(entries: Delivery[]) {
    if (this.file) saveJson(this.file, entries);
    this.entries = entries;
  }

  receipt(ticket: string, now: number) {
    const item = this.entries.find(row => row.ticket === digest(ticket) && row.at + 900_000 > now);
    if (!item || item.outcome === "unknown") return;
    const title = { started: "Thread started", sent: "Sent", queued: "Queued", answered: "Answered" }[item.outcome];
    return { title, delivered: true, text: item.outcome === "answered" ?
      "Your message answered a question. Check the thread on your phone." :
      "Your Mac confirmed delivery. Open the thread to catch up." };
  }

  // Commit before invoking the CLI. A crash at any later instruction leaves a conservative guard.
  begin(ticket: string, message: string, now: number) {
    const active = this.entries.filter(row => row.at + 900_000 > now);
    const previous = active.find(row => row.message === message && row.at + 180_000 > now);
    if (previous) return previous.outcome === "unknown" ? checkDelivery :
      { title: "Already sent", text: "The same prompt went through less than three minutes ago. Check the thread." };
    this.write([...active, { ticket: digest(ticket), message, at: now, outcome: "unknown" }]);
  }

  confirm(ticket: string, outcome: Exclude<Delivery["outcome"], "unknown">) {
    const id = digest(ticket);
    this.write(this.entries.map(item => item.ticket === id ? { ...item, outcome } : item));
  }
}
