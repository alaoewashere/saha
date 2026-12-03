import { readFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
const root = new URL('../../', import.meta.url);
if (
  readFileSync(new URL('supabase/.temp/project-ref', root), 'utf8').trim() !==
  'xnwjoevmzlnayxfyxwtr'
)
  throw Error('Development link required');
const sql = readFileSync(
  new URL('./seed-development.sql', import.meta.url),
  'utf8',
);
try {
  execFileSync(
    'supabase',
    ['db', 'query', '--linked', '--yes', '-o', 'json', `BEGIN; ${sql} COMMIT;`],
    { cwd: root, stdio: ['ignore', 'pipe', 'pipe'], timeout: 90000 },
  );
  console.log(
    'Two explicitly labelled Development discovery fixtures are available. No real bank details, reviews, photos or payments were invented.',
  );
} catch {
  console.error(
    'Development fixture operation failed; sensitive details suppressed.',
  );
  process.exitCode = 1;
}
