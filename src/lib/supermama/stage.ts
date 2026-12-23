// The optional "pregnancy week / baby age" note of a request. It is health data, so it is only sent when the person
// ticks the separate box (share_stage); the server drops it otherwise.
import { fill } from '@/lib/feature-text';

const DAY = 86_400_000;

export function pregnancyWeekFromDue(dueDate: Date, now: Date): number | null {
  const daysLeft = Math.round((dueDate.getTime() - now.getTime()) / DAY);
  const week = Math.floor((280 - daysLeft) / 7);
  return week >= 1 && week <= 42 ? week : null;
}

export function babyMonths(birth: Date, now: Date): number | null {
  if (birth.getTime() > now.getTime()) return null;
  let months = (now.getFullYear() - birth.getFullYear()) * 12 + now.getMonth() - birth.getMonth();
  if (now.getDate() < birth.getDate()) months -= 1;
  return months >= 0 && months <= 36 ? months : null;
}

export function stageNote(input: { lifeStage: string | null; dueDate: Date | null; babyBirthDate: Date | null; now?: Date },
  text: { stage_week: string; stage_baby: string }): string | null {
  const now = input.now ?? new Date();
  if (input.lifeStage === 'bump' && input.dueDate) {
    const week = pregnancyWeekFromDue(new Date(input.dueDate), now);
    return week ? fill(text.stage_week, { n: week }).slice(0, 60) : null;
  }
  if (input.lifeStage === 'mommy' && input.babyBirthDate) {
    const months = babyMonths(new Date(input.babyBirthDate), now);
    return months !== null ? fill(text.stage_baby, { n: months }).slice(0, 60) : null;
  }
  return null;
}
