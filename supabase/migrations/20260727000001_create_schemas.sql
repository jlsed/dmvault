-- Migration: Create private + api schemas, revoke public defaults
-- Architecture: ALL tables in `private` (unreachable via PostgREST),
-- views/functions only in `api` (sole client-facing interface).

-- Revoke default privileges on public schema (left empty)
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE SELECT, INSERT, UPDATE, DELETE ON TABLES FROM anon, authenticated, service_role;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE EXECUTE ON FUNCTIONS FROM anon, authenticated, service_role;

-- Create schemas
CREATE SCHEMA private;
CREATE SCHEMA api;

-- Expose only 'api' to PostgREST (Dashboard → API Settings → Exposed schemas)
GRANT USAGE ON SCHEMA api TO authenticated, service_role;
