// Shapes of everything a user stores. The Flutter app uses the same field names
// (rova/app/lib/data/models.dart). Validation is deliberately small: known
// collection, plain JSON object, bounded size, string id.

export const COLLECTIONS = [
  "tasks",
  "events",
  "people",
  "txns",
  "subs",
  "bills",
  "bizflows",
  "businesses",
  "childlogs",
  "inbox",
  "approvals",
  "workouts",
] as const;

export type Collection = (typeof COLLECTIONS)[number];

export function isCollection(v: string): v is Collection {
  return (COLLECTIONS as readonly string[]).includes(v);
}

export type Item = Record<string, unknown> & { id: string; updatedAt?: string };

export interface Profile {
  name: string;
  address: string; // how Rova addresses the user, e.g. "Türkan xanım"
  tone: "siz" | "sən";
  childName?: string;
  childBirth?: string; // YYYY-MM-DD
  briefTime: string; // HH:MM
  recapTime: string; // HH:MM
  quietFrom: string; // family time, HH:MM
  quietTo: string;
  sleepFrom: string;
  sleepTo: string;
  budget: number; // monthly personal budget
  currency: string;
  timezone: string;
  onboarded: boolean;
}

export const DEFAULT_PROFILE: Profile = {
  name: "",
  address: "",
  tone: "siz",
  briefTime: "07:30",
  recapTime: "21:30",
  quietFrom: "18:00",
  quietTo: "20:30",
  sleepFrom: "23:00",
  sleepTo: "07:00",
  budget: 0,
  currency: "AZN",
  timezone: "Asia/Baku",
  onboarded: false,
};

export const MAX_ITEM_BYTES = 16_000;
export const MAX_ITEMS_PER_COLLECTION = 3_000;
const ID_RE = /^[A-Za-z0-9_-]{1,64}$/;

export function validId(id: string): boolean {
  return ID_RE.test(id);
}

export function cleanItem(id: string, body: unknown): Item {
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    throw new HttpError(400, "item must be a JSON object");
  }
  const size = Buffer.byteLength(JSON.stringify(body));
  if (size > MAX_ITEM_BYTES) throw new HttpError(413, "item too large");
  return { ...(body as Record<string, unknown>), id, updatedAt: new Date().toISOString() };
}

const PROFILE_KEYS = Object.keys(DEFAULT_PROFILE) as (keyof Profile)[];

export function cleanProfile(current: Profile, body: unknown): Profile {
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    throw new HttpError(400, "profile must be a JSON object");
  }
  const next: Record<string, unknown> = { ...current };
  for (const key of PROFILE_KEYS) {
    const v = (body as Record<string, unknown>)[key];
    if (v === undefined) continue;
    const expected = typeof DEFAULT_PROFILE[key];
    if (expected !== "undefined" && typeof v !== expected) {
      throw new HttpError(400, `profile.${key} has the wrong type`);
    }
    if (typeof v === "string" && v.length > 200) throw new HttpError(400, `profile.${key} too long`);
    next[key] = v;
  }
  for (const opt of ["childName", "childBirth"] as const) {
    const v = (body as Record<string, unknown>)[opt];
    if (v === null) delete next[opt];
    else if (typeof v === "string" && v.length <= 60) next[opt] = v;
  }
  return next as unknown as Profile;
}

export class HttpError extends Error {
  constructor(
    public status: number,
    message: string,
  ) {
    super(message);
  }
}
