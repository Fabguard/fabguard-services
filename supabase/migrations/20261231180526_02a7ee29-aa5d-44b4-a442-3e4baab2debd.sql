CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA private TO authenticated, service_role;
CREATE OR REPLACE FUNCTION private.has_role(_user_id uuid, _role public.app_role)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, private
AS $$
  SELECT EXISTS (SELECT 1 FROM public.user_roles WHERE user_id = _user_id AND role = _role)
$$;
REVOKE ALL ON FUNCTION private.has_role(uuid, public.app_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.has_role(uuid, public.app_role) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.has_role(uuid, public.app_role) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS "Admins can manage partner rates" ON public.partner_service_rates;
CREATE POLICY "Admins can manage partner rates" ON public.partner_service_rates FOR ALL TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can manage booking reminders" ON public.booking_reminders;
CREATE POLICY "Admins can manage booking reminders" ON public.booking_reminders FOR ALL TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view reminder deliveries" ON public.reminder_deliveries;
CREATE POLICY "Admins can view reminder deliveries" ON public.reminder_deliveries FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view contact submissions" ON public.contact_submissions;
CREATE POLICY "Admins can view contact submissions" ON public.contact_submissions FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view memberships" ON public.customer_memberships;
CREATE POLICY "Admins can view memberships" ON public.customer_memberships FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can update memberships" ON public.customer_memberships;
CREATE POLICY "Admins can update memberships" ON public.customer_memberships FOR UPDATE TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view customers" ON public.customers;
CREATE POLICY "Admins can view customers" ON public.customers FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view order items" ON public.order_items;
CREATE POLICY "Admins can view order items" ON public.order_items FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view orders" ON public.orders;
CREATE POLICY "Admins can view orders" ON public.orders FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can update orders" ON public.orders;
CREATE POLICY "Admins can update orders" ON public.orders FOR UPDATE TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view partner registrations" ON public.partner_registrations;
CREATE POLICY "Admins can view partner registrations" ON public.partner_registrations FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can update partner registrations" ON public.partner_registrations;
CREATE POLICY "Admins can update partner registrations" ON public.partner_registrations FOR UPDATE TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view all memberships" ON public.memberships;
CREATE POLICY "Admins can view all memberships" ON public.memberships FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view all coupons" ON public.coupons;
CREATE POLICY "Admins can view all coupons" ON public.coupons FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view all services" ON public.services;
CREATE POLICY "Admins can view all services" ON public.services FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
DROP POLICY IF EXISTS "Admins can view service items" ON public.service_items;
CREATE POLICY "Admins can view service items" ON public.service_items FOR SELECT TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));
CREATE INDEX IF NOT EXISTS booking_reminders_customer_id_idx ON public.booking_reminders (customer_id);
CREATE INDEX IF NOT EXISTS booking_reminders_order_id_idx ON public.booking_reminders (order_id);
CREATE INDEX IF NOT EXISTS booking_reminders_service_id_idx ON public.booking_reminders (service_id);
CREATE INDEX IF NOT EXISTS partner_registrations_verified_by_idx ON public.partner_registrations (verified_by);
CREATE INDEX IF NOT EXISTS partner_service_rates_reviewed_by_idx ON public.partner_service_rates (reviewed_by);