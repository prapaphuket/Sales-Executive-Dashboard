-- 22_meter_map : ตำแหน่งมาตรน้ำของผู้ใช้น้ำที่เปิดใช้งาน (status = active) สำหรับหน้าแผนที่แนวท่อ (ขอ 11/12/69 ให้ CEO ดูได้โดยไม่ต้องเข้า WMS)
-- พิกัด = customer_waters.latitude/longitude (ทุกทะเบียนที่ออกบิลมีพิกัด) · ชื่อ = ชื่อในใบแจ้งหนี้ล่าสุด (ไม่มีบิลใช้ชื่อในทะเบียน) เหมือน 04_top_customers — ฝ่ายกลยุทธ์ขอ 11/12/69 · ไม่ส่งที่อยู่หรือเบอร์โทร
-- หมู่: กฎเดียวกับ 02_moo_monthly · ยอดล่าสุด = ใบแจ้งหนี้ค่าน้ำใบล่าสุดถึงวันอ้างอิง (ไม่รวม VAT)
with addr as (select distinct on (customer_water_id) customer_water_id cw, customer_address a, customer_name nm from record_invoices
         where status <> 'cancelled' and customer_water_id is not null order by customer_water_id, issue_date desc, id desc),
cw as (
  select c.id, c.registration_number reg, coalesce((select x.nm from addr x where x.cw = c.id), nullif(trim(wt.name), '')) nm, case when c.registration_number = 'AR00C-03022' then 'T2.3M5' else split_part(t.name, ' - ', 1) end ty,
         (select b.name from branches b where b.id = wt.branch_id) br,
         round(wt.latitude::numeric, 6) lat, round(wt.longitude::numeric, 6) lng,
         case when wt.sub_district in ('ไม้ขาว', 'ใม้ขาว', 'สาคู', 'สาคุ') and wt.moo ~ '^\s*\d{1,2}\s*$' then 'หมู่ ' || trim(wt.moo)::int
              when wt.registration_number = 'AR00C-02708' then 'หมู่ 3'
              when m.moo is not null and (m.tb is null or m.tb in ('ไม้ขาว', 'ใม้ขาว', 'สาคู', 'สาคุ')) then 'หมู่ ' || m.moo::int
              when ar.title ~ 'หมู่\s*\d' then 'หมู่ ' || substring(ar.title from 'หมู่\s*(\d{1,2})')::int
              when ar.title ~ 'ในทอน' then 'หมู่ 4' when ar.title ~ 'บางม่าเหลา' then 'หมู่ 5' when ar.title ~ 'บ้านสาคู' then 'หมู่ 3'
              when ar.title ~ 'หมากปรก' then 'หมู่ 1' when ar.title ~ 'คอเอน' then 'หมู่ 2' when ar.title ~ 'สวนมะพร้าว' then 'หมู่ 3'
              when ar.title ~ 'บ้านไม้ขาว' then 'หมู่ 4' when ar.title ~ 'ท่าฉัตรไชย' then 'หมู่ 5' when ar.title ~ 'บ่อไทร' then 'หมู่ 6' when ar.title ~ 'บ้านหยิด' then 'หมู่ 7'
              else 'ไม่ระบุหมู่' end moo
  from vw_dash_customer_waters c
  join customer_waters wt on wt.id = c.id
  left join customer_water_types t on t.id = case when c.id = 1363 then 11 else c.type_id end
  left join meter_reading_areas ar on ar.id = wt.meter_reading_area_id
  left join lateral (select substring(x.a from '(?:หมู่ที่|หมู่|ม\.)\s*(\d{1,2})') moo, substring(x.a from '(?:ตำบล|ต\.)\s*([ก-๙]+)') tb from addr x where x.cw = c.id) m on true
  where wt.status = 'active' and wt.latitude ~ '^\s*-?\d+(\.\d+)?\s*$' and wt.longitude ~ '^\s*-?\d+(\.\d+)?\s*$'),
last as (  -- บิลล่าสุด + ค่าเฉลี่ยหน่วยน้ำของบิลล่าสุดไม่เกิน 3 ใบในช่วง 120 วัน (ใช้ประเมินความต้องการน้ำตามแนวท่อ)
  select cw, max(m) filter (where rn = 1) m, max(u) filter (where rn = 1) u, max(net) filter (where rn = 1) net, avg(u) u3
  from (select i.customer_water_id cw, to_char(i.issue_date, 'YYYY-MM') m, i.water_unit u,
               i.sum + i.sum_service - case when coalesce(i.discount, 0) = 0 or coalesce(i.total_before_discount, 0) = 0 then 0 else i.discount * (i.sum + i.sum_service) / i.total_before_discount end net,
               row_number() over (partition by i.customer_water_id order by i.issue_date desc, i.id desc) rn
        from record_invoices i where i.status <> 'cancelled' and i.issue_date <= $2::date and i.issue_date >= $2::date - 120) z
  where rn <= 3 group by cw)
select json_build_object('ds', 'meter_map', 'cols', json_build_array('reg','name','ty','br','moo','lat','lng','m','u','net','u3'),
  'rows', json_agg(json_build_array(cw.reg, cw.nm, cw.ty, cw.br, cw.moo, cw.lat, cw.lng, l.m, round(l.u, 0), round(l.net, 0), round(l.u3, 1)) order by cw.reg),
  'check', json_build_object('n', count(*), 'billed', count(l.cw)))
from cw left join last l on l.cw = cw.id;
