-- แก้สาขาในเอกสารเก่าของ 4 ทะเบียนที่ย้ายจากสาขาสาคูเป็นไม้ขาว (ไม้ขาว หมู่ 6) — รันที่ฐาน UAT (hea_uat) เท่านั้น
-- 11/12/69 · ทะเบียนแก้สาขาใน WMS Production แล้ว แต่ใบแจ้งหนี้เก่าเก็บสาขาเดิม (สาคู) ไว้
-- ไม่ต้องรันไฟล์นี้ก็ได้: SQL ของ Dashboard ใช้สาขาในทะเบียนก่อนสาขาในเอกสารแล้ว (ไฟล์นี้ช่วยให้รายงานอื่นที่อ่าน UAT ตรงกันด้วย)
-- รันใหม่ทุกครั้งหลัง restore UAT จาก Production จนกว่าจะแก้ใน Production
-- วิธีรัน: psql -h 172.20.1.94 -U <ผู้ใช้ที่มีสิทธิ์แก้ไข> -d hea_uat -f uat_fix_branch_moo6.sql
--   สคริปต์จบด้วย ROLLBACK เพื่อให้ดูผลก่อน · ตรวจตัวเลขแล้วเปลี่ยนบรรทัดสุดท้ายเป็น COMMIT แล้วรันอีกครั้ง

begin;

-- ก่อนแก้: จำนวนเอกสารที่สาขาไม่ตรงกับทะเบียน
select 'ก่อนแก้' step, t, count(*) n from (
  select 'record_invoices' t from record_invoices x join customer_waters c on c.id = x.customer_water_id
   where c.registration_number in ('AR00C-02552', 'AR00C-00036', 'AR00C-02038', 'AR00C-02550') and x.branch_id is distinct from c.branch_id
  union all
  select 'credit_notes' from credit_notes x join customer_waters c on c.id = x.customer_water_id
   where c.registration_number in ('AR00C-02552', 'AR00C-00036', 'AR00C-02038', 'AR00C-02550') and x.branch_id is distinct from c.branch_id
) z group by t;

-- ใบแจ้งหนี้ค่าน้ำ (รวมใบที่ยกเลิก เพื่อให้ทั้งทะเบียนอยู่สาขาเดียวกัน) · คาดว่า 186 − 4 ใบของรายอื่น = 182 ใบ
update record_invoices x set branch_id = c.branch_id
from customer_waters c
where c.id = x.customer_water_id
  and c.registration_number in ('AR00C-02552', 'AR00C-00036', 'AR00C-02038', 'AR00C-02550')
  and c.branch_id is not null and x.branch_id is distinct from c.branch_id;

-- ใบลดหนี้ (ตอนตรวจ 11/12/69 ไม่พบรายการที่สาขาไม่ตรง ใส่ไว้กันกรณีมีเพิ่ม)
update credit_notes x set branch_id = c.branch_id
from customer_waters c
where c.id = x.customer_water_id
  and c.registration_number in ('AR00C-02552', 'AR00C-00036', 'AR00C-02038', 'AR00C-02550')
  and c.branch_id is not null and x.branch_id is distinct from c.branch_id;

-- ตำบลในทะเบียน AR00C-02550 ยังเป็น "สาคู" (หมู่ 6) · แก้ตามอีก 3 รายเป็นไม้ขาว
update customer_waters set sub_district = 'ไม้ขาว'
where registration_number = 'AR00C-02550' and sub_district = 'สาคู';

-- SK67050018 (ปิดแล้ว · ใบแจ้งหนี้งานขาย ISK67050053 พ.ค. 67) พื้นที่จดมาตร "ไม้ขาว หมู่ 6" แต่ทะเบียนลงสาขาสาคู ตำบลปากหมาก
-- → ทำให้ Dashboard มี "สาคู หมู่ 6" · แก้ทะเบียนเป็นสาขาไม้ขาว ตำบลไม้ขาว (ควรแก้ใน WMS Production ด้วย)
update customer_waters set branch_id = (select id from branches where name = 'ไม้ขาว'), sub_district = 'ไม้ขาว'
where registration_number = 'SK67050018' and branch_id = (select id from branches where name = 'สาคู');

-- หลังแก้: ทุกบรรทัดควรเป็น 0
select 'หลังแก้' step, t, count(*) n from (
  select 'record_invoices' t from record_invoices x join customer_waters c on c.id = x.customer_water_id
   where c.registration_number in ('AR00C-02552', 'AR00C-00036', 'AR00C-02038', 'AR00C-02550') and x.branch_id is distinct from c.branch_id
  union all
  select 'credit_notes' from credit_notes x join customer_waters c on c.id = x.customer_water_id
   where c.registration_number in ('AR00C-02552', 'AR00C-00036', 'AR00C-02038', 'AR00C-02550') and x.branch_id is distinct from c.branch_id
) z group by t;

-- ยอดปี 2569 แยกสาขา (ไม่รวมใบยกเลิก): ไม้ขาว ควรเป็น 38.82 ล้าน สาคู 26.01 ล้าน (ค่าน้ำ + ค่าบริการ ก่อนส่วนลด)
select b.name br, count(*) docs, round(sum(i.sum + i.sum_service) / 1e6, 2) mb
from record_invoices i left join branches b on b.id = i.branch_id
where i.status <> 'cancelled' and i.issue_date between '2026-01-01' and '2026-12-31'
group by 1 order by 1;

rollback;   -- ตรวจตัวเลขแล้วเปลี่ยนเป็น commit;
