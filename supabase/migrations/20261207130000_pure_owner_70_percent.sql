-- Prospective Pure-only allocation; historical order snapshots remain immutable.
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM reps c JOIN reps p ON p.id=c.parent_rep_id WHERE c.rep_slug='CLARASANTOYO' AND p.rep_slug='LILY60' AND c.brand_id='purepeptidelabs') THEN
 RAISE EXCEPTION 'Expected Pure hierarchy missing'; END IF;
 UPDATE checkout_scopes SET default_commission_rate=.70, notes='Pure direct: 70% Lily / 30% platform. Clara: 40% Clara / 30% Lily override / 30% platform.',updated_at=now() WHERE scope_code='PUREPEPTIDELABS';
 UPDATE distributors SET commission_rate=.70,updated_at=now() WHERE slug='purepeptidelabs';
 UPDATE distributor_products dp SET commission_rate=.70,updated_at=now() FROM distributors d WHERE d.id=dp.distributor_id AND d.slug='purepeptidelabs';
 UPDATE reps SET commission_rate=.40,override_percent=.30,platform_percent=.30 WHERE rep_slug='CLARASANTOYO' AND brand_id='purepeptidelabs';
 UPDATE partner_rep_commission_settings SET commission_percent=70,platform_percent=30,parent_override_percent=0,special_note='Pure direct sales: 70% of existing commissionable margin.',updated_at=now() WHERE store_scope='PUREPEPTIDELABS' AND rep_id=(SELECT id FROM reps WHERE rep_slug='LILY60');
 UPDATE partner_brands SET pricing_guardrails=coalesce(pricing_guardrails,'{}')||jsonb_build_object('commission_rate',.70),updated_at=now() WHERE brand_id='purepeptidelabs';
END $$;
