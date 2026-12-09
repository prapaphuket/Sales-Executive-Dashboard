# นำเข้างบกำไรขาดทุนรายเดือนของฝ่ายบัญชี (ไฟล์ EXCOM FS Present Analyze · ชีต "PL TH HEA") → data/pl_acct.json
# ใช้: py scripts/acct_pl_import.py "<path ไฟล์ xlsx>" [--received YYYY-MM-DD]
# - อ่านอย่างเดียว ไม่แก้ไฟล์ต้นฉบับ · ไฟล์ xlsx และ data/pl_acct.json ไม่ขึ้น repo
# - ไฟล์บัญชีมี defined name ที่เสีย (#N/A) ทำให้ openpyxl เปิดไม่ได้ → คัดลอกไปโฟลเดอร์ชั่วคราวแล้วตัดชื่อที่เสียออกก่อนอ่าน
# - อ่านตามรหัสคอลัมน์ Index (R1, X1.1 …) ไม่อิงเลขแถว · ตรวจยอดรวมย่อยรายเดือนกับแถวในไฟล์ (กำไรส่วนเกิน ขั้นต้น EBITDA EBT สุทธิ)
# - ตรวจช่อง "รวม 2569" ของไฟล์เทียบผลรวมรายเดือน และรายงานส่วนต่าง (เช่น ช่องรวมไม่ได้บวกหนี้สงสัยจะสูญ)
import json, os, re, shutil, sys, tempfile, zipfile
from datetime import date

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SHEET = 'PL TH HEA'
TH_M = ['มกราคม', 'กุมภาพันธ์', 'มีนาคม', 'เมษายน', 'พฤษภาคม', 'มิถุนายน', 'กรกฎาคม', 'สิงหาคม', 'กันยายน', 'ตุลาคม', 'พฤศจิกายน', 'ธันวาคม']
# กลุ่มบรรทัดตามโครงงบของฝ่ายบัญชี (ใช้ทั้งในหน้าเว็บและการตรวจยอด)
GRP = {
    'rev': ['R1'], 'var': ['X1.1', 'X1.2', 'X1.3', 'X1.4'], 'fix': ['X2.1', 'X2.2', 'X2.3', 'X2.4', 'X2.5', 'X2.7'],
    'oth': ['R2.1', 'R2.2', 'R2.3', 'R2.4', 'R2.5', 'R2.6'], 'sga': ['X3.1', 'X3.2', 'X3.3', 'X3.4', 'X3.5', 'X3.6', 'X3.7', 'X3.8', 'X3.9', 'X3.10', 'X3.12'],
    'dep': ['X2.6', 'X3.13', 'X3.11', 'X3.15'], 'fin': ['X4.1', 'X4.2', 'X4.3', 'X4.31', 'X4.4'], 'tax': ['X5'],
}
# แถวยอดรวมย่อยในไฟล์ (หาจากข้อความในคอลัมน์ A) → สูตรที่ควรเท่ากัน
CHECKS = [
    ('กำไร (ขาดทุน) ส่วนเกิน', ['rev', 'var']),
    ('กำไร (ขาดทุน) ขั้นต้น', ['rev', 'var', 'fix']),
    ('กำไร (ขาดทุน) ก่อนหักดอกเบี้ย ภาษี ค่าเสื่อมราคา และค่าตัดจำหน่าย', ['rev', 'var', 'fix', 'oth', 'sga']),
    ('กำไร (ขาดทุน) ก่อนภาษีเงินได้', ['rev', 'var', 'fix', 'oth', 'sga', 'dep', 'fin']),
    ('กำไร (ขาดทุน) สุทธิสำหรับงวด', ['rev', 'var', 'fix', 'oth', 'sga', 'dep', 'fin', 'tax']),
]


def open_wb(path):
    import openpyxl
    try:
        return openpyxl.load_workbook(path, data_only=True, read_only=True)
    except Exception:
        tmp = tempfile.mkdtemp()
        fixed = os.path.join(tmp, 'fixed.xlsx')
        with zipfile.ZipFile(path) as zin, zipfile.ZipFile(fixed, 'w', zipfile.ZIP_DEFLATED) as zout:
            for it in zin.infolist():
                data = zin.read(it.filename)
                if it.filename == 'xl/workbook.xml':
                    s = data.decode('utf-8')
                    s = re.sub(r'<definedName[^>]*>[^<]*(#N/A|#REF!)[^<]*</definedName>', '', s)
                    data = s.encode('utf-8')
                zout.writestr(it, data)
        wb = openpyxl.load_workbook(fixed, data_only=True, read_only=True)
        return wb


def num(v):
    return float(v) if isinstance(v, (int, float)) else None


