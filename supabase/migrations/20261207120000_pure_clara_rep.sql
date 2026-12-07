-- Pure-only rep hierarchy. No auth user, email, invitation or password is seeded.
alter table public.patient_submissions add column if not exists pure_commission_snapshot jsonb;
do $$ declare owner_id uuid; owner_profile uuid; begin
 select id,profile_id into owner_id,owner_profile from reps where rep_slug='LILY60' and brand_id='purepeptidelabs' and active;
 if owner_id is null then raise exception 'Pure owner missing'; end if;
 if exists(select 1 from reps where rep_slug='CLARASANTOYO' and (rep_name<>'Clara Santoyo' or parent_rep_id is distinct from owner_id)) then raise exception 'Rep code conflict'; end if;
 insert into reps(rep_slug,rep_name,rep_identifier,commission_rate,commission_type,override_percent,platform_percent,rep_tier,rep_channel,discount_code,discount_amount,referral_path,custom_store_slug,brand_name,account_type,parent_type,parent_rep_id,managed_by_profile_id,brand_id,parent_brand_id,assigned_store_slug,active)
 values('CLARASANTOYO','Clara Santoyo','CLARASANTOYO',.40,'net_profit_after_true_cost',.20,.40,'standard_rep','pure_downline_rep','CLARASANTOYO',0,'/purepeptidelabs?rep=CLARASANTOYO','purepeptidelabs','Pure Peptide Labs','rep','pure_downline',owner_id,owner_profile,'purepeptidelabs','purepeptidelabs','purepeptidelabs',true)
 on conflict(rep_slug) do nothing;
 -- Lily is a shared payee with Pure PetTides. Only Pure's scope controls this rate.
 update checkout_scopes set default_commission_rate=.60,notes='Pure direct sales: 60% owner, 40% platform. Child sales: child rate plus override must total 60%.',updated_at=now() where scope_code='PUREPEPTIDELABS';
 update distributors set commission_rate=.60,updated_at=now() where slug='purepeptidelabs';
 update distributor_products dp set commission_rate=.60,updated_at=now() from distributors d where d.id=dp.distributor_id and d.slug='purepeptidelabs';
end $$;

create or replace function public.capture_pure_commission_snapshot() returns trigger
language plpgsql security definer set search_path=public,pg_temp as $$
declare r reps%rowtype; parent reps%rowtype; owner_rate numeric; rep_rate numeric; override_rate numeric;
begin
 if tg_op='UPDATE' and old.pure_commission_snapshot is not null then
   if new.rep_id is distinct from old.rep_id or new.store_slug is distinct from old.store_slug or new.checkout_scope_code is distinct from old.checkout_scope_code then
     raise exception 'Pure order attribution is locked';
   end if;
   new.pure_commission_snapshot:=old.pure_commission_snapshot; return new;
 end if;
 if tg_op<>'INSERT' or new.store_slug is distinct from 'purepeptidelabs' then new.pure_commission_snapshot:=null; return new; end if;
 if new.checkout_scope_code is distinct from 'PUREPEPTIDELABS' then raise exception 'Pure checkout scope is required'; end if;
 select * into parent from reps where rep_slug='LILY60' and active;
 select * into r from reps where id=new.rep_id and active;
 if r.id is null then raise exception 'Pure representative is required'; end if;
 select default_commission_rate into owner_rate from checkout_scopes where scope_code='PUREPEPTIDELABS' and is_active;
 if r.id=parent.id then rep_rate:=owner_rate; override_rate:=0;
 elsif r.parent_rep_id=parent.id and r.brand_id='purepeptidelabs' then rep_rate:=r.commission_rate; override_rate:=r.override_percent;
 else raise exception 'Representative does not belong to Pure'; end if;
 if owner_rate is null or rep_rate<0 or override_rate<0 or owner_rate>1 or rep_rate+override_rate<>owner_rate then raise exception 'Invalid Pure allocation'; end if;
 new.pure_commission_snapshot:=jsonb_build_object('rep_id',r.id,'parent_id',case when override_rate>0 then parent.id else null end,'rep_rate',rep_rate,'override_rate',override_rate,'platform_rate',1-owner_rate,'basis','max(0, merchandise - discounts - cost_of_goods)','captured_at',now());
 new.commission_rate:=rep_rate; new.commission_owner:=r.rep_slug;
 return new;
end $$;
drop trigger if exists zzzzz_pure_commission_snapshot on patient_submissions;
create trigger zzzzz_pure_commission_snapshot before insert or update on patient_submissions for each row execute function capture_pure_commission_snapshot();
revoke all on function capture_pure_commission_snapshot() from public,anon,authenticated;

-- Public resolver exposes only names and referral codes, never auth/contact data.
create or replace function public.pure_store_representative(p_code text default 'LILY60') returns jsonb
language sql stable security definer set search_path=public,pg_temp as $$
 select jsonb_build_object('code',r.rep_slug,'name',r.rep_name,'path',r.referral_path)
 from reps r where r.active and r.rep_slug=upper(p_code) and
 (r.rep_slug='LILY60' or (r.brand_id='purepeptidelabs' and r.parent_rep_id=(select id from reps where rep_slug='LILY60')))
$$;
revoke all on function pure_store_representative(text) from public;
grant execute on function pure_store_representative(text) to anon,authenticated;

