# สร้าง data/pl.json (งบกำไรขาดทุนรายเดือน HEA) จากยอดที่ดึงจาก TRCLOUD ด้วย A3 get_profit_and_loss_live (อ่านอย่างเดียว)
# ใช้: py scripts/pl_build.py
# ข้อมูลดิบอยู่ใน data/pl_raw/ (ไม่ขึ้น repo):
#   m<YYYY-MM>.txt  = ยอดรายบัญชีของเดือนนั้น  บรรทัดละ "<acc_code> <ยอด> [<ยอด> ...]" (หลายยอด = แยกแผนก ให้รวมกัน)
#   ytd_<from>_<to>.txt = ยอดสะสมทั้งช่วงจากการเรียกครั้งเดียว ใช้กระทบยอด (ผลรวมรายเดือนต้องเท่ากันทุกบัญชี)
#   names.txt = ชื่อบัญชี
# เครื่องหมายตาม TRCLOUD: รายได้เป็นบวก ค่าใช้จ่ายเป็นลบ — หน้าเว็บกลับเครื่องหมายค่าใช้จ่ายเป็นบวกเอง
import glob, json, os, re, sys
from decimal import Decimal as D

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RAW = os.path.join(ROOT, 'data', 'pl_raw')

# การจัดกลุ่มแบบเดียวกับ PSG (Management P&L) — ทุกการเปลี่ยนต้องให้ฝ่ายบัญชียืนยัน
GROUPS = [
    ('rev_sales', 'รายได้จากการขายน้ำและบริการ (400, 410)', ['400', '410'], []),
    ('rev_other', 'รายได้อื่น (411, 420)', ['411', '420'], []),
    ('cos', 'ต้นทุนขายและบริการ (510, 511, 512, 514 — ไม่รวมค่าซ่อมแซม)', ['510', '511', '512', '514'], []),
    ('sell', 'ค่าใช้จ่ายในการขาย (520)', ['520'], []),
    ('rm', 'ค่าซ่อมแซมและบำรุงรักษา (513, 5308)', ['513', '5308'], []),
    ('dep', 'ค่าเสื่อมราคาและค่าตัดจำหน่าย (5309, 5310)', ['5309', '5310'], []),
    ('admin', 'ค่าใช้จ่ายบริหารอื่น (530x, 531x ไม่รวมค่าซ่อม ค่าเสื่อม)', ['530', '531', '999'], []),
    ('int', 'ดอกเบี้ยจ่าย (550)', ['550'], []),
    ('tax', 'ภาษีเงินได้ (600)', ['600'], []),
]


def group_of(acc):
    for k, _, pre, ex in GROUPS:
        if any(acc.startswith(p) for p in pre) and not any(acc.startswith(x) for x in ex):
            return k
    return None


def load(path):
    out = {}
    for line in open(path, encoding='utf-8'):
        p = line.split()
        if not p: continue
        out[p[0]] = out.get(p[0], D(0)) + sum(D(x) for x in p[1:])
    return out


