-- สาขา (11/12/69): ใบแจ้งหนี้/ใบลดหนี้/ใบแจ้งหนี้งานขาย ใช้สาขาในทะเบียนผู้ใช้น้ำก่อน (เฉพาะไม้ขาว/สาคู) ถ้าไม่มีจึงใช้สาขาในเอกสาร (บิลเก่าของทะเบียนที่ย้ายสาขาใน WMS ยังเก็บสาขาเดิมไว้ เช่น 4 รายไม้ขาว หมู่ 6 ที่เคยลงสาขาสาคู)
-- ผู้ใช้น้ำ id 1363: เฉพาะมิเตอร์หอถัง 42472469 = T2.3 (Fix Rate 5 บาท) · มิเตอร์อื่นของรายเดียวกัน (มิเตอร์เก่าสำนักงาน อบต. 3576561) = T2 (คุณวิชาญยืนยัน 29/11/69)
-- T2.3M5 = หอถัง ม.5 ท่าเรือ (AR00C-03022) แยกจาก T2.3 ตามที่ฝ่ายกลยุทธ์ขอ 9/12/69 · บิลหอถังระบบเดิม (ก่อน มี.ค. 69 ใต้ทะเบียน 1363) แยกรายหอไม่ได้ ยังอยู่ใน T2.3
-- 02_moo_monthly : ยอดขายค่าน้ำ (ใบแจ้งหนี้ค่าน้ำเท่านั้น) และหน่วยน้ำ รายเดือน x สาขา x ประเภท x หมู่
-- wat/svc/disc/free (เพิ่ม 11/12/69): แยกค่าน้ำ ค่าบริการ ส่วนลด น้ำฟรี ให้หน้ารายได้และการใช้น้ำกรองทุกส่วนตามหมู่ได้ (net = wat + svc − disc)
-- ใช้แทน 02_dma_monthly (การผูก DMA ในทะเบียนยังไม่ครบ จึงยังไม่ใช้ DMA ในรายงาน)
-- หมู่: อ่านจากที่อยู่ในใบแจ้งหนี้ล่าสุดของผู้ใช้น้ำ (ข้อความ "หมู่ที่/หมู่/ม.") เหมือน 13_revenue_groups
--       ใช้เฉพาะที่อยู่ในตำบลไม้ขาว/สาคู หรือไม่ระบุตำบล นอกนั้น = ไม่ระบุหมู่ · สาขา = สาขาของใบแจ้งหนี้
-- หมู่ (ปรับ 11/11/69): ใช้หมู่ + ตำบลในทะเบียน customer_waters (moo, sub_district = ที่ตั้งมาตร) ก่อน · ถ้าตำบลในทะเบียนไม่ใช่ไม้ขาว/สาคู (กรอกที่อยู่สำนักงาน) ใช้ที่อยู่ใบแจ้งหนี้ แล้วจึงชื่อพื้นที่จดมาตร
--       ถ้าทะเบียนไม่ระบุหรืออยู่นอกตำบลไม้ขาว/สาคู จึงอ่านจากที่อยู่ในใบแจ้งหนี้ล่าสุดเหมือนเดิม
-- ทอท. (22/12/69): ใบลดหนี้ CN2608210001 (BL2607020002 มิ.ย.) และ CN2608210002 (BL2607310219 ก.ค.) มีผลใน TRCloud แต่ WMS สถานะยกเลิก (รอฝ่ายบัญชี) → นับตามวันที่ออกเอกสาร: บิลใบแรกอยู่ มิ.ย./ก.ค. และใส่แถวติดลบของบิลใบแรกที่วันที่ใบลดหนี้ 21/8/69 (หน่วยและเงิน) · ใบลดหนี้ที่ยกเลิกอื่นไม่นับ
with addr as (select distinct on (customer_water_id) customer_water_id cw, customer_address a from record_invoices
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
inv as (
  select distinct on (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit) i.*
  from (select * from record_invoices union all select (jsonb_populate_record(null::record_invoices, to_jsonb(r) || jsonb_build_object('id', -r.id, 'invoice_number', n.credit_note_number, 'issue_date', n.issue_date, 'water_unit', -r.water_unit, 'sum', -r.sum, 'sum_service', -r.sum_service, 'vat', -r.vat, 'total', -r.total))).* from record_invoices r join vw_dash_credit_notes n on n.record_invoice_id = r.id where n.credit_note_number in ('CN2608210001', 'CN2608210002')) i where i.status <> 'cancelled' and not exists (select 1 from vw_dash_credit_notes zr where zr.record_invoice_id = i.id and coalesce(zr.status, '') <> 'cancelled' and zr.total >= i.total - 0.01) and i.issue_date between $1::date and $2::date
  order by i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit, i.id),
x as (
  select to_char(i.issue_date, 'YYYY-MM') m, coalesce(b.name, 'ไม่ระบุ') br, case when (i.customer_water_id = 1363 and (ltrim(coalesce(i.meter_number, i.customer_meter_number, ''), '0') <> '42472469' or i.issue_date >= date '2026-03-31')) then 'T2' else coalesce(cw.ty, '?') end ty, coalesce(cw.moo, 'ไม่ระบุหมู่') moo, count(*) docs,
         sum(i.sum + i.sum_service - case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0
                  else i.discount * (i.sum + i.sum_service) / i.total_before_discount end) net,
         sum(i.water_unit) units, count(distinct i.customer_water_id) cust,
         sum(i.sum) wat, sum(i.sum_service) svc,
         sum(case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0 else i.discount * (i.sum + i.sum_service) / i.total_before_discount end) disc,
         sum(case when i.discount_config ->> 'discount_type' = 'free_units' and coalesce(i.discount, 0) > 0 then least(i.water_unit, (i.discount_config ->> 'discount_value')::numeric) else 0 end) free
  from inv i left join cw on cw.id = i.customer_water_id left join branches b on b.id = coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id)
  group by 1, 2, 3, 4)
select json_build_object('ds', 'moo_monthly', 'cols', json_build_array('m','br','ty','moo','docs','net','units','cust','wat','svc','disc','free'),
  'rows', json_agg(json_build_array(m, br, ty, moo, docs, round(net, 2), round(units, 0), cust, round(wat, 2), round(svc, 2), round(disc, 2), round(free, 0)) order by m, br, ty, moo),
  'check', json_build_object('net', round(sum(net), 2), 'units', round(sum(units), 0)))
from x;
