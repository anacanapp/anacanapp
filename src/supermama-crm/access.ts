// Who may use the CRM. The server is the authority (every supermama_crm_* RPC checks the staff role); this only
// chooses the screen: sign-in, "no access", or the CRM with the sections the role may open.
export type CrmRole = 'owner' | 'manager' | 'trainer' | 'admin';
export type CrmGate = { state: 'login' } | { state: 'denied' } | { state: 'error' } | { state: 'ok'; role: CrmRole };

export function crmGate(hasSession: boolean, me: { role?: unknown } | null, errorCode: string | null): CrmGate {
  if (!hasSession || errorCode === 'SM_LOGIN') return { state: 'login' };
  if (errorCode === 'SM_STAFF_ONLY') return { state: 'denied' };
  if (errorCode) return { state: 'error' };
  const role = me?.role;
  if (role === 'owner' || role === 'manager' || role === 'trainer' || role === 'admin') return { state: 'ok', role };
  return { state: 'denied' };
}

export type CrmSection = 'today' | 'clients' | 'calendar' | 'sales' | 'promo' | 'team' | 'settings';
export const CRM_SECTIONS: CrmSection[] = ['today', 'clients', 'calendar', 'sales', 'promo', 'team', 'settings'];

/** Trainers see the day, the calendar and the team (questions); people's contact data and money stay with managers. */
export function sectionsFor(role: CrmRole): CrmSection[] {
  return role === 'trainer' ? ['today', 'calendar', 'team'] : CRM_SECTIONS;
}
