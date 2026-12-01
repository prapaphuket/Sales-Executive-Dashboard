-- =====================================================================
-- ลบใบแจ้งหนี้ซ้ำใน record_invoices (แถวที่นำเข้าซ้ำจากระบบเดิม)
-- จัดทำ 30 พ.ย. 2569 · ทดสอบนับบน UAT (hea_uat) หลัง restore วันนี้
--
-- นิยาม "ซ้ำ": แถวที่ไม่ใช่ cancelled และเหมือนกันทุกค่าใน
--   invoice_number, customer_water_id, issue_date, total, water_unit
--   (ตรวจแล้ว: ทุกคู่ตรงกันทั้ง status, sum, vat, branch_id, meter_number,
--    water_meter_record_id · ต่างกันแค่ created_at = นำเข้าคนละรอบ)
--
-- กติกาเลือกแถวที่เก็บไว้ (ต่อ 1 กลุ่มซ้ำ):
--   1) แถวที่มีเอกสารอื่นอ้างถึง (ใบเสร็จ record_bills, ใบลดหนี้, หักบัญชี,
--      e-payment, ผ่อนชำระ, ติดตามหนี้) → เก็บไว้ทุกแถว ไม่ลบ
--   2) ถ้าไม่มีแถวไหนถูกอ้างถึงเลย → เก็บแถว id น้อยที่สุด 1 แถว
--   3) แถวที่เหลือ → ลบ
--   กลุ่มที่มีมากกว่า 1 แถวถูกอ้างถึง (มีใบเสร็จคนละใบผูกกับแต่ละแถว)
--   จะยังซ้ำอยู่ ต้องให้บัญชีตรวจเอง (ดูขั้นที่ 1)
--
-- ผลที่คาดไว้บน UAT (30/11/69): กลุ่มซ้ำ 6,310 กลุ่ม · ลบ 6,307 แถว
--   ยอดรวม (total รวม VAT) ที่ลบ 4,188,627.87 บาท · กลุ่มที่ต้องตรวจเอง 4 กลุ่ม
--   Production ตัวเลขอาจต่างเล็กน้อย — ใช้ตัวเลขจากขั้นที่ 1 ของเครื่องนั้นเทียบ
--
-- วิธีใช้: รันทั้งไฟล์ด้วยสิทธิ์ที่ลบได้ (เช่น psql -f) สคริปต์จบที่
--   ROLLBACK เสมอ → ตรวจตัวเลขขั้นที่ 3 ก่อน ถ้าถูกต้องให้แก้ ROLLBACK
--   บรรทัดสุดท้ายเป็น COMMIT แล้วรันใหม่
-- ก่อนรันบน Production: backup ฐานข้อมูลก่อนทุกครั้ง
-- =====================================================================

BEGIN;

-- ขั้นที่ 0: คำนวณแถวที่จะลบเก็บไว้ในตารางชั่วคราว ------------------------
CREATE TEMP TABLE dedupe_plan ON COMMIT DROP AS
WITH d AS (
  SELECT id, total,
         dense_rank() OVER (ORDER BY invoice_number, customer_water_id, issue_date, total, water_unit) AS g,
         count(*)     OVER (PARTITION BY invoice_number, customer_water_id, issue_date, total, water_unit) AS n
  FROM record_invoices
  WHERE status <> 'cancelled'
), x AS (
  SELECT d.*,
         (   EXISTS (SELECT 1 FROM record_bills                  r WHERE r.record_invoice_id = d.id)
          OR EXISTS (SELECT 1 FROM credit_notes                  r WHERE r.record_invoice_id = d.id)
          OR EXISTS (SELECT 1 FROM direct_debit_items            r WHERE r.record_invoice_id = d.id)
          OR EXISTS (SELECT 1 FROM e_payment_items               r WHERE r.record_invoice_id = d.id)
          OR EXISTS (SELECT 1 FROM installment_payment_bills     r WHERE r.record_invoice_id = d.id)
          OR EXISTS (SELECT 1 FROM installment_payments          r WHERE r.record_invoice_id = d.id)
          OR EXISTS (SELECT 1 FROM record_invoice_tracking_items r WHERE r.invoice_id        = d.id)
         ) AS refd
  FROM d
  WHERE n > 1
), y AS (
  SELECT x.*,
         bool_or(refd)                OVER (PARTITION BY g) AS g_refd,
         min(id)                      OVER (PARTITION BY g) AS g_min,
         count(*) FILTER (WHERE refd) OVER (PARTITION BY g) AS g_nref
  FROM x
)
SELECT id, g, total, refd, g_nref,
       NOT (refd OR (NOT g_refd AND id = g_min)) AS del
