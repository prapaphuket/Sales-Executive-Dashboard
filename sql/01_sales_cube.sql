-- สาขา (11/12/69): ใบแจ้งหนี้/ใบลดหนี้/ใบแจ้งหนี้งานขาย ใช้สาขาในทะเบียนผู้ใช้น้ำก่อน (เฉพาะไม้ขาว/สาคู) ถ้าไม่มีจึงใช้สาขาในเอกสาร (บิลเก่าของทะเบียนที่ย้ายสาขาใน WMS ยังเก็บสาขาเดิมไว้ เช่น 4 รายไม้ขาว หมู่ 6 ที่เคยลงสาขาสาคู)
-- ผู้ใช้น้ำ id 1363: เฉพาะมิเตอร์หอถัง 42472469 = T2.3 (Fix Rate 5 บาท) · มิเตอร์อื่นของรายเดียวกัน (มิเตอร์เก่าสำนักงาน อบต. 3576561) = T2 (คุณวิชาญยืนยัน 29/11/69) · ใช้กฎหอถังเฉพาะบิลก่อน 31/03/69 (วันที่หอถังเริ่มมีทะเบียนของตัวเอง AR00C-03019…) — บิล BL2611200031 ของสำนักงานที่ใช้เลขมาตร 42472469 จึงนับเป็น T2
-- T2.3M5 = หอถัง ม.5 ท่าเรือ (AR00C-03022) แยกจาก T2.3 ตามที่ฝ่ายกลยุทธ์ขอ 9/12/69 · บิลหอถังระบบเดิม (ก่อน มี.ค. 69 ใต้ทะเบียน 1363) แยกรายหอไม่ได้ ยังอยู่ใน T2.3
-- สาขาของ BL งานขายที่ไม่ผูกสาขาใน WMS (คุณวิชาญยืนยัน 21/11/69): BL2611040002 = สาคู (1) · BL2605230004, BL2606100002 = ไม้ขาว (2)
-- 01_sales_cube : ยอดขายสุทธิไม่รวม VAT + หน่วยน้ำ รายเดือน x สาขา x กลุ่มลูกค้า x แหล่งเอกสาร
-- ฐานเวลา: วันที่ออกเอกสาร (ใบแจ้งหนี้ค่าน้ำ = record_invoices.issue_date, ใบแจ้งหนี้งานขาย = bill_invoice_fees.bill_date, ใบลดหนี้ = credit_notes.issue_date)
-- $1::date = วันแรกของช่วง (date), $2::date = วันอ้างอิง/วันสุดท้ายของข้อมูล (date)
-- src: W = ค่าน้ำ+ค่าบริการ (ใบแจ้งหนี้ค่าน้ำ) | L = ค่าน้ำลูกค้ารายใหญ่จากใบแจ้งหนี้ระบบเดิม (INT/IMK) | F = งานขายและบริการอื่น | C = ใบลดหนี้ (ติดลบ)
-- ใบแจ้งหนี้ระบบเดิมที่นำเข้า record_invoices แล้ว: ใบเดิมใน bill_invoice_fees ถูกเปลี่ยนเลขเป็น -1 (11/12/69) → จับคู่ด้วยเลขที่ตัดเลขต่อท้าย + ผู้ใช้น้ำ + ยอด + วันที่ เพื่อไม่นับซ้ำ
-- ทอท. (22/12/69): ใบลดหนี้ CN2608210001 (BL2607020002 มิ.ย.) และ CN2608210002 (BL2607310219 ก.ค.) มีผลใน TRCloud แต่ WMS สถานะยกเลิก (รอฝ่ายบัญชี) → นับตามวันที่ออกเอกสาร: บิลใบแรกอยู่ มิ.ย./ก.ค. และใส่แถวติดลบของบิลใบแรกที่วันที่ใบลดหนี้ 21/8/69 เป็นใบลดหนี้ (src C) ที่มีหน่วยติดลบ · ใบลดหนี้ที่ยกเลิกอื่นไม่นับ
with big as (select unnest(array[4, 2438, 1363]) cw),  -- กปภ. AR00C-00029, ทอท. AR00C-02663, อบต.ไม้ขาว/หอถัง (เดิม NT63020004)
cw as (select c.id, c.branch_id, c.dma_id, case when c.registration_number = 'AR00C-03022' then 'T2.3M5' else split_part(t.name, ' - ', 1) end ty from vw_dash_customer_waters c left join customer_water_types t on t.id = case when c.id = 1363 then 11 else c.type_id end),
inv as (  -- ตัดแถวซ้ำที่เหมือนกันทุกค่า (เลขเอกสาร ลูกค้า วันที่ ยอด หน่วย) เหลือแถวเดียว
  select distinct on (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit) i.*
  from (select * from record_invoices union all select (jsonb_populate_record(null::record_invoices, to_jsonb(r) || jsonb_build_object('id', -r.id, 'invoice_number', n.credit_note_number, 'issue_date', n.issue_date, 'water_unit', -r.water_unit, 'sum', -r.sum, 'sum_service', -r.sum_service, 'vat', -r.vat, 'total', -r.total))).* from record_invoices r join vw_dash_credit_notes n on n.record_invoice_id = r.id where n.credit_note_number in ('CN2608210001', 'CN2608210002')) i
  where i.status <> 'cancelled' and not exists (select 1 from vw_dash_credit_notes zr where zr.record_invoice_id = i.id and coalesce(zr.status, '') <> 'cancelled' and zr.total >= i.total - 0.01) and i.issue_date between $1::date and $2::date
  order by i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit, i.id),
