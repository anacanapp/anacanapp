// Community "Supermama" label: which post authors are Supermama staff. Lookups from many post cards are batched into
// one supermama_staff_labels_v1 call (at most 200 ids) and cached for the session. The server answers nothing while
// the community_label flag is off.

type Fetch = (ids: string[]) => Promise<string[]>;

export function createLabelBatcher(fetchIds: Fetch, delayMs = 40) {
  const known = new Map<string, boolean>();
  let queue = new Set<string>();
  let waiting: Array<() => void> = [];
  let timer: ReturnType<typeof setTimeout> | null = null;

  const flush = async () => {
    timer = null;
    const ids = [...queue].slice(0, 200);
    const rest = [...queue].slice(200);
    queue = new Set(rest);
    const done = waiting;
    waiting = [];
    let staff: string[] = [];
    try { staff = await fetchIds(ids); } catch { staff = []; }
    const set = new Set(staff);
    for (const id of ids) known.set(id, set.has(id));
    done.forEach((resolve) => resolve());
    if (queue.size) timer = setTimeout(() => void flush(), delayMs);
  };

  return {
    async isStaff(userId: string): Promise<boolean> {
      if (known.has(userId)) return known.get(userId)!;
      queue.add(userId);
      await new Promise<void>((resolve) => {
        waiting.push(resolve);
        if (!timer) timer = setTimeout(() => void flush(), delayMs);
      });
      return known.get(userId) ?? false;
    },
    clear() { known.clear(); },
  };
}
