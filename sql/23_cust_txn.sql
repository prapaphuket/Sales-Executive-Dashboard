-- 23_cust_txn : ยอดเงินรายเดือนรายผู้ใช้น้ำ — ตาราง "ลูกค้าทั้งหมด รายเดือน" ในหน้ารายได้และการใช้น้ำ (ฝ่ายกลยุทธ์ขอ 27/12/69)
--   ใช้คู่กับ 18_cust_months (หน่วยน้ำ) โดยหน้าเว็บจับคู่ด้วย reg + สาขา + ประเภท
-- ช่วงข้อมูล = $1 ถึงสิ้นเดือนก่อนวันอ้างอิง $2 · months = รายชื่อเดือนเรียงตามช่อง w และ x
-- w = ค่าน้ำก่อน VAT ก่อนส่วนลด (W + L + ใบลดหนี้ ทอท. ที่มีหน่วย) · x = รายการอื่นที่ทำให้เป็นรายได้สุทธิ (ค่าบริการ + งานขาย F − ส่วนลด + ใบลดหนี้ C) · รายได้สุทธิ = w + x
-- f = ปริมาณน้ำฟรี (ลบ.ม.) เฉพาะเดือนที่มี รูปแบบ ลำดับเดือน:หน่วย คั่นด้วย , (ลำดับเริ่มที่ 0 ตาม months) · ปริมาณขาย = หน่วยน้ำ − f · ฝ่ายกลยุทธ์ขอ 30/12/69
-- fb = มูลค่าน้ำฟรีก่อน VAT (บาท) รูปแบบเดียวกับ f · ค่าน้ำหลังหักน้ำฟรี = w − fb · ฝ่ายกลยุทธ์ขอ 30/12/69
--   ส่วนลดน้ำฟรีในบิลบันทึก 2 แบบ: ก่อน VAT (total = (ค่าน้ำ + ค่าบริการ − ส่วนลด) × 1.07) หรือรวม VAT แล้ว (ต้องหาร 1.07) · บิลที่ฟรีทั้งใบ ส่วนลดรวมค่าบริการด้วย จึงนับไม่เกินค่าน้ำ
--   ค่าต่อเดือนคั่นด้วย , · ว่าง = ไม่มีเอกสาร (w) หรือเป็น 0 (x)
-- กติกาเอกสาร สาขา ประเภท หมู่ เหมือน 13_revenue_groups ทุกข้อ (แก้ที่นั่นต้องแก้ที่นี่ด้วย รวมข้อยกเว้น ทอท. 22/12/69) → ผลรวมสุทธิต้องเท่ากับ 01_sales_cube (ตรวจใน scripts/validate.py)
-- reg ว่าง = ใบแจ้งหนี้งานขายที่ไม่ผูกทะเบียนผู้ใช้น้ำ
with big as (select unnest(array[4, 2438, 1363]) cw),
p as (select (date_trunc('month', $2::date) - interval '1 day')::date e1, date_trunc('month', $1::date)::date a0),
w as (select date_trunc('year', e1)::date s1, e1, (date_trunc('year', e1) - interval '1 year')::date s0, (e1 - interval '1 year')::date e0, a0 from p),
addr as (select distinct on (customer_water_id) customer_water_id cw, customer_address a, customer_name nm from record_invoices
         where status <> 'cancelled' and customer_water_id is not null order by customer_water_id, issue_date desc, id desc),
