import { readFile, writeFile } from 'node:fs/promises';
import { spawn } from 'node:child_process';
import { parseDevelopmentEnv } from '../auth-poc/harness.mjs';
const root = new URL('../../', import.meta.url);
const developmentEnvPath = new URL(
  '../../apps/customer/.env.development.local',
  import.meta.url,
);
const values = parseDevelopmentEnv(
  await readFile(developmentEnvPath, 'utf8'),
);
const ref = 'aqoqjretewnlmigaeqnf';
if (
  values.SAHA_ENVIRONMENT !== 'development' ||
  values.SAHA_DEV_SUPABASE_PROJECT_REF !== ref ||
  values.SUPABASE_URL !== `https://${ref}.supabase.co` ||
  !values.SUPABASE_PUBLISHABLE_KEY?.startsWith('sb_publishable_')
)
  throw Error('Dedicated Development public configuration required');
const mediaScanApiUrl = values.SAHA_MEDIA_SCAN_API_URL ??
  'http://localhost:3000/api/media/scan-booking-receipt';
const mediaScanEndpoint = new URL(mediaScanApiUrl);
if (
  !['http:', 'https:'].includes(mediaScanEndpoint.protocol) ||
  !['localhost', '127.0.0.1', '10.0.2.2'].includes(mediaScanEndpoint.hostname) ||
  mediaScanEndpoint.pathname !== '/api/media/scan-booking-receipt' ||
  mediaScanEndpoint.username || mediaScanEndpoint.password ||
  mediaScanEndpoint.search || mediaScanEndpoint.hash
) throw Error('Local Development receipt scan endpoint required');
const path = new URL('apps/customer/.env.development.json', root);
await writeFile(
  path,
  JSON.stringify({
    SUPABASE_URL: values.SUPABASE_URL,
    SUPABASE_PUBLISHABLE_KEY: values.SUPABASE_PUBLISHABLE_KEY,
    SAHA_MEDIA_SCAN_API_URL: mediaScanEndpoint.toString().replace(/\/$/, ''),
    SAHA_ALLOW_DEV_SUPABASE: true,
  }),
  { mode: 0o600 },
);
const mode = process.argv[2] ?? 'prepare';
const commands = {
  run: ['run', ...process.argv.slice(3)],
  'test-live': ['test', 'test/live_discovery_test.dart'],
  'build-android': ['build', 'apk', '--debug'],
  'build-ios': ['build', 'ios', '--no-codesign'],
};
if (mode === 'prepare') {
  console.log(
    'Prepared ignored Development public-only Dart configuration. No hosted request made.',
  );
} else {
  if (!commands[mode]) throw Error('Unsupported Flutter operation');
  const env = { ...process.env };
  for (const name of Object.keys(env))
    if (/SECRET|SERVICE_ROLE|PASSWORD|DATABASE_URL|ACCESS_TOKEN/.test(name))
      delete env[name];
  const child = spawn(
    'flutter',
    [...commands[mode], `--dart-define-from-file=${path.pathname}`],
    { cwd: new URL('apps/customer/', root), env, stdio: 'inherit' },
  );
  child.on('exit', (code) => {
    process.exitCode = code ?? 1;
  });
}
