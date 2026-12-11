# แปลงไฟล์แนวท่อจาก Google Earth (KMZ/KML) เป็น data/pipes.json สำหรับหน้า "แผนที่แนวท่อ"
# ใช้: py scripts/kmz_import.py [โฟลเดอร์หรือไฟล์ ... ]   (ค่าเริ่มต้น data/kmz/ — โฟลเดอร์นี้ไม่ขึ้น Git)
# - เส้นท่อ (LineString): เก็บสีและความหนาตามไฟล์ · ลดจำนวนจุด (Douglas-Peucker ~0.5 ม.) และปัดพิกัด 6 ตำแหน่ง (~0.1 ม.)
# - จุดอุปกรณ์ (Placemark จุด) และสัญลักษณ์รูปภาพ (GroundOverlay) → จุดพร้อมประเภทจากชื่อ/ชื่อไฟล์รูป
# - ข้ามโฟลเดอร์ตัวอย่างของ Google Earth ("ทัวร์ชมสถานที่") และจุดนอกพื้นที่ภูเก็ต
import sys, os, re, json, zipfile, math, glob
import xml.etree.ElementTree as ET

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..')
K = '{http://www.opengis.net/kml/2.2}'
BOX = (7.7, 8.5, 98.2, 98.5)  # lat0, lat1, lng0, lng1 (ภูเก็ตตอนเหนือ)
AREA = {'mk': 'ไม้ขาว', 'sk': 'สาคู', 'nt': 'นาเตย'}

def inbox(la, ln): return BOX[0] <= la <= BOX[1] and BOX[2] <= ln <= BOX[3]

def kml_color(c, default='#ff00ff'):
    c = (c or '').strip()
    if len(c) != 8: return default
    return '#' + c[6:8] + c[4:6] + c[2:4]  # aabbggrr -> #rrggbb

def rdp(pts, eps):
    if len(pts) < 3: return pts
    (y0, x0), (y1, x1) = pts[0], pts[-1]
    dx, dy = x1 - x0, y1 - y0; L = math.hypot(dx, dy) or 1e-12
    dmax, idx = 0, 0
    for i in range(1, len(pts) - 1):
        y, x = pts[i]; d = abs(dy * x - dx * y + x1 * y0 - y1 * x0) / L
        if d > dmax: dmax, idx = d, i
    if dmax <= eps: return [pts[0], pts[-1]]
    return rdp(pts[:idx + 1], eps)[:-1] + rdp(pts[idx:], eps)

def coords(txt):
    out = []
    for t in (txt or '').split():
        p = t.split(',')
        if len(p) >= 2:
            try: ln, la = float(p[0]), float(p[1])
            except ValueError: continue
            out.append((la, ln))
    return out

def kind_of(label):
    s = label.strip(); u = s.upper().replace(' ', '')
    if re.match(r'^TANK', u): return 'tank'
    if 'หัวดับเพลิง' in s: return 'hydrant'
    if re.match(r'^PRV', u): return 'prv'
    if re.match(r'^AV', u): return 'av'
    if re.match(r'^BO', u): return 'bo'
    if re.match(r'^[ฺ]?BV', u): return 'bv'
    if re.match(r'^V\d', u) or 'ประตูน้ำ' in s: return 'valve'
    if re.match(r'^M\d', u): return 'meter'
    if re.match(r'^(PE|PVC|S\d)', u): return 'pipe'
    return 'other'

def label_of_img(href):
    b = os.path.splitext(os.path.basename(href))[0]
    b = re.sub(r'\s*-\s*$', '', b).strip().rstrip('.').strip()
    return re.sub(r'\s+', ' ', b)

def area_of(name):
    m = re.search(r'(mk|sk|nt)\s*$', (name or '').strip(), re.I)
    return AREA.get(m.group(1).lower()) if m else None

def read_kml(path):
    if path.lower().endswith('.kmz'):
        with zipfile.ZipFile(path) as z:
            n = next(x for x in z.namelist() if x.lower().endswith('.kml'))
            return z.read(n)
    return open(path, 'rb').read()

