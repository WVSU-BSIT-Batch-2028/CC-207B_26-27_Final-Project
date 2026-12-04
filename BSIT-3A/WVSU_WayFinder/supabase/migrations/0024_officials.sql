-- 0024_officials.sql
-- WVSU WayFinder: Officials module (public.people).
-- Requires existing public.is_wayfinder_admin() and
-- public.wayfinder_capture_audit() from earlier migrations.
-- Source metadata and seed records supplied for the original directory.
-- Apply once as a migration. Re-running the seed can restore deleted or
-- renamed original records; existing matching (name, unit) rows are not overwritten.

BEGIN;

-- 1. Create officials table
CREATE TABLE IF NOT EXISTS public.people (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL,
    cred TEXT,
    role TEXT NOT NULL,
    unit TEXT NOT NULL,
    phone TEXT,
    tel TEXT,
    source_url TEXT,
    source_checked DATE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (name, unit)
);

ALTER TABLE public.people ENABLE ROW LEVEL SECURITY;

-- 2. Seed the original ten officials (before installing the audit trigger)
INSERT INTO public.people
  (name, cred, role, unit, phone, tel, source_url, source_checked)
VALUES
  ('Joselito F. Villaruz', 'MD, PhD, FPPS', 'SUC President IV', 'Office of the President', '(033) 320-0870 to 77 loc. 1101 & 1102', '+63333200870', 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Ma. Asuncion Christine V. Dequilla', 'PhD', 'Vice President for Academic Affairs', 'VPAA', '(033) 320-0870 to 77 loc. 1128–1129', '+63333200870', 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Peter Ernie D. Paris', 'RMT, PhD', 'Vice President for Administration and Finance', 'VPAF', '(033) 320-0870 to 77 loc. 1134–1135', '+63333200870', 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Victorino A. Salcedo III', 'MD, MPG, FPCS, FPSGS', 'Vice President for Medical and Allied Sciences', 'VPMAS', '(033) 320-2431 to 38 loc. 502', '+63333202431', 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Greta G. Gabinete', 'PhD', 'Vice President for Research, Innovation, and Extension', 'VPRIE', '(033) 320-0870 to 77 loc. 1126–1127', '+63333200870', 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Nona P. Salvio', 'LPT, JD', 'Board of Regents Secretary', 'BOR Secretary Office', '(033) 320-0870 to 77 loc. 1901–1902', '+63333200870', 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Ruth A. Florentino', 'JD', 'Head', 'University Legal Office', NULL, NULL, 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Regielyn L. Canja', 'CPA, MPA', 'Director', 'Internal Audit Services', '(033) 320-0870 to 77 loc. 1123–1124', '+63333200870', 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Ian Van V. Sumagaysay', 'RN, MAN', 'Director', 'University Disaster Risk Reduction Management Council', '(033) 320-0870 to 77 loc. 1910', '+63333200870', 'https://wvsu.edu.ph/directory', '2026-11-27'),
  ('Alona M. Belarga', 'PhD', 'Concurrent Director', 'Quality Assurance Office', NULL, NULL, 'https://wvsu.edu.ph/directory', '2026-11-27')
ON CONFLICT (name, unit) DO NOTHING;

-- 3. Public read access, administrator-only RPC operations
ALTER TABLE public.people ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.people FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.people TO anon, authenticated;

DROP POLICY IF EXISTS "wayfinder public can read officials" ON public.people;
CREATE POLICY "wayfinder public can read officials"
  ON public.people FOR SELECT TO anon, authenticated USING (true);

CREATE OR REPLACE FUNCTION public.wayfinder_admin_list_people(
  p_limit integer DEFAULT 500, p_after_id uuid DEFAULT NULL
) RETURNS SETOF public.people
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path = ''
AS $$
BEGIN
  IF NOT coalesce(public.is_wayfinder_admin(), false) THEN
    RAISE EXCEPTION 'Administrator access required' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY SELECT p.* FROM public.people p
    WHERE p_after_id IS NULL OR p.id > p_after_id
    ORDER BY p.id LIMIT greatest(1, least(coalesce(p_limit, 500), 500));
END;
$$;

CREATE OR REPLACE FUNCTION public.save_wayfinder_person(p_id uuid, p_values jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE
  v_id uuid;
  v_name text := nullif(btrim(p_values->>'name'), '');
  v_role text := nullif(btrim(p_values->>'role'), '');
  v_unit text := nullif(btrim(p_values->>'unit'), '');
BEGIN
  IF NOT coalesce(public.is_wayfinder_admin(), false) THEN
    RAISE EXCEPTION 'Administrator access required' USING ERRCODE = '42501';
  END IF;
  IF v_name IS NULL OR v_role IS NULL OR v_unit IS NULL THEN
    RAISE EXCEPTION 'Name, role and unit are required' USING ERRCODE = '22023';
  END IF;
  IF p_id IS NULL THEN
    INSERT INTO public.people (name, cred, role, unit, phone, tel, source_url, source_checked)
    VALUES (v_name, nullif(btrim(p_values->>'cred'), ''), v_role, v_unit,
      nullif(btrim(p_values->>'phone'), ''), nullif(btrim(p_values->>'tel'), ''),
      nullif(btrim(p_values->>'source_url'), ''), nullif(btrim(p_values->>'source_checked'), '')::date)
    RETURNING id INTO v_id;
  ELSE
    UPDATE public.people SET name = v_name, role = v_role, unit = v_unit,
      cred = nullif(btrim(p_values->>'cred'), ''), phone = nullif(btrim(p_values->>'phone'), ''),
      tel = nullif(btrim(p_values->>'tel'), ''), source_url = nullif(btrim(p_values->>'source_url'), ''),
      source_checked = nullif(btrim(p_values->>'source_checked'), '')::date, updated_at = now()
    WHERE id = p_id RETURNING id INTO v_id;
  END IF;
  IF v_id IS NULL THEN RAISE EXCEPTION 'Official record not found' USING ERRCODE = 'P0002'; END IF;
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_wayfinder_person(p_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
DECLARE v_id uuid;
BEGIN
  IF NOT coalesce(public.is_wayfinder_admin(), false) THEN
    RAISE EXCEPTION 'Administrator access required' USING ERRCODE = '42501';
  END IF;
  DELETE FROM public.people WHERE id = p_id RETURNING id INTO v_id;
  IF v_id IS NULL THEN RAISE EXCEPTION 'Official record not found' USING ERRCODE = 'P0002'; END IF;
  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.wayfinder_admin_list_people(integer, uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.save_wayfinder_person(uuid, jsonb) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.delete_wayfinder_person(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.wayfinder_admin_list_people(integer, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.save_wayfinder_person(uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.delete_wayfinder_person(uuid) TO authenticated;

-- 4. Persistent audit logging (reuse existing audit infrastructure)
DROP TRIGGER IF EXISTS wayfinder_audit ON public.people;
CREATE TRIGGER wayfinder_audit
AFTER INSERT OR UPDATE OR DELETE ON public.people
FOR EACH ROW EXECUTE FUNCTION public.wayfinder_capture_audit();

-- 5. Reload the PostgREST schema cache
NOTIFY pgrst, 'reload schema';
COMMIT;

-- Optional verification queries (run separately as needed):
-- SELECT * FROM public.people;
-- SELECT event_object_table, trigger_name, event_manipulation
-- FROM information_schema.triggers
-- WHERE event_object_schema = 'public' AND event_object_table = 'people';
-- SELECT * FROM public.wayfinder_audit_log WHERE entity = 'people' ORDER BY id DESC;
