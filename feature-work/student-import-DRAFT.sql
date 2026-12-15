-- Draft: paid-plan, append-only, atomic student roster import.
CREATE TABLE public.student_import_jobs (
  teacher_id uuid NOT NULL REFERENCES auth.users(id),
  request_id uuid NOT NULL,
  payload_hash text NOT NULL,
  row_count integer NOT NULL CHECK (row_count BETWEEN 1 AND 100),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (teacher_id,request_id)
);
ALTER TABLE public.student_import_jobs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.student_import_jobs FROM PUBLIC, anon, authenticated;
CREATE OR REPLACE FUNCTION public.school_import_students(p_request_id uuid, p_rows jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE v_user uuid:=auth.uid(); v_row jsonb; v_hash text; v_prev public.student_import_jobs%ROWTYPE; v_fee text; v_name text; v_phone text; v_batch text; v_count integer;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Sign in required' USING ERRCODE='42501'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.subscriptions s WHERE s.teacher_id=v_user AND s.status='active' AND s.start_date<=current_date AND s.expiry_date>=current_date AND s.plan_code IN ('coaching','institution')) THEN RAISE EXCEPTION 'Coaching or institution plan required' USING ERRCODE='42501'; END IF;
  IF p_request_id IS NULL OR p_rows IS NULL OR jsonb_typeof(p_rows)<>'array' OR octet_length(p_rows::text)>100000 THEN RAISE EXCEPTION 'Invalid import'; END IF;
  v_count:=jsonb_array_length(p_rows); IF v_count<1 OR v_count>100 THEN RAISE EXCEPTION 'Import must contain 1 to 100 rows'; END IF;
  v_hash:=encode(sha256(convert_to(p_rows::text,'UTF8')),'hex');
  PERFORM pg_advisory_xact_lock(hashtextextended('student-import:'||v_user::text,0));
  SELECT * INTO v_prev FROM public.student_import_jobs WHERE teacher_id=v_user AND request_id=p_request_id;
  IF FOUND THEN
    IF v_prev.payload_hash<>v_hash THEN RAISE EXCEPTION 'Request ID was already used with different data'; END IF;
    RETURN jsonb_build_object('status','already_imported','count',v_prev.row_count);
  END IF;
  FOR v_row IN SELECT value FROM jsonb_array_elements(p_rows) LOOP
    IF jsonb_typeof(v_row)<>'object' OR EXISTS (SELECT 1 FROM jsonb_object_keys(v_row) AS k WHERE k NOT IN ('name','parent_phone','monthly_fee','batch_name')) OR jsonb_typeof(v_row->'name') IS DISTINCT FROM 'string' OR jsonb_typeof(v_row->'monthly_fee') IS DISTINCT FROM 'string' OR (v_row ? 'parent_phone' AND jsonb_typeof(v_row->'parent_phone') IS DISTINCT FROM 'string') OR (v_row ? 'batch_name' AND jsonb_typeof(v_row->'batch_name') IS DISTINCT FROM 'string') THEN RAISE EXCEPTION 'Invalid row structure'; END IF;
    v_name:=btrim(v_row->>'name'); v_phone:=btrim(coalesce(v_row->>'parent_phone','')); v_batch:=btrim(coalesce(v_row->>'batch_name','')); v_fee:=btrim(v_row->>'monthly_fee');
    IF length(v_name)<1 OR length(v_name)>50 OR v_name ~ '[[:cntrl:]]' OR length(v_batch)>50 OR v_batch ~ '[[:cntrl:]]' OR (v_phone<>'' AND v_phone !~ '^[6-9][0-9]{9}$') OR length(v_fee)>12 OR v_fee !~ '^[0-9]+(\.[0-9]{1,2})?$' THEN RAISE EXCEPTION 'Invalid student data'; END IF;
    IF v_fee::numeric < 1 OR v_fee::numeric > 100000 THEN RAISE EXCEPTION 'Fee outside supported range'; END IF;
  END LOOP;
  INSERT INTO public.student_import_jobs(teacher_id,request_id,payload_hash,row_count) VALUES(v_user,p_request_id,v_hash,v_count);
  FOR v_row IN SELECT value FROM jsonb_array_elements(p_rows) LOOP
    INSERT INTO public.students (teacher_id,name,parent_phone,monthly_fee,batch_name,is_active)
    VALUES (v_user,btrim(v_row->>'name'),nullif(btrim(coalesce(v_row->>'parent_phone','')),''),(v_row->>'monthly_fee')::numeric,nullif(btrim(coalesce(v_row->>'batch_name','')),''),true);
  END LOOP;
  RETURN jsonb_build_object('status','imported','count',v_count);
END $$;
REVOKE ALL ON FUNCTION public.school_import_students(uuid,jsonb) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.school_import_students(uuid,jsonb) TO authenticated;
