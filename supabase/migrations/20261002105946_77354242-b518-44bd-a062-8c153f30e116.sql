ALTER TABLE public.h_contacts ADD COLUMN IF NOT EXISTS salutation TEXT NOT NULL DEFAULT 'Dr.';
ALTER TABLE public.h_master ADD COLUMN IF NOT EXISTS purchase_status TEXT NOT NULL DEFAULT 'Follow-up Required';
ALTER TABLE public.h_master ADD COLUMN IF NOT EXISTS product_category TEXT;
ALTER TABLE public.daily_visit_logs ADD COLUMN IF NOT EXISTS product_notes TEXT;
ALTER TABLE public.collections ADD COLUMN IF NOT EXISTS verified BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE public.collections ADD COLUMN IF NOT EXISTS verified_by UUID REFERENCES public.staff_profiles(id) ON DELETE SET NULL;
ALTER TABLE public.collections ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS public.weekly_plans (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  worker_id UUID NOT NULL REFERENCES public.staff_profiles(id) ON DELETE CASCADE,
  week_start DATE NOT NULL,
  goal_notes TEXT NOT NULL,
  route_plan TEXT,
  created_by UUID REFERENCES public.staff_profiles(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (worker_id, week_start)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.weekly_plans TO authenticated;
GRANT ALL ON public.weekly_plans TO service_role;
ALTER TABLE public.weekly_plans ENABLE ROW LEVEL SECURITY;
CREATE POLICY wp_select ON public.weekly_plans FOR SELECT TO authenticated USING (worker_id = auth.uid() OR public.has_role(auth.uid(),'admin'));
CREATE POLICY wp_insert ON public.weekly_plans FOR INSERT TO authenticated WITH CHECK (public.has_role(auth.uid(),'admin'));
CREATE POLICY wp_update ON public.weekly_plans FOR UPDATE TO authenticated USING (public.has_role(auth.uid(),'admin')) WITH CHECK (public.has_role(auth.uid(),'admin'));
CREATE POLICY wp_delete ON public.weekly_plans FOR DELETE TO authenticated USING (public.has_role(auth.uid(),'admin'));
CREATE TRIGGER trg_weekly_plans_updated BEFORE UPDATE ON public.weekly_plans FOR EACH ROW EXECUTE FUNCTION public.tg_touch_updated_at();

CREATE TABLE public.demo_kits (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  kit_name TEXT NOT NULL,
  serial_number TEXT,
  staff_id UUID NOT NULL REFERENCES public.staff_profiles(id) ON DELETE RESTRICT,
  h_id UUID NOT NULL REFERENCES public.h_master(id) ON DELETE RESTRICT,
  contact_id UUID REFERENCES public.h_contacts(id) ON DELETE SET NULL,
  visit_log_id UUID REFERENCES public.daily_visit_logs(id) ON DELETE SET NULL,
  checked_out_date DATE NOT NULL DEFAULT CURRENT_DATE,
  due_date DATE NOT NULL,
  status TEXT NOT NULL DEFAULT 'Checked Out' CHECK (status IN ('Checked Out','Returned','Pending Follow-up')),
  notes TEXT,
  returned_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX ON public.demo_kits(staff_id);
CREATE INDEX ON public.demo_kits(h_id);
CREATE INDEX ON public.demo_kits(due_date);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.demo_kits TO authenticated;
GRANT ALL ON public.demo_kits TO service_role;
ALTER TABLE public.demo_kits ENABLE ROW LEVEL SECURITY;
CREATE POLICY dk_select ON public.demo_kits FOR SELECT TO authenticated USING (staff_id = auth.uid() OR public.has_role(auth.uid(),'admin'));
CREATE POLICY dk_insert ON public.demo_kits FOR INSERT TO authenticated WITH CHECK (staff_id = auth.uid());
CREATE POLICY dk_update ON public.demo_kits FOR UPDATE TO authenticated USING (staff_id = auth.uid() OR public.has_role(auth.uid(),'admin')) WITH CHECK (staff_id = auth.uid() OR public.has_role(auth.uid(),'admin'));
CREATE POLICY dk_delete ON public.demo_kits FOR DELETE TO authenticated USING (staff_id = auth.uid() OR public.has_role(auth.uid(),'admin'));
CREATE TRIGGER trg_demo_kits_updated BEFORE UPDATE ON public.demo_kits FOR EACH ROW EXECUTE FUNCTION public.tg_touch_updated_at();

CREATE TABLE public.follow_ups (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  staff_id UUID NOT NULL REFERENCES public.staff_profiles(id) ON DELETE RESTRICT,
  h_id UUID NOT NULL REFERENCES public.h_master(id) ON DELETE RESTRICT,
  contact_id UUID REFERENCES public.h_contacts(id) ON DELETE SET NULL,
  visit_log_id UUID REFERENCES public.daily_visit_logs(id) ON DELETE CASCADE,
  action_type TEXT NOT NULL CHECK (action_type IN ('Quotation Review','Sample Collection','Price Negotiation','Demo Scheduling','Payment Follow-up','Other')),
  due_date DATE NOT NULL,
  notes TEXT,
  status TEXT NOT NULL DEFAULT 'Pending' CHECK (status IN ('Pending','Done')),
  completed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX ON public.follow_ups(staff_id);
CREATE INDEX ON public.follow_ups(due_date);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.follow_ups TO authenticated;
GRANT ALL ON public.follow_ups TO service_role;
ALTER TABLE public.follow_ups ENABLE ROW LEVEL SECURITY;
CREATE POLICY fu_select ON public.follow_ups FOR SELECT TO authenticated USING (staff_id = auth.uid() OR public.has_role(auth.uid(),'admin'));
CREATE POLICY fu_insert ON public.follow_ups FOR INSERT TO authenticated WITH CHECK (staff_id = auth.uid());
CREATE POLICY fu_update ON public.follow_ups FOR UPDATE TO authenticated USING (staff_id = auth.uid() OR public.has_role(auth.uid(),'admin')) WITH CHECK (staff_id = auth.uid() OR public.has_role(auth.uid(),'admin'));
CREATE POLICY fu_delete ON public.follow_ups FOR DELETE TO authenticated USING (staff_id = auth.uid() OR public.has_role(auth.uid(),'admin'));
CREATE TRIGGER trg_follow_ups_updated BEFORE UPDATE ON public.follow_ups FOR EACH ROW EXECUTE FUNCTION public.tg_touch_updated_at();