def main():
    files = sorted(glob.glob(os.path.join(RAW, 'm????-??.txt')))
    if not files: sys.exit('ไม่พบไฟล์ data/pl_raw/mYYYY-MM.txt')
    months = [re.search(r'm(\d{4}-\d\d)\.txt$', f).group(1) for f in files]
    M = {m: load(f) for m, f in zip(months, files)}
    names = {}
    for line in open(os.path.join(RAW, 'names.txt'), encoding='utf-8'):
        if line.strip(): a, n = line.rstrip('\n').split(' ', 1); names[a] = n
    accs = sorted({a for d in M.values() for a in d})
    miss = [a for a in accs if group_of(a) is None]
    if miss: sys.exit('บัญชีไม่อยู่ในกลุ่มใด: ' + ', '.join(miss))
    # กระทบยอด: ผลรวมรายเดือน = ยอดสะสมจากการเรียกครั้งเดียว
    recon = []
    for f in sorted(glob.glob(os.path.join(RAW, 'ytd_*.txt'))):
        Y = load(f); bad = []
        fr, to = re.search(r'ytd_(\d{4}-\d\d)_(\d\d)\.txt$', f).groups()
        rng = [m for m in months if fr <= m <= fr[:5] + to]
        for a in sorted(set(Y) | set(accs)):
            s = sum(M[m].get(a, D(0)) for m in rng)
            if s != Y.get(a, D(0)): bad.append((a, str(s), str(Y.get(a, D(0)))))
        recon.append({'from': fr, 'to': fr[:5] + to, 'accounts': len(set(Y) | set(accs)), 'diffs': len(bad)})
        print(f'กระทบยอด {fr}..{fr[:5]}{to}: {len(set(Y) | set(accs))} บัญชี ต่าง {len(bad)}', bad[:5])
        if bad: sys.exit('ยอดรายเดือนไม่ตรงกับยอดสะสม — ตรวจไฟล์ดิบก่อน')
    out = {
        'ds': 'pl', 'company': 'HEA',
        'source': 'TRCLOUD (HEA) · A3 งบกำไรขาดทุน get_profit_and_loss_live อ่านอย่างเดียว · ดึงทีละเดือน (ไม่มีแพ็กเกจ Data Warehouse)',
        'pulled': '2026-12-21', 'status': 'ดึงหลังฝ่ายบัญชีปิดงบ พ.ย. 69 (21/12/69) · ยังไม่มีเอกสารยืนยันการปิดงวดจากฝ่ายบัญชี',
        'months': months, 'recon': recon,
        'groups': [{'key': k, 'label': l} for k, l, _, _ in GROUPS],
        'accounts': [{'acc': a, 'name': names.get(a, a), 'grp': group_of(a), 'v': [float(M[m].get(a, D(0))) for m in months]} for a in accs],
        'prior': None,   # ปี 2568 ใน TRCLOUD เป็น 0 ทุกบัญชี — ใส่ได้เมื่อมีไฟล์งบจากฝ่ายบัญชี
        'notes': [
            'ปี 2568 ใน TRCLOUD ของ HEA เป็น 0 ทุกบัญชี จึงยังเทียบปีก่อน (YoY) ด้านบัญชีไม่ได้ — ปริมาณขายและยอดออกบิลเทียบปีก่อนจาก WMS แทน',
            'ก.พ. 69: รายได้จากการขาย (4001000) มีรายการลดยอด 2,803,234.02 บาทที่ไม่ระบุแผนก และต้นทุนสินค้าเพื่อขาย (5101000) มีรายการโอนระหว่างแผนกหลายรายการ',
            'มี.ค. 69: ตั้งค่าเผื่อหนี้สงสัยจะสูญ (5312000) 370,931.97 บาท · มิ.ย. 69 กลับรายการ 341,864.80 บาท',
            'ก.ย. 69: ตั้งค่าเผื่อหนี้สงสัยจะสูญ-ลูกหนี้การค้า (5312000) 2,860,592.84 บาท ทำให้ผลขาดทุนเดือนนี้สูงกว่าปกติ',
            'ตั้งแต่ ส.ค. 69: ค่า Management Fee (5303005) เดือนละ 500,000 บาท · เงินเดือนฝ่ายบริหาร (5301000) เป็น 0 ขณะที่ต้นทุนเงินเดือนทางตรง (5121001) สูงขึ้น — รอฝ่ายบัญชียืนยันการจัดประเภท',
            'ยังไม่มีรายการภาษีเงินได้ (600) ในปีนี้ กำไรสุทธิจึงยังไม่หักภาษี',
            'พ.ย. 69 (ดึง 21/12/69): ยังไม่มีค่าเสื่อมราคาและค่าตัดจำหน่าย (5309, 5310) และดอกเบี้ยจ่าย (550) ซึ่งเดือนก่อน ๆ มีเดือนละราว 1.1–1.2 ล้านบาท และ 0.2 ล้านบาท — ผลขาดทุน พ.ย. จึงอาจต่ำกว่าความจริง รอฝ่ายบัญชียืนยันการปิดงวด',
            'ต.ค. 69: ยอดต่างจากการดึงครั้งก่อน (4/12/69) 6 บัญชี ค่าใช้จ่ายเพิ่มรวม 61,122.98 บาท (ส่วนใหญ่ 5131001 ค่าซ่อมแซม-เครื่องมือเครื่องใช้ +58,306.05) — บันทึกเพิ่มหลังวันที่ดึงครั้งก่อน',
    'พ.ย. 69: ค่า Management Fee (5303005) 500,000 · ค่าซ่อมแซม-เครื่องจักร (5131000) 419,005 · ค่าที่ปรึกษา (5306001) 347,600 สูงกว่าเดือนปกติ',
        ],
    }
    path = os.path.join(ROOT, 'data', 'pl.json')
    json.dump(out, open(path, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    G = {}
    for a in out['accounts']:
        G[a['grp']] = G.get(a['grp'], 0) + sum(a['v'])
    print(path, len(out['accounts']), 'บัญชี', months[0], '..', months[-1], {k: round(v, 2) for k, v in G.items()})


if __name__ == '__main__':
    main()
