-- สาขา (11/12/69): ใบแจ้งหนี้/ใบลดหนี้/ใบแจ้งหนี้งานขาย ใช้สาขาในทะเบียนผู้ใช้น้ำก่อน (เฉพาะไม้ขาว/สาคู) ถ้าไม่มีจึงใช้สาขาในเอกสาร (บิลเก่าของทะเบียนที่ย้ายสาขาใน WMS ยังเก็บสาขาเดิมไว้ เช่น 4 รายไม้ขาว หมู่ 6 ที่เคยลงสาขาสาคู)
-- ผู้ใช้น้ำ id 1363: เฉพาะมิเตอร์หอถัง 42472469 = T2.3 (Fix Rate 5 บาท) · มิเตอร์อื่นของรายเดียวกัน (มิเตอร์เก่าสำนักงาน อบต. 3576561) = T2 (คุณวิชาญยืนยัน 29/11/69) · ใช้กฎหอถังเฉพาะบิลก่อน 31/03/69 (วันที่หอถังเริ่มมีทะเบียนของตัวเอง AR00C-03019…) — บิล BL2611200031 ของสำนักงานที่ใช้เลขมาตร 42472469 จึงนับเป็น T2
-- T2.3M5 = หอถัง ม.5 ท่าเรือ (AR00C-03022) แยกจาก T2.3 ตามที่ฝ่ายกลยุทธ์ขอ 9/12/69 · บิลหอถังระบบเดิม (ก่อน มี.ค. 69 ใต้ทะเบียน 1363) แยกรายหอไม่ได้ ยังอยู่ใน T2.3
-- สาขาของ BL งานขายที่ไม่ผูกสาขาใน WMS (คุณวิชาญยืนยัน 21/11/69): BL2611040002 = สาคู (1) · BL2605230004, BL2606100002 = ไม้ขาว (2)
-- 13_revenue_groups : รายได้ตามกลุ่มลูกค้า รายเดือน แยกสาขา(ตำบล) x ประเภท x หมู่ — หน้าเว็บรวมตามช่วงเดือนที่เลือก เทียบช่วงเดียวกันปีก่อน
-- ช่วงข้อมูล = 12 เดือนก่อน $1 ถึงสิ้นเดือนก่อนวันอ้างอิง $2 (ให้ทุกเดือนที่เลือกได้มีปีก่อนไว้เทียบ)
-- window (ค่าเริ่มต้นของหน้าเว็บ) = ม.ค. ถึงเดือนเต็มล่าสุดของปี เทียบช่วงเดียวกันปีก่อน
-- หมู่: อ่านจากที่อยู่ในใบแจ้งหนี้ล่าสุดของผู้ใช้น้ำ (ข้อความ "หมู่ที่/หมู่/ม.") ใช้เฉพาะที่อยู่ในตำบลไม้ขาว/สาคู หรือไม่ระบุตำบล นอกนั้น = ไม่ระบุหมู่
-- src: W = ใบแจ้งหนี้ค่าน้ำ | L = ค่าน้ำลูกค้ารายใหญ่ระบบเดิม (ไม่มีหน่วย) | F = งานขาย/บริการอื่น | C = ใบลดหนี้ (ติดลบ)
-- หมู่ (ปรับ 11/11/69): ใช้หมู่ + ตำบลในทะเบียน customer_waters (moo, sub_district = ที่ตั้งมาตร) ก่อน · ถ้าตำบลในทะเบียนไม่ใช่ไม้ขาว/สาคู (กรอกที่อยู่สำนักงาน) ใช้ที่อยู่ใบแจ้งหนี้ แล้วจึงชื่อพื้นที่จดมาตร
--       ถ้าทะเบียนไม่ระบุหรืออยู่นอกตำบลไม้ขาว/สาคู จึงอ่านจากที่อยู่ในใบแจ้งหนี้ล่าสุดเหมือนเดิม
-- ทอท. (22/12/69): ใบลดหนี้ CN2608210001 (BL2607020002 มิ.ย.) และ CN2608210002 (BL2607310219 ก.ค.) มีผลใน TRCloud แต่ WMS สถานะยกเลิก (รอฝ่ายบัญชี) → นับตามวันที่ออกเอกสาร: บิลใบแรกอยู่ มิ.ย./ก.ค. และใส่แถวติดลบของบิลใบแรกที่วันที่ใบลดหนี้ 21/8/69 (หน่วยและเงิน) · ใบลดหนี้ที่ยกเลิกอื่นไม่นับ
with big as (select unnest(array[4, 2438, 1363]) cw),
p as (select (date_trunc('month', $2::date) - interval '1 day')::date e1, (date_trunc('month', $1::date) - interval '12 months')::date a0),
w as (select date_trunc('year', e1)::date s1, e1, (date_trunc('year', e1) - interval '1 year')::date s0, (e1 - interval '1 year')::date e0, a0 from p),
addr as (select distinct on (customer_water_id) customer_water_id cw, customer_address a from record_invoices
         where status <> 'cancelled' and customer_water_id is not null order by customer_water_id, issue_date desc, id desc),
