-- One-use bearer invites; branch-viewer role only, aggregate report only.
CREATE TABLE public.institution_staff_invites (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 owner_id uuid NOT NULL REFERENCES auth.users(id),
 branch_id uuid NOT NULL,
 token_hash text NOT NULL UNIQUE,
 expires_at timestamptz NOT NULL,
 claimed_by uuid REFERENCES auth.users(id), claimed_at timestamptz,
 created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(branch_id,owner_id) REFERENCES public.institution_branches(id,owner_id)
);
CREATE TABLE public.institution_staff_access (
 owner_id uuid NOT NULL REFERENCES auth.users(id),
 branch_id uuid NOT NULL,
 staff_id uuid NOT NULL REFERENCES auth.users(id),
 created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(owner_id,branch_id,staff_id),
 FOREIGN KEY(branch_id,owner_id) REFERENCES public.institution_branches(id,owner_id),
 CHECK(owner_id<>staff_id)
);
ALTER TABLE public.institution_staff_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.institution_staff_access ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.institution_staff_invites,public.institution_staff_access FROM PUBLIC,anon,authenticated;
CREATE FUNCTION public.institution_create_staff_invite(p_branch uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); code text; v_exp timestamptz; BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.institution_branches WHERE id=p_branch AND owner_id=u) THEN RAISE EXCEPTION 'Branch not found'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('institution-staff:'||u::text,0));
 IF (SELECT count(*) FROM public.institution_staff_invites WHERE owner_id=u AND claimed_at IS NULL AND expires_at>now())>=30 THEN RAISE EXCEPTION 'Too many unclaimed invites'; END IF;
 code:=gen_random_uuid()::text||gen_random_uuid()::text; v_exp:=now()+interval '24 hours';
 INSERT INTO public.institution_staff_invites(owner_id,branch_id,token_hash,expires_at) VALUES(u,p_branch,encode(sha256(convert_to(code,'UTF8')),'hex'),v_exp);
 RETURN jsonb_build_object('code',code,'expires_at',v_exp);
END $$;
CREATE FUNCTION public.institution_accept_staff_invite(p_code text) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE staff uuid:=auth.uid(); inv public.institution_staff_invites%ROWTYPE; BEGIN
 IF staff IS NULL THEN RAISE EXCEPTION 'Sign in required' USING ERRCODE='42501'; END IF;
 IF p_code IS NULL OR length(p_code)<>72 OR p_code !~ '^[0-9a-f-]+$' THEN RAISE EXCEPTION 'Invalid or expired invite'; END IF;
 SELECT * INTO inv FROM public.institution_staff_invites WHERE token_hash=encode(sha256(convert_to(p_code,'UTF8')),'hex') FOR UPDATE;
 IF NOT FOUND OR inv.claimed_at IS NOT NULL OR inv.expires_at<=now() OR inv.owner_id=staff OR NOT EXISTS (SELECT 1 FROM public.subscriptions s WHERE s.teacher_id=inv.owner_id AND s.status='active' AND s.start_date<=current_date AND s.expiry_date>=current_date AND s.plan_code='institution') THEN RAISE EXCEPTION 'Invalid or expired invite'; END IF;
 INSERT INTO public.institution_staff_access(owner_id,branch_id,staff_id) VALUES(inv.owner_id,inv.branch_id,staff) ON CONFLICT DO NOTHING;
 UPDATE public.institution_staff_invites SET claimed_by=staff,claimed_at=now() WHERE id=inv.id;
 RETURN jsonb_build_object('status','accepted');
END $$;
CREATE FUNCTION public.institution_owner_staff_list() RETURNS TABLE(branch_id uuid,branch_name text,staff_id uuid,staff_email text,created_at timestamptz) LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); BEGIN
 RETURN QUERY SELECT a.branch_id,b.name,a.staff_id,coalesce(s.email,''),a.created_at FROM public.institution_staff_access a JOIN public.institution_branches b ON b.id=a.branch_id AND b.owner_id=a.owner_id JOIN auth.users s ON s.id=a.staff_id WHERE a.owner_id=u ORDER BY b.name,s.email,a.staff_id;
END $$;
CREATE FUNCTION public.institution_revoke_staff(p_branch uuid,p_staff uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); BEGIN
 DELETE FROM public.institution_staff_access a WHERE a.owner_id=u AND a.branch_id=p_branch AND a.staff_id=p_staff;
END $$;
CREATE FUNCTION public.institution_pending_staff_invites() RETURNS TABLE(invite_id uuid,branch_name text,expires_at timestamptz) LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); BEGIN
 RETURN QUERY SELECT i.id,b.name,i.expires_at FROM public.institution_staff_invites i JOIN public.institution_branches b ON b.id=i.branch_id AND b.owner_id=i.owner_id WHERE i.owner_id=u AND i.claimed_at IS NULL AND i.expires_at>now() ORDER BY i.created_at;
