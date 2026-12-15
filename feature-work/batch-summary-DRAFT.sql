-- Draft only. Coaching/institution batch summary. No database changes by itself.
CREATE OR REPLACE FUNCTION public.school_batch_summary(p_month date)
RETURNS TABLE (batch_name text, student_count bigint, fees numeric, recorded_payments numeric, shown_due numeric, shown_overpayment numeric)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public AS $$
DECLARE v_user uuid := auth.uid(); v_from date; v_to date;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Sign in required' USING ERRCODE='42501'; END IF;
  IF p_month IS NULL OR p_month < DATE '1900-01-01' OR p_month >= DATE '9999-12-01' THEN RAISE EXCEPTION 'Invalid month'; END IF;
  v_from := date_trunc('month',p_month)::date;
  v_to := (v_from + INTERVAL '1 month')::date;
  IF NOT EXISTS (SELECT 1 FROM public.subscriptions s WHERE s.teacher_id=v_user AND s.status='active' AND s.start_date <= current_date AND s.expiry_date >= current_date AND s.plan_code IN ('coaching','institution')) THEN
    RAISE EXCEPTION 'Coaching or institution plan required' USING ERRCODE='42501';
  END IF;
  IF EXISTS (SELECT 1 FROM public.students s WHERE s.teacher_id=v_user AND s.is_active IS TRUE AND (s.monthly_fee <= 0 OR s.monthly_fee > 100000 OR s.monthly_fee <> round(s.monthly_fee,2))) OR
     EXISTS (SELECT 1 FROM public.payments p JOIN public.students s ON s.id=p.student_id AND s.teacher_id=p.teacher_id WHERE p.teacher_id=v_user AND s.is_active IS TRUE AND p.payment_date>=v_from AND p.payment_date<v_to AND (p.amount <= 0 OR p.amount > 100000 OR p.amount <> round(p.amount,2))) THEN
    RAISE EXCEPTION 'Amounts require review before reporting';
  END IF;
  RETURN QUERY
  WITH per_student AS (
    SELECT s.id, coalesce(nullif(btrim(s.batch_name),''),'Unassigned') AS b, s.monthly_fee,
      coalesce(sum(p.amount),0::numeric) AS paid
    FROM public.students s LEFT JOIN public.payments p ON p.student_id=s.id AND p.teacher_id=s.teacher_id AND p.payment_date>=v_from AND p.payment_date<v_to
    WHERE s.teacher_id=v_user AND s.is_active IS TRUE
    GROUP BY s.id,s.batch_name,s.monthly_fee
  )
  SELECT x.b,count(*)::bigint,sum(x.monthly_fee),sum(x.paid),sum(greatest(x.monthly_fee-x.paid,0::numeric)),sum(greatest(x.paid-x.monthly_fee,0::numeric))
  FROM per_student x GROUP BY x.b ORDER BY x.b;
END $$;
REVOKE ALL ON FUNCTION public.school_batch_summary(date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.school_batch_summary(date) TO authenticated;