w as (
  select to_char(i.issue_date, 'YYYY-MM') m, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id) branch_id, case when (i.customer_water_id = 1363 and (ltrim(coalesce(i.meter_number, i.customer_meter_number, ''), '0') <> '42472469' or i.issue_date >= date '2026-03-31')) then 'T2' else coalesce(cw.ty, '?') end ty, 'W' src,
         count(*) docs, sum(i.sum) wat, sum(i.sum_service) svc,
         sum(case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0
                  else i.discount * (i.sum + i.sum_service) / i.total_before_discount end) disc,
         sum(i.water_unit) units,
         sum(case when i.discount_config ->> 'discount_type' = 'free_units' and coalesce(i.discount, 0) > 0  -- นับน้ำฟรีเฉพาะใบที่มีส่วนลดจริง (ใบระบบเดิม/หอถังมีค่า config ติดมาแต่ไม่ได้ลด)
                  then least(i.water_unit, (i.discount_config ->> 'discount_value')::numeric) else 0 end) free_units,
         sum(i.vat) vat_doc
  from inv i left join cw on cw.id = i.customer_water_id where i.id > 0
  group by 1, 2, 3),
wc as (  -- แถวติดลบของ ทอท. (id < 0) = ใบลดหนี้ (C) ที่มีหน่วยติดลบ · หน้าเว็บนับหน่วย/ราคาเฉลี่ยของแถว C ที่มีหน่วยด้วย
  select to_char(i.issue_date, 'YYYY-MM') m, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id) branch_id, coalesce(cw.ty, '?') ty, 'C' src,
         count(*) docs, sum(i.sum + i.sum_service) wat, 0::numeric svc, 0::numeric disc, sum(i.water_unit) units, 0::numeric free_units, sum(i.vat) vat_doc
  from inv i left join cw on cw.id = i.customer_water_id where i.id < 0
  group by 1, 2, 3),
