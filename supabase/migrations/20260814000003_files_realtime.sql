-- Migration: Real-time vault file list delivery.
--
-- Architecture: AFTER triggers on private.file_metadata (upload, revision,
-- rename, archive, delete) and private.file_dek (share grant / revocation)
-- broadcast a slim ping via realtime.send() on the per-application PRIVATE
-- channel `application:<id>:files`. Clients (the shared VaultWorkspace on
-- /files/[id] and /application/[id]) subscribe with { private: true };
-- Realtime Authorization (RLS on realtime.messages) restricts a topic to
-- users who can already read that application's files (System Admin /
-- assigned team / uploader / wrapped-DEK holder, all gated on files.view).
--
-- The payload is a ping, not a row: clients debounce bursts (bulk shares,
-- multi-uploads) into a single server-load refetch, so every cell still
-- arrives through RLS, so the channel only carries timing, never data.
-- Clients receive NO publish permission: only the SECURITY DEFINER trigger
-- functions (table owner) can broadcast, so forged file events are
-- impossible.

-- --- 1. Topic-join authorization helper -------------------------------------
-- Mirrors the file_metadata_select read model without recursing through RLS
-- (SECURITY DEFINER, boolean-only, pinned search_path, using the same trust pattern as
-- private.can_access_file).

CREATE FUNCTION private.can_stream_application_files(p_application_id uuid, p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = private, public
AS $$
  SELECT private.has_permission(p_user_id, 'files.view')
    AND (
      -- System Admin or the assigned team follows every change live...
      private.can_manage_application_files(p_application_id, p_user_id)
      -- ...otherwise the caller must hold read access to at least one file
      -- of the application (uploader or wrapped-DEK holder).
      OR EXISTS (
        SELECT 1
        FROM private.file_metadata fm
        WHERE fm.application_id = p_application_id
          AND private.can_access_file(fm.file_id, p_user_id)
      )
    );
$$;

REVOKE ALL ON FUNCTION private.can_stream_application_files(uuid, uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.can_stream_application_files(uuid, uuid) TO authenticated;

-- --- 2. Broadcast triggers --------------------------------------------------

CREATE OR REPLACE FUNCTION private.broadcast_file_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  PERFORM realtime.send(
    jsonb_build_object(
      'file_id',        COALESCE(NEW.file_id, OLD.file_id),
      'application_id', COALESCE(NEW.application_id, OLD.application_id),
      'kind',           'metadata',
      'op',             TG_OP
    ),
    'files_changed', -- event
    'application:' || COALESCE(NEW.application_id, OLD.application_id)::text || ':files', -- topic
    true             -- private channel
  );
  -- application_id is immutable in the app layer; if a future migration ever
  -- moves a file between applications, the old section's listeners must hear
  -- it too or their view goes stale.
  IF TG_OP = 'UPDATE' AND NEW.application_id <> OLD.application_id THEN
    PERFORM realtime.send(
      jsonb_build_object(
        'file_id',        OLD.file_id,
        'application_id', OLD.application_id,
        'kind',           'metadata',
        'op',             TG_OP
      ),
      'files_changed',
      'application:' || OLD.application_id::text || ':files',
      true
    );
  END IF;
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.broadcast_file_change() FROM PUBLIC;

CREATE OR REPLACE FUNCTION private.broadcast_file_access_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_file_id uuid;
  v_application_id uuid;
BEGIN
  v_file_id := COALESCE(NEW.file_id, OLD.file_id);

  SELECT fm.application_id INTO v_application_id
  FROM private.file_metadata fm
  WHERE fm.file_id = v_file_id;

  -- Cascade-deleted grants (file removal) arrive with the metadata row
  -- already gone; the file_metadata trigger's own DELETE ping covers those.
  IF v_application_id IS NULL THEN
    RETURN NULL;
  END IF;

  -- The grant subject's user_id stays out of the payload on purpose: topic
  -- subscribers include non-uploaders who cannot read other users' file_dek
  -- rows, and the refetch resolves access through RLS anyway.
  PERFORM realtime.send(
    jsonb_build_object(
      'file_id',        v_file_id,
      'application_id', v_application_id,
      'kind',           'access',
      'op',             TG_OP
    ),
    'files_changed',
    'application:' || v_application_id::text || ':files',
    true
  );
  RETURN NULL;
END;
$$;

REVOKE ALL ON FUNCTION private.broadcast_file_access_change() FROM PUBLIC;

CREATE TRIGGER file_metadata_broadcast
  AFTER INSERT OR UPDATE OR DELETE ON private.file_metadata
  FOR EACH ROW EXECUTE FUNCTION private.broadcast_file_change();

-- Grants are append-only for clients (revocation is service-role), so UPDATE
-- never fires; DELETE covers the service-role revocation path.
CREATE TRIGGER file_dek_broadcast
  AFTER INSERT OR DELETE ON private.file_dek
  FOR EACH ROW EXECUTE FUNCTION private.broadcast_file_access_change();

-- --- 3. Realtime Authorization (RLS on realtime.messages) -------------------
-- Join = a SELECT probe against realtime.messages for the requested topic.
-- The application id is lifted out of the topic and re-checked against the
-- file read model. No INSERT policy is created: clients can never publish,
-- only the triggers (table owner) send.

CREATE POLICY "application_files_receive_permitted" ON realtime.messages
FOR SELECT TO authenticated
USING (
  realtime.messages.extension = 'broadcast'
  AND (SELECT realtime.topic()) ~ '^application:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:files$'
  AND private.can_stream_application_files(
    (substring((SELECT realtime.topic()) FROM 'application:([0-9a-f-]{36}):files$'))::uuid,
    (SELECT auth.uid())
  )
);
