// What the integrations need from the outside world. Injected so tests can run
// without AWS, Google or Meta.
import { DecryptCommand, EncryptCommand, KMSClient } from "@aws-sdk/client-kms";
import { GetSecretValueCommand, SecretsManagerClient } from "@aws-sdk/client-secrets-manager";
import { InvokeCommand, LambdaClient } from "@aws-sdk/client-lambda";
import type { ClaudeLike } from "../ai.js";
import type { Store } from "../store.js";

export interface GoogleConfig {
  client_id: string;
  client_secret: string;
}

export interface WhatsAppConfig {
  phone_number_id: string;
  access_token: string;
  /** Rova account e-mail(s) allowed to connect this number, comma separated. */
  owner_email: string;
}

export interface InstagramConfig {
  ig_user_id: string;
  access_token: string;
  username?: string;
  owner_email: string;
}

export interface MetaConfig {
  app_secret: string;
  verify_token: string;
  graph_version?: string;
  /** Meta app id and the Embedded Signup configuration (Facebook Login for Business). */
  app_id?: string;
  es_config_id?: string;
  /** Optional override of Embedded Signup `extras`. */
  es_extras?: Record<string, unknown>;
  /** Manual setup with a system-user token (numbers not used in the WhatsApp Business app). */
  whatsapp?: WhatsAppConfig;
  instagram?: InstagramConfig[];
}

/** Placeholder values written at deploy time count as "not configured". */
export const isSet = (v: unknown): v is string => typeof v === "string" && v.length > 0 && !v.startsWith("REPLACE");

/** Encrypts OAuth refresh tokens before they are stored. */
export interface Sealer {
  seal(plain: string): Promise<string>;
  open(sealed: string): Promise<string>;
}

/** Background work: run Gmail sync or message triage for one user. */
export type Job = { kind: "gmail"; sub: string; initial?: boolean } | { kind: "triage"; sub: string };

export interface Services {
  store: Store;
  fetch: typeof fetch;
  sealer: Sealer;
  claude(): Promise<ClaudeLike>;
  google(): Promise<GoogleConfig | undefined>;
  meta(): Promise<MetaConfig | undefined>;
  /** Starts a job without waiting for it (async Lambda invoke in AWS). */
  runLater(job: Job): Promise<void>;
}

// ---- AWS implementations ----

const sm = new SecretsManagerClient({});
const cache = new Map<string, { at: number; value: unknown }>();

/** Reads a JSON secret, cached for 5 minutes so key rotations take effect. */
export async function jsonSecret<T>(arn: string | undefined): Promise<T | undefined> {
  if (!arn) return undefined;
  const hit = cache.get(arn);
  if (hit && Date.now() - hit.at < 300_000) return hit.value as T;
  const r = await sm.send(new GetSecretValueCommand({ SecretId: arn }));
  let value: T | undefined;
  try {
    value = JSON.parse(r.SecretString ?? "") as T;
  } catch {
    value = undefined;
  }
  cache.set(arn, { at: Date.now(), value });
  return value;
}

export class KmsSealer implements Sealer {
  private kms = new KMSClient({});
  constructor(private keyId: string) {}
  async seal(plain: string) {
    const r = await this.kms.send(new EncryptCommand({ KeyId: this.keyId, Plaintext: Buffer.from(plain, "utf8") }));
    return Buffer.from(r.CiphertextBlob!).toString("base64");
  }
  async open(sealed: string) {
    const r = await this.kms.send(new DecryptCommand({ CiphertextBlob: Buffer.from(sealed, "base64") }));
    return Buffer.from(r.Plaintext!).toString("utf8");
  }
}

export async function invokeWorker(job: Job) {
  const name = process.env.WORKER_FUNCTION;
  if (!name) throw new Error("WORKER_FUNCTION is not set");
  await new LambdaClient({}).send(
    new InvokeCommand({ FunctionName: name, InvocationType: "Event", Payload: Buffer.from(JSON.stringify(job)) }),
  );
}
