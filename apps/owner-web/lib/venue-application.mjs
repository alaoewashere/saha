export function parseMinorAmount(value, market) {
  if (market === 'IQ') {
    if (!/^\d{1,12}$/.test(value)) return null;
    const amount = Number(value);
    return Number.isSafeInteger(amount) && amount > 0 ? amount : null;
  }
  if (market === 'TR') {
    const match = /^(\d{1,10})(?:\.(\d{1,2}))?$/.exec(value);
    if (!match) return null;
    const amount =
      Number(match[1]) * 100 + Number((match[2] ?? '').padEnd(2, '0') || '0');
    return Number.isSafeInteger(amount) && amount > 0 ? amount : null;
  }
  return null;
}

export function isValidMarketIban(value, market) {
  const iban = String(value ?? '').replace(/\s/g, '').toUpperCase();
  // Iraq: IQ + 2 check digits + 4-letter bank ID + 3-digit branch + 12-digit account.
  if (market === 'IQ' && !/^IQ[0-9]{2}[A-Z]{4}[0-9]{15}$/.test(iban)) return false;
  // Türkiye: TR + 2 check digits + 5-digit bank ID + 1 reserved digit + 16 alphanumeric.
  if (market === 'TR' && !/^TR[0-9]{8}[A-Z0-9]{16}$/.test(iban)) return false;
  if (market !== 'IQ' && market !== 'TR') return false;

  const rearranged = `${iban.slice(4)}${iban.slice(0, 4)}`;
  let remainder = 0;
  for (const character of rearranged) {
    const expanded = /[0-9]/.test(character)
      ? character
      : String(character.charCodeAt(0) - 55);
    for (const digit of expanded) {
      remainder = (remainder * 10 + Number(digit)) % 97;
    }
  }
  return remainder === 1;
}
