import 'server-only';

import {
  createDevelopmentAuthAdminClient,
  hasActiveAuthBan,
} from './supabase/auth-admin';

export type OwnerIdentity = {
  email: string | null;
  verifiedPhone: string | null;
  emailConfirmed: boolean;
  restricted: boolean;
  createdAt: string | null;
};

/** Resolve only the requested owners, independently, through the server-only Auth Admin API. */
export async function loadOwnerIdentities(userIds: string[]) {
  const identities = new Map<string, OwnerIdentity>();
  const uniqueIds = [...new Set(userIds)];
  if (!uniqueIds.length) return { identities, unavailable: false };

  let authAdmin;
  try {
    authAdmin = createDevelopmentAuthAdminClient();
  } catch {
    return { identities, unavailable: true };
  }

  let unavailable = false;
  for (let offset = 0; offset < uniqueIds.length; offset += 20) {
    const batch = uniqueIds.slice(offset, offset + 20);
    const results = await Promise.all(
      batch.map(async (userId) => {
        try {
          const { data, error } =
            await authAdmin.auth.admin.getUserById(userId);
          if (error || !data.user) return [userId, null] as const;
          return [
            userId,
            {
              email: data.user.email ?? null,
              verifiedPhone: data.user.phone_confirmed_at
                ? (data.user.phone ?? null)
                : null,
              emailConfirmed: Boolean(data.user.email_confirmed_at),
              restricted: hasActiveAuthBan(data.user.banned_until),
              createdAt: data.user.created_at ?? null,
            },
          ] as const;
        } catch {
          return [userId, null] as const;
        }
      }),
    );

    for (const [userId, identity] of results) {
      if (identity) identities.set(userId, identity);
      else unavailable = true;
    }
  }

  return { identities, unavailable };
}
