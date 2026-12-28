import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import {
  BatchWriteCommand,
  DeleteCommand,
  DynamoDBDocumentClient,
  GetCommand,
  PutCommand,
  QueryCommand,
  UpdateCommand,
} from "@aws-sdk/lib-dynamodb";
import { type Collection, DEFAULT_PROFILE, HttpError, type Item, MAX_ITEMS_PER_COLLECTION, type Profile } from "./collections.js";

/** Everything the API and the AI tools need from storage. */
export interface Store {
  getProfile(user: string): Promise<Profile>;
  putProfile(user: string, p: Profile): Promise<void>;
  list(user: string, col: Collection): Promise<Item[]>;
  get(user: string, col: Collection, id: string): Promise<Item | undefined>;
  put(user: string, col: Collection, item: Item): Promise<void>;
  remove(user: string, col: Collection, id: string): Promise<void>;
  deleteAll(user: string): Promise<number>;
  /** Increments today's AI-call counter and returns the new value. */
  bumpUsage(user: string, day: string): Promise<number>;

  // Raw records outside the user collections: integrations, OAuth states,
  // webhook routes, seen-message markers. `ttl` is seconds from now.
  getRaw(pk: string, sk: string): Promise<Record<string, unknown> | undefined>;
  putRaw(pk: string, sk: string, data: Record<string, unknown>, ttl?: number): Promise<void>;
  /** Writes only if the key is new; returns false when it already existed. */
  putRawIfAbsent(pk: string, sk: string, data: Record<string, unknown>, ttl?: number): Promise<boolean>;
  deleteRaw(pk: string, sk: string): Promise<void>;
  listRaw(pk: string, prefix: string): Promise<{ sk: string; data: Record<string, unknown> }[]>;
}

export const userPk = (user: string) => `U#${user}`;
const expiry = (ttl?: number) => (ttl ? Math.floor(Date.now() / 1000) + ttl : undefined);

// Single table: pk = U#<sub>, sk = PROFILE | <collection>#<id> | USAGE#<day>
export class DynamoStore implements Store {
  private doc: DynamoDBDocumentClient;
  constructor(private table: string) {
    this.doc = DynamoDBDocumentClient.from(new DynamoDBClient({}), {
      marshallOptions: { removeUndefinedValues: true },
    });
  }

  private pk(user: string) {
    return `U#${user}`;
  }

  async getProfile(user: string): Promise<Profile> {
    const r = await this.doc.send(new GetCommand({ TableName: this.table, Key: { pk: this.pk(user), sk: "PROFILE" } }));
    return { ...DEFAULT_PROFILE, ...((r.Item?.data as Partial<Profile>) ?? {}) };
  }

  async putProfile(user: string, p: Profile) {
    await this.doc.send(new PutCommand({ TableName: this.table, Item: { pk: this.pk(user), sk: "PROFILE", data: p } }));
  }

  async list(user: string, col: Collection): Promise<Item[]> {
    const out: Item[] = [];
    let start: Record<string, unknown> | undefined;
    do {
      const r = await this.doc.send(
        new QueryCommand({
          TableName: this.table,
          KeyConditionExpression: "pk = :pk AND begins_with(sk, :p)",
          ExpressionAttributeValues: { ":pk": this.pk(user), ":p": `${col}#` },
          ExclusiveStartKey: start,
        }),
      );
      for (const it of r.Items ?? []) out.push(it.data as Item);
      start = r.LastEvaluatedKey;
    } while (start);
    return out;
  }

  async get(user: string, col: Collection, id: string) {
    const r = await this.doc.send(new GetCommand({ TableName: this.table, Key: { pk: this.pk(user), sk: `${col}#${id}` } }));
    return r.Item?.data as Item | undefined;
  }

  async put(user: string, col: Collection, item: Item) {
    const existing = await this.get(user, col, item.id);
    if (!existing) {
      const count = (await this.list(user, col)).length;
      if (count >= MAX_ITEMS_PER_COLLECTION) throw new HttpError(409, `${col} is full`);
    }
    await this.doc.send(
      new PutCommand({ TableName: this.table, Item: { pk: this.pk(user), sk: `${col}#${item.id}`, data: item } }),
    );
  }

  async remove(user: string, col: Collection, id: string) {
    await this.doc.send(new DeleteCommand({ TableName: this.table, Key: { pk: this.pk(user), sk: `${col}#${id}` } }));
  }

  async deleteAll(user: string) {
    const keys: { pk: string; sk: string }[] = [];
    let start: Record<string, unknown> | undefined;
    do {
      const r = await this.doc.send(
        new QueryCommand({
          TableName: this.table,
          KeyConditionExpression: "pk = :pk",
          ExpressionAttributeValues: { ":pk": this.pk(user) },
          ProjectionExpression: "pk, sk",
          ExclusiveStartKey: start,
        }),
      );
      for (const it of r.Items ?? []) keys.push({ pk: it.pk as string, sk: it.sk as string });
      start = r.LastEvaluatedKey;
    } while (start);
    for (let i = 0; i < keys.length; i += 25) {
      let req: Record<string, { DeleteRequest: { Key: Record<string, string> } }[]> | undefined = {
        [this.table]: keys.slice(i, i + 25).map((Key) => ({ DeleteRequest: { Key } })),
      };
      for (let attempt = 0; req && Object.keys(req).length && attempt < 5; attempt++) {
        const r = await this.doc.send(new BatchWriteCommand({ RequestItems: req }));
        req = r.UnprocessedItems as typeof req;
      }
    }
    return keys.length;
  }