def parse(path):
    r = ET.fromstring(read_kml(path)); doc = r.find(K + 'Document')
    styles = {}
    for s in doc.iter(K + 'Style'):
        if not s.get('id'): continue
        ls = s.find(K + 'LineStyle')
        styles['#' + s.get('id')] = {'c': ls.findtext(K + 'color') if ls is not None else None, 'w': ls.findtext(K + 'width') if ls is not None else None}
    for sm in doc.iter(K + 'StyleMap'):
        for p in sm.findall(K + 'Pair'):
            if p.findtext(K + 'key') == 'normal': styles['#' + sm.get('id')] = styles.get(p.findtext(K + 'styleUrl'), {})
    skip = set()
    for f in doc.iter(K + 'Folder'):
        if (f.findtext(K + 'name') or '').strip() == 'ทัวร์ชมสถานที่': skip.update(f.iter(K + 'Placemark'))
    lines, pts, nraw = [], [], 0
    for p in doc.iter(K + 'Placemark'):
        if p in skip: continue
        st = dict(styles.get(p.findtext(K + 'styleUrl'), {}))
        inl = p.find(K + 'Style')
        if inl is not None and inl.find(K + 'LineStyle') is not None:
            ls = inl.find(K + 'LineStyle'); st['c'] = ls.findtext(K + 'color') or st.get('c'); st['w'] = ls.findtext(K + 'width') or st.get('w')
        for g in p.iter(K + 'LineString'):
            c = [x for x in coords(g.findtext(K + 'coordinates')) if inbox(*x)]
            nraw += len(c)
            if len(c) < 2: continue
            c = rdp(c, 5e-6)
            try: w = float(st.get('w') or 3)
            except ValueError: w = 3
            lines.append([kml_color(st.get('c')), round(min(max(w, 1.5), 6), 1), [[round(a, 6), round(b, 6)] for a, b in c]])
        pt = p.find(K + 'Point')
        if pt is not None:
            c = coords(pt.findtext(K + 'coordinates'))
            nm = (p.findtext(K + 'name') or '').strip()
            if c and inbox(*c[0]) and nm and not re.match(r'^[\d.,\s]+$', nm) and 'ไม่มีชื่อ' not in nm:
                pts.append([kind_of(nm), nm, round(c[0][0], 6), round(c[0][1], 6), area_of(nm), 'pm'])
    for g in doc.iter(K + 'GroundOverlay'):
        b = g.find(K + 'LatLonBox')
        if b is None: continue
        n_, s_, e_, w_ = [float(b.findtext(K + x)) for x in ('north', 'south', 'east', 'west')]
        la, ln = (n_ + s_) / 2, (e_ + w_) / 2
        if not inbox(la, ln): continue
        lab = label_of_img(g.findtext(K + 'Icon/' + K + 'href') or '')
        nm = (g.findtext(K + 'name') or '').strip()
        k = kind_of(lab)
        if k == 'other' and re.search(r'tank', nm, re.I): k = 'tank'
        pts.append([k, lab, round(la, 6), round(ln, 6), area_of(nm), 'ov'])
    return lines, pts, nraw

def near(a, b, m):
    return abs(a[2] - b[2]) * 111000 < m and abs(a[3] - b[3]) * 110000 < m

def main():
    args = sys.argv[1:] or [os.path.join(ROOT, 'data', 'kmz')]
    files = []
    for a in args: files += sorted(glob.glob(os.path.join(a, '*.km[lz]'))) if os.path.isdir(a) else [a]
    if not files: sys.exit('ไม่พบไฟล์ .kmz/.kml (วางไฟล์ไว้ที่ data/kmz/)')
    L, P, meta = [], [], []
    for f in files:
        lines, pts, nraw = parse(f)
        L += lines; P += pts
        meta.append({'file': os.path.basename(f), 'lines': len(lines), 'points': len(pts), 'mtime': int(os.path.getmtime(f))})
        print(f'{os.path.basename(f)}: เส้นท่อ {len(lines)} เส้น · จุด {len(pts)} · พิกัดเส้นเดิม {nraw} → {sum(len(x[2]) for x in lines)}')
    # ตัดจุดซ้ำ: ชื่อ/ประเภทเดียวกันห่างกันไม่เกิน 3 ม. · สัญลักษณ์รูป AV/BO/PRV ที่อยู่ใกล้จุดชื่อเดียวกันประเภทเดียวกัน (≤ 25 ม.) ถือเป็นจุดเดียวกัน
    out = []
    for p in sorted(P, key=lambda x: x[5] != 'pm'):
        if any(q[0] == p[0] and (q[1] == p[1] or p[5] == 'ov') and near(p, q, 3 if q[1] == p[1] else 25) for q in out if p[0] in ('av', 'bo', 'prv', 'bv') or q[1] == p[1]):
            continue
        out.append(p)
    # ตัดเส้นซ้ำ (พิกัดเหมือนกันทุกจุด)
    seen, LL = set(), []
    for l in L:
        k = json.dumps(l[2])
        if k in seen: continue
        seen.add(k); LL.append(l)
    lat = [x[0] for l in LL for x in l[2]] + [p[2] for p in out]; lng = [x[1] for l in LL for x in l[2]] + [p[3] for p in out]
    res = {'ds': 'pipes', 'files': meta, 'bbox': [min(lat), min(lng), max(lat), max(lng)],
           'lines': LL, 'pcols': ['k', 'label', 'lat', 'lng', 'area', 'src'], 'pts': out}
    dst = os.path.join(ROOT, 'data', 'pipes.json')
    with open(dst, 'w', encoding='utf-8') as fh: json.dump(res, fh, ensure_ascii=False, separators=(',', ':'))
    from collections import Counter
    print('รวม: เส้นท่อ', len(LL), '· จุด', len(out), dict(Counter(p[0] for p in out)), '·', round(os.path.getsize(dst) / 1024), 'KB →', dst)

if __name__ == '__main__': main()