cw as (
  select c.id, c.registration_number reg, coalesce(m.nm, nullif(trim(wt.name), '')) nm, case when c.registration_number = 'AR00C-03022' then 'T2.3M5' else split_part(t.name, ' - ', 1) end ty,
         case when wt.sub_district in ('ไม้ขาว', 'ใม้ขาว', 'สาคู', 'สาคุ') and wt.moo ~ '^\s*\d{1,2}\s*$' then 'หมู่ ' || trim(wt.moo)::int
              when wt.registration_number = 'AR00C-02708' then 'หมู่ 3'   -- ภูเก็ตไพล (หมู่บ้านบูกิตตา): ไม้ขาว หมู่ 3 ตามหมุดพิกัด (ยืนยัน 11/11/69)
              when m.moo is not null and (m.tb is null or m.tb in ('ไม้ขาว', 'ใม้ขาว', 'สาคู', 'สาคุ')) then 'หมู่ ' || m.moo::int
              when ar.title ~ 'หมู่\s*\d' then 'หมู่ ' || substring(ar.title from 'หมู่\s*(\d{1,2})')::int   -- ชื่อพื้นที่จดมาตรมีเลขหมู่ เช่น "ไม้ขาว หมู่ 4"
              -- ชื่อหมู่บ้านในพื้นที่จดมาตร (ทำเนียบหมู่บ้านจากฝ่ายกลยุทธ์ 11/11/69) · บ้านในยาง = สาคู หมู่ 1 และ 2 จึงไม่ใช้
              when ar.title ~ 'ในทอน' then 'หมู่ 4' when ar.title ~ 'บางม่าเหลา' then 'หมู่ 5' when ar.title ~ 'บ้านสาคู' then 'หมู่ 3'
              when ar.title ~ 'หมากปรก' then 'หมู่ 1' when ar.title ~ 'คอเอน' then 'หมู่ 2' when ar.title ~ 'สวนมะพร้าว' then 'หมู่ 3'
              when ar.title ~ 'บ้านไม้ขาว' then 'หมู่ 4' when ar.title ~ 'ท่าฉัตรไชย' then 'หมู่ 5' when ar.title ~ 'บ่อไทร' then 'หมู่ 6' when ar.title ~ 'บ้านหยิด' then 'หมู่ 7'
              else 'ไม่ระบุหมู่' end moo
  from vw_dash_customer_waters c left join customer_water_types t on t.id = case when c.id = 1363 then 11 else c.type_id end
  left join customer_waters wt on wt.id = c.id
  left join meter_reading_areas ar on ar.id = wt.meter_reading_area_id
  left join lateral (select x.nm, substring(x.a from '(?:หมู่ที่|หมู่|ม\.)\s*(\d{1,2})') moo, substring(x.a from '(?:ตำบล|ต\.)\s*([ก-๙]+)') tb from addr x where x.cw = c.id) m on true),
inv as (select distinct on (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit) i.*
        from (select * from record_invoices union all select (jsonb_populate_record(null::record_invoices, to_jsonb(r) || jsonb_build_object('id', -r.id, 'invoice_number', n.credit_note_number, 'issue_date', n.issue_date, 'water_unit', -r.water_unit, 'sum', -r.sum, 'sum_service', -r.sum_service, 'vat', -r.vat, 'total', -r.total))).* from record_invoices r join vw_dash_credit_notes n on n.record_invoice_id = r.id where n.credit_note_number in ('CN2608210001', 'CN2608210002')) i, w where i.status <> 'cancelled' and not exists (select 1 from vw_dash_credit_notes zr where zr.record_invoice_id = i.id and coalesce(zr.status, '') <> 'cancelled' and zr.total >= i.total - 0.01) and (i.issue_date between w.a0 and w.e1)
        order by i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit, i.id),
