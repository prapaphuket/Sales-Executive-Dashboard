/* ตั้งค่าการเข้าสู่ระบบ Microsoft 365 ของเว็บ static (ไม่มีความลับในไฟล์นี้ — client/tenant/group ID เปิดเผยได้) */
window.HEA_AUTH = {
  clientId: '75b5084b-4823-4a13-bb79-d47af910fb21',     // App registration (SPA) เดิมของ WMS dashboard — ต้องเพิ่ม Redirect URI ของเว็บนี้
  tenantId: '54cf0b45-7b5b-41b0-bbeb-dddef5eae512',
  groupId: '2ab759da-156e-4ab1-aa67-330f90b3b7e8',      // กลุ่มที่ดูได้: hea_dashboard_viewers (Executive Snapshot For HEA) · เปลี่ยนจาก wms_dashboard_viewers 11/12/69
  groupName: 'hea_dashboard_viewers',
  // ลิงก์แชร์ไฟล์กุญแจใน SharePoint/OneDrive (แชร์ให้เฉพาะกลุ่มที่ดูได้) — ใส่หลังอัปโหลดไฟล์กุญแจ
  keyShareUrl: 'https://sevenutilitiesandpower.sharepoint.com/:t:/g/IQA6s7e8fk24SLF_lNzKQtsCAXIvVD47_S2lknUPCqogHtY',
  // redirectUri: 'https://<owner>.github.io/<repo>/',   // ไม่ใส่ = ใช้ URL ของหน้าเว็บเอง
};
