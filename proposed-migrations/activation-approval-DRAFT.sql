-- DRAFT ONLY. Not applied. Requires database integration and concurrency tests.
-- A trusted operator must verify payment outside this system before approving a code.
CREATE TABLE public.payment_code_approvals (
  payment_code_id uuid PRIMARY KEY REFERENCES public.payment_codes(id) ON DELETE CASCADE,
  approved_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.payment_code_approvals ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.payment_code_approvals FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.activate_with_code(p_code text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE
  v_user uuid := auth.uid();
  v_code public.payment_codes%ROWTYPE;
  v_expiry date;
BEGIN
  IF v_user IS NULL OR p_code IS NULL OR length(p_code) > 100 THEN RETURN 'invalid'; END IF;
  -- Serialize activation for each user, including distinct codes.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_user::text, 0));
  SELECT * INTO v_code FROM public.payment_codes
   WHERE code = p_code AND teacher_id = v_user FOR UPDATE;
  IF NOT FOUND THEN RETURN 'invalid'; END IF;
  IF v_code.status = 'used' THEN RETURN 'used'; END IF;
  IF v_code.status IS DISTINCT FROM 'pending' THEN RETURN 'invalid'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.payment_code_approvals a WHERE a.payment_code_id = v_code.id)
    THEN RETURN 'pending'; END IF;
  SELECT max(expiry_date) INTO v_expiry FROM public.subscriptions
    WHERE teacher_id = v_user AND status = 'active';
  INSERT INTO public.subscriptions (teacher_id,start_date,expiry_date,amount,transaction_id,status)
    VALUES (v_user,current_date,greatest(current_date,coalesce(v_expiry,current_date)) + 30,99,'manual-' || v_code.code,'active');
  UPDATE public.payment_codes SET status='used', used_at=now() WHERE id=v_code.id;
  RETURN 'ok';
END $$;
REVOKE ALL ON FUNCTION public.activate_with_code(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.activate_with_code(text) TO authenticated;