u as (
  select i.issue_date d, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id) branch_id, i.customer_water_id cwid, 'W' src, i.sum wat, i.sum_service svc,
         case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0 else i.discount * (i.sum + i.sum_service) / i.total_before_discount end disc,
         i.water_unit units,
         case when i.discount_config ->> 'discount_type' = 'free_units' and coalesce(i.discount, 0) > 0 then least(i.water_unit, (i.discount_config ->> 'discount_value')::numeric) else 0 end free,
         case when i.discount_config ->> 'discount_type' = 'free_units' and coalesce(i.discount, 0) > 0 then least(i.sum, round(case when abs(i.total - (i.sum + i.sum_service - i.discount) * 1.07) < 0.021 then i.discount else i.discount / 1.07 end, 2)) else 0 end fb,
         (i.customer_water_id = 1363 and (ltrim(coalesce(i.meter_number, i.customer_meter_number, ''), '0') <> '42472469' or i.issue_date >= date '2026-03-31')) off
  from inv i where i.id > 0
  union all  -- แถวติดลบของ ทอท. (id < 0) = ใบลดหนี้ (C) ที่มีหน่วยติดลบ
  select i.issue_date, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id), i.customer_water_id, 'C', i.sum + i.sum_service, 0::numeric, 0::numeric, i.water_unit, 0::numeric, 0::numeric, false
  from inv i where i.id < 0
  union all
  select f.bill_date, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = f.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), f.branch_id, case f.invoice_number when 'BL2611040002' then 1 when 'BL2605230004' then 2 when 'BL2606100002' then 2 end), f.customer_water_id, case when f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%' then 'L' else 'F' end,
         case when f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%' then f.subtotal else 0 end::numeric,
         case when f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%' then 0 else f.subtotal end::numeric, 0::numeric, null::numeric, 0::numeric, 0::numeric, false
  from vw_dash_bill_invoice_fees f, w where f.status = 'active' and (f.bill_date between w.a0 and w.e1) and not exists (select 1 from record_invoices zd where zd.invoice_number = regexp_replace(f.invoice_number, '-\d+$', '') and zd.customer_water_id = f.customer_water_id and (zd.invoice_number = f.invoice_number or (abs(zd.total - f.total) < 0.01 and zd.issue_date = f.bill_date)) and zd.status <> 'cancelled')
  union all
  select n.issue_date, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = n.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), n.branch_id), n.customer_water_id, 'C', -(n.total * (n.sum + n.sum_service) / nullif(n.sum + n.sum_service + n.vat, 0)), 0::numeric, 0::numeric, null::numeric, 0::numeric, 0::numeric, (n.customer_water_id = 1363 and exists (select 1 from record_invoices ri where ri.id = n.record_invoice_id and (ltrim(coalesce(ri.meter_number, ri.customer_meter_number, ''), '0') <> '42472469' or ri.issue_date >= date '2026-03-31')))
  from vw_dash_credit_notes n, w where coalesce(n.status, '') <> 'cancelled' and not exists (select 1 from record_invoices zi where zi.id = n.record_invoice_id and n.total >= zi.total - 0.01) and (n.issue_date between w.a0 and w.e1)),mon as (select to_char(g, 'YYYY-MM') m, row_number() over (order by g) i from p, generate_series(p.a0, p.e1, interval '1 month') g),
g as (
  select u.cwid, coalesce(b.name, 'ไม่ระบุ') br, coalesce(case when u.off then 'T2' when u.cwid = 4 then 'T2.2' when u.cwid = 2438 then 'T3.1' when u.cwid = 1363 and u.src = 'L' then 'T2.3' else cw.ty end, '?') ty, to_char(u.d, 'YYYY-MM') m,
         sum(u.wat) filter (where u.src in ('W', 'L') or (u.src = 'C' and u.units is not null)) w,
         sum(u.svc - u.disc + case when u.src in ('W', 'L') or (u.src = 'C' and u.units is not null) then 0 else u.wat end) x,
         sum(u.free) f, sum(u.fb) fb
  from u left join cw on cw.id = u.cwid left join branches b on b.id = u.branch_id group by 1, 2, 3, 4),
k as (select distinct cwid, br, ty from g),
agg as (
  select k.cwid, k.br, k.ty, string_agg(coalesce(trim_scale(round(g.w, 2))::text, ''), ',' order by mon.i) w,
         string_agg(coalesce(trim_scale(nullif(round(g.w + g.x, 2) - round(g.w, 2), 0))::text, case when g.w is null then trim_scale(nullif(round(g.x, 2), 0))::text end, ''), ',' order by mon.i) x,
         coalesce(string_agg((mon.i - 1) || ':' || trim_scale(g.f), ',' order by mon.i) filter (where g.f <> 0), '') f,
         coalesce(string_agg((mon.i - 1) || ':' || trim_scale(g.fb), ',' order by mon.i) filter (where g.fb <> 0), '') fb
  from k cross join mon left join g on g.cwid is not distinct from k.cwid and g.br = k.br and g.ty = k.ty and g.m = mon.m group by 1, 2, 3)
select json_build_object('ds', 'cust_txn',
  'months', (select json_agg(m order by i) from mon),
  'cols', json_build_array('reg', 'name', 'br', 'ty', 'moo', 'w', 'x', 'f', 'fb'),
  'rows', (select json_agg(json_build_array(coalesce(cw.reg, ''), coalesce(cw.nm, '–'), a.br, a.ty, coalesce(cw.moo, 'ไม่ระบุหมู่'), a.w, a.x, a.f, a.fb) order by cw.reg, a.ty)
           from agg a left join cw on cw.id = a.cwid),
  'check', (select json_build_object('w', round(sum(w), 2), 'net', round(sum(coalesce(w, 0) + x), 2), 'free', sum(f), 'free_baht', sum(fb)) from g));
