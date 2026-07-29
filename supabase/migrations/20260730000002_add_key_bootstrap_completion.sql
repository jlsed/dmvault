-- A user_secret row is only considered usable after its recovery wrapping is
-- complete and the user has explicitly acknowledged the one-time recovery key.
ALTER TABLE private.user_secret
  ADD COLUMN recovery_confirmed_at timestamptz;

ALTER TABLE private.user_secret
  ADD CONSTRAINT user_secret_recovery_material_complete
  CHECK (
    (
      recovery_encrypted_private_key IS NULL
      AND recovery_salt IS NULL
      AND recovery_nonce IS NULL
      AND recovery_confirmed_at IS NULL
    )
    OR (recovery_encrypted_private_key IS NOT NULL AND recovery_salt IS NOT NULL AND recovery_nonce IS NOT NULL)
  );

CREATE OR REPLACE VIEW api.user_secret
  WITH (security_invoker = on) AS
  SELECT user_id, encrypted_private_key, public_key, pk_salt, pk_nonce,
         recovery_encrypted_private_key, recovery_salt, recovery_nonce,
         created_at, recovery_confirmed_at
  FROM private.user_secret;
