// Finance forecasts. The Flutter app has the same logic in
// rova/app/lib/logic/forecast.dart; keep the two in step.
import type { Item } from "./collections.js";

const n = (v: unknown) => (typeof v === "number" && Number.isFinite(v) ? v : Number(v) || 0);
const s = (v: unknown) => (typeof v === "string" ? v : "");

export function daysInMonth(y: number, m: number) {
  return new Date(Date.UTC(y, m, 0)).getUTCDate(); // m is 1-based
}

/** YYYY-MM-DD → {y,m,d}. */
export function parts(date: string) {
  const [y, m, d] = date.slice(0, 10).split("-").map(Number);
  return { y, m, d };
}

function addDays(date: string, k: number) {
  const { y, m, d } = parts(date);
  return new Date(Date.UTC(y, m - 1, d + k)).toISOString().slice(0, 10);
}

const round10 = (v: number) => Math.round(v / 10) * 10;
const FIXED_CATEGORIES = new Set(["subscription", "bill"]);

export interface PersonalForecast {
  month: string;
  spent: number;
  budget: number;
  daysLeft: number;
  upcomingSubs: { name: string; amount: number; day: number; used: boolean }[];
  upcomingBills: { name: string; amount: number; day: number }[];
  subsRest: number;
  billsRest: number;
  avgDaily: number;
  variableRest: number;
  need: number;
  needLow: number;
  needHigh: number;
  projected: number;
  overBudget: number;
  nextMonth: number;
  monthlySubs: number;
  unusedSubs: { name: string; amount: number }[];
  byCategory: Record<string, number>;
}

export function personalForecast(
  today: string,
  budget: number,
  txns: Item[],
  subs: Item[],
  bills: Item[],
): PersonalForecast {
  const { y, m, d } = parts(today);
  const dim = daysInMonth(y, m);
  const monthKey = today.slice(0, 7);
  const personal = txns.filter((t) => !t.income && (!t.scope || t.scope === "personal"));

  const thisMonth = personal.filter((t) => s(t.date).slice(0, 7) === monthKey && s(t.date).slice(0, 10) <= today);
  const spent = thisMonth.reduce((a, t) => a + n(t.amount), 0);
  const byCategory: Record<string, number> = {};
  for (const t of thisMonth) {
    const c = s(t.category) || "other";
    byCategory[c] = (byCategory[c] ?? 0) + n(t.amount);
  }

  const from = addDays(today, -29);
  const variable = personal.filter((t) => {
    const dt = s(t.date).slice(0, 10);
    return dt >= from && dt <= today && !FIXED_CATEGORIES.has(s(t.category));
  });
  const avgDaily = variable.reduce((a, t) => a + n(t.amount), 0) / 30;
  const daysLeft = dim - d;

  const activeSubs = subs.filter((x) => x.active !== false);
  const activeBills = bills.filter((x) => x.active !== false);
  const dueDay = (x: Item) => Math.min(Math.max(1, Math.round(n(x.day))), dim);
  const upcomingSubs = activeSubs
    .filter((x) => dueDay(x) > d)
    .map((x) => ({ name: s(x.name), amount: n(x.amount), day: dueDay(x), used: x.used !== false }))
    .sort((a, b) => a.day - b.day);
  const upcomingBills = activeBills
    .filter((x) => dueDay(x) > d)
    .map((x) => ({ name: s(x.name), amount: n(x.amount), day: dueDay(x) }))
    .sort((a, b) => a.day - b.day);
  const subsRest = upcomingSubs.reduce((a, x) => a + x.amount, 0);
  const billsRest = upcomingBills.reduce((a, x) => a + x.amount, 0);
  const variableRest = avgDaily * daysLeft;
  const need = subsRest + billsRest + variableRest;
  const projected = spent + need;

  const nm = m === 12 ? { y: y + 1, m: 1 } : { y, m: m + 1 };
  const monthlySubs = activeSubs.reduce((a, x) => a + n(x.amount), 0);
  const monthlyBills = activeBills.reduce((a, x) => a + n(x.amount), 0);
  const nextMonth = monthlySubs + monthlyBills + avgDaily * daysInMonth(nm.y, nm.m);

  return {
    month: monthKey,
    spent: Math.round(spent),
    budget,
    daysLeft,
    upcomingSubs,
    upcomingBills,
    subsRest: Math.round(subsRest),
    billsRest: Math.round(billsRest),
    avgDaily: Math.round(avgDaily * 10) / 10,
    variableRest: Math.round(variableRest),
    need: Math.round(need),
    needLow: round10(subsRest + billsRest + variableRest * 0.85),
    needHigh: round10(subsRest + billsRest + variableRest * 1.2),
    projected: Math.round(projected),
    overBudget: budget > 0 ? Math.round(projected - budget) : 0,
    nextMonth: round10(nextMonth),
    monthlySubs: Math.round(monthlySubs),
    unusedSubs: activeSubs.filter((x) => x.used === false).map((x) => ({ name: s(x.name), amount: n(x.amount) })),
    byCategory,
  };
}

