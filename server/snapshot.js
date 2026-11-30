// สร้าง snapshot จากฐานข้อมูลจริง: node server/snapshot.js [YYYY-MM-DD]
// ใช้ environment variables ชุดเดียวกับ server.js และเขียนไฟล์ลง data/
'use strict';
const fs = require('fs');
const path = require('path');
const { Pool } = require('pg');

const ROOT = path.join(__dirname, '..');
const asof = process.argv[2] || new Date(Date.now() + 7 * 3600 * 1000).toISOString().slice(0, 10);
if (!/^\d{4}-\d{2}-\d{2}$/.test(asof)) { console.error('วันที่ต้องเป็นรูปแบบ YYYY-MM-DD'); process.exit(1); }
// วันเริ่มข้อมูล: ค่าเริ่มต้น 1 ม.ค. 2566 (ข้อมูลก่อนหน้านี้ใน WMS ไม่ครบปี) · เปลี่ยนได้ด้วย HISTORY_START=YYYY-MM-DD หรือ HISTORY_MONTHS=จำนวนเดือน
const d = new Date(asof + 'T00:00:00Z');
const start = process.env.HISTORY_START
  || (process.env.HISTORY_MONTHS ? new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() - Number(process.env.HISTORY_MONTHS), 1)).toISOString().slice(0, 10) : '2023-01-01');
if (!/^\d{4}-\d{2}-\d{2}$/.test(start)) { console.error('HISTORY_START ต้องเป็นรูปแบบ YYYY-MM-DD'); process.exit(1); }

const pool = new Pool({
  host: process.env.PGHOST, port: Number(process.env.PGPORT || 5432), database: process.env.PGDATABASE,
  user: process.env.PGUSER, password: process.env.PGPASSWORD,
  ssl: process.env.PGSSL === '1' ? { rejectUnauthorized: process.env.PGSSL_REJECT_UNAUTHORIZED !== '0' } : false,
  options: '-c default_transaction_read_only=on -c statement_timeout=120000',
});

(async () => {
  const files = fs.readdirSync(path.join(ROOT, 'sql')).filter((f) => /^\d\d_.*\.sql$/.test(f)).sort();
  for (const f of files) {
    const name = f.replace(/^\d\d_/, '').replace(/\.sql$/, '');
    const sql = fs.readFileSync(path.join(ROOT, 'sql', f), 'utf8');
    // ใส่วันที่เป็นค่าคงที่แทน $1/$2 (บาง SQL ใช้แค่ $2 หรือไม่ใช้พารามิเตอร์เลย) — วันที่ผ่านการตรวจรูปแบบแล้ว
    const res = await pool.query(sql.replace(/\$1\b/g, "'" + start + "'").replace(/\$2\b/g, "'" + asof + "'"));
    const row = res.rows[0];
    fs.writeFileSync(path.join(ROOT, 'data', name + '.json'), JSON.stringify(row[Object.keys(row)[0]]));
    console.log('ok', name);
  }
  fs.writeFileSync(path.join(ROOT, 'data', '_snapshot.json'), JSON.stringify({ asof, start, fetched_at: new Date().toISOString(), source: 'server/snapshot.js' }, null, 1));
  await pool.end();
})().catch((e) => { console.error(e.message); process.exit(1); });