l as (
  select to_char(f.bill_date, 'YYYY-MM') m, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = f.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), f.branch_id, case f.invoice_number when 'BL2611040002' then 1 when 'BL2605230004' then 2 when 'BL2606100002' then 2 end) branch_id,
         case f.customer_water_id when 4 then 'T2.2' when 2438 then 'T3.1' else 'T2.3' end ty, 'L' src,
         count(*) docs, sum(f.subtotal)::numeric wat, 0::numeric svc, 0::numeric disc, null::numeric units, null::numeric free_units, sum(f.vat)::numeric vat_doc
  from vw_dash_bill_invoice_fees f
  where f.status = 'active' and f.bill_date between $1::date and $2::date
    and f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%'
    and not exists (select 1 from record_invoices zd where zd.invoice_number = regexp_replace(f.invoice_number, '-\d+$', '') and zd.customer_water_id = f.customer_water_id and (zd.invoice_number = f.invoice_number or (abs(zd.total - f.total) < 0.01 and zd.issue_date = f.bill_date)) and zd.status <> 'cancelled')
  group by 1, 2, 3),
f as (
  select to_char(f.bill_date, 'YYYY-MM') m, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = f.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), f.branch_id, case f.invoice_number when 'BL2611040002' then 1 when 'BL2605230004' then 2 when 'BL2606100002' then 2 end) branch_id, coalesce(cw.ty, '?') ty, 'F' src,
         count(*) docs, 0::numeric wat, sum(f.subtotal)::numeric svc, 0::numeric disc, null::numeric units, null::numeric free_units, sum(f.vat)::numeric vat_doc
  from vw_dash_bill_invoice_fees f left join cw on cw.id = f.customer_water_id
  where f.status = 'active' and f.bill_date between $1::date and $2::date
    and not (f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%')
    and not exists (select 1 from record_invoices zd where zd.invoice_number = regexp_replace(f.invoice_number, '-\d+$', '') and zd.customer_water_id = f.customer_water_id and (zd.invoice_number = f.invoice_number or (abs(zd.total - f.total) < 0.01 and zd.issue_date = f.bill_date)) and zd.status <> 'cancelled')
  group by 1, 2, 3),
c as (
  select to_char(n.issue_date, 'YYYY-MM') m, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = n.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), n.branch_id) branch_id, case when (n.customer_water_id = 1363 and exists (select 1 from record_invoices ri where ri.id = n.record_invoice_id and (ltrim(coalesce(ri.meter_number, ri.customer_meter_number, ''), '0') <> '42472469' or ri.issue_date >= date '2026-03-31'))) then 'T2' else coalesce(cw.ty, '?') end ty, 'C' src,
         count(*) docs, -sum(n.total * (n.sum + n.sum_service) / nullif(n.sum + n.sum_service + n.vat, 0)) wat, 0::numeric svc, 0::numeric disc, null::numeric units, null::numeric free_units, -sum(n.total - n.total * (n.sum + n.sum_service) / nullif(n.sum + n.sum_service + n.vat, 0)) vat_doc
  from vw_dash_credit_notes n left join cw on cw.id = n.customer_water_id
  where coalesce(n.status, '') <> 'cancelled' and not exists (select 1 from record_invoices zi where zi.id = n.record_invoice_id and n.total >= zi.total - 0.01) and n.issue_date between $1::date and $2::date
  group by 1, 2, 3),
u as (select * from w union all select * from wc union all select * from l union all select * from f union all select * from c)
select json_build_object('ds', 'sales_cube',
  'cols', json_build_array('m','br','ty','src','docs','wat','svc','disc','net','units','free','vat'),
  'rows', json_agg(json_build_array(u.m, coalesce(b.name, 'ไม่ระบุ'), u.ty, u.src, u.docs,
           round(u.wat, 2), round(u.svc, 2), round(u.disc, 2), round(u.wat + u.svc - u.disc, 2),
           round(u.units, 0), round(u.free_units, 0), round(u.vat_doc, 2)) order by u.m, b.name, u.ty, u.src),
  'check', json_build_object('net', round(sum(u.wat + u.svc - u.disc), 2), 'units', round(sum(u.units), 0), 'docs', sum(u.docs), 'vat', round(sum(u.vat_doc), 2)))
from u left join branches b on b.id = u.branch_id;
