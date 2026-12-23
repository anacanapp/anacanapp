import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { describe, expect, it } from 'vitest';
import { ALL_SINKS, CATALOG_EVENTS, EVENT_CATALOG, FIREBASE_EVENT_NAME, FIREBASE_RESERVED_PREFIXES, LEGACY_SINKS, SINK_CONSENT, sinksFor } from './events';
import { LEGACY_EVENT_CATEGORIES, eventCategory } from './sinks';
import { FACEBOOK_EVENT_MAP } from '@/lib/facebook-events';
import { TIKTOK_EVENT_MAP } from '@/lib/tiktok-events';

// Names Firebase reserves for automatically collected events (logEvent rejects them).
const FIREBASE_RESERVED = ['ad_activeview', 'ad_click', 'ad_exposure', 'ad_impression', 'ad_query', 'adunit_exposure', 'app_clear_data',
  'app_exception', 'app_install', 'app_remove', 'app_store_refund', 'app_update', 'app_upgrade', 'dynamic_link_app_open',
  'dynamic_link_app_update', 'dynamic_link_first_open', 'error', 'first_open', 'first_visit', 'in_app_purchase', 'notification_dismiss',
  'notification_foreground', 'notification_open', 'notification_receive', 'os_update', 'session_start', 'user_engagement'];

describe('analytics event catalog', () => {
  it('uses names Firebase accepts', () => {
    for (const name of CATALOG_EVENTS) {
      expect(name, name).toMatch(FIREBASE_EVENT_NAME);
      expect(FIREBASE_RESERVED).not.toContain(name);
      expect(FIREBASE_RESERVED_PREFIXES.some(prefix => name.startsWith(prefix))).toBe(false);
    }
  });

  it('declares only known sinks, each with a consent rule', () => {
    for (const name of CATALOG_EVENTS) {
      const { sinks, fires, category } = EVENT_CATALOG[name];
      expect(fires.length).toBeGreaterThan(10);
      expect(category).toMatch(/^[a-z_]+$/);
      expect(sinks.length).toBeGreaterThan(0);
      for (const sink of sinks) expect(ALL_SINKS).toContain(sink);
    }
    for (const sink of ALL_SINKS) expect(SINK_CONSENT[sink]).toBeDefined();
  });

  it('every catalog event goes to the analytics sinks', () => {
    for (const name of CATALOG_EVENTS) expect(EVENT_CATALOG[name].sinks).toEqual(expect.arrayContaining(['firebase', 'internal', 'mixpanel']));
  });

  it('matches the Meta and TikTok allowlists exactly, so the docs describe real delivery', () => {
    for (const name of CATALOG_EVENTS) {
      const sinks = EVENT_CATALOG[name].sinks;
      expect(sinks.includes('meta'), `meta ${name}`).toBe(Object.prototype.hasOwnProperty.call(FACEBOOK_EVENT_MAP, name));
      expect(sinks.includes('tiktok'), `tiktok ${name}`).toBe(Object.prototype.hasOwnProperty.call(TIKTOK_EVENT_MAP, name));
    }
  });

  it('never sends health usage events to ad sinks', () => {
    for (const name of CATALOG_EVENTS.filter(event => EVENT_CATALOG[event].category === 'health')) {
      expect(EVENT_CATALOG[name].sinks).not.toContain('meta');
      expect(EVENT_CATALOG[name].sinks).not.toContain('tiktok');
    }
    expect(CATALOG_EVENTS.filter(name => EVENT_CATALOG[name].category === 'health').sort())
      .toEqual(['baby_log_added', 'cycle_logged', 'pregnancy_tracker_viewed']);
  });

  it('routes Customer.io only for community posts (its only tracked event)', () => {
    expect(CATALOG_EVENTS.filter(name => EVENT_CATALOG[name].sinks.includes('customerio'))).toEqual(['community_post_created']);
  });

  it('keeps the internal event_category of events that existed before the catalog', () => {
    for (const name of CATALOG_EVENTS) {
      if (LEGACY_EVENT_CATEGORIES[name]) expect(eventCategory(name), name).toBe(LEGACY_EVENT_CATEGORIES[name]);
    }
    expect(eventCategory('tool_opened')).toBe('tools');
    expect(eventCategory('something_new')).toBe('general');
  });

  it('gives legacy events the previous fan-out', () => {
    expect(sinksFor('tool_opened')).toEqual(LEGACY_SINKS);
    expect(sinksFor('sign_up')).toBe(EVENT_CATALOG.sign_up.sinks);
    expect(LEGACY_SINKS).not.toContain('customerio');
  });

  it('is documented in docs/analytics/EVENTS.md', () => {
    const doc = readFileSync(resolve(__dirname, '../../../docs/analytics/EVENTS.md'), 'utf8');
    for (const name of CATALOG_EVENTS) expect(doc, name).toContain(`\`${name}\``);
  });
});