export type Scenario = "cautious" | "base" | "optimistic";
const UNSURE_SHARE: Record<Scenario, number> = { cautious: 0.5, base: 0.85, optimistic: 1 };

export interface BizForecast {
  biz: string;
  name: string;
  cash: number;
  inflow: number;
  outflow: number;
  endCash: number;
  lowPoint: { date: string; cash: number };
  runwayMonths: number | null;
  risks: string[];
  daily: { date: string; cash: number }[];
}

export function bizForecast(
  today: string,
  businesses: Item[],
  flows: Item[],
  scenario: Scenario = "base",
  only?: string,
): { scenario: Scenario; total: Omit<BizForecast, "biz" | "name" | "risks">; items: BizForecast[] } {
  const { y, m } = parts(today);
  const monthEnd = `${today.slice(0, 7)}-${String(daysInMonth(y, m)).padStart(2, "0")}`;
  const horizon30 = addDays(today, 30);
  const share = UNSURE_SHARE[scenario];
  const items: BizForecast[] = [];

  for (const b of businesses) {
    if (only && b.id !== only) continue;
    const mine = flows.filter((f) => f.biz === b.id);
    const weight = (f: Item) => (f.dir === "in" && f.sure === false ? share : 1);
    const inMonth = mine.filter((f) => s(f.date) >= today && s(f.date) <= monthEnd);
    const inflow = inMonth.filter((f) => f.dir === "in").reduce((a, f) => a + n(f.amount) * weight(f), 0);
    const outflow = inMonth.filter((f) => f.dir === "out").reduce((a, f) => a + n(f.amount), 0);
    const cash = n(b.cash);

    const daily: { date: string; cash: number }[] = [];
    let running = cash;
    let low = { date: today, cash };
    for (let dt = today; dt <= monthEnd; dt = addDays(dt, 1)) {
      for (const f of inMonth.filter((x) => s(x.date).slice(0, 10) === dt)) {
        running += (f.dir === "in" ? 1 : -1) * n(f.amount) * weight(f);
      }
      daily.push({ date: dt, cash: Math.round(running) });
      if (running < low.cash) low = { date: dt, cash: Math.round(running) };
    }

    const next30 = mine.filter((f) => s(f.date) >= today && s(f.date) <= horizon30);
    const burn =
      next30.filter((f) => f.dir === "out").reduce((a, f) => a + n(f.amount), 0) -
      next30.filter((f) => f.dir === "in").reduce((a, f) => a + n(f.amount) * weight(f), 0);
    const runwayMonths = burn > 0 ? Math.round((cash / burn) * 10) / 10 : null;

    const risks: string[] = [];
    if (low.cash < 0) risks.push(`Kassa ${low.date} tarixində mənfiyə düşür (${low.cash}).`);
    if (runwayMonths !== null && runwayMonths < 6) risks.push(`Pul ${runwayMonths} aya çatır.`);
    const unsure = inMonth.filter((f) => f.dir === "in" && f.sure === false);
    if (unsure.length) {
      risks.push(`${unsure.length} təsdiqlənməmiş daxilolma: ${unsure.map((f) => s(f.note) || n(f.amount)).join(", ")}.`);
    }

    items.push({
      biz: b.id,
      name: s(b.name),
      cash: Math.round(cash),
      inflow: Math.round(inflow),
      outflow: Math.round(outflow),
      endCash: Math.round(cash + inflow - outflow),
      lowPoint: low,
      runwayMonths,
      risks,
      daily,
    });
  }

  const sum = (k: "cash" | "inflow" | "outflow" | "endCash") => items.reduce((a, x) => a + x[k], 0);
  const totalDaily = items.length
    ? items[0].daily.map((p, i) => ({ date: p.date, cash: items.reduce((a, x) => a + (x.daily[i]?.cash ?? 0), 0) }))
    : [];
  const totalLow = totalDaily.reduce((lo, p) => (p.cash < lo.cash ? p : lo), { date: today, cash: sum("cash") });
  const runways = items.map((x) => x.runwayMonths).filter((v): v is number => v !== null);
  return {
    scenario,
    total: {
      cash: sum("cash"),
      inflow: sum("inflow"),
      outflow: sum("outflow"),
      endCash: sum("endCash"),
      lowPoint: totalLow,
      runwayMonths: runways.length ? Math.min(...runways) : null,
      daily: totalDaily,
    },
    items,
  };
}