def main():
    if len(sys.argv) < 2: sys.exit('ใช้: py scripts/acct_pl_import.py "<ไฟล์ xlsx>" [--received YYYY-MM-DD]')
    src = sys.argv[1]
    received = sys.argv[sys.argv.index('--received') + 1] if '--received' in sys.argv else date.today().isoformat()
    wb = open_wb(src)
    if SHEET not in wb.sheetnames: sys.exit(f'ไม่พบชีต "{SHEET}"')
    rows = [list(r) for r in wb[SHEET].iter_rows(values_only=True)]
    # หาคอลัมน์เดือนจากหัวตาราง (แถวที่มี "รายละเอียด") + แถวถัดไปที่เป็นปี พ.ศ.
    hi = next(i for i, r in enumerate(rows) if r and r[0] == 'รายละเอียด')
    head, yrs = rows[hi], rows[hi + 1]
    cols = {}   # 'YYYY-MM' -> col index
    for c, (h, y) in enumerate(zip(head, yrs)):
        if isinstance(h, str) and h.strip() in TH_M and isinstance(y, (int, float)):
            m = f'{int(y) - 543}-{TH_M.index(h.strip()) + 1:02d}'
            cols.setdefault(m, c)
    tot_col = next((c for c, (h, y) in enumerate(zip(head, yrs)) if h == 'รวม' and isinstance(y, (int, float)) and int(y) == max(int(v) for v in yrs if isinstance(v, (int, float)) and v > 2500)), None)
    # บรรทัดตาม Index
    lines, labels = {}, {}
    for r in rows[hi + 2:]:
        if len(r) > 1 and isinstance(r[1], str) and re.fullmatch(r'[RX]\d+(\.\d+)?', r[1].strip()):
            code = r[1].strip()
            lines[code] = {m: num(r[c]) for m, c in cols.items()}
            labels[code] = str(r[0]).strip()
    # เดือนที่มีข้อมูลจริง = มียอดรายได้ R1
    months = sorted(m for m in cols if lines.get('R1', {}).get(m) not in (None, 0))
    known = {c for g in GRP.values() for c in g}
    extra = sorted(set(lines) - known)
    if extra: sys.exit('พบรหัสบรรทัดที่ไม่อยู่ในกลุ่มใด (ต้องเพิ่มใน GRP ก่อน): ' + ', '.join(extra))
    gsum = lambda g, m: sum((lines.get(c, {}).get(m) or 0) for c in GRP[g])
    # ตรวจยอดรวมย่อยรายเดือนกับแถวในไฟล์
    sub_rows = {str(r[0]).strip(): r for r in rows if r and isinstance(r[0], str)}
    checks = []
    for label, gs in CHECKS:
        r = sub_rows.get(label)
        if not r: checks.append({'line': label, 'status': 'ไม่พบแถวในไฟล์'}); continue
        bad = []
        for m in months:
            calc, file = sum(gsum(g, m) for g in gs), num(r[cols[m]])
            if file is None or abs(calc - file) > 1: bad.append([m, round(calc, 2), file])
        checks.append({'line': label, 'months': len(months), 'diffs': bad})
        print(f'ตรวจ {label}: {len(months)} เดือน ต่าง {len(bad)}', bad[:3])
    # ช่อง "รวม" ปีปัจจุบันของไฟล์ เทียบผลรวมรายเดือน
    tot_check = []
    if tot_col is not None:
        cy = months[-1][:4]
        for label, gs in CHECKS:
            r = sub_rows.get(label)
            if not r: continue
            calc = sum(sum(gsum(g, m) for g in gs) for m in months if m.startswith(cy))
            file = num(r[tot_col])
            if file is not None and abs(calc - file) > 1:
                tot_check.append({'line': label, 'file_total': round(file, 2), 'sum_months': round(calc, 2), 'diff': round(calc - file, 2)})
        for t in tot_check: print('ช่องรวมในไฟล์ไม่เท่าผลรวมรายเดือน:', t)
    out = {
        'ds': 'pl_acct', 'company': 'HEA', 'file': os.path.basename(src), 'sheet': SHEET, 'received': received,
        'source': f'งบกำไรขาดทุนจากฝ่ายบัญชี (ไฟล์ {os.path.basename(src)} · ชีต {SHEET})',
        'months': months, 'groups': GRP,
        'lines': [{'code': c, 'label': labels[c], 'v': [round(lines[c].get(m) or 0, 2) for m in months]} for c in sorted(lines, key=lambda x: (x[0], [float(p) for p in x[1:].split('.')]))],
        'checks': checks, 'total_check': tot_check,
    }
    path = os.path.join(ROOT, 'data', 'pl_acct.json')
    json.dump(out, open(path, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print(path, len(out['lines']), 'บรรทัด', months[0], '..', months[-1])


if __name__ == '__main__':
    main()