END $$;
CREATE FUNCTION public.institution_cancel_staff_invite(p_invite uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE u uuid:=public.institution_require_owner(); BEGIN DELETE FROM public.institution_staff_invites i WHERE i.id=p_invite AND i.owner_id=u AND i.claimed_at IS NULL; END $$;
CREATE FUNCTION public.institution_staff_branches() RETURNS TABLE(owner_id uuid,branch_id uuid,branch_name text) LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE staff uuid:=auth.uid(); BEGIN
 IF staff IS NULL THEN RAISE EXCEPTION 'Sign in required' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT a.owner_id,a.branch_id,b.name FROM public.institution_staff_access a JOIN public.institution_branches b ON b.id=a.branch_id AND b.owner_id=a.owner_id WHERE a.staff_id=staff AND EXISTS(SELECT 1 FROM public.subscriptions s WHERE s.teacher_id=a.owner_id AND s.status='active' AND s.start_date<=current_date AND s.expiry_date>=current_date AND s.plan_code='institution') ORDER BY b.name,a.branch_id;
END $$;
CREATE FUNCTION public.institution_staff_branch_summary(p_owner uuid,p_branch uuid,p_month date)
RETURNS TABLE(branch_name text,student_count bigint,fees numeric,recorded_payments numeric,shown_due numeric,shown_overpayment numeric)
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,public AS $$
DECLARE staff uuid:=auth.uid(); d date; e date; BEGIN
 IF staff IS NULL OR NOT EXISTS(SELECT 1 FROM public.institution_staff_access a WHERE a.staff_id=staff AND a.owner_id=p_owner AND a.branch_id=p_branch) OR NOT EXISTS(SELECT 1 FROM public.subscriptions s WHERE s.teacher_id=p_owner AND s.status='active' AND s.start_date<=current_date AND s.expiry_date>=current_date AND s.plan_code='institution') THEN RAISE EXCEPTION 'Access denied' USING ERRCODE='42501'; END IF;
 IF p_month IS NULL OR p_month<date '1900-01-01' OR p_month>=date '9999-12-01' THEN RAISE EXCEPTION 'Invalid month'; END IF;
 d:=date_trunc('month',p_month)::date;e:=(d+interval '1 month')::date;
 IF EXISTS(SELECT 1 FROM public.students s JOIN public.institution_student_branches x ON x.student_id=s.id AND x.owner_id=s.teacher_id WHERE x.owner_id=p_owner AND x.branch_id=p_branch AND s.is_active IS TRUE AND (s.monthly_fee<=0 OR s.monthly_fee>100000 OR s.monthly_fee<>round(s.monthly_fee,2))) OR EXISTS(SELECT 1 FROM public.payments p JOIN public.students s ON s.id=p.student_id AND s.teacher_id=p.teacher_id JOIN public.institution_student_branches x ON x.student_id=s.id AND x.owner_id=s.teacher_id WHERE x.owner_id=p_owner AND x.branch_id=p_branch AND s.is_active IS TRUE AND p.payment_date>=d AND p.payment_date<e AND (p.amount<=0 OR p.amount>100000 OR p.amount<>round(p.amount,2))) THEN RAISE EXCEPTION 'Amounts require review'; END IF;
 RETURN QUERY WITH each AS (SELECT s.id,s.monthly_fee,coalesce(sum(p.amount),0::numeric) paid FROM public.students s JOIN public.institution_student_branches x ON x.owner_id=s.teacher_id AND x.student_id=s.id LEFT JOIN public.payments p ON p.student_id=s.id AND p.teacher_id=s.teacher_id AND p.payment_date>=d AND p.payment_date<e WHERE x.owner_id=p_owner AND x.branch_id=p_branch AND s.is_active IS TRUE GROUP BY s.id,s.monthly_fee)
 SELECT b.name,count(each.id)::bigint,coalesce(sum(each.monthly_fee),0),coalesce(sum(each.paid),0),coalesce(sum(greatest(each.monthly_fee-each.paid,0::numeric)),0),coalesce(sum(greatest(each.paid-each.monthly_fee,0::numeric)),0) FROM public.institution_branches b LEFT JOIN each ON true WHERE b.owner_id=p_owner AND b.id=p_branch GROUP BY b.name;
END $$;
REVOKE ALL ON FUNCTION public.institution_create_staff_invite(uuid),public.institution_accept_staff_invite(text),public.institution_owner_staff_list(),public.institution_revoke_staff(uuid,uuid),public.institution_pending_staff_invites(),public.institution_cancel_staff_invite(uuid),public.institution_staff_branches(),public.institution_staff_branch_summary(uuid,uuid,date) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.institution_create_staff_invite(uuid),public.institution_accept_staff_invite(text),public.institution_owner_staff_list(),public.institution_revoke_staff(uuid,uuid),public.institution_pending_staff_invites(),public.institution_cancel_staff_invite(uuid),public.institution_staff_branches(),public.institution_staff_branch_summary(uuid,uuid,date) TO authenticated;
