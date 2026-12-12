import { describe, expect, it, vi, beforeEach } from 'vitest';
import { act, render, screen } from '@testing-library/react';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import type { ReactNode } from 'react';

const flags = vi.fn();
vi.mock('@/lib/supermama/app', () => ({
  useSupermamaFlags: () => flags(),
  SUPERMAMA_FLAGS_QUERY: ['supermama', 'flags'],
  smApi: {},
}));
vi.mock('@/store/userStore', () => ({ useUserStore: (pick: (s: { language: string }) => unknown) => pick({ language: 'az' }) }));

import SupermamaHomeCard from './SupermamaHomeCard';
import { parseSupermamaFlags, SUPERMAMA_FLAGS_OFF } from '@/lib/supermama/flags';
import { loadSupermamaText } from '@/data/supermama';

const wrap = (node: ReactNode) => <QueryClientProvider client={new QueryClient()}>{node}</QueryClientProvider>;

describe('Supermama home card gating', () => {
  // Copy is loaded first, so an empty render means the flags hid the card (not that text was still loading).
  beforeEach(async () => { flags.mockReset(); await loadSupermamaText('az'); });

  it('renders nothing while the flags are off', async () => {
    flags.mockReturnValue(SUPERMAMA_FLAGS_OFF);
    const { container } = await act(async () => render(wrap(<SupermamaHomeCard onOpen={() => undefined} />)));
    expect(container.textContent).toBe('');
  });

  it('renders nothing with home_card on but no section on', async () => {
    flags.mockReturnValue(parseSupermamaFlags({ enabled: true, home_card: true }));
    const { container } = await act(async () => render(wrap(<SupermamaHomeCard onOpen={() => undefined} />)));
    expect(container.textContent).toBe('');
  });

  it('shows the card when the switch, the card and a section are on', async () => {
    flags.mockReturnValue(parseSupermamaFlags({ enabled: true, home_card: true, requests: true }));
    await act(async () => { render(wrap(<SupermamaHomeCard onOpen={() => undefined} />)); });
    expect(screen.getByRole('button').textContent).toContain('Supermama');
  });
});
