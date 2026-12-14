-- Customer promotion only. Keep catalog prices, attribution and commission rates intact.
insert into public.aactivated_promo_links
  (link_slug, store_scope_code, promo_title, discount_code, discount_amount,
   discount_type, discount_percent, promo_kind, is_active, rep_slug,
   requires_platform_approval, approval_status, approved_at, updated_at, starts_at, expires_at)
values ('purepeptidelabs-purechristmas', 'PUREPEPTIDELABS', 'Pure Peptide Labs Christmas 25% customer discount',
  'PURECHRISTMAS', 0, 'percentage', 25, 'customer_discount', true, 'LILY60', false, 'approved', now(), now(), '2026-12-14T08:00:00Z', '2027-01-01T08:00:00Z')
on conflict (link_slug) do update set
  store_scope_code = excluded.store_scope_code, discount_code = excluded.discount_code,
  discount_type = excluded.discount_type, discount_percent = excluded.discount_percent,
  discount_amount = 0, promo_kind = 'customer_discount', is_active = true,
  product_id = null, starts_at = excluded.starts_at, expires_at = excluded.expires_at, usage_limit = null, min_subtotal = 0,
  requires_platform_approval = false, approval_status = 'approved', updated_at = now();


-- Extend existing Pure guard without changing other stores or collection accounting.
do $migration$
declare definition text := pg_get_functiondef('public.apply_aactivated_server_promo_to_submission()'::regprocedure);
begin
 if position('PURECHRISTMAS' in definition)=0 then
  if position('if v_base_code = ''PURE25'' then' in definition)=0 then raise exception 'Pure promotion guard changed; inspect before applying'; end if;
  definition:=replace(definition,'if v_base_code = ''PURE25'' then','if v_base_code in (''PURE25'',''PURECHRISTMAS'') then');
  definition:=replace(definition,'v_raw_code <> ''PURE25''','v_raw_code <> v_base_code');
  definition:=replace(definition,'PURE25 is valid only','Pure customer promotions are valid only');
  definition:=replace(definition,'and (v_base_code <> ''PURE25'' or p.link_slug = ''purepeptidelabs-pure25'')','and (v_base_code <> ''PURE25'' or p.link_slug = ''purepeptidelabs-pure25'') and (v_base_code <> ''PURECHRISTMAS'' or p.link_slug = ''purepeptidelabs-purechristmas'')');
  definition:=replace(definition,'if not found and v_base_code = ''PURE25'' then','if not found and v_base_code in (''PURE25'',''PURECHRISTMAS'') then');
  definition:=replace(definition,'PURE25 is not available','Pure customer promotion is not available');
  execute definition;
 end if;
end $migration$;
