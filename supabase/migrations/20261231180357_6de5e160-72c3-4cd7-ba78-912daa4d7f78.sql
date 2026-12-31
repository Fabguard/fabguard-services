DO $$ BEGIN CREATE TYPE public.app_role AS ENUM ('admin', 'user'); EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE public.user_roles (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role public.app_role NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, role)
);
GRANT SELECT ON public.user_roles TO authenticated;
GRANT ALL ON public.user_roles TO service_role;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users can read their own role" ON public.user_roles FOR SELECT TO authenticated USING (user_id = (SELECT auth.uid()));

CREATE OR REPLACE FUNCTION public.has_role(_user_id uuid, _role public.app_role)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role)
$$;
REVOKE ALL ON FUNCTION public.has_role(uuid, public.app_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_role(uuid, public.app_role) TO authenticated, service_role;

ALTER TABLE public.customers ADD COLUMN IF NOT EXISTS auth_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.customers ADD COLUMN IF NOT EXISTS city text;
CREATE UNIQUE INDEX IF NOT EXISTS customers_auth_user_id_unique ON public.customers (auth_user_id) WHERE auth_user_id IS NOT NULL;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS city text;
ALTER TABLE public.order_items ADD COLUMN IF NOT EXISTS selected_items text[] NOT NULL DEFAULT ARRAY[]::text[];
ALTER TABLE public.partner_registrations ADD COLUMN IF NOT EXISTS verified_by uuid REFERENCES auth.users(id) ON DELETE SET NULL;
ALTER TABLE public.partner_registrations ADD COLUMN IF NOT EXISTS verified_at timestamptz;

CREATE TABLE public.partner_service_rates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  registration_id uuid NOT NULL REFERENCES public.partner_registrations(id) ON DELETE CASCADE,
  service_id integer NOT NULL REFERENCES public.services(id) ON DELETE RESTRICT,
  city text NOT NULL,
  estimated_rate numeric(12,2) NOT NULL,
  is_approved boolean NOT NULL DEFAULT false,
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  reviewed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (registration_id, service_id),
  UNIQUE (registration_id, service_id, city)
);
GRANT SELECT ON public.partner_service_rates TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.partner_service_rates TO authenticated;
GRANT ALL ON public.partner_service_rates TO service_role;
ALTER TABLE public.partner_service_rates ENABLE ROW LEVEL SECURITY;
CREATE INDEX partner_service_rates_service_city_idx ON public.partner_service_rates (service_id, city);
CREATE INDEX partner_service_rates_registration_id_idx ON public.partner_service_rates (registration_id);
CREATE POLICY "Anyone can view approved partner rates" ON public.partner_service_rates FOR SELECT TO anon, authenticated USING (
  is_approved = true AND EXISTS (
    SELECT 1 FROM public.partner_registrations p
    WHERE p.id = registration_id AND p.status = 'approved'
  )
);
CREATE POLICY "Admins can manage partner rates" ON public.partner_service_rates FOR ALL TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (public.has_role((SELECT auth.uid()), 'admin'));

CREATE TABLE public.booking_reminders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_id uuid REFERENCES public.customers(id) ON DELETE SET NULL,
  auth_user_id uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  order_id uuid REFERENCES public.orders(id) ON DELETE SET NULL,
  service_id integer REFERENCES public.services(id) ON DELETE SET NULL,
  customer_name text NOT NULL,
  customer_email text NOT NULL,
  service_name text NOT NULL,
  city text,
  next_reminder_at timestamptz NOT NULL,
  repeat_interval_days integer,
  status text NOT NULL DEFAULT 'scheduled',
  last_sent_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, UPDATE ON public.booking_reminders TO authenticated;
GRANT ALL ON public.booking_reminders TO service_role;
ALTER TABLE public.booking_reminders ENABLE ROW LEVEL SECURITY;
CREATE INDEX booking_reminders_due_idx ON public.booking_reminders (status, next_reminder_at);
CREATE INDEX booking_reminders_owner_idx ON public.booking_reminders (auth_user_id);
CREATE POLICY "Customers can view their own booking reminders" ON public.booking_reminders FOR SELECT TO authenticated USING (auth_user_id = (SELECT auth.uid()));
CREATE POLICY "Admins can manage booking reminders" ON public.booking_reminders FOR ALL TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (public.has_role((SELECT auth.uid()), 'admin'));

