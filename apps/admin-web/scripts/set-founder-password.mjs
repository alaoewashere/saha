import { createClient } from '@supabase/supabase-js';
import { createInterface } from 'node:readline/promises';
import { stdin, stdout } from 'node:process';

const projectUrl = 'https://bifarfiannbergjsgkzz.supabase.co';
class SafeFailure extends Error {}

function readHidden(prompt) {
  const input = process.stdin;
  if (!input.isTTY || !process.stdout.isTTY) {
    throw new SafeFailure('Run this command directly in an interactive terminal.');
  }

  process.stdout.write(prompt);
  const wasRaw = input.isRaw;
  input.setEncoding('utf8');
  input.setRawMode(true);
  input.resume();

  return new Promise((resolve, reject) => {
    let value = '';
    const finish = (error) => {
      input.off('data', onData);
      input.setRawMode(wasRaw);
      input.pause();
      process.stdout.write('\n');
      if (error) reject(error);
      else resolve(value);
    };
    const onData = (chunk) => {
      for (const character of chunk) {
        if (character === '\u0003') {
          finish(new Error('Cancelled.'));
          return;
        }
        if (character === '\r' || character === '\n') {
          finish();
          return;
        }
        if (character === '\u007f' || character === '\b') {
          value = Array.from(value).slice(0, -1).join('');
        } else if (character >= ' ') {
          value += character;
        }
      }
    };
    input.on('data', onData);
  });
}

async function main() {
  const founderEmail = process.env.SAHA_FOUNDER_EMAIL?.trim();
  if (!founderEmail) {
    throw new SafeFailure('Set SAHA_FOUNDER_EMAIL in your shell before running this command.');
  }

  process.stdout.write(
    `This changes the founder account password in the fixed Supabase project:\n${projectUrl}\n`,
  );
  process.stdout.write(`Account: ${founderEmail}\n\n`);

  const confirmationPrompt = createInterface({ input: stdin, output: stdout });
  const confirmation = await confirmationPrompt.question(
    `Type SET PASSWORD FOR ${founderEmail} to continue: `,
  );
  confirmationPrompt.close();
  if (confirmation !== `SET PASSWORD FOR ${founderEmail}`) {
    process.stdout.write('Cancelled; no account changes were made.\n');
    return;
  }

  let secretKey = await readHidden('Paste the active project secret key (input hidden): ');
  if (!secretKey.startsWith('sb_secret_')) {
    secretKey = '';
    throw new SafeFailure('Expected a modern Supabase secret key; no request was sent.');
  }

  let password = await readHidden('Choose a new password (input hidden): ');
  let passwordAgain = await readHidden('Enter the new password again (input hidden): ');
  if (password.length < 12 || password.length > 128) {
    secretKey = '';
    password = '';
    passwordAgain = '';
    throw new SafeFailure('Password must be between 12 and 128 characters; no request was sent.');
  }
  if (password !== passwordAgain) {
    secretKey = '';
    password = '';
    passwordAgain = '';
    throw new SafeFailure('Passwords did not match; no request was sent.');
  }
  passwordAgain = '';

  const supabase = createClient(projectUrl, secretKey, {
    auth: {
      autoRefreshToken: false,
      detectSessionInUrl: false,
      persistSession: false,
    },
  });
  secretKey = '';

  let page = 1;
  let matches = [];
  while (true) {
    const { data, error } = await supabase.auth.admin.listUsers({
      page,
      perPage: 1000,
    });
    if (error) {
      password = '';
      throw new SafeFailure('Auth account lookup failed; no password change was attempted.');
    }

    matches = data.users.filter(
      (user) => user.email?.toLowerCase() === founderEmail,
    );
    if (matches.length > 0 || data.users.length < 1000) break;
    page += 1;
  }

  if (matches.length !== 1) {
    password = '';
    throw new SafeFailure(
      matches.length === 0
        ? 'No matching Auth account was found; no password change was attempted.'
        : 'More than one matching Auth account was found; no password change was attempted.',
    );
  }

  const { error } = await supabase.auth.admin.updateUserById(matches[0].id, {
    password,
  });
  password = '';
  if (error) {
    throw new SafeFailure(
      'Password update did not return success. The request may have reached Auth; do not rerun immediately.',
    );
  }

  process.stdout.write(
    'Password updated successfully. Sign in at http://localhost:3001/en/admin/login.\n',
  );
}

main().catch((error) => {
  process.stderr.write(
    error instanceof SafeFailure
      ? `${error.message}\n`
      : 'Unexpected failure. Sensitive values were not printed. If the password update request began, verify account access before retrying.\n',
  );
  process.exitCode = 1;
});
