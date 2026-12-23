import { describe, expect, it, vi } from 'vitest';
import { crmGate, CRM_SECTIONS, sectionsFor } from './access';
import { crmBackendConfig, crmStorageKey, functionsUrl } from './config';
import { fileExt, uploadToSignedUrl } from './upload';
import { framingAllowed, parentOriginOf, WIDGET_TEXT, widgetErrorText, widgetLang } from './widget/logic';

describe('CRM auth guard', () => {
  it('asks for sign-in without a session or when the server says so', () => {
    expect(crmGate(false, null, null)).toEqual({ state: 'login' });
    expect(crmGate(true, null, 'SM_LOGIN')).toEqual({ state: 'login' });
  });
  it('refuses accounts the server does not know as staff', () => {
    expect(crmGate(true, null, 'SM_STAFF_ONLY')).toEqual({ state: 'denied' });
    expect(crmGate(true, { role: 'mum' }, null)).toEqual({ state: 'denied' });
    expect(crmGate(true, null, null)).toEqual({ state: 'denied' });
  });
  it('shows an error for other failures and opens for staff roles', () => {
    expect(crmGate(true, null, 'SM_UNAVAILABLE')).toEqual({ state: 'error' });
    for (const role of ['owner', 'manager', 'trainer', 'admin'] as const) expect(crmGate(true, { role }, null)).toEqual({ state: 'ok', role });
  });
  it('has the 7 sections and keeps contacts and money away from trainers', () => {
    expect(CRM_SECTIONS).toEqual(['today', 'clients', 'calendar', 'sales', 'promo', 'team', 'settings']);
    expect(sectionsFor('manager')).toEqual(CRM_SECTIONS);
    expect(sectionsFor('trainer')).toEqual(['today', 'calendar', 'team']);
  });
});

describe('CRM backend configuration', () => {
  it('only talks to the managed API', () => {
    expect(crmBackendConfig({ VITE_SUPABASE_URL: 'https://api.anacan.az', VITE_SUPABASE_PUBLISHABLE_KEY: 'pk' })).toEqual({ url: 'https://api.anacan.az', key: 'pk' });
    expect(() => crmBackendConfig({ VITE_SUPABASE_URL: 'https://example.supabase.co', VITE_SUPABASE_PUBLISHABLE_KEY: 'pk' })).toThrow('SUPERMAMA_CRM_MANAGED_CONFIGURATION_REQUIRED');
    expect(() => crmBackendConfig({ VITE_SUPABASE_URL: 'https://api.anacan.az', VITE_SUPABASE_PUBLISHABLE_KEY: ' ' })).toThrow();
  });
  it('keeps its own session key and function URLs', () => {
    expect(crmStorageKey('https://api.anacan.az')).toBe('anacan-supermama-crm-auth-v1:api.anacan.az');
    expect(functionsUrl('supermama-widget', { VITE_SUPABASE_URL: 'https://gcp.anacan.az', VITE_SUPABASE_PUBLISHABLE_KEY: 'pk' }))
      .toBe('https://gcp.anacan.az/functions/v1/supermama-widget');
  });
});

class FakeXhr {
  static last: FakeXhr;
  method = ''; url = ''; headers: Record<string, string> = {}; status = 0; body: unknown;
  upload: { onprogress: ((e: { lengthComputable: boolean; loaded: number; total: number }) => void) | null } = { onprogress: null };
  onload: (() => void) | null = null; onerror: (() => void) | null = null; onabort: (() => void) | null = null;
  constructor() { FakeXhr.last = this; }
  open(method: string, url: string) { this.method = method; this.url = url; }
  setRequestHeader(name: string, value: string) { this.headers[name] = value; }
  send(body: unknown) { this.body = body; }
  abort() { this.onabort?.(); }
}
const fakeXhr = () => new FakeXhr() as unknown as XMLHttpRequest;