cw as (
  select c.id, case when c.registration_number = 'AR00C-03022' then 'T2.3M5' else split_part(t.name, ' - ', 1) end ty,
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
  left join lateral (select substring(x.a from '(?:หมู่ที่|หมู่|ม\.)\s*(\d{1,2})') moo, substring(x.a from '(?:ตำบล|ต\.)\s*([ก-๙]+)') tb from addr x where x.cw = c.id) m on true),
inv as (select distinct on (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit) i.*
        from (select * from record_invoices union all select (jsonb_populate_record(null::record_invoices, to_jsonb(r) || jsonb_build_object('id', -r.id, 'invoice_number', n.credit_note_number, 'issue_date', n.issue_date, 'water_unit', -r.water_unit, 'sum', -r.sum, 'sum_service', -r.sum_service, 'vat', -r.vat, 'total', -r.total))).* from record_invoices r join vw_dash_credit_notes n on n.record_invoice_id = r.id where n.credit_note_number in ('CN2608210001', 'CN2608210002')) i, w where i.status <> 'cancelled' and not exists (select 1 from vw_dash_credit_notes zr where zr.record_invoice_id = i.id and coalesce(zr.status, '') <> 'cancelled' and zr.total >= i.total - 0.01) and (i.issue_date between w.a0 and w.e1)
        order by i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit, i.id),
u as (
  select i.issue_date d, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id) branch_id, i.customer_water_id cwid, 'W' src, i.sum wat, i.sum_service svc,
         case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0 else i.discount * (i.sum + i.sum_service) / i.total_before_discount end disc,
         i.water_unit units,
         case when i.discount_config ->> 'discount_type' = 'free_units' and coalesce(i.discount, 0) > 0 then least(i.water_unit, (i.discount_config ->> 'discount_value')::numeric) else 0 end free,
         (i.customer_water_id = 1363 and (ltrim(coalesce(i.meter_number, i.customer_meter_number, ''), '0') <> '42472469' or i.issue_date >= date '2026-03-31')) off
  from inv i where i.id > 0
  union all  -- แถวติดลบของ ทอท. (id < 0) = ใบลดหนี้ (C) ที่มีหน่วยติดลบ
  select i.issue_date, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id), i.customer_water_id, 'C', i.sum + i.sum_service, 0::numeric, 0::numeric, i.water_unit, 0::numeric, false
  from inv i where i.id < 0
  union all
  select f.bill_date, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = f.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), f.branch_id, case f.invoice_number when 'BL2611040002' then 1 when 'BL2605230004' then 2 when 'BL2606100002' then 2 end), f.customer_water_id, case when f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%' then 'L' else 'F' end,
         case when f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%' then f.subtotal else 0 end::numeric,
         case when f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%' then 0 else f.subtotal end::numeric, 0::numeric, null::numeric, 0::numeric, false
  from vw_dash_bill_invoice_fees f, w where f.status = 'active' and (f.bill_date between w.a0 and w.e1) and not exists (select 1 from record_invoices zd where zd.invoice_number = regexp_replace(f.invoice_number, '-\d+$', '') and zd.customer_water_id = f.customer_water_id and (zd.invoice_number = f.invoice_number or (abs(zd.total - f.total) < 0.01 and zd.issue_date = f.bill_date)) and zd.status <> 'cancelled')
  union all
  select n.issue_date, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = n.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), n.branch_id), n.customer_water_id, 'C', -(n.total * (n.sum + n.sum_service) / nullif(n.sum + n.sum_service + n.vat, 0)), 0::numeric, 0::numeric, null::numeric, 0::numeric, (n.customer_water_id = 1363 and exists (select 1 from record_invoices ri where ri.id = n.record_invoice_id and (ltrim(coalesce(ri.meter_number, ri.customer_meter_number, ''), '0') <> '42472469' or ri.issue_date >= date '2026-03-31')))
  from vw_dash_credit_notes n, w where coalesce(n.status, '') <> 'cancelled' and not exists (select 1 from record_invoices zi where zi.id = n.record_invoice_id and n.total >= zi.total - 0.01) and (n.issue_date between w.a0 and w.e1)),
