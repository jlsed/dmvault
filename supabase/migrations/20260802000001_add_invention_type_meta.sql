-- Migration: add display metadata (description + tag) to the type_of_invention
-- lookup so the intake form can render rich selectable cards driven by the DB
-- instead of hard-coded frontend copy.

-- ─── Columns ────────────────────────────────────────────────────────────────

ALTER TABLE private.type_of_invention
  ADD COLUMN IF NOT EXISTS description text NOT NULL DEFAULT '',
  ADD COLUMN IF NOT EXISTS tag         text NOT NULL DEFAULT '';

-- ─── Seed metadata for the existing lookup rows ─────────────────────────────

UPDATE private.type_of_invention SET
  description = 'Exclusive 20-year monopoly right for a new process, machine, or chemical composition.',
  tag         = 'Novel Technical Process / Apparatus'
WHERE name = 'Patent';

UPDATE private.type_of_invention SET
  description = 'Shorter 7-10 year protection for technical improvements with lower inventive step.',
  tag         = 'Incremental Innovation / Petty Patent'
WHERE name = 'Utility Model';

UPDATE private.type_of_invention SET
  description = 'Visual design and external configuration of an industrial or handicraft object.',
  tag         = 'Aesthetic Shape, Texture & Ornament'
WHERE name = 'Industrial Design';

UPDATE private.type_of_invention SET
  description = 'Distinctive sign or symbol identifying commercial origin of goods or services.',
  tag         = 'Logo, Brand Name, Slogan'
WHERE name = 'Trademark';

UPDATE private.type_of_invention SET
  description = 'Protection for original literary works, algorithmic firmware, and software source code.',
  tag         = 'Literary, Software, Source Code'
WHERE name = 'Copyright';

-- ─── Recreate the api view to expose the new columns ───────────────────────
-- The view is security_invoker; RLS on the base table already gates SELECT.

DROP VIEW IF EXISTS api.type_of_invention;

CREATE VIEW api.type_of_invention
  WITH (security_invoker = on) AS
  SELECT id, name, description, tag, created_at FROM private.type_of_invention;

GRANT SELECT ON api.type_of_invention TO authenticated, service_role;
