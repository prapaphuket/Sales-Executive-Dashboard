-- 04_top_customers : ลูกค้าตามยอดขายสุทธิ 12 เดือนล่าสุดที่ครบเดือน เทียบ 12 เดือนก่อนหน้า + หนี้เกินกำหนด ณ วันอ้างอิง
-- T2.3M5 = หอถัง ม.5 ท่าเรือ (AR00C-03022) แยกจาก T2.3 ตามที่ฝ่ายกลยุทธ์ขอ 9/12/69 · บิลหอถังระบบเดิม (ก่อน มี.ค. 69 ใต้ทะเบียน 1363) แยกรายหอไม่ได้ ยังอยู่ใน T2.3
-- ชื่อลูกค้าแสดงเต็ม (ลูกค้ายินยอมเปิดเผยชื่อตอนสมัครใช้น้ำ) · ไม่แสดงเลขบัตร โทร ที่อยู่
-- ทอท. (22/12/69): ใบลดหนี้ CN2608210001 (BL2607020002 มิ.ย.) และ CN2608210002 (BL2607310219 ก.ค.) มีผลใน TRCloud แต่ WMS สถานะยกเลิก (รอฝ่ายบัญชี) → นับตามวันที่ออกเอกสาร: บิลใบแรกอยู่ มิ.ย./ก.ค. และใส่แถวติดลบของบิลใบแรกที่วันที่ใบลดหนี้ 21/8/69 (หน่วยและเงิน) · ใบลดหนี้ที่ยกเลิกอื่นไม่นับ
with big as (select unnest(array[4, 2438, 1363]) cw),
p as (select date_trunc('month', $2::date)::date - interval '12 months' a1, date_trunc('month', $2::date)::date - interval '1 day' a2,
             date_trunc('month', $2::date)::date - interval '24 months' b1, date_trunc('month', $2::date)::date - interval '12 months' - interval '1 day' b2),
inv as (
  select distinct on (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit) i.*
  from (select * from record_invoices union all select (jsonb_populate_record(null::record_invoices, to_jsonb(r) || jsonb_build_object('id', -r.id, 'invoice_number', n.credit_note_number, 'issue_date', n.issue_date, 'water_unit', -r.water_unit, 'sum', -r.sum, 'sum_service', -r.sum_service, 'vat', -r.vat, 'total', -r.total))).* from record_invoices r join vw_dash_credit_notes n on n.record_invoice_id = r.id where n.credit_note_number in ('CN2608210001', 'CN2608210002')) i, p where i.status <> 'cancelled' and not exists (select 1 from vw_dash_credit_notes zr where zr.record_invoice_id = i.id and coalesce(zr.status, '') <> 'cancelled' and zr.total >= i.total - 0.01) and i.issue_date between p.b1 and p.a2
  order by i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit, i.id),
s as (
  select i.customer_water_id cw, i.issue_date d, i.sum + i.sum_service - case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0
         else i.discount * (i.sum + i.sum_service) / i.total_before_discount end net, i.water_unit units, i.customer_name nm from inv i
  union all
  select f.customer_water_id, f.bill_date, f.subtotal::numeric, null, null from vw_dash_bill_invoice_fees f, p
  where f.status = 'active' and f.customer_water_id in (select cw from big) and f.invoice_number not like 'BL%' and f.bill_date between p.b1 and p.a2 and not exists (select 1 from record_invoices zd where zd.invoice_number = regexp_replace(f.invoice_number, '-\d+$', '') and zd.customer_water_id = f.customer_water_id and (zd.invoice_number = f.invoice_number or (abs(zd.total - f.total) < 0.01 and zd.issue_date = f.bill_date)) and zd.status <> 'cancelled')
  union all
  select n.customer_water_id, n.issue_date, -(n.total * (n.sum + n.sum_service) / nullif(n.sum + n.sum_service + n.vat, 0)), null, null from vw_dash_credit_notes n, p
  where coalesce(n.status, '') <> 'cancelled' and not exists (select 1 from record_invoices zi where zi.id = n.record_invoice_id and n.total >= zi.total - 0.01) and n.issue_date between p.b1 and p.a2),
-- ชื่อ: ใบแจ้งหนี้ล่าสุด → ถ้ายังไม่เคยมีบิลใช้ชื่อในทะเบียน customer_waters.name (อ่านเฉพาะ id, name)
nm as (select w.id cw, coalesce(i.customer_name, nullif(trim(w.name), '')) customer_name from customer_waters w
       left join (select distinct on (customer_water_id) customer_water_id, customer_name from record_invoices where status <> 'cancelled' order by customer_water_id, issue_date desc, id desc) i on i.customer_water_id = w.id),
agg as (
  select s.cw, sum(net) filter (where d >= p.a1) net, sum(net) filter (where d < p.a1) prev, sum(units) filter (where d >= p.a1) units
  from s, p group by s.cw),
ar as (select customer_water_id cw, sum(total) ar, sum(total) filter (where due_date < $2::date) overdue from record_invoices where status = 'pending' and issue_date <= $2::date and not exists (select 1 from bill_invoice_fees zf join bill_fees zb on zb.id = zf.bill_fee_id where zf.invoice_number = record_invoices.invoice_number and zf.customer_water_id = record_invoices.customer_water_id and zf.status = 'active' and zb.status = 'active') group by 1),
tot as (select sum(net) total_net, count(*) filter (where net > 0) n_cust from agg),
ranked as (select agg.*, row_number() over (order by net desc nulls last) rk from agg)
select json_build_object('ds', 'top_customers',
  'window', (select json_build_array(to_char(a1, 'YYYY-MM-DD'), to_char(a2, 'YYYY-MM-DD'), to_char(b1, 'YYYY-MM-DD'), to_char(b2, 'YYYY-MM-DD')) from p),
  'total_net', (select round(total_net, 2) from tot), 'n_cust', (select n_cust from tot),
  'top10_net', (select round(sum(net), 2) from ranked where rk <= 10), 'top20_net', (select round(sum(net), 2) from ranked where rk <= 20),
  'cols', json_build_array('rk','cw','reg','name','br','ty','net','prev','units','ar','overdue','status'),
  'rows', (select json_agg(json_build_array(r.rk, r.cw, c.registration_number,
            coalesce(nm.customer_name, '–'),
            coalesce(b.name, 'ไม่ระบุ'), coalesce(case when c.registration_number = 'AR00C-03022' then 'T2.3M5' else split_part(t.name, ' - ', 1) end, '?'), round(r.net, 2), round(r.prev, 2), round(r.units, 0),
            round(coalesce(ar.ar, 0), 2), round(coalesce(ar.overdue, 0), 2), c.status) order by r.rk)
           from ranked r left join vw_dash_customer_waters c on c.id = r.cw left join customer_water_types t on t.id = case when c.id = 1363 then 11 else c.type_id end
           left join branches b on b.id = c.branch_id left join nm on nm.cw = r.cw left join ar on ar.cw = r.cw where r.rk <= 15));