FROM y;

-- ขั้นที่ 1: สรุปก่อนลบ --------------------------------------------------
SELECT count(DISTINCT g)                               AS dup_groups,
       count(*) FILTER (WHERE del)                     AS rows_to_delete,
       round(sum(total) FILTER (WHERE del), 2)         AS total_to_delete_incl_vat,
       count(DISTINCT g) FILTER (WHERE g_nref > 1)     AS groups_need_manual_review
FROM dedupe_plan;

-- กลุ่มที่ต้องให้บัญชีตรวจเอง (มีใบเสร็จผูกมากกว่า 1 แถว) — ไม่ถูกลบ
SELECT i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.id,
       (SELECT string_agg(b.bill_number || ' (' || b.status || ')', ', ')
          FROM record_bills b WHERE b.record_invoice_id = i.id) AS receipts
FROM dedupe_plan p JOIN record_invoices i ON i.id = p.id
WHERE p.g_nref > 1
ORDER BY i.invoice_number, i.id;

-- ขั้นที่ 2: สำรองแถวที่จะลบ แล้วลบ ---------------------------------------
-- ตารางสำรองถาวร (กู้คืนได้ด้วย INSERT INTO record_invoices SELECT * FROM ...)
CREATE TABLE record_invoices_dup_backup_20261130 AS
SELECT i.* FROM record_invoices i JOIN dedupe_plan p ON p.id = i.id WHERE p.del;

DELETE FROM record_invoices i
USING dedupe_plan p
WHERE p.id = i.id AND p.del;

-- ขั้นที่ 3: ตรวจผล ------------------------------------------------------
-- (a) จำนวนที่ลบ = จำนวนในตารางสำรอง
SELECT (SELECT count(*) FROM record_invoices_dup_backup_20261130) AS backed_up_rows;

-- (b) เหลือกลุ่มซ้ำเท่ากับจำนวน "groups_need_manual_review" ในขั้นที่ 1
SELECT count(*) AS dup_groups_left
FROM (SELECT 1 FROM record_invoices WHERE status <> 'cancelled'
      GROUP BY invoice_number, customer_water_id, issue_date, total, water_unit
      HAVING count(*) > 1) z;

-- (c) ไม่มีเอกสารใดอ้างถึงแถวที่ลบ (ต้องได้ 0 ทุกช่อง)
SELECT
  (SELECT count(*) FROM record_bills                  r WHERE r.record_invoice_id IN (SELECT id FROM record_invoices_dup_backup_20261130)) AS record_bills,
  (SELECT count(*) FROM credit_notes                  r WHERE r.record_invoice_id IN (SELECT id FROM record_invoices_dup_backup_20261130)) AS credit_notes,
  (SELECT count(*) FROM direct_debit_items            r WHERE r.record_invoice_id IN (SELECT id FROM record_invoices_dup_backup_20261130)) AS direct_debit,
  (SELECT count(*) FROM e_payment_items               r WHERE r.record_invoice_id IN (SELECT id FROM record_invoices_dup_backup_20261130)) AS e_payment,
  (SELECT count(*) FROM installment_payment_bills     r WHERE r.record_invoice_id IN (SELECT id FROM record_invoices_dup_backup_20261130)) AS installment_bills,
  (SELECT count(*) FROM installment_payments          r WHERE r.record_invoice_id IN (SELECT id FROM record_invoices_dup_backup_20261130)) AS installment,
  (SELECT count(*) FROM record_invoice_tracking_items r WHERE r.invoice_id        IN (SELECT id FROM record_invoices_dup_backup_20261130)) AS tracking;

-- (d) ทุกเลขใบแจ้งหนี้ที่ลบยังมีแถวเหลืออยู่อย่างน้อย 1 แถว (ต้องได้ 0)
SELECT count(*) AS invoice_numbers_lost
FROM (SELECT DISTINCT invoice_number, customer_water_id, issue_date, total, water_unit
        FROM record_invoices_dup_backup_20261130) b
WHERE NOT EXISTS (SELECT 1 FROM record_invoices i
                  WHERE (i.invoice_number, i.customer_water_id, i.issue_date, i.total, i.water_unit)
                      = (b.invoice_number, b.customer_water_id, b.issue_date, b.total, b.water_unit)
                    AND i.status <> 'cancelled');

-- ขั้นสุดท้าย: ตรวจตัวเลขแล้วค่อยเปลี่ยนเป็น COMMIT --------------------------
ROLLBACK;
-- COMMIT;
