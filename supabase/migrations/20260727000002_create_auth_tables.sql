-- Migration: Login-module tables in `private` schema
-- Covers: RBAC (roles, permissions, role_permissions, user_permissions),
-- user profiles, encryption secrets, and audit logging.

-- ─── Enum ───────────────────────────────────────────────────────────────────

CREATE TYPE private.audit_severity AS ENUM ('warning', 'danger', 'neutral', 'notice');

-- ─── Roles ──────────────────────────────────────────────────────────────────

CREATE TABLE private.roles (
  role_id     uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  name        text        NOT NULL UNIQUE,
  description text,
  is_system   boolean     NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now(),
  updated_at  timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.roles ENABLE ROW LEVEL SECURITY;

-- ─── Permissions ────────────────────────────────────────────────────────────

CREATE TABLE private.permissions (
  permission_id uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
  key           text        NOT NULL UNIQUE,
  label         text        NOT NULL,
  description   text,
  category      text        NOT NULL,
  sort_order    integer     NOT NULL DEFAULT 0
);

ALTER TABLE private.permissions ENABLE ROW LEVEL SECURITY;

-- ─── User Profiles ──────────────────────────────────────────────────────────

CREATE TABLE private.user_profiles (
  user_id        uuid        PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role           text        NOT NULL DEFAULT 'User' REFERENCES private.roles(name) ON DELETE RESTRICT,
  first_name     text,
  middle_name    text,
  last_name      text,
  is_active      boolean     NOT NULL DEFAULT true,
  contact_number text,
  address        text,
  created_at     timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.user_profiles ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_user_profiles_role ON private.user_profiles(role);

-- ─── Role ↔ Permission (join) ──────────────────────────────────────────────

CREATE TABLE private.role_permissions (
  role          text        NOT NULL REFERENCES private.roles(name) ON DELETE CASCADE,
  permission_id uuid        NOT NULL REFERENCES private.permissions(permission_id) ON DELETE CASCADE,
  granted_at    timestamptz NOT NULL DEFAULT now(),
  granted_by    uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  PRIMARY KEY (role, permission_id)
);

ALTER TABLE private.role_permissions ENABLE ROW LEVEL SECURITY;

-- ─── User ↔ Permission (direct grant, join) ────────────────────────────────

CREATE TABLE private.user_permissions (
  user_id       uuid        NOT NULL REFERENCES private.user_profiles(user_id) ON DELETE CASCADE,
  permission_id uuid        NOT NULL REFERENCES private.permissions(permission_id) ON DELETE CASCADE,
  granted_at    timestamptz NOT NULL DEFAULT now(),
  granted_by    uuid        REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  PRIMARY KEY (user_id, permission_id)
);

ALTER TABLE private.user_permissions ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_user_permissions_user ON private.user_permissions(user_id);

-- ─── User Secrets (encryption keys) ─────────────────────────────────────────

CREATE TABLE private.user_secret (
  user_id                          uuid        PRIMARY KEY REFERENCES private.user_profiles(user_id) ON DELETE CASCADE,
  encrypted_private_key            text        NOT NULL,
  public_key                       text        NOT NULL,
  pk_salt                          text        NOT NULL,
  pk_nonce                         text        NOT NULL,
  recovery_encrypted_private_key   text,
  recovery_salt                    text,
  recovery_nonce                   text,
  created_at                       timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE private.user_secret ENABLE ROW LEVEL SECURITY;

-- ─── Audit Logs ─────────────────────────────────────────────────────────────

CREATE TABLE private.audit_logs (
  log_id         uuid                  PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id       uuid                  REFERENCES private.user_profiles(user_id) ON DELETE SET NULL,
  details        text                  NOT NULL,
  severity_level private.audit_severity NOT NULL DEFAULT 'neutral',
  ip_address     inet,
  event_type     text                  NOT NULL,
  changes        jsonb,
  "timestamp"    timestamptz           NOT NULL DEFAULT now()
);

ALTER TABLE private.audit_logs ENABLE ROW LEVEL SECURITY;

CREATE INDEX idx_audit_logs_timestamp_event ON private.audit_logs("timestamp", event_type);
CREATE INDEX idx_audit_logs_actor ON private.audit_logs(actor_id);

-- ─── Grants on private tables ───────────────────────────────────────────────
-- authenticated/service_role access private tables ONLY through RLS policies.
-- These grants allow the roles to attempt queries; RLS determines what passes.

GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA private TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA private TO service_role;
GRANT USAGE ON SCHEMA private TO authenticated, service_role;