  async bumpUsage(user: string, day: string) {
    const r = await this.doc.send(
      new UpdateCommand({
        TableName: this.table,
        Key: { pk: this.pk(user), sk: `USAGE#${day}` },
        UpdateExpression: "ADD n :one SET expiresAt = :exp",
        ExpressionAttributeValues: { ":one": 1, ":exp": Math.floor(Date.now() / 1000) + 3 * 86400 },
        ReturnValues: "UPDATED_NEW",
      }),
    );
    return Number(r.Attributes?.n ?? 1);
  }

  async getRaw(pk: string, sk: string) {
    const r = await this.doc.send(new GetCommand({ TableName: this.table, Key: { pk, sk } }));
    if (!r.Item) return undefined;
    const exp = r.Item.expiresAt as number | undefined;
    if (exp && exp < Date.now() / 1000) return undefined; // TTL deletion is lazy
    return r.Item.data as Record<string, unknown>;
  }

  async putRaw(pk: string, sk: string, data: Record<string, unknown>, ttl?: number) {
    await this.doc.send(new PutCommand({ TableName: this.table, Item: { pk, sk, data, expiresAt: expiry(ttl) } }));
  }

  async putRawIfAbsent(pk: string, sk: string, data: Record<string, unknown>, ttl?: number) {
    try {
      await this.doc.send(
        new PutCommand({
          TableName: this.table,
          Item: { pk, sk, data, expiresAt: expiry(ttl) },
          ConditionExpression: "attribute_not_exists(pk)",
        }),
      );
      return true;
    } catch (e) {
      if ((e as Error).name === "ConditionalCheckFailedException") return false;
      throw e;
    }
  }

  async deleteRaw(pk: string, sk: string) {
    await this.doc.send(new DeleteCommand({ TableName: this.table, Key: { pk, sk } }));
  }

  async listRaw(pk: string, prefix: string) {
    const out: { sk: string; data: Record<string, unknown> }[] = [];
    let start: Record<string, unknown> | undefined;
    do {
      const r = await this.doc.send(
        new QueryCommand({
          TableName: this.table,
          KeyConditionExpression: "pk = :pk AND begins_with(sk, :p)",
          ExpressionAttributeValues: { ":pk": pk, ":p": prefix },
          ExclusiveStartKey: start,
        }),
      );
      for (const it of r.Items ?? []) out.push({ sk: it.sk as string, data: it.data as Record<string, unknown> });
      start = r.LastEvaluatedKey;
    } while (start);
    return out;
  }
}

/** In-memory store for tests and local runs. */
export class MemoryStore implements Store {
  profiles = new Map<string, Profile>();
  data = new Map<string, Map<string, Item>>();
  usage = new Map<string, number>();
  private bucket(user: string, col: string) {
    const k = `${user}|${col}`;
    if (!this.data.has(k)) this.data.set(k, new Map());
    return this.data.get(k)!;
  }
  async getProfile(user: string) {
    return { ...DEFAULT_PROFILE, ...(this.profiles.get(user) ?? {}) };
  }
  async putProfile(user: string, p: Profile) {
    this.profiles.set(user, p);
  }
  async list(user: string, col: Collection) {
    return [...this.bucket(user, col).values()];
  }
  async get(user: string, col: Collection, id: string) {
    return this.bucket(user, col).get(id);
  }
  async put(user: string, col: Collection, item: Item) {
    this.bucket(user, col).set(item.id, item);
  }
  async remove(user: string, col: Collection, id: string) {
    this.bucket(user, col).delete(id);
  }
  async deleteAll(user: string) {
    let n = this.profiles.delete(user) ? 1 : 0;
    for (const k of [...this.raw.keys()]) {
      if (k.startsWith(`${userPk(user)}|`)) {
        this.raw.delete(k);
        n++;
      }
    }
    for (const k of [...this.data.keys()]) {
      if (k.startsWith(`${user}|`)) {
        n += this.data.get(k)!.size;
        this.data.delete(k);
      }
    }
    return n;
  }
  raw = new Map<string, { data: Record<string, unknown>; exp?: number }>();
  async getRaw(pk: string, sk: string) {
    const r = this.raw.get(`${pk}|${sk}`);
    if (!r || (r.exp && r.exp < Date.now() / 1000)) return undefined;
    return structuredClone(r.data);
  }
  async putRaw(pk: string, sk: string, data: Record<string, unknown>, ttl?: number) {
    this.raw.set(`${pk}|${sk}`, { data: structuredClone(data), exp: expiry(ttl) });
  }
  async putRawIfAbsent(pk: string, sk: string, data: Record<string, unknown>, ttl?: number) {
    if (await this.getRaw(pk, sk)) return false;
    await this.putRaw(pk, sk, data, ttl);
    return true;
  }
  async deleteRaw(pk: string, sk: string) {
    this.raw.delete(`${pk}|${sk}`);
  }
  async listRaw(pk: string, prefix: string) {
    return [...this.raw.entries()]
      .filter(([k]) => k.startsWith(`${pk}|${prefix}`))
      .map(([k, v]) => ({ sk: k.slice(pk.length + 1), data: structuredClone(v.data) }));
  }
  async bumpUsage(user: string, day: string) {
    const k = `${user}|${day}`;
    const n = (this.usage.get(k) ?? 0) + 1;
    this.usage.set(k, n);
    return n;
  }
}