create or replace function public.pure_sales_dashboard() returns jsonb
language plpgsql stable security definer set search_path=public,pg_temp as $$
declare viewer uuid:=current_profile_id(); owner_id uuid; own_rep uuid; can_manage boolean;
begin
 select id into owner_id from reps where rep_slug='LILY60';
 can_manage:=is_platform_admin() or exists(select 1 from reps r join profiles p on p.id=r.profile_id join auth.users u on u.id=p.auth_user_id where r.id=owner_id and p.id=viewer and p.role in ('partner_admin_limited','partner_admin_full') and p.brand_id='purepeptidelabs' and u.email_confirmed_at is not null);
 select id into own_rep from reps where profile_id=viewer and active and brand_id='purepeptidelabs' and parent_rep_id=owner_id;
 if not coalesce(can_manage,false) and own_rep is null then raise exception 'Pure sales access denied' using errcode='42501'; end if;
 return jsonb_build_object('can_manage',can_manage,'representatives',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'name',r.rep_name,'code',r.rep_slug,'path',r.referral_path,'login_ready',r.profile_id is not null,'rate',r.commission_rate,'override_rate',r.override_percent)) from reps r where r.parent_rep_id=owner_id and r.brand_id='purepeptidelabs' and (can_manage or r.id=own_rep)),'[]'::jsonb),
 'orders',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'created_at',s.created_at,'status',s.status,'payment_status',s.payment_status,'rep_id',s.rep_id,'subtotal',s.quoted_price,'discount',s.discount_amount,'cost_of_goods',s.cost_of_goods,'commissionable',greatest(0,s.quoted_price-coalesce(s.discount_amount,0)-coalesce(s.cost_of_goods,0)),'split',s.pure_commission_snapshot,
 'commissions',coalesce((select jsonb_agg(to_jsonb(c)) from commission_ledger c where c.submission_id=s.id and (can_manage or c.rep_id=own_rep)),'[]'::jsonb),
 'adjustments',coalesce((select jsonb_agg(jsonb_build_object('type',e.event_type,'amount_cents',e.event_amount_cents,'reason',e.reason,'occurred_at',e.occurred_at)) from payment_reconciliation_events e where e.order_id=s.id),'[]'::jsonb)) order by s.created_at desc) from patient_submissions s where s.store_slug='purepeptidelabs' and s.checkout_scope_code='PUREPEPTIDELABS' and (can_manage or s.rep_id=own_rep)),'[]'::jsonb));
end $$;
revoke all on function pure_sales_dashboard() from public,anon;
grant execute on function pure_sales_dashboard() to authenticated;

-- Existing RLS handles the main tables; give mapped rep identities the same own-ledger access.
create policy pure_rep_own_ledger on commission_ledger for select to authenticated using
 (exists(select 1 from reps r where r.id=commission_ledger.rep_id and r.profile_id=current_profile_id() and r.brand_id='purepeptidelabs' and r.rep_slug='CLARASANTOYO'));
