-- Ginto customer promotion only. Valid through December 27, 2026 in Pacific time.
insert into public.aactivated_promo_links
  (link_slug, store_scope_code, promo_title, discount_code, discount_amount,
   discount_type, discount_percent, promo_kind, is_active, rep_slug,
   requires_platform_approval, approval_status, approved_at, updated_at, starts_at, expires_at)
values ('ginto-christmas30', 'GINTO', 'Ginto CHRISTMAS30 30% holiday customer discount',
  'CHRISTMAS30', 0, 'percentage', 30, 'customer_discount', true, null, false, 'approved',
  now(), now(), '2026-12-18T08:00:00Z', '2026-12-28T08:00:00Z')
on conflict (link_slug) do update set
  store_scope_code = excluded.store_scope_code,
  promo_title = excluded.promo_title,
  discount_code = excluded.discount_code,
  discount_type = excluded.discount_type,
  discount_percent = excluded.discount_percent,
  discount_amount = 0,
  promo_kind = 'customer_discount',
  is_active = true,
  rep_id = null,
  rep_slug = null,
  product_id = null,
  starts_at = excluded.starts_at,
  expires_at = excluded.expires_at,
  usage_limit = null,
  min_subtotal = 0,
  requires_platform_approval = false,
  approval_status = 'approved',
  approved_at = coalesce(public.aactivated_promo_links.approved_at, now()),
  updated_at = now();

-- Extend the existing Ginto guard without changing other storefront promo behavior.
do $migration$
declare
  definition text := pg_get_functiondef('public.apply_aactivated_server_promo_to_submission()'::regprocedure);
begin
  if position('CHRISTMAS30' in definition) = 0 then
    if position('if v_base_code = ''KATHY30'' then' in definition) = 0
      or position('or v_raw_code <> ''KATHY30'' then' in definition) = 0
      or position('(v_base_code <> ''KATHY30'' or p.link_slug = ''ginto-kathy30'')' in definition) = 0
      or position('if not found and v_base_code = ''KATHY30'' then' in definition) = 0 then
      raise exception 'Ginto promotion guard changed; inspect before applying CHRISTMAS30';
    end if;

    definition := replace(definition,
      'if v_base_code = ''KATHY30'' then',
      'if v_base_code in (''KATHY30'',''CHRISTMAS30'') then');
    definition := replace(definition,
      'or v_raw_code <> ''KATHY30'' then',
      'or v_raw_code <> v_base_code then');
    definition := replace(definition,
      'KATHY30 is valid only for Ginto customer orders and cannot be combined with another code',
      'Ginto customer promotions are valid only for Ginto customer orders and cannot be combined with another code');
    definition := replace(definition,
      '(v_base_code <> ''KATHY30'' or p.link_slug = ''ginto-kathy30'')',
      '(v_base_code <> ''KATHY30'' or p.link_slug = ''ginto-kathy30'') and (v_base_code <> ''CHRISTMAS30'' or p.link_slug = ''ginto-christmas30'')');
    definition := replace(definition,
      'if not found and v_base_code = ''KATHY30'' then',
      'if not found and v_base_code in (''KATHY30'',''CHRISTMAS30'') then');
    definition := replace(definition,
      'KATHY30 is not available for this order',
      'Ginto customer promotion is not available for this order');

    execute definition;
  end if;
end $migration$;
