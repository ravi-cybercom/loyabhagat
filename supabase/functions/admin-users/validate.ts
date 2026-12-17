// Request checks for the admin-users function. Pure code, no network, so it
// can be unit tested with `deno test`.

export type AdminRequest =
  | { action: 'invite'; email: string; displayName: string | null; roles: string[] }
  | { action: 'set_active'; userId: string; active: boolean; reason: string | null }
  | { action: 'reset_mfa'; userId: string }
  | MarkDeceasedRequest;

export type MarkDeceasedRequest = {
  action: 'mark_deceased';
  devoteeId: string;
  dateOfDeath: string;
  isApproximate: boolean;
  location: string | null;
  notes: string | null;
};

export class BadRequest extends Error {}

const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const roleCodePattern = /^[a-z][a-z0-9_]*$/;
const datePattern = /^\d{4}-\d{2}-\d{2}$/;

function str(v: unknown): string | null {
  return typeof v === 'string' && v.trim() !== '' ? v.trim() : null;
}

function userIdOf(body: Record<string, unknown>): string {
  const id = str(body.user_id);
  if (!id || !uuidPattern.test(id)) throw new BadRequest('user_id must be a uuid');
  return id.toLowerCase();
}

export function parseRequest(body: unknown): AdminRequest {
  if (typeof body !== 'object' || body === null || Array.isArray(body)) {
    throw new BadRequest('body must be a JSON object');
  }
  const b = body as Record<string, unknown>;
  switch (b.action) {
    case 'invite': {
      const email = str(b.email)?.toLowerCase() ?? null;
      if (!email || email.length > 254 || !emailPattern.test(email)) {
        throw new BadRequest('a valid email is required');
      }
      const displayName = str(b.display_name);
      if (displayName && displayName.length > 120) throw new BadRequest('display_name is too long');
      const roles = b.roles ?? [];
      if (!Array.isArray(roles) || roles.some((r) => typeof r !== 'string' || !roleCodePattern.test(r))) {
        throw new BadRequest('roles must be a list of role codes');
      }
      return { action: 'invite', email, displayName, roles: [...new Set(roles as string[])] };
    }
    case 'set_active': {
      if (typeof b.active !== 'boolean') throw new BadRequest('active must be true or false');
      const reason = str(b.reason);
      if (reason && reason.length > 500) throw new BadRequest('reason is too long');
      return { action: 'set_active', userId: userIdOf(b), active: b.active, reason };
    }
    case 'reset_mfa':
      return { action: 'reset_mfa', userId: userIdOf(b) };
    case 'mark_deceased': {
      const devoteeId = str(b.devotee_id);
      if (!devoteeId || !uuidPattern.test(devoteeId)) throw new BadRequest('devotee_id must be a uuid');
      const date = str(b.date_of_death);
      if (!date || !datePattern.test(date) || Number.isNaN(Date.parse(date + 'T00:00:00Z'))) {
        throw new BadRequest('date_of_death must be a date (YYYY-MM-DD)');
      }
      if (b.is_approximate !== undefined && typeof b.is_approximate !== 'boolean') {
        throw new BadRequest('is_approximate must be true or false');
      }
      const location = str(b.location);
      if (location && location.length > 200) throw new BadRequest('location is too long');
      const notes = str(b.notes);
      if (notes && notes.length > 2000) throw new BadRequest('notes are too long');
      return {
        action: 'mark_deceased',
        devoteeId: devoteeId.toLowerCase(),
        dateOfDeath: date,
        isApproximate: b.is_approximate === true,
        location,
        notes,
      };
    }
    default:
      throw new BadRequest('unknown action');
  }
}

// A disabled user is banned in Supabase Auth so they cannot refresh their
// session or sign in again. 'none' lifts the ban.
export function banDuration(active: boolean): string {
  return active ? 'none' : '876000h';
}
