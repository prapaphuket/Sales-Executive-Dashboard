-- 21_reg_watch : ทะเบียนที่ฝ่ายกลยุทธ์ขอติดตามแยก (ตัวกรอง "ทะเบียน" หน้ารายได้และการใช้น้ำ) — ขอ 8/12/69
-- รายการทะเบียนอยู่ในบรรทัด watch ด้านล่าง เพิ่มได้ภายหลัง (เลขทะเบียนปัจจุบันใน customer_waters)
-- AR00C-03022 = อบต.ไม้ขาว หอถัง ม.5 ท่าเรือ (T2.3 Fix Rate 5 บาท)
-- ยอดใช้กติกาเดียวกับ 01_sales_cube: ไม่รวม VAT · ส่วนลดถอด VAT ตามสัดส่วน · ใบลดหนี้ลงตามวันที่ออก · ตัดใบที่ถูกลดหนี้เต็มใบ · ตัดแถวซ้ำ
-- ใบแจ้งหนี้ (docs) แสดงทุกสถานะรวมที่ยกเลิก เพื่อใช้ติดตามหนี้ · ยอดค้าง = status pending ณ $2 (นิยามเดียวกับ 09_debtors)
-- $1::date = วันแรกของช่วง, $2::date = วันอ้างอิง
with watch as (select unnest(array['AR00C-03022']) reg),
cw as (select c.id, c.registration_number reg, c.branch_id, split_part(t.name, ' - ', 1) ty
       from customer_waters c join watch w on w.reg = c.registration_number left join customer_water_types t on t.id = c.type_id),
inv as (
  select distinct on (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit) i.*
  from record_invoices i join cw on cw.id = i.customer_water_id
  where i.status <> 'cancelled' and i.issue_date between $1::date and $2::date
    and not exists (select 1 from vw_dash_credit_notes zr where zr.record_invoice_id = i.id and coalesce(zr.status, '') <> 'cancelled' and zr.total >= i.total - 0.01)
  order by i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit, i.id),
w as (
  select i.customer_water_id cwid, to_char(i.issue_date, 'YYYY-MM') m, count(*) docs, sum(i.sum) wat, sum(i.sum_service) svc,
         sum(case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0 else i.discount * (i.sum + i.sum_service) / i.total_before_discount end) disc,
         0::numeric cn, sum(i.water_unit) units,
         sum(case when i.discount_config ->> 'discount_type' = 'free_units' and coalesce(i.discount, 0) > 0 then least(i.water_unit, (i.discount_config ->> 'discount_value')::numeric) else 0 end) free
  from inv i group by 1, 2),
c as (
  select n.customer_water_id, to_char(n.issue_date, 'YYYY-MM'), count(*), 0::numeric, 0::numeric, 0::numeric,
         -sum(n.total * (n.sum + n.sum_service) / nullif(n.sum + n.sum_service + n.vat, 0)), 0::numeric, 0::numeric
  from vw_dash_credit_notes n join cw on cw.id = n.customer_water_id
  where coalesce(n.status, '') <> 'cancelled' and n.issue_date between $1::date and $2::date
    and not exists (select 1 from record_invoices zi where zi.id = n.record_invoice_id and n.total >= zi.total - 0.01)
  group by 1, 2),
u as (select * from w union all select * from c),
g as (select cw.reg, u.m, sum(u.docs) docs, sum(u.wat) wat, sum(u.svc) svc, sum(u.disc) disc, sum(u.cn) cn, sum(u.units) units, sum(u.free) free from u join cw on cw.id = u.cwid group by 1, 2),
nm as (select distinct on (i.customer_water_id) i.customer_water_id, i.customer_name from record_invoices i join cw on cw.id = i.customer_water_id where i.status <> 'cancelled' order by i.customer_water_id, i.issue_date desc, i.id desc)
select json_build_object('ds', 'reg_watch',
  'regs', (select json_agg(json_build_object('reg', cw.reg, 'name', nm.customer_name, 'ty', cw.ty, 'br', b.name) order by cw.reg)
           from cw left join nm on nm.customer_water_id = cw.id left join branches b on b.id = cw.branch_id),
  'cols', json_build_array('reg', 'm', 'docs', 'wat', 'svc', 'disc', 'cn', 'units', 'free'),
  'rows', (select json_agg(json_build_array(g.reg, g.m, g.docs, round(g.wat, 2), round(g.svc, 2), round(g.disc, 2), round(g.cn, 2), round(g.units, 0), round(g.free, 0)) order by g.reg, g.m) from g),
  'dcols', json_build_array('reg', 'invoice', 'issue', 'due', 'status', 'units', 'net', 'vat', 'total', 'days_overdue', 'cancel_reason'),
  'docs', (select json_agg(json_build_array(cw.reg, i.invoice_number, to_char(i.issue_date, 'YYYY-MM-DD'), to_char(i.due_date, 'YYYY-MM-DD'), i.status,
                  round(i.water_unit, 0), round(i.sum + i.sum_service - coalesce(i.discount, 0), 2), round(i.vat, 2), round(i.total, 2),
                  case when i.status = 'pending' and i.due_date < $2::date then $2::date - i.due_date end, case when i.status = 'cancelled' then i.cancel_reason end) order by cw.reg, i.issue_date desc, i.invoice_number desc)
           from record_invoices i join cw on cw.id = i.customer_water_id where i.issue_date between $1::date and $2::date),
  'ar', (select json_agg(json_build_object('reg', cw.reg, 'n', x.n, 'ar', x.ar, 'overdue', x.overdue, 'oldest_due', x.oldest)) from cw join
           (select customer_water_id, count(*) n, round(sum(total), 2) ar, round(sum(total) filter (where due_date < $2::date), 2) overdue, to_char(min(due_date), 'YYYY-MM-DD') oldest
            from record_invoices where status = 'pending' and issue_date <= $2::date group by 1) x on x.customer_water_id = cw.id))