x as (
  select extract(year from u.d)::int y, to_char(u.d, 'MM') mm, coalesce(b.name, 'ไม่ระบุ') br,
         coalesce(case when u.off then 'T2' when u.cwid = 4 then 'T2.2' when u.cwid = 2438 then 'T3.1' when u.cwid = 1363 and u.src = 'L' then 'T2.3' else cw.ty end, '?') ty, coalesce(cw.moo, 'ไม่ระบุหมู่') moo, u.src,
         sum(u.wat) wat, sum(u.svc) svc, sum(u.disc) disc, sum(u.units) units, sum(u.free) free,
         count(distinct u.cwid) filter (where u.src in ('W', 'L')) cm
  from u left join cw on cw.id = u.cwid left join branches b on b.id = u.branch_id
  group by 1, 2, 3, 4, 5, 6),
-- cust = ลูกค้าไม่ซ้ำของช่วงค่าเริ่มต้น (window) · ช่วงอื่นหน้าเว็บนับจาก 18_cust_months
cust as (
  select extract(year from u.d)::int y, coalesce(b.name, 'ไม่ระบุ') br, coalesce(case when u.off then 'T2' when u.cwid = 4 then 'T2.2' when u.cwid = 2438 then 'T3.1' when u.cwid = 1363 and u.src = 'L' then 'T2.3' else cw.ty end, '?') ty,
         coalesce(cw.moo, 'ไม่ระบุหมู่') moo, count(distinct u.cwid) n
  from u left join cw on cw.id = u.cwid left join branches b on b.id = u.branch_id, w
  where u.src in ('W', 'L') and (u.d between w.s1 and w.e1 or u.d between w.s0 and w.e0) group by 1, 2, 3, 4)
select json_build_object('ds', 'revenue_groups',
  'window', (select json_build_array(to_char(s1, 'YYYY-MM-DD'), to_char(e1, 'YYYY-MM-DD'), to_char(s0, 'YYYY-MM-DD'), to_char(e0, 'YYYY-MM-DD')) from w),
  'cols', json_build_array('y','mm','br','ty','moo','src','wat','svc','disc','net','units','free','cm'),
  'rows', (select json_agg(json_build_array(y, mm, br, ty, moo, src, round(wat, 2), round(svc, 2), round(disc, 2), round(wat + svc - disc, 2), round(units, 0), round(free, 0), cm) order by y, mm, br, ty, moo, src) from x),
  'cust_cols', json_build_array('y','br','ty','moo','n'),
  'cust', (select json_agg(json_build_array(y, br, ty, moo, n) order by y, br, ty, moo) from cust),
  'check', (select json_build_object('net', round(sum(wat + svc - disc), 2), 'units', round(sum(units), 0)) from x));
