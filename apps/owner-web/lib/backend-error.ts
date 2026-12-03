export type BackendErrorKind =
  'missing-schema' | 'permission' | 'network' | 'unknown';

type SupabaseErrorLike = {
  code?: unknown;
  status?: unknown;
  message?: unknown;
  name?: unknown;
};

export function classifyBackendError(error: unknown): BackendErrorKind {
  const candidate = (
    error && typeof error === 'object' ? error : {}
  ) as SupabaseErrorLike;
  const code = typeof candidate.code === 'string' ? candidate.code : '';
  const status = typeof candidate.status === 'number' ? candidate.status : 0;
  const message =
    typeof candidate.message === 'string'
      ? candidate.message.toLowerCase()
      : '';
  const name =
    typeof candidate.name === 'string' ? candidate.name.toLowerCase() : '';

  if (['42P01', '42703', 'PGRST200', 'PGRST202', 'PGRST205'].includes(code))
    return 'missing-schema';
  if (
    code === '42501' ||
    status === 401 ||
    status === 403 ||
    /permission denied|row-level security|not authorized/.test(message)
  )
    return 'permission';
  if (
    /fetcherror|networkerror|fetch failed|failed to fetch|network request failed|econn|etimedout|enotfound/.test(
      `${name} ${message}`,
    )
  )
    return 'network';
  return 'unknown';
}

export function describeBackendErrors(errors: unknown[]) {
  const kinds = errors.filter(Boolean).map(classifyBackendError);
  if (kinds.includes('permission')) return 'permission';
  if (kinds.includes('missing-schema')) return 'missing-schema';
  if (kinds.includes('network')) return 'network';
  return kinds.length ? 'unknown' : null;
}