CREATE OR REPLACE FUNCTION public.create_public_patient_submission_pre_isparta_core(payload jsonb)
 RETURNS TABLE(submission_id uuid, public_payment_token text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  new_id uuid := gen_random_uuid();
  v_payment_token text := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  v_full_name text := nullif(payload->>'full_name', '');
  v_email text := nullif(payload->>'email', '');
  v_phone text := nullif(payload->>'phone', '');
  v_shipping_speed text := lower(coalesce(nullif(payload->>'shipping_speed', ''), 'standard'));
  v_shipping_cost numeric := 0;
  v_order_ready boolean := lower(coalesce(payload->>'order_ready', 'false')) = 'true'
    or lower(coalesce(payload->>'status', '')) = 'payment_sent';
  v_receipt_review boolean := lower(coalesce(payload->>'receipt_discount_review', 'false')) = 'true';
  v_submission_type text := coalesce(nullif(payload->>'submission_type', ''), 'savings_check');
  v_is_accessory_only boolean := lower(coalesce(payload->>'is_accessory_only', 'false')) = 'true';
  v_scope_code text := public.normalize_checkout_scope_code(coalesce(nullif(payload->>'checkout_scope_code', ''), nullif(payload->>'source_rep', ''), nullif(payload->>'admin_code', ''), nullif(payload->>'referral_code', ''), 'MAIN'));
  v_scope record;
  v_rep_id uuid := null;
  v_store_hint text := lower(concat_ws(
    ' ',
    nullif(payload->>'store_slug', ''),
    nullif(payload->>'source_store', ''),
    nullif(payload->>'source_portal', ''),
    nullif(payload->>'source_route', ''),
    nullif(payload->>'brand_id', ''),
    nullif(payload->>'admin_code', ''),
    nullif(payload->>'source_admin', ''),
    nullif(payload->>'source_rep', ''),
    nullif(payload->>'referral_code', ''),
    nullif(payload->>'checkout_scope_code', '')
  ));
  v_distributor_slug text := null;
  v_aactivated_store_slug text := null;
  v_referral_code text := nullif(payload->>'referral_code', '');
  v_discount_code text := upper(coalesce(nullif(payload->>'discount_code', ''), ''));
  v_discount_amount numeric := 0;
  v_discount_percent numeric := 0;
  v_status text := 'new_submission';
  v_product_total numeric := 0;
  v_order_total numeric := null;
  v_cost_of_goods numeric := 0;
  v_order_items jsonb := '[]'::jsonb;
  v_selected_addons jsonb := case when jsonb_typeof(payload->'selected_addons') = 'array' then payload->'selected_addons' else '[]'::jsonb end;
  v_raw_items jsonb := case when jsonb_typeof(payload->'order_items') = 'array' then payload->'order_items' else '[]'::jsonb end;
  v_item jsonb;
  v_item_id text;
  v_item_sku text;
  v_qty int;
  v_name text;
  v_category text;
  v_strength text;
  v_price numeric;
  v_cost numeric;
  v_qty_text text;
  v_medication text := nullif(payload->>'medication', '');
  v_product_id text := nullif(payload->>'product_id', '');
  v_product_name text := nullif(payload->>'product_name', '');
  v_product_category text := nullif(payload->>'product_category', '');
  v_product_type text := nullif(payload->>'product_type', '');
  v_dob_raw text := nullif(payload->>'date_of_birth', '');
  v_current_price_raw text := nullif(payload->>'current_price', '');
begin
  if v_shipping_speed not in ('standard', 'expedited', 'overnight') then
    v_shipping_speed := 'standard';
  end if;
  v_shipping_cost := case v_shipping_speed when 'expedited' then 25 when 'overnight' then 50 else 0 end;

  select *
  into v_scope
  from public.checkout_scopes
  where scope_code = coalesce(v_scope_code, 'MAIN')
    and is_active = true
  limit 1;

  if found then
    v_scope_code := v_scope.scope_code;
    v_referral_code := coalesce(nullif(v_scope.account_id, ''), v_referral_code, v_scope.scope_code);
    if v_scope_code='PUREPEPTIDELABS' then
      v_referral_code := upper(coalesce(nullif(payload->>'source_rep',''),nullif(payload->>'referral_code',''),'LILY60'));
      if not exists(select 1 from reps r where r.active and r.rep_slug=v_referral_code
        and (r.rep_slug='LILY60' or (r.brand_id='purepeptidelabs' and r.parent_rep_id=(select id from reps where rep_slug='LILY60')))) then
        raise exception 'Invalid Pure Peptide Labs representative';
      end if;
    end if;
  else
    v_scope_code := 'MAIN';
  end if;

  select r.id
  into v_rep_id
  from public.reps r
  where r.active = true
    and (
      upper(r.rep_slug) = upper(coalesce(v_referral_code, ''))
      or (v_discount_code <> '' and upper(r.discount_code) = v_discount_code)
    )
  limit 1;

  v_distributor_slug := case
    when v_scope_code = 'PUREPEPTIDELABS' then 'purepeptidelabs'
    when v_scope_code in ('AACTIVATED', 'AACTIVATEDRX', 'VITALITYINS', 'GUY60')
      or v_store_hint like '%aactivated%'
      or v_store_hint like '%vitality%'
      or exists (
        select 1
        from public.reps r
        where r.active = true
          and upper(r.rep_slug) = upper(coalesce(v_referral_code, v_scope_code, ''))
          and (
            lower(coalesce(r.brand_id, '')) = 'aactivated'
            or lower(coalesce(r.parent_brand_id, '')) = 'aactivated'
            or lower(coalesce(r.custom_store_slug, '')) = 'aactivated'
            or lower(coalesce(r.assigned_store_slug, '')) = 'aactivated'
            or upper(coalesce(r.brand_name, '')) like '%AACTIVATED%'
          )
      )
      then 'guy'
    when v_scope_code = 'THEPLOUNGE' or v_store_hint like '%the-p-lounge%' or v_store_hint like '%theplounge%' or v_store_hint like '%p lounge%' or v_store_hint like '%plounge%' then 'the-p-lounge'
    when v_scope_code = 'BLACKLINE' or v_store_hint like '%blackline%' then 'blackline'
    when v_scope_code = 'ROCKPHORM' or v_store_hint like '%rock%' then 'rockphorm'
    when v_store_hint like '%optimax%' then 'optimax'
    when v_store_hint like '%alpha%' then 'alpha'
    when v_store_hint like '%ronin%' then 'ronin'
    when v_store_hint like '%agprime%' then 'agprime'
    when v_store_hint like '%vyigenix%' then 'vyigenix'
    when v_store_hint like '%zenora%' then 'zenora'
    when v_scope_code = 'GINTO' or v_store_hint like '%ginto%' then 'ginto'
    when v_store_hint like '%anatolia%' then 'anatolia'
    when v_scope_code = 'JSK' or v_store_hint like '%jsk%' then 'jsk-medical-wellness'
    else null
  end;
  v_aactivated_store_slug := case when v_distributor_slug = 'guy' then 'aactivated' else null end;

  if v_order_ready or jsonb_array_length(v_raw_items) > 0 then
    if jsonb_array_length(v_raw_items) = 0 and v_product_id is not null then
      v_raw_items := jsonb_build_array(jsonb_build_object(
        'id', v_product_id,
        'sku', payload->>'sku',
        'quantity', 1,
        'price', payload->>'quoted_price'
      ));
    end if;

    for v_item in select value from jsonb_array_elements(v_raw_items)
    loop
      v_item_id := nullif(v_item->>'id', '');
      v_item_sku := upper(coalesce(nullif(v_item->>'sku', ''), ''));
      v_qty_text := coalesce(nullif(v_item->>'quantity', ''), nullif(v_item->>'qty', ''), '1');
      v_qty := case when v_qty_text ~ '^[0-9]+$' then greatest(1, least(20, v_qty_text::int)) else 1 end;
      v_name := null;
      v_category := null;
      v_strength := null;
      v_price := null;
      v_cost := 0;
      
      
 -- PetTides authorized retail pricing, isolated from human/partner catalogs.
 if public.pettides_is_order(payload) then
   if jsonb_array_length(v_raw_items)=0 then raise exception 'A PetTides cart is required'; end if;
   if nullif(payload->>'discount_code','') is not null then raise exception 'PetTides discount codes are not enabled'; end if;
   if jsonb_typeof(public.pettides_quote(v_raw_items)->'items')<>'array' then raise exception 'Invalid PetTides cart'; end if;
   v_aactivated_store_slug:=null; v_distributor_slug:=null; v_rep_id:=null; v_referral_code:=null; v_scope_code:='MAIN'; v_discount_code:='';
   select 'PetTides '||name,'PetTides',null::text,provisional_price,coalesce(cost,0)
   into v_name,v_category,v_strength,v_price,v_cost from public.pettides_concepts where 'pettides-'||slug=v_item_id and active and purchasable;
   if v_price is null then raise exception 'This product is unavailable for PetTides'; end if;
 end if;
 -- Pure Peptide Labs explicit catalog guard: no fallback to main/other stores.
      if v_distributor_slug = 'purepeptidelabs' and not exists (
        select 1 from public.distributor_products dp
        join public.distributors d on d.id=dp.distributor_id
        join public.rx_plus_products p on p.id=dp.product_id
        where d.slug='purepeptidelabs' and d.is_active=true
          and dp.is_enabled=true and coalesce(dp.enabled,true)=true and p.active=true
          and p.visibility_type in ('public','rx_plus','distributor_only')
          -- Pure Peptide Labs approved GLOW selection (2026-09-28).
          and (coalesce(p.partner_slug,'') in ('','purepeptidelabs') or (p.partner_slug='guy' and p.sku in ('RXP-COG-PT141','RXP-COG-SELANK','RXP-COG-SEMAX','RXP-GLP-AOD-10','RXP-GLP-AOD-5','RXP-GLP-CAGRI-5','RXP-GLP-CAGRISEMA','RXP-GLP-RETA-10','RXP-GLP-RETA-15','RXP-GLP-RETA-20','RXP-GLP-RETA-5','RXP-GLP-SEMA-10','RXP-GLP-TIRZ-10','RXP-GLP-TIRZ-15','RXP-GLP-TIRZ-20','RXP-GLP-TIRZ-30','RXP-GLP-TIRZ-60','RXP-GROW-CJCIPA-10','RXP-GROW-HGH-10','RXP-GROW-IGF1-LR3-1','RXP-GROW-MK677','RXP-GROW-TESA-10','RXP-GROW-TESA-2','RXP-GROW-TESA-5','RXP-LONG-EPI-10','RXP-LONG-GLUTA-1500','RXP-LONG-MOTSC-10','RXP-LONG-NAD-100','RXP-LONG-NAD-1000','RXP-LONG-NAD-500','RXP-LONG-SS31','RXP-REC-BPC157-10','RXP-REC-GHKCU-100','RXP-REC-GLOW','RXP-REC-KLOW','RXP-REC-TB500-10','RXP-REC-WOLV')))
          and coalesce(dp.custom_price,dp.custom_retail_price)>0
          and p.id::text=v_item_id
          and (v_item_sku is null or v_item_sku='' or upper(p.sku)=v_item_sku)
      ) then
        raise exception 'This item is not published for Pure Peptide Labs';
      end if;
      
      -- POWERED316 authoritative retail: ignore partner overrides and client prices.
      if payload->>'store_slug'='316' or payload->>'brand_id'='316' or payload->>'source_store'='316' then
        v_aactivated_store_slug := null;
        v_distributor_slug := null;
        v_rep_id := null;
        v_referral_code := null;
        v_scope_code := 'MAIN';
        v_discount_code := '';
        select coalesce(p.display_name,p.product_name),p.category,p.strength,
          coalesce(p.retail_price,p.suggested_retail_price),
          coalesce(p.true_wholesale_cost_per_vial,p.base_cost,0)
        into v_name,v_category,v_strength,v_price,v_cost
        from public.rx_plus_products p
        join public.public_inventory_status i on i.product_id=p.id::text and i.catalog_source='rx_plus_products'
        where p.id::text=v_item_id and (coalesce(v_item_sku,'')='' or upper(p.sku)=v_item_sku)
          and p.active=true and p.visibility_type in ('public','rx_plus','distributor_only')
          and i.checkout_allowed=true
          and exists (select 1 from public.powered316_catalog catalog where catalog.id=p.id);
        if v_price is null or v_price<=0 then raise exception 'This item is unavailable for POWERED BY 316'; end if;
      end if;
      if v_aactivated_store_slug is not null then
        select
          coalesce(asp.product_name, p.display_name, p.product_name, asp.product_id),
          p.category,
          p.strength,
          coalesce(asp.sale_price, asp.retail_price, p.retail_price, p.suggested_retail_price),
          coalesce(p.true_wholesale_cost_per_vial, p.base_cost, 0)
        into v_name, v_category, v_strength, v_price, v_cost
        from public.aactivated_store_product_prices asp
        left join public.rx_plus_products p
          on p.id::text = asp.product_id
          or upper(p.sku) = upper(asp.product_id)
        where asp.store_slug = v_aactivated_store_slug
          and asp.is_active = true
          and (
            asp.product_id = v_item_id
            or upper(asp.product_id) = v_item_sku
            or p.id::text = v_item_id
            or upper(p.sku) = v_item_sku
          )
        order by asp.sort_order nulls last, asp.product_id
        limit 1;
      end if;

      if v_price is null and v_distributor_slug is not null then
        select
          coalesce(p.display_name, p.product_name),
          p.category,
          p.strength,
          coalesce(dp.custom_price, dp.custom_retail_price, p.retail_price, p.suggested_retail_price),
          coalesce(dp.internal_wholesale_cost_per_vial, p.true_wholesale_cost_per_vial, p.base_cost, 0)
        into v_name, v_category, v_strength, v_price, v_cost
        from public.rx_plus_products p
        join public.distributor_products dp on dp.product_id = p.id
        join public.distributors d on d.id = dp.distributor_id
        where d.slug = v_distributor_slug
          and coalesce(dp.is_enabled, true) = true
          and coalesce(p.active, true) = true
          and (
            p.id::text = v_item_id
            or upper(p.sku) = v_item_sku
          )
        limit 1;
      end if;

      if v_price is null then
        select
          coalesce(p.display_name, p.product_name),
          p.category,
          p.strength,
          coalesce(p.retail_price, p.suggested_retail_price),
          coalesce(p.true_wholesale_cost_per_vial, p.base_cost, 0)
        into v_name, v_category, v_strength, v_price, v_cost
        from public.rx_plus_products p
        where coalesce(p.active, true) = true
          and (
            p.id::text = v_item_id
            or upper(p.sku) = v_item_sku
          )
        limit 1;
      end if;

      if v_price is null then
        select
          p.name,
          p.category,
          null::text,
          p.price,
          0::numeric
        into v_name, v_category, v_strength, v_price, v_cost
        from public.products p
        where p.id = v_item_id
          and p.status in ('active', 'manual_review', 'physician_review')
        limit 1;
      end if;

      if v_price is null or v_price <= 0 then
        raise exception 'Could not price checkout item %', coalesce(v_item_sku, v_item_id, 'unknown');
      end if;

      v_order_items := v_order_items || jsonb_build_array(jsonb_build_object(
        'id', coalesce(v_item_id, v_item_sku),
        'sku', nullif(v_item_sku, ''),
        'name', coalesce(v_name, 'PepScriptRX order'),
        'category', v_category,
        'strength', v_strength,
        'price', v_price,
        'quantity', v_qty
      ));
      v_product_total := v_product_total + (v_price * v_qty);
      v_cost_of_goods := v_cost_of_goods + (coalesce(v_cost, 0) * v_qty);
      v_medication := coalesce(v_medication, coalesce(v_name, 'PepScriptRX order'));
      v_product_name := coalesce(v_product_name, v_name);
      v_product_category := coalesce(v_product_category, v_category);
    end loop;
  end if;

  
    -- Pure collection identity; amounts and components are revalidated by the order trigger.
    if v_scope_code='PUREPEPTIDELABS' then
      if exists(select 1 from jsonb_array_elements(v_raw_items) x where nullif(x->>'bundle_id','') is not null)
         and nullif(payload->>'quoted_price','') is not null
         and (payload->>'quoted_price')::numeric <> v_product_total then
        raise exception 'Component prices changed. Refresh your cart and review the updated total.';
      end if;
      select coalesce(jsonb_agg(priced.value || jsonb_build_object('bundle_id',raw.value->>'bundle_id') order by priced.ordinality),'[]'::jsonb)
      into v_order_items from jsonb_array_elements(v_order_items) with ordinality priced
      join jsonb_array_elements(v_raw_items) with ordinality raw using(ordinality);
    end if;
    if v_discount_code <> '' and v_product_total > 0 then
    v_discount_percent := case
      when v_discount_code in ('PORTAL10', 'PEP10', 'EHWSUB10') then 0.10
      when v_discount_code = 'BROOKS25' then 0.25
      else 0
    end;

    if v_discount_percent > 0 then
      v_discount_amount := round(v_product_total * greatest(0, least(1, coalesce(v_discount_percent, 0))), 2);
    else
      select coalesce(r.discount_amount, 0)
      into v_discount_amount
      from public.reps r
      where upper(r.discount_code) = v_discount_code
        and r.active = true
      limit 1;
    end if;

    v_discount_amount := least(v_product_total, greatest(0, coalesce(v_discount_amount, 0)));
  end if;

  if v_order_ready and v_product_total > 0 and not v_receipt_review then
    v_status := 'payment_sent';
    v_order_total := greatest(0, v_product_total - v_discount_amount) + v_shipping_cost;
  elsif v_receipt_review then
    v_status := 'under_review';
  else
    v_status := 'new_submission';
  end if;

  insert into public.patient_submissions (
    id,
    public_payment_token,
    full_name,
    email,
    phone,
    rep_id,
    medication,
    current_dose,
    current_price,
    state,
    date_of_birth,
    current_pharmacy,
    shipping_address,
    shipping_city,
    shipping_state,
    shipping_zip,
    shipping_speed,
    shipping_cost,
    referral_code,
    discount_code,
    discount_amount,
    status,
    payment_status,
    paid_at,
    quoted_price,
    product_id,
    product_name,
    product_category,
    product_type,
    selected_addons,
    is_accessory_only,
    submission_type,
    inquiry_notes,
    order_number,
    order_items,
    order_total,
    cost_of_goods,
    admin_code,
    store_slug,
    store_name,
    account_type,
    parent_type,
    checkout_scope_code,
    attribution_source,
    source_portal,
    source_route,
    source_store,
    source_admin,
    source_rep,
    locale,
    commission_owner,
    commission_rate,
    partner_payout_eligible
  )
  values (
    new_id,
    v_payment_token,
    v_full_name,
    v_email,
    v_phone,
    v_rep_id,
    coalesce(v_medication, 'PepScriptRX request'),
    nullif(payload->>'current_dose', ''),
    case when v_current_price_raw ~ '^[0-9]+(\.[0-9]{1,2})?$' then v_current_price_raw::numeric else null end,
    coalesce(nullif(payload->>'state', ''), nullif(payload->>'shipping_state', '')),
    case when v_dob_raw ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then v_dob_raw::date else null end,
    nullif(payload->>'current_pharmacy', ''),
    nullif(payload->>'shipping_address', ''),
    nullif(payload->>'shipping_city', ''),
    nullif(payload->>'shipping_state', ''),
    nullif(payload->>'shipping_zip', ''),
    v_shipping_speed,
    v_shipping_cost,
    v_referral_code,
    nullif(v_discount_code, ''),
    v_discount_amount,
    v_status,
    'unpaid',
    null,
    case when v_status = 'payment_sent' then v_product_total else null end,
    v_product_id,
    v_product_name,
    v_product_category,
    v_product_type,
    v_selected_addons,
    v_is_accessory_only,
    v_submission_type,
    nullif(payload->>'inquiry_notes', ''),
    'PSRX-' || upper(left(new_id::text, 8)),
    case when v_status = 'payment_sent' then v_order_items else '[]'::jsonb end,
    v_order_total,
    coalesce(v_cost_of_goods, 0),
    nullif(payload->>'admin_code', ''),
    nullif(payload->>'store_slug', ''),
    nullif(payload->>'store_name', ''),
    nullif(payload->>'account_type', ''),
    nullif(payload->>'parent_type', ''),
    v_scope_code,
    coalesce(nullif(payload->>'attribution_source', ''), 'default'),
    coalesce(nullif(payload->>'source_portal', ''), 'main'),
    nullif(payload->>'source_route', ''),
    nullif(payload->>'source_store', ''),
    nullif(payload->>'source_admin', ''),
    nullif(payload->>'source_rep', ''),
    nullif(payload->>'locale', ''),
    nullif(payload->>'commission_owner', ''),
    nullif(payload->>'commission_rate', '')::numeric,
    nullif(payload->>'partner_payout_eligible', '')::boolean
  );

  return query select new_id, v_payment_token;
end;
$function$;

CREATE OR REPLACE FUNCTION public.finalize_verified_paid_order_unlocked(p_provider text, p_provider_event_id text, p_provider_order_reference text, p_provider_transaction_reference text, p_order_id uuid, p_amount_cents integer, p_currency text, p_paid_at timestamp with time zone, p_event_payload jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare
  v_order public.patient_submissions%rowtype;
  v_existing public.provider_payment_events%rowtype;
  v_expected_cents integer;
  v_fingerprint text;
  v_result text;
  v_scope public.checkout_scopes%rowtype;
  v_rep public.reps%rowtype;
  v_parent public.reps%rowtype;
  v_product_total numeric;
  v_discount numeric;
  v_shipping numeric;
  v_cogs numeric;
  v_gross numeric;
  v_profit numeric;
  v_rate numeric;
  v_override numeric;
  v_platform numeric;
  v_scope_amount numeric;
  v_platform_amount numeric;
  v_row record;
  v_wallet_id uuid;
  v_wallet_type text;
  v_wallet_account text;
  v_wallet_name text;
  v_entry_type text;
  v_has_scope boolean := false;
begin
  p_provider := lower(trim(coalesce(p_provider, '')));
  p_currency := upper(trim(coalesce(p_currency, '')));
  if p_provider not in ('stripe', 'paypal', 'woocommerce')
     or nullif(trim(coalesce(p_provider_event_id, '')), '') is null
     or nullif(trim(coalesce(p_provider_transaction_reference, '')), '') is null then
    return jsonb_build_object('result', 'invalid_provider_event');
  end if;

  v_fingerprint := encode(digest(concat_ws('|', p_provider, p_provider_event_id,
    coalesce(p_provider_order_reference, ''), p_provider_transaction_reference,
    p_order_id::text, p_amount_cents::text, p_currency), 'sha256'), 'hex');

  select * into v_existing from public.provider_payment_events
  where provider = p_provider and provider_event_id = p_provider_event_id;
  if found then
    if v_existing.event_fingerprint = v_fingerprint then
      return jsonb_build_object('result', 'already_finalized', 'order_id', v_existing.order_id);
    end if;
    insert into public.payment_reconciliation_events(
      provider, provider_event_id, provider_transaction_reference, order_id, event_type,
      event_amount_cents, currency, reason, occurred_at, private_details
    ) values (
      p_provider, p_provider_event_id, p_provider_transaction_reference, p_order_id,
      'conflicting_provider_event', p_amount_cents, p_currency,
      'provider_event_id_reused_with_conflicting_facts', now(),
      jsonb_build_object('fingerprint', v_fingerprint)
    ) on conflict (provider, provider_event_id, event_type) do nothing;
    return jsonb_build_object('result', 'conflicting_provider_reference');
  end if;

  select * into v_order from public.patient_submissions where id = p_order_id for update;
  if not found then return jsonb_build_object('result', 'invalid_order_state'); end if;

  v_product_total := greatest(0, coalesce(v_order.quoted_price, 0));
  v_discount := least(v_product_total, greatest(0, coalesce(v_order.discount_amount, 0)));
  v_shipping := greatest(0, coalesce(v_order.shipping_cost, 0));
  if p_provider = 'woocommerce' then
    if coalesce(p_provider_order_reference, '') !~ '^[0-9]+$' then
      return jsonb_build_object('result', 'invalid_provider_event');
    end if;
    select s.expected_amount_cents
    into v_expected_cents
    from public.woocommerce_payment_sessions s
    where s.submission_id = p_order_id
      and s.woo_order_id = p_provider_order_reference::bigint
    order by s.created_at desc
    limit 1;
    if not found then
      return jsonb_build_object('result', 'invalid_order_state');
    end if;
  else
    v_expected_cents := round((v_product_total - v_discount + v_shipping) * 100)::integer;
  end if;

  if p_currency <> 'USD' then
    insert into public.payment_reconciliation_events(provider, provider_event_id,
      provider_transaction_reference, order_id, event_type, original_amount_cents,
      event_amount_cents, currency, reason, occurred_at)
    values (p_provider, p_provider_event_id, p_provider_transaction_reference, p_order_id,
      'currency_mismatch', v_expected_cents, p_amount_cents, p_currency,
      'verified_currency_does_not_match_usd', now())
    on conflict (provider, provider_event_id, event_type) do nothing;
    return jsonb_build_object('result', 'currency_mismatch', 'expected_currency', 'USD');
  end if;
  if p_amount_cents <> v_expected_cents then
    insert into public.payment_reconciliation_events(provider, provider_event_id,
      provider_transaction_reference, order_id, event_type, original_amount_cents,
      event_amount_cents, currency, reason, occurred_at)
    values (p_provider, p_provider_event_id, p_provider_transaction_reference, p_order_id,
      'amount_mismatch', v_expected_cents, p_amount_cents, p_currency,
      'verified_amount_does_not_match_order', now())
    on conflict (provider, provider_event_id, event_type) do nothing;
    return jsonb_build_object('result', 'amount_mismatch', 'expected_amount_cents', v_expected_cents);
  end if;

  select * into v_existing from public.provider_payment_events
  where provider = p_provider
    and provider_transaction_reference = p_provider_transaction_reference
    and event_type = 'payment_approved';
  if found and (v_existing.order_id <> p_order_id or v_existing.amount_cents <> p_amount_cents or v_existing.currency <> p_currency) then
    insert into public.payment_reconciliation_events(provider, provider_event_id,
      provider_transaction_reference, order_id, event_type, original_amount_cents,
      event_amount_cents, currency, reason, occurred_at)
    values (p_provider, p_provider_event_id, p_provider_transaction_reference, p_order_id,
      'conflicting_provider_reference', v_existing.amount_cents, p_amount_cents,
      p_currency, 'transaction_reference_reused_with_conflicting_facts', now())
    on conflict (provider, provider_event_id, event_type) do nothing;
    return jsonb_build_object('result', 'conflicting_provider_reference');
  end if;

  if v_order.payment_status = 'paid' or v_order.status in ('paid', 'fulfilled') then
    if v_order.payment_provider is distinct from p_provider
       or coalesce(v_order.payment_reference, coalesce(nullif(p_provider_order_reference,''),p_provider_transaction_reference))
          <> coalesce(nullif(p_provider_order_reference,''),p_provider_transaction_reference) then
      insert into public.payment_reconciliation_events(provider, provider_event_id,
        provider_transaction_reference, order_id, event_type, original_amount_cents,
        event_amount_cents, currency, reason, occurred_at)
      values (p_provider, p_provider_event_id, p_provider_transaction_reference, p_order_id,
        'already_paid_conflict', v_expected_cents, p_amount_cents, p_currency,
        'order_already_paid_by_different_provider_or_reference', now())
      on conflict (provider, provider_event_id, event_type) do nothing;
      return jsonb_build_object('result', 'conflicting_provider_reference');
    end if;
    v_result := 'already_finalized';
  elsif v_order.status <> 'payment_sent' then
    return jsonb_build_object('result', 'invalid_order_state', 'order_status', v_order.status);
  else
    update public.patient_submissions set
      status = 'paid',
      payment_provider = p_provider,
      payment_status = 'paid',
      payout_status = 'pending',
      fulfillment_status = 'pending',
      payment_release_policy = 'released',
      payment_reference = coalesce(nullif(p_provider_order_reference,''),p_provider_transaction_reference),
      paid_at = coalesce(p_paid_at, now()),
      stripe_checkout_session_id = case when p_provider = 'stripe' then p_provider_order_reference else stripe_checkout_session_id end,
      stripe_payment_intent_id = case when p_provider = 'stripe' then p_provider_transaction_reference else stripe_payment_intent_id end,
      stripe_payment_status = case when p_provider = 'stripe' then 'paid' else stripe_payment_status end,
      paypal_order_id = case when p_provider = 'paypal' then p_provider_order_reference else paypal_order_id end,
      paypal_capture_id = case when p_provider = 'paypal' then p_provider_transaction_reference else paypal_capture_id end,
      paypal_capture_status = case when p_provider = 'paypal' then 'COMPLETED' else paypal_capture_status end
    where id = p_order_id;
    v_result := 'finalized';
  end if;

  insert into public.provider_payment_events(provider, provider_event_id,
    provider_order_reference, provider_transaction_reference, order_id, event_type,
    amount_cents, currency, provider_paid_at, event_fingerprint, result, event_payload)
  values (p_provider, p_provider_event_id, nullif(p_provider_order_reference, ''),
    p_provider_transaction_reference, p_order_id, 'payment_approved', p_amount_cents,
    p_currency, p_paid_at, v_fingerprint, v_result, coalesce(p_event_payload, '{}'::jsonb))
  on conflict (provider, provider_event_id) do nothing;

  -- Existing policies: no automatic inventory mutation and no promo-use mutation.
  if v_result = 'finalized' then
    create temporary table if not exists pg_temp.finalizer_commission_rows(
      rep_id uuid, gross_sale numeric, margin numeric, commission_rate numeric,
      commission_amount numeric, commission_role text, owner_label text,
      wallet_account_type text, wallet_account_id text
    ) on commit drop;
    truncate pg_temp.finalizer_commission_rows;

    v_cogs := greatest(0, coalesce(v_order.cost_of_goods, 0));
    v_gross := greatest(0, v_product_total - v_discount) + v_shipping;
    v_profit := greatest(0, v_product_total - v_discount - v_cogs);

    if upper(coalesce(v_order.order_type, 'CUSTOMER_ORDER')) not in ('REP_SAMPLE', 'REP_INTERNAL') then
      if v_order.checkout_scope_id is not null or nullif(v_order.checkout_scope_code, '') is not null then
        select * into v_scope from public.checkout_scopes
        where is_active and (id = v_order.checkout_scope_id or scope_code = v_order.checkout_scope_code)
        order by (id = v_order.checkout_scope_id) desc limit 1;
        v_has_scope := v_scope.id is not null;
      end if;

      if v_order.pure_commission_snapshot is not null and v_order.store_slug='purepeptidelabs' then
        select * into v_rep from reps where id=(v_order.pure_commission_snapshot->>'rep_id')::uuid;
        v_rate := (v_order.pure_commission_snapshot->>'rep_rate')::numeric;
        v_override := (v_order.pure_commission_snapshot->>'override_rate')::numeric;
        v_platform := (v_order.pure_commission_snapshot->>'platform_rate')::numeric;
        insert into pg_temp.finalizer_commission_rows values
          (v_rep.id,v_gross,v_profit,v_rate,round(v_profit*v_rate,2),'rep_commission_owner',v_rep.rep_name,'rep',v_rep.rep_slug);
        if v_override>0 then
          select * into v_parent from reps where id=(v_order.pure_commission_snapshot->>'parent_id')::uuid;
          insert into pg_temp.finalizer_commission_rows values
            (v_parent.id,v_gross,v_profit,v_override,round(v_profit*v_override,2),'override_owner',v_parent.rep_name,'rep',v_parent.rep_slug);
        end if;
        insert into pg_temp.finalizer_commission_rows values
          (null,v_gross,v_profit,v_platform,v_profit-round(v_profit*v_rate,2)-round(v_profit*v_override,2),'platform_margin_owner','PepScriptRX',null,null);
      elsif v_has_scope and v_scope.scope_code <> 'MAIN' then
        if v_scope.account_type in ('rep', 'sub_account', 'admin') and v_scope.account_id is not null then
          select * into v_rep from public.reps where lower(rep_slug) = lower(v_scope.account_id) limit 1;
        end if;
        if v_rep.id is not null then
          if v_rep.parent_rep_id is not null then select * into v_parent from public.reps where id = v_rep.parent_rep_id; end if;
          v_rate := greatest(0, least(1, coalesce(v_rep.commission_rate, v_scope.default_commission_rate, 0)));
          v_override := greatest(0, least(1, coalesce(v_rep.override_percent, 0)));
          v_platform := greatest(0, least(1, coalesce(v_rep.platform_percent, greatest(0, 1-v_rate-v_override))));
          insert into pg_temp.finalizer_commission_rows values
            (v_rep.id,v_gross,v_profit,v_rate,round(v_profit*v_rate,2),'rep_commission_owner',coalesce(v_scope.display_name,v_rep.rep_name,v_rep.rep_slug),v_scope.account_type,v_scope.account_id);
          if v_parent.id is not null and v_override > 0 then
            insert into pg_temp.finalizer_commission_rows values
              (v_parent.id,v_gross,v_profit,v_override,round(v_profit*v_override,2),'override_owner',coalesce(v_parent.rep_name,v_parent.rep_slug,'Parent rep'),'rep',coalesce(v_parent.rep_slug,v_parent.id::text));
          end if;
          if v_platform > 0 then insert into pg_temp.finalizer_commission_rows values
            (null,v_gross,v_profit,v_platform,round(v_profit*v_platform,2),'platform_margin_owner','PepScriptRX',null,null); end if;
        else
          v_rate := greatest(0, least(1, coalesce(v_scope.default_commission_rate,0)));
          v_scope_amount := round(v_profit*v_rate,2);
          v_platform_amount := round(greatest(0,v_profit-v_scope_amount),2);
          if v_scope_amount > 0 then insert into pg_temp.finalizer_commission_rows values
            ((select id from public.reps where lower(rep_slug)=lower(coalesce(v_scope.account_id,v_scope.display_name)) limit 1),
             v_gross,v_profit,v_rate,v_scope_amount,'scope_commission_owner',coalesce(v_scope.display_name,v_scope.scope_code),v_scope.account_type,coalesce(v_scope.account_id,v_scope.scope_code)); end if;
          if v_platform_amount > 0 then insert into pg_temp.finalizer_commission_rows values
            (null,v_gross,v_profit,1-v_rate,v_platform_amount,'platform_margin_owner','PepScriptRX',null,null); end if;
        end if;
      elsif v_order.rep_id is not null then
        select * into v_rep from public.reps where id=v_order.rep_id;
        if v_rep.parent_rep_id is not null then select * into v_parent from public.reps where id=v_rep.parent_rep_id; end if;
        v_rate:=greatest(0,least(1,coalesce(v_rep.commission_rate,0.2)));
        v_override:=greatest(0,least(1,coalesce(v_rep.override_percent,0)));
        v_platform:=greatest(0,least(1,coalesce(v_rep.platform_percent,greatest(0,1-v_rate-v_override))));
        insert into pg_temp.finalizer_commission_rows values
          (v_rep.id,v_gross,v_profit,v_rate,round(v_profit*v_rate,2),'rep_commission_owner',coalesce(v_rep.rep_name,v_rep.rep_slug,'Rep'),null,null);
        if v_parent.id is not null and v_override>0 then insert into pg_temp.finalizer_commission_rows values
          (v_parent.id,v_gross,v_profit,v_override,round(v_profit*v_override,2),'override_owner',coalesce(v_parent.rep_name,v_parent.rep_slug,'Parent rep'),null,null); end if;
        if v_platform>0 then insert into pg_temp.finalizer_commission_rows values
          (v_rep.id,v_gross,v_profit,v_platform,round(v_profit*v_platform,2),'platform_margin_owner','PepScriptRX',null,null); end if;
      else
        insert into pg_temp.finalizer_commission_rows values
          (null,v_gross,v_profit,1,v_profit,'platform_margin_owner','PepScriptRX',null,null);
      end if;

      for v_row in select * from pg_temp.finalizer_commission_rows where commission_amount > 0 loop
        if v_row.rep_id is not null then
          insert into public.commission_ledger(submission_id,rep_id,gross_sale,margin,
            commission_rate,commission_amount,commission_role,owner_label,status)
          values(p_order_id,v_row.rep_id,v_row.gross_sale,v_row.margin,v_row.commission_rate,
            v_row.commission_amount,case when v_row.commission_role='scope_commission_owner' then 'rep_commission_owner' else v_row.commission_role end,v_row.owner_label,'pending')
          on conflict (submission_id,rep_id,commission_role) do nothing;
        end if;

        if v_row.commission_role='platform_margin_owner' then
          v_wallet_type:='platform'; v_wallet_account:='platform'; v_wallet_name:='PepScriptRX'; v_entry_type:='platform_margin';
        elsif v_row.wallet_account_type is not null and v_row.wallet_account_id is not null then
          v_wallet_type:=v_row.wallet_account_type; v_wallet_account:=v_row.wallet_account_id; v_wallet_name:=v_row.owner_label;
          v_entry_type:=case when v_row.commission_role='override_owner' then 'override' else 'commission' end;
        elsif v_row.commission_role='rep_commission_owner' and lower(coalesce(v_order.account_type,''))='admin' and v_order.admin_code is not null then
          v_wallet_type:='admin'; v_wallet_account:=v_order.admin_code; v_wallet_name:=coalesce(v_order.store_name,v_order.source_portal,v_order.admin_code); v_entry_type:='commission';
        else
          v_wallet_type:='rep'; v_wallet_account:=coalesce(v_row.rep_id::text,v_order.source_rep,'unassigned'); v_wallet_name:=coalesce(v_row.owner_label,v_order.source_portal,'Rep');
          v_entry_type:=case when v_row.commission_role='override_owner' then 'override' else 'commission' end;
        end if;
        insert into public.internal_wallets(account_type,account_id,display_name,status)
        values(v_wallet_type,v_wallet_account,v_wallet_name,'active')
        on conflict(account_type,account_id) do update set display_name=excluded.display_name
        returning id into v_wallet_id;
        insert into public.wallet_entries(wallet_id,order_id,entry_type,amount,status,description)
        values(v_wallet_id,p_order_id,v_entry_type,v_row.commission_amount,'pending',
          v_row.owner_label||' - '||replace(v_row.commission_role,'_',' '))
        on conflict(wallet_id,order_id,entry_type) do nothing;
      end loop;
    end if;

    insert into public.payment_notification_outbox(order_id,notification_type,payment_provider)
    values(p_order_id,'partner_sale',p_provider)
    on conflict(order_id,notification_type) do nothing;
  end if;

  insert into public.payment_audit_log(order_id,actor_type,event_type,event_payload)
  values(p_order_id,'system','shared_paid_order_'||v_result,
    jsonb_build_object('provider',p_provider,'provider_event_id',p_provider_event_id,
      'amount_cents',p_amount_cents,'currency',p_currency));
  return jsonb_build_object('result',v_result,'order_id',p_order_id,
    'notification_outbox',true,'inventory_automation',false,'promo_mutation',false);
exception when unique_violation then
  return jsonb_build_object('result','already_finalized','order_id',p_order_id);
end;
$function$;
-- Keep the store-scoped administrative configuration consistent with the new allocation.
update partner_rep_commission_settings set commission_percent=60,platform_percent=40,parent_override_percent=0,
 special_note='Pure direct sales: 60% of the existing commissionable margin.',updated_at=now()
 where store_scope='PUREPEPTIDELABS' and rep_id=(select id from reps where rep_slug='LILY60');
update partner_brands set pricing_guardrails=coalesce(pricing_guardrails,'{}')||jsonb_build_object('commission_rate',.60),updated_at=now() where brand_id='purepeptidelabs';

create or replace function public.pure_current_child_rep_id() returns uuid
language sql stable security definer set search_path=public,pg_temp as $$
 select r.id from reps r join profiles p on p.id=r.profile_id
 where p.id=current_profile_id() and p.role='rep' and r.active and r.brand_id='purepeptidelabs'
 and r.parent_rep_id=(select id from reps where rep_slug='LILY60') limit 1
$$;
revoke all on function pure_current_child_rep_id() from public,anon;
grant execute on function pure_current_child_rep_id() to authenticated;
create policy pure_child_reps_boundary on reps as restrictive for select to authenticated using
 (pure_current_child_rep_id() is null or id=pure_current_child_rep_id());
create policy pure_child_orders_boundary on patient_submissions as restrictive for select to authenticated using
 (pure_current_child_rep_id() is null or (rep_id=pure_current_child_rep_id() and store_slug='purepeptidelabs' and checkout_scope_code='PUREPEPTIDELABS'));
create policy pure_child_ledger_boundary on commission_ledger as restrictive for select to authenticated using
 (pure_current_child_rep_id() is null or rep_id=pure_current_child_rep_id());
create policy pure_child_payout_boundary on payouts as restrictive for select to authenticated using
 (pure_current_child_rep_id() is null or (lower(recipient_email)=lower((select email from profiles where id=current_profile_id())) and exists(select 1 from patient_submissions s where s.id=submission_id and s.rep_id=pure_current_child_rep_id())));
