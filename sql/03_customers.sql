-- สาขา (11/12/69): ใบแจ้งหนี้/ใบลดหนี้/ใบแจ้งหนี้งานขาย ใช้สาขาในทะเบียนผู้ใช้น้ำก่อน (เฉพาะไม้ขาว/สาคู) ถ้าไม่มีจึงใช้สาขาในเอกสาร (บิลเก่าของทะเบียนที่ย้ายสาขาใน WMS ยังเก็บสาขาเดิมไว้ เช่น 4 รายไม้ขาว หมู่ 6 ที่เคยลงสาขาสาคู)
-- 03_customers : ลูกค้าที่มีบิลค่าน้ำในเดือน, ลูกค้าเริ่มมีบิลครั้งแรก (ลูกค้าใหม่ตามการเรียกเก็บ), สถานะทะเบียนปัจจุบัน
-- T2.3M5 = หอถัง ม.5 ท่าเรือ (AR00C-03022) แยกจาก T2.3 ตามที่ฝ่ายกลยุทธ์ขอ 9/12/69 · บิลหอถังระบบเดิม (ก่อน มี.ค. 69 ใต้ทะเบียน 1363) แยกรายหอไม่ได้ ยังอยู่ใน T2.3
-- ใบลดหนี้ ทอท. CN2608210003/CN2608210004 ถูกยกเลิกใน WMS 12/11/69 (รอบัญชียืนยัน) → ใช้สถานะก่อนยกเลิก (นับเป็นใบลดหนี้ที่ใช้งาน) ตามที่คุณวิชาญตัดสิน 21/11/69
with cw as (select c.id, c.branch_id, c.status, case when c.registration_number = 'AR00C-03022' then 'T2.3M5' else split_part(t.name, ' - ', 1) end ty from vw_dash_customer_waters c left join customer_water_types t on t.id = case when c.id = 1363 then 11 else c.type_id end),
-- ใบแรก = ใบแจ้งหนี้ค่าน้ำใบแรก · ไม่นับทะเบียนที่ไม่เคยมีหน่วยน้ำเลยและไม่ได้อยู่ในสถานะใช้งาน
-- (เช่นทะเบียนเก่าที่ออกบิลหน่วย 0 ครั้งเดียวแล้วงดจ่ายน้ำ) · ลูกค้าที่ติดตั้งแล้วแต่ยังไม่ใช้น้ำ (บิลหน่วย 0 + ใช้งาน) ยังนับเป็นลูกค้าใหม่
firstbill as (select i.customer_water_id, min(i.issue_date) d1 from record_invoices i join customer_waters c on c.id = i.customer_water_id
  where i.status <> 'cancelled' group by 1 having max(i.water_unit) > 0 or max(c.status) = 'active'),
act as (
  select to_char(i.issue_date, 'YYYY-MM') m, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id) branch_id, coalesce(cw.ty, '?') ty,
         count(distinct i.customer_water_id) active,
         count(distinct i.customer_water_id) filter (where to_char(fb.d1, 'YYYY-MM') = to_char(i.issue_date, 'YYYY-MM')) newc
  from record_invoices i left join cw on cw.id = i.customer_water_id left join firstbill fb on fb.customer_water_id = i.customer_water_id
  where i.status <> 'cancelled' and i.issue_date between $1::date and $2::date
  group by 1, 2, 3),
reg as (select coalesce(b.name, 'ไม่ระบุ') br, coalesce(cw.ty, '?') ty, cw.status, count(*) n from cw left join branches b on b.id = cw.branch_id group by 1, 2, 3),
newreg as (select to_char(c.created_at, 'YYYY-MM') m, count(*) n from vw_dash_customer_waters c where c.created_at::date between $1::date and $2::date group by 1),
-- ยอดขายของลูกค้าใหม่: ผู้ใช้น้ำที่ใบแจ้งหนี้ค่าน้ำใบแรกอยู่ในช่วง แยกตามเดือนใบแรก (fm) และเดือนที่เกิดยอด (m)
-- ค่าน้ำ + ค่าบริการ − ส่วนลด (ไม่รวม VAT) จากใบแจ้งหนี้ค่าน้ำ · fee = งานขาย (เช่น ค่าติดตั้ง/ค่ามาตร) ของลูกค้ากลุ่มเดียวกัน
-- ไม่นับใบแจ้งหนี้ที่ถูกลดหนี้เต็มจำนวน (เหมือน sales_cube)
ninv as (select distinct on (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit) i.*
  from record_invoices i join firstbill fb on fb.customer_water_id = i.customer_water_id
  where i.status <> 'cancelled' and not exists (select 1 from vw_dash_credit_notes zr where zr.record_invoice_id = i.id and (coalesce(zr.status, '') <> 'cancelled' or zr.credit_note_number in ('CN2608210003', 'CN2608210004')) and zr.total >= i.total - 0.01)
    and fb.d1 between $1::date and $2::date and i.issue_date between $1::date and $2::date
  order by i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit, i.id),
nu as (
  select to_char(fb.d1, 'YYYY-MM') fm, to_char(i.issue_date, 'YYYY-MM') m, coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id) branch_id, coalesce(cw.ty, '?') ty, i.customer_water_id cwid,
         i.sum + i.sum_service - case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0 else i.discount * (i.sum + i.sum_service) / i.total_before_discount end net,
         i.water_unit units, 0::numeric fee, 'W' k
  from ninv i join firstbill fb on fb.customer_water_id = i.customer_water_id left join cw on cw.id = i.customer_water_id
  union all
  select to_char(fb.d1, 'YYYY-MM'), to_char(f.bill_date, 'YYYY-MM'), coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = f.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), f.branch_id), coalesce(cw.ty, '?'), f.customer_water_id, 0, 0, f.subtotal::numeric, 'F'
  from vw_dash_bill_invoice_fees f join firstbill fb on fb.customer_water_id = f.customer_water_id left join cw on cw.id = f.customer_water_id
  where f.status = 'active' and fb.d1 between $1::date and $2::date and f.bill_date between $1::date and $2::date and not exists (select 1 from record_invoices zd where zd.invoice_number = regexp_replace(f.invoice_number, '-\d+$', '') and zd.customer_water_id = f.customer_water_id and (zd.invoice_number = f.invoice_number or (abs(zd.total - f.total) < 0.01 and zd.issue_date = f.bill_date)) and zd.status <> 'cancelled')),
newrev as (select fm, m, branch_id, ty, count(distinct cwid) filter (where k = 'W') n, sum(net) net, sum(units) units, sum(fee) fee from nu group by 1, 2, 3, 4)
select json_build_object('ds', 'customers',
  'cols', json_build_array('m','br','ty','active','new'),
  'rows', (select json_agg(json_build_array(a.m, coalesce(b.name, 'ไม่ระบุ'), a.ty, a.active, a.newc) order by a.m, b.name, a.ty) from act a left join branches b on b.id = a.branch_id),
  'status', (select json_agg(json_build_array(br, ty, status, n) order by br, ty, status) from reg),
  'created', (select json_agg(json_build_array(m, n) order by m) from newreg),
  'newrev_cols', json_build_array('fm','m','br','ty','n','net','units','fee'),
  'newrev', (select json_agg(json_build_array(x.fm, x.m, coalesce(b.name, 'ไม่ระบุ'), x.ty, x.n, round(x.net, 2), round(x.units, 0), round(x.fee, 2)) order by x.fm, x.m, b.name, x.ty) from newrev x left join branches b on b.id = x.branch_id),
  'newrev_check', (select json_build_object('net', round(sum(net), 2), 'fee', round(sum(fee), 2)) from newrev));
