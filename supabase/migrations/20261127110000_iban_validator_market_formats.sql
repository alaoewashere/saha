-- Align the trusted database validator with the country structures shown in
-- owner onboarding. Iraq uses a four-letter bank identifier; Türkiye's final
-- 16-character account component may be alphanumeric. No SWIFT/BIC is collected.
CREATE OR REPLACE FUNCTION app_private.booking_iban_is_valid(p_market text, p_iban text)
RETURNS boolean
LANGUAGE plpgsql IMMUTABLE SECURITY DEFINER
SET search_path = pg_catalog AS $$
DECLARE
  iban text := upper(regexp_replace(coalesce(p_iban, ''), '\s', '', 'g'));
  rearranged text;
  remainder integer := 0;
  digit text;
  letter_value integer;
  i integer;
BEGIN
  IF p_market = 'IQ' THEN
    IF iban !~ '^IQ[0-9]{2}[A-Z]{4}[0-9]{15}$' THEN RETURN false; END IF;
  ELSIF p_market = 'TR' THEN
    IF iban !~ '^TR[0-9]{8}[A-Z0-9]{16}$' THEN RETURN false; END IF;
  ELSE
    RETURN false;
  END IF;
  rearranged := substring(iban FROM 5) || substring(iban FROM 1 FOR 4);
  FOR i IN 1..length(rearranged) LOOP
    digit := substring(rearranged FROM i FOR 1);
    IF digit ~ '^[0-9]$' THEN
      remainder := (remainder * 10 + digit::integer) % 97;
    ELSE
      letter_value := ascii(digit) - ascii('A') + 10;
      remainder := (remainder * 10 + letter_value / 10) % 97;
      remainder := (remainder * 10 + letter_value % 10) % 97;
    END IF;
  END LOOP;
  RETURN remainder = 1;
END;
$$;
