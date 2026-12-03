/**
 * A successful role lookup is protected by app_private.is_super_admin(), which
 * now requires an authenticated Auth session and an active code authorization
 * session bound to that exact Auth session. AAL claims are not an admin grant.
 */
export function isAuthorizedAdminSession({ activeRole, roleLookupFailed }) {
  return activeRole === true && roleLookupFailed === false;
}
