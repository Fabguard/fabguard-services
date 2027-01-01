DROP POLICY IF EXISTS "Admins can manage booking reminders" ON public.booking_reminders;
CREATE POLICY "Owners and admins can view booking reminders" ON public.booking_reminders FOR SELECT TO authenticated USING (auth_user_id = (SELECT auth.uid()) OR private.has_role((SELECT auth.uid()), 'admin'));
CREATE POLICY "Admins can insert booking reminders" ON public.booking_reminders FOR INSERT TO authenticated WITH CHECK (private.has_role((SELECT auth.uid()), 'admin'));
CREATE POLICY "Admins can update booking reminders" ON public.booking_reminders FOR UPDATE TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin')) WITH CHECK (private.has_role((SELECT auth.uid()), 'admin'));
CREATE POLICY "Admins can delete booking reminders" ON public.booking_reminders FOR DELETE TO authenticated USING (private.has_role((SELECT auth.uid()), 'admin'));

DROP POLICY IF EXISTS "Customers can view their own memberships" ON public.customer_memberships;
DROP POLICY IF EXISTS "Admins can view memberships" ON public.customer_memberships;
CREATE POLICY "Owners and admins can view memberships" ON public.customer_memberships FOR SELECT TO authenticated USING (
  private.has_role((SELECT auth.uid()), 'admin') OR EXISTS (
    SELECT 1 FROM public.customers c WHERE c.id = customer_id AND c.auth_user_id = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS "Customers can view their own customer record" ON public.customers;
DROP POLICY IF EXISTS "Admins can view customers" ON public.customers;
CREATE POLICY "Owners and admins can view customer records" ON public.customers FOR SELECT TO authenticated USING (auth_user_id = (SELECT auth.uid()) OR private.has_role((SELECT auth.uid()), 'admin'));

DROP POLICY IF EXISTS "Customers can view their own orders" ON public.orders;
DROP POLICY IF EXISTS "Admins can view orders" ON public.orders;
CREATE POLICY "Owners and admins can view orders" ON public.orders FOR SELECT TO authenticated USING (
  private.has_role((SELECT auth.uid()), 'admin') OR EXISTS (
    SELECT 1 FROM public.customers c WHERE c.id = customer_id AND c.auth_user_id = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS "Customers can view their own order items" ON public.order_items;
DROP POLICY IF EXISTS "Admins can view order items" ON public.order_items;
CREATE POLICY "Owners and admins can view order items" ON public.order_items FOR SELECT TO authenticated USING (
  private.has_role((SELECT auth.uid()), 'admin') OR EXISTS (
    SELECT 1 FROM public.orders o JOIN public.customers c ON c.id = o.customer_id
    WHERE o.id = order_id AND c.auth_user_id = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS "Anyone can view active coupons" ON public.coupons;
CREATE POLICY "Anyone can view active coupons" ON public.coupons FOR SELECT TO anon USING (is_active = true);
CREATE POLICY "Signed-in users can view active coupons or admins can view all" ON public.coupons FOR SELECT TO authenticated USING (is_active = true OR private.has_role((SELECT auth.uid()), 'admin'));

DROP POLICY IF EXISTS "Anyone can view active memberships" ON public.memberships;
DROP POLICY IF EXISTS "Admins can view all memberships" ON public.memberships;
CREATE POLICY "Anyone can view active memberships" ON public.memberships FOR SELECT TO anon USING (is_active = true);
CREATE POLICY "Signed-in users can view active memberships or admins can view all" ON public.memberships FOR SELECT TO authenticated USING (is_active = true OR private.has_role((SELECT auth.uid()), 'admin'));

DROP POLICY IF EXISTS "Anyone can view active services" ON public.services;
DROP POLICY IF EXISTS "Admins can view all services" ON public.services;
CREATE POLICY "Anyone can view active services" ON public.services FOR SELECT TO anon USING (is_active = true);
CREATE POLICY "Signed-in users can view active services or admins can view all" ON public.services FOR SELECT TO authenticated USING (is_active = true OR private.has_role((SELECT auth.uid()), 'admin'));

DROP POLICY IF EXISTS "Anyone can view service items" ON public.service_items;
DROP POLICY IF EXISTS "Admins can view service items" ON public.service_items;
CREATE POLICY "Anyone can view service items for active services" ON public.service_items FOR SELECT TO anon USING (service_id IN (SELECT id FROM public.services WHERE is_active = true));
CREATE POLICY "Signed-in users can view active service items or admins can view all" ON public.service_items FOR SELECT TO authenticated USING (
  service_id IN (SELECT id FROM public.services WHERE is_active = true) OR private.has_role((SELECT auth.uid()), 'admin')
);
