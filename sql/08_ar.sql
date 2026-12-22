-- ทอท. (22/12/69): ใบลดหนี้ CN2608210001–0004 สถานะยกเลิกใน WMS → ไม่นับ (รอฝ่ายบัญชี) · ลูกหนี้ ทอท. จึงยังรวมบิลออกใหม่ BL2608210001/BL2608210003 (1,551,900 บาท) ตามสถานะใน WMS
-- สาขา (11/12/69): ใบแจ้งหนี้/ใบลดหนี้/ใบแจ้งหนี้งานขาย ใช้สาขาในทะเบียนผู้ใช้น้ำก่อน (เฉพาะไม้ขาว/สาคู) ถ้าไม่มีจึงใช้สาขาในเอกสาร (บิลเก่าของทะเบียนที่ย้ายสาขาใน WMS ยังเก็บสาขาเดิมไว้ เช่น 4 รายไม้ขาว หมู่ 6 ที่เคยลงสาขาสาคู)
-- สาขาของ BL งานขายที่ไม่ผูกสาขาใน WMS (คุณวิชาญยืนยัน 21/11/69): BL2611040002 = สาคู (1) · BL2605230004, BL2606100002 = ไม้ขาว (2)
-- T2.3M5 = หอถัง ม.5 ท่าเรือ (AR00C-03022) แยกจาก T2.3 ตามที่ฝ่ายกลยุทธ์ขอ 9/12/69 · บิลหอถังระบบเดิม (ก่อน มี.ค. 69 ใต้ทะเบียน 1363) แยกรายหอไม่ได้ ยังอยู่ใน T2.3
-- 08_ar : ลูกหนี้คงค้าง ณ วันอ้างอิง (สถานะเอกสาร ณ เวลาที่สำรองข้อมูล) แยกช่วงอายุตามวันครบกำหนด x สาขา x กลุ่มลูกค้า
-- ใบค่าน้ำที่ยังเป็น pending แต่ใบเลขเดียวกันในระบบงานขายมีใบเสร็จแล้ว (ใบนำเข้าจาก Pay2Head เช่น IMK69020004 ชำระ 9/4/69) ถือว่าชำระแล้ว
-- แก้ 12/12/69: หักใบลดหนี้ที่อ้างใบแจ้งหนี้ (ลดเต็มจำนวน = ไม่เป็นลูกหนี้) · ตัดแถวซ้ำแบบเดียวกับ 01 · ทะเบียน 1363 แยก T2 (มิเตอร์สำนักงาน/บิลหลัง 31/03/69) ให้ตรงกับ 01
-- ช่วง: 0 ยังไม่ครบกำหนด (due >= วันอ้างอิง) | 1 = 1-30 | 2 = 31-60 | 3 = 61-90 | 4 = มากกว่า 90 วัน | 9 = ไม่มีวันครบกำหนด
with cw as (select c.id, case when c.registration_number = 'AR00C-03022' then 'T2.3M5' else split_part(t.name, ' - ', 1) end ty from vw_dash_customer_waters c left join customer_water_types t on t.id = case when c.id = 1363 then 11 else c.type_id end),
a as (
  select coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = i.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), i.branch_id) branch_id, case when (i.customer_water_id = 1363 and (ltrim(coalesce(i.meter_number, i.customer_meter_number, ''), '0') <> '42472469' or i.issue_date >= date '2026-03-31')) then 'T2' else coalesce(cw.ty, '?') end ty, 'water' kind,
         case when i.due_date is null then 9 when i.due_date >= $2::date then 0 when $2::date - i.due_date <= 30 then 1 when $2::date - i.due_date <= 60 then 2 when $2::date - i.due_date <= 90 then 3 else 4 end bk,
         i.total - coalesce(cn.amt, 0) amt, (i.issue_date < date '2026-03-01') legacy
  from (select distinct on (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit) i.* from record_invoices i
        where i.status = 'pending' and i.issue_date <= $2::date order by i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit, i.id) i
  left join cw on cw.id = i.customer_water_id
  left join lateral (select sum(n.total) amt from vw_dash_credit_notes n where n.record_invoice_id = i.id and n.issue_date <= $2::date
                       and coalesce(n.status, '') <> 'cancelled') cn on true
  where i.total - coalesce(cn.amt, 0) > 0.01 and not exists (select 1 from bill_invoice_fees zf join bill_fees zb on zb.id = zf.bill_fee_id where regexp_replace(zf.invoice_number, '-\d+$', '') = i.invoice_number and zf.customer_water_id = i.customer_water_id and zf.status = 'active' and zb.status = 'active')
  union all
  select coalesce((select cwb.branch_id from customer_waters cwb join branches bb on bb.id = cwb.branch_id where cwb.id = f.customer_water_id and bb.name in ('ไม้ขาว', 'สาคู')), f.branch_id, case f.invoice_number when 'BL2611040002' then 1 when 'BL2605230004' then 2 when 'BL2606100002' then 2 end), coalesce(cw.ty, '?'), 'fee', 9, f.total::numeric, f.bill_date < date '2026-03-01'
  from vw_dash_bill_invoice_fees f left join cw on cw.id = f.customer_water_id where f.status = 'active' and f.bill_fee_id is null and f.bill_date <= $2::date and not exists (select 1 from record_invoices zd where zd.invoice_number = regexp_replace(f.invoice_number, '-\d+$', '') and zd.customer_water_id = f.customer_water_id and (zd.invoice_number = f.invoice_number or (abs(zd.total - f.total) < 0.01 and zd.issue_date = f.bill_date)) and zd.status <> 'cancelled')),
x as (select branch_id, ty, kind, bk, legacy, count(*) n, sum(amt) amt from a group by 1, 2, 3, 4, 5)
select json_build_object('ds', 'ar', 'asof', to_char($2::date, 'YYYY-MM-DD'), 'cols', json_build_array('br','ty','kind','bk','legacy','n','amt'),
  'rows', json_agg(json_build_array(coalesce(b.name, 'ไม่ระบุ'), x.ty, x.kind, x.bk, x.legacy, x.n, round(x.amt, 2)) order by b.name, x.ty, x.kind, x.bk),
  'check', json_build_object('amt', round(sum(x.amt), 2), 'n', sum(x.n)),
  'cn_unused', (select json_build_object('n', count(*), 'amt', round(sum(total - coalesce(amount_used_total, 0)), 2)) from vw_dash_credit_notes where status = 'issued' and issue_date <= $2::date),
  'legacy_paid_no_receipt', (select json_build_object('n', count(*), 'amt', round(sum(i.total), 2)) from record_invoices i
       where i.status = 'paymented' and not exists (select 1 from record_bills b where b.record_invoice_id = i.id and b.status = 'paymented')))
from x left join branches b on b.id = x.branch_id;
