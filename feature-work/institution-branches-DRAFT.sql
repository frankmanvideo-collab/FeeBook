-- Owner-only institution branches. Not staff access; no automatic historical branch attribution.
CREATE TABLE public.institution_branches (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 owner_id uuid NOT NULL REFERENCES auth.users(id),
 name text NOT NULL CHECK (length(btrim(name)) BETWEEN 1 AND 60 AND name !~ '[[:cntrl:]]'),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE (id, owner_id)
);
CREATE UNIQUE INDEX institution_branches_name ON public.institution_branches(owner_id, lower(btrim(name)));
CREATE TABLE public.institution_student_branches (
 owner_id uuid NOT NULL REFERENCES auth.users(id),
 student_id uuid NOT NULL,
 branch_id uuid NOT NULL,
 PRIMARY KEY(owner_id, student_id),
 FOREIGN KEY(branch_id,owner_id) REFERENCES public.institution_branches(id,owner_id),
 FOREIGN KEY(student_id,owner_id) REFERENCES public.students(id,teacher_id)
);
ALTER TABLE public.institution_branches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.institution_student_branches ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.institution_branches,public.institution_student_branches FROM PUBLIC,anon,authenticated;
CREATE FUNCTION public.institution_require_owner() RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=auth.uid(); BEGIN
 IF u IS NULL OR NOT EXISTS (SELECT 1 FROM public.subscriptions s WHERE s.teacher_id=u AND s.status='active' AND s.start_date<=current_date AND s.expiry_date>=current_date AND s.plan_code='institution') THEN RAISE EXCEPTION 'Active institution plan required' USING ERRCODE='42501'; END IF;
 RETURN u;
END $$;
REVOKE ALL ON FUNCTION public.institution_require_owner() FROM PUBLIC,anon,authenticated;
CREATE FUNCTION public.institution_create_branch(p_name text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); b public.institution_branches%ROWTYPE; BEGIN
 IF p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 1 AND 60 OR p_name ~ '[[:cntrl:]]' THEN RAISE EXCEPTION 'Invalid branch name'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('institution-branch:'||u::text,0));
 IF (SELECT count(*) FROM public.institution_branches WHERE owner_id=u)>=50 THEN RAISE EXCEPTION 'Branch limit reached'; END IF;
 INSERT INTO public.institution_branches(owner_id,name) VALUES(u,btrim(p_name)) RETURNING * INTO b;
 RETURN jsonb_build_object('id',b.id,'name',b.name);
END $$;
CREATE FUNCTION public.institution_list_branches() RETURNS TABLE(id uuid,name text) LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); BEGIN RETURN QUERY SELECT b.id,b.name FROM public.institution_branches b WHERE b.owner_id=u ORDER BY b.name,b.id; END $$;
CREATE FUNCTION public.institution_assign_student(p_student_id uuid,p_branch_id uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.students s WHERE s.id=p_student_id AND s.teacher_id=u) THEN RAISE EXCEPTION 'Student not found'; END IF;
 IF p_branch_id IS NULL THEN DELETE FROM public.institution_student_branches x WHERE x.owner_id=u AND x.student_id=p_student_id; RETURN; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institution_branches b WHERE b.id=p_branch_id AND b.owner_id=u) THEN RAISE EXCEPTION 'Branch not found'; END IF;
 INSERT INTO public.institution_student_branches(owner_id,student_id,branch_id) VALUES(u,p_student_id,p_branch_id) ON CONFLICT (owner_id,student_id) DO UPDATE SET branch_id=excluded.branch_id;
END $$;
CREATE FUNCTION public.institution_student_assignments() RETURNS TABLE(student_id uuid,branch_id uuid) LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); BEGIN RETURN QUERY SELECT x.student_id,x.branch_id FROM public.institution_student_branches x WHERE x.owner_id=u; END $$;
CREATE FUNCTION public.institution_branch_summary(p_month date)
RETURNS TABLE(branch_id uuid,branch_name text,student_count bigint,fees numeric,recorded_payments numeric,shown_due numeric,shown_overpayment numeric)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); d date; e date; BEGIN
 IF p_month IS NULL OR p_month<date '1900-01-01' OR p_month>=date '9999-12-01' THEN RAISE EXCEPTION 'Invalid month'; END IF;
 d:=date_trunc('month',p_month)::date; e:=(d+interval '1 month')::date;
 IF EXISTS(SELECT 1 FROM public.students s WHERE s.teacher_id=u AND s.is_active IS TRUE AND (s.monthly_fee<=0 OR s.monthly_fee>100000 OR s.monthly_fee<>round(s.monthly_fee,2))) OR EXISTS(SELECT 1 FROM public.payments p JOIN public.students s ON s.id=p.student_id AND s.teacher_id=p.teacher_id WHERE p.teacher_id=u AND s.is_active IS TRUE AND p.payment_date>=d AND p.payment_date<e AND (p.amount<=0 OR p.amount>100000 OR p.amount<>round(p.amount,2))) THEN RAISE EXCEPTION 'Amounts require review'; END IF;
 RETURN QUERY WITH per_student AS (
 SELECT s.id,s.monthly_fee,x.branch_id,coalesce(sum(p.amount),0::numeric) paid
 FROM public.students s LEFT JOIN public.institution_student_branches x ON x.owner_id=s.teacher_id AND x.student_id=s.id
 LEFT JOIN public.payments p ON p.student_id=s.id AND p.teacher_id=s.teacher_id AND p.payment_date>=d AND p.payment_date<e
 WHERE s.teacher_id=u AND s.is_active IS TRUE GROUP BY s.id,s.monthly_fee,x.branch_id
 ) SELECT x.branch_id,coalesce(b.name,'Unassigned'),count(*)::bigint,sum(x.monthly_fee),sum(x.paid),sum(greatest(x.monthly_fee-x.paid,0::numeric)),sum(greatest(x.paid-x.monthly_fee,0::numeric))
 FROM per_student x LEFT JOIN public.institution_branches b ON b.id=x.branch_id AND b.owner_id=u GROUP BY x.branch_id,b.name ORDER BY b.name NULLS LAST;
END $$;
REVOKE ALL ON FUNCTION public.institution_create_branch(text),public.institution_list_branches(),public.institution_assign_student(uuid,uuid),public.institution_student_assignments(),public.institution_branch_summary(date) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.institution_create_branch(text),public.institution_list_branches(),public.institution_assign_student(uuid,uuid),public.institution_student_assignments(),public.institution_branch_summary(date) TO authenticated;