CREATE TABLE public.reminder_deliveries (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_membership_id uuid REFERENCES public.customer_memberships(id) ON DELETE CASCADE,
  booking_reminder_id uuid REFERENCES public.booking_reminders(id) ON DELETE CASCADE,
  reminder_kind text NOT NULL,
  reminder_date date NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (customer_membership_id, reminder_kind, reminder_date),
  UNIQUE (booking_reminder_id, reminder_kind, reminder_date)
);
GRANT SELECT ON public.reminder_deliveries TO authenticated;
GRANT ALL ON public.reminder_deliveries TO service_role;
ALTER TABLE public.reminder_deliveries ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Admins can view reminder deliveries" ON public.reminder_deliveries FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));

CREATE TRIGGER update_partner_service_rates_updated_at BEFORE UPDATE ON public.partner_service_rates FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();
CREATE TRIGGER update_booking_reminders_updated_at BEFORE UPDATE ON public.booking_reminders FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth
AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name)
  VALUES (NEW.id, NEW.email, COALESCE(NEW.raw_user_meta_data ->> 'full_name', ''))
  ON CONFLICT (id) DO UPDATE SET email = EXCLUDED.email, full_name = COALESCE(NULLIF(EXCLUDED.full_name, ''), public.profiles.full_name);
  IF lower(COALESCE(NEW.email, '')) = 'info@fabguard.co.in' THEN
    INSERT INTO public.user_roles (user_id, role) VALUES (NEW.id, 'admin') ON CONFLICT (user_id, role) DO NOTHING;
  ELSE
    INSERT INTO public.user_roles (user_id, role) VALUES (NEW.id, 'user') ON CONFLICT (user_id, role) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP POLICY IF EXISTS "Anyone can view contact submissions" ON public.contact_submissions;
DROP POLICY IF EXISTS "Anyone can insert contact submissions" ON public.contact_submissions;
DROP POLICY IF EXISTS "Admins can view contact submissions" ON public.contact_submissions;
CREATE POLICY "Admins can view contact submissions" ON public.contact_submissions FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.contact_submissions FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE ON public.contact_submissions TO authenticated;
GRANT ALL ON public.contact_submissions TO service_role;

DROP POLICY IF EXISTS "Anyone can insert membership registrations" ON public.customer_memberships;
DROP POLICY IF EXISTS "Anyone can update membership registrations" ON public.customer_memberships;
DROP POLICY IF EXISTS "Anyone can view membership registrations" ON public.customer_memberships;
CREATE POLICY "Customers can view their own memberships" ON public.customer_memberships FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.customers c WHERE c.id = customer_id AND c.auth_user_id = (SELECT auth.uid()))
);
CREATE POLICY "Admins can view memberships" ON public.customer_memberships FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
CREATE POLICY "Admins can update memberships" ON public.customer_memberships FOR UPDATE TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.customer_memberships FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE ON public.customer_memberships TO authenticated;
GRANT ALL ON public.customer_memberships TO service_role;

DROP POLICY IF EXISTS "Anyone can insert customer data for orders" ON public.customers;
DROP POLICY IF EXISTS "Anyone can update customer data" ON public.customers;
DROP POLICY IF EXISTS "Anyone can view customer data" ON public.customers;
CREATE POLICY "Customers can view their own customer record" ON public.customers FOR SELECT TO authenticated USING (auth_user_id = (SELECT auth.uid()));
CREATE POLICY "Admins can view customers" ON public.customers FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.customers FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.customers TO authenticated;
GRANT ALL ON public.customers TO service_role;

DROP POLICY IF EXISTS "Anyone can insert order items" ON public.order_items;
DROP POLICY IF EXISTS "Anyone can view order items" ON public.order_items;
CREATE POLICY "Customers can view their own order items" ON public.order_items FOR SELECT TO authenticated USING (
  EXISTS (
    SELECT 1 FROM public.orders o JOIN public.customers c ON c.id = o.customer_id
    WHERE o.id = order_id AND c.auth_user_id = (SELECT auth.uid())
  )
);
CREATE POLICY "Admins can view order items" ON public.order_items FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.order_items FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.order_items TO authenticated;
GRANT ALL ON public.order_items TO service_role;