describe('signed upload', () => {
  it('PUTs the file with progress and resolves on 2xx', async () => {
    const progress = vi.fn();
    const done = uploadToSignedUrl('https://api.anacan.az/storage/v1/object/upload/sign/x?token=t', new Blob(['abc']), 'video/mp4', { apikey: 'pk', onProgress: progress, xhr: fakeXhr });
    const xhr = FakeXhr.last;
    expect(xhr.method).toBe('PUT');
    expect(xhr.headers).toMatchObject({ 'content-type': 'video/mp4', 'x-upsert': 'false', apikey: 'pk' });
    xhr.upload.onprogress?.({ lengthComputable: true, loaded: 50, total: 100 });
    expect(progress).toHaveBeenCalledWith(0.5);
    xhr.status = 200; xhr.onload?.();
    await expect(done).resolves.toBeUndefined();
  });
  it('rejects on HTTP errors, network errors, abort and non-https URLs', async () => {
    const failed = uploadToSignedUrl('https://x/y', new Blob(['a']), 'image/png', { apikey: 'pk', xhr: fakeXhr });
    FakeXhr.last.status = 400; FakeXhr.last.onload?.();
    await expect(failed).rejects.toThrow('UPLOAD_HTTP_400');
    const offline = uploadToSignedUrl('https://x/y', new Blob(['a']), 'image/png', { apikey: 'pk', xhr: fakeXhr });
    FakeXhr.last.onerror?.();
    await expect(offline).rejects.toThrow('UPLOAD_NETWORK');
    const controller = new AbortController();
    const aborted = uploadToSignedUrl('https://x/y', new Blob(['a']), 'image/png', { apikey: 'pk', xhr: fakeXhr, signal: controller.signal });
    controller.abort();
    await expect(aborted).rejects.toThrow('UPLOAD_ABORTED');
    await expect(uploadToSignedUrl('http://x/y', new Blob(['a']), 'image/png', { apikey: 'pk', xhr: fakeXhr })).rejects.toThrow('UPLOAD_URL_INVALID');
  });
  it('reads file extensions', () => {
    expect(fileExt('Dərs 1.MP4')).toBe('mp4');
    expect(fileExt('noext')).toBe('');
  });
});

describe('website request form', () => {
  it('picks the language from the embed and falls back to az', () => {
    expect(widgetLang('?lang=ru')).toBe('ru');
    expect(widgetLang('?lang=tr')).toBe('az');
  });
  it('has the same copy keys in every language and no em dashes', () => {
    const keys = Object.keys(WIDGET_TEXT.az).sort();
    for (const lang of ['ru', 'en'] as const) expect(Object.keys(WIDGET_TEXT[lang]).sort()).toEqual(keys);
    for (const lang of ['az', 'en'] as const) expect(Object.values(WIDGET_TEXT[lang]).join(' ')).not.toContain('—');
  });
  it('only renders inside the partner sites', () => {
    const allowed = ['https://supermama.az'];
    expect(framingAllowed(null, true, allowed)).toBe(true);
    expect(framingAllowed('https://supermama.az', false, allowed)).toBe(true);
    expect(framingAllowed('https://super.anacan.az', false, allowed)).toBe(true);
    expect(framingAllowed('https://evil.example', false, allowed)).toBe(false);
    expect(framingAllowed(null, false, allowed)).toBe(false);
    expect(parentOriginOf(['https://supermama.az'], '')).toBe('https://supermama.az');
    expect(parentOriginOf(undefined, 'https://supermama.az/kurslar')).toBe('https://supermama.az');
    expect(parentOriginOf(undefined, '')).toBeNull();
  });
  it('maps server answers to copy', () => {
    expect(widgetErrorText('rate_limited', WIDGET_TEXT.en)).toBe(WIDGET_TEXT.en.err_rate);
    expect(widgetErrorText(undefined, WIDGET_TEXT.az)).toBe(WIDGET_TEXT.az.err_generic);
  });
});
