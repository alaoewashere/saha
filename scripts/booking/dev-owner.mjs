import { spawn } from 'node:child_process';
import { loadDevelopmentEnvFile } from '../auth-poc/harness.mjs';
const config = await loadDevelopmentEnvFile();
const env = {
  ...process.env,
  NEXT_PUBLIC_SUPABASE_URL: config.SUPABASE_URL,
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: config.SUPABASE_PUBLISHABLE_KEY,
};
for (const key of Object.keys(env))
  if (/SECRET|SERVICE_ROLE|PASSWORD|DATABASE_URL|ACCESS_TOKEN/.test(key))
    delete env[key];
const child = spawn(
  'pnpm',
  [
    '--filter',
    process.argv.includes('--admin') ? '@saha/admin-web' : '@saha/owner-web',
    'dev',
  ],
  {
    stdio: 'inherit',
    env,
  },
);
child.on('exit', (code) => {
  process.exitCode = code ?? 1;
});
for (const signal of ['SIGINT', 'SIGTERM'])
  process.on(signal, () => child.kill(signal));