DROP POLICY IF EXISTS "Anyone can insert orders" ON public.orders;
DROP POLICY IF EXISTS "Anyone can update orders" ON public.orders;
DROP POLICY IF EXISTS "Anyone can view orders" ON public.orders;
CREATE POLICY "Customers can view their own orders" ON public.orders FOR SELECT TO authenticated USING (
  EXISTS (SELECT 1 FROM public.customers c WHERE c.id = customer_id AND c.auth_user_id = (SELECT auth.uid()))
);
CREATE POLICY "Admins can view orders" ON public.orders FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
CREATE POLICY "Admins can update orders" ON public.orders FOR UPDATE TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.orders FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE ON public.orders TO authenticated;
GRANT ALL ON public.orders TO service_role;

DROP POLICY IF EXISTS "Anyone can insert partner registrations" ON public.partner_registrations;
DROP POLICY IF EXISTS "Users can view their own partner registrations" ON public.partner_registrations;
CREATE POLICY "Admins can view partner registrations" ON public.partner_registrations FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
CREATE POLICY "Admins can update partner registrations" ON public.partner_registrations FOR UPDATE TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.partner_registrations FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE ON public.partner_registrations TO authenticated;
GRANT ALL ON public.partner_registrations TO service_role;

DROP POLICY IF EXISTS "Users can insert their own profile" ON public.profiles;
DROP POLICY IF EXISTS "Users can update their own profile" ON public.profiles;
DROP POLICY IF EXISTS "Users can view their own profile" ON public.profiles;
CREATE POLICY "Users can insert their own profile" ON public.profiles FOR INSERT TO authenticated WITH CHECK ((SELECT auth.uid()) = id);
CREATE POLICY "Users can update their own profile" ON public.profiles FOR UPDATE TO authenticated USING ((SELECT auth.uid()) = id) WITH CHECK ((SELECT auth.uid()) = id);
CREATE POLICY "Users can view their own profile" ON public.profiles FOR SELECT TO authenticated USING ((SELECT auth.uid()) = id);
REVOKE ALL ON public.profiles FROM PUBLIC, anon;
GRANT SELECT, INSERT, UPDATE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;

DROP POLICY IF EXISTS "Admins can view all memberships" ON public.memberships;
CREATE POLICY "Admins can view all memberships" ON public.memberships FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.memberships FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.memberships TO anon, authenticated;
GRANT ALL ON public.memberships TO service_role;

DROP POLICY IF EXISTS "Admins can view all coupons" ON public.coupons;
CREATE POLICY "Admins can view all coupons" ON public.coupons FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.coupons FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.coupons TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.coupons TO authenticated;
GRANT ALL ON public.coupons TO service_role;

DROP POLICY IF EXISTS "Admins can view all services" ON public.services;
CREATE POLICY "Admins can view all services" ON public.services FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.services FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.services TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.services TO authenticated;
GRANT ALL ON public.services TO service_role;

DROP POLICY IF EXISTS "Admins can view service items" ON public.service_items;
CREATE POLICY "Admins can view service items" ON public.service_items FOR SELECT TO authenticated USING (public.has_role((SELECT auth.uid()), 'admin'));
REVOKE ALL ON public.service_items FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.service_items TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON public.service_items TO authenticated;
GRANT ALL ON public.service_items TO service_role;

DO $$ BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND policyname = 'Anyone can view active coupons' AND tablename = 'coupons') THEN
    CREATE POLICY "Anyone can view active coupons" ON public.coupons FOR SELECT TO anon, authenticated USING (is_active = true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND policyname = 'Anyone can view active memberships' AND tablename = 'memberships') THEN
    CREATE POLICY "Anyone can view active memberships" ON public.memberships FOR SELECT TO anon, authenticated USING (is_active = true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND policyname = 'Anyone can view active services' AND tablename = 'services') THEN
    CREATE POLICY "Anyone can view active services" ON public.services FOR SELECT TO anon, authenticated USING (is_active = true);
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND policyname = 'Anyone can view service items' AND tablename = 'service_items') THEN
    CREATE POLICY "Anyone can view service items" ON public.service_items FOR SELECT TO anon, authenticated USING (true);
  END IF;
END $$;