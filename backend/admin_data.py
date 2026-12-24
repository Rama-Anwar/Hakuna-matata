"""Validate CSV and normalize data without retaining original uploaded files."""
import base64
import csv
import io
import re

DAYS = set('Sun Mon Tue Wed Thu Fri Sat'.split())

def repair_name(value):
    """Recover Arabic UTF-8 text previously decoded as Latin-1 or Windows-1252."""
    for _ in range(2):
        if not re.search(r'[\u00d8\u00d9]', value): break
        try:
            raw = bytes(ord(c) if ord(c) <= 255 else c.encode('cp1252')[0] for c in value)
            fixed = raw.decode('utf-8')
        except (UnicodeError, ValueError):
            break
        if not re.search(r'[\u0600-\u06ff]', fixed): break
        value = fixed
    return value

def repair_dataset(data):
    return {**data, 'courses': [
        {**c, 'name': repair_name(c['name'])} if isinstance(c.get('name'), str) else c
        for c in data['courses']
    ]}

def records(encoded, required):
    try:
        raw = base64.b64decode(encoded, validate=True)
        if len(raw) > 1_000_000: raise ValueError('CSV must be smaller than 1 MB.')
        text = raw.decode('utf-8-sig')
        reader = csv.DictReader(io.StringIO(text, newline=''), strict=True)
        fields = [x.strip().lower() for x in (reader.fieldnames or [])]
        if len(set(fields)) != len(fields): raise ValueError('Duplicate CSV headers.')
        missing = required - set(fields)
        if missing: raise ValueError('Missing columns: ' + ', '.join(sorted(missing)))
        reader.fieldnames = fields
        out = []
        for row in reader:
            if None in row or any(v is None for v in row.values()): raise ValueError(f'Incomplete row {reader.line_num}.')
            if not any(v.strip() for v in row.values()): continue
            out.append({k:v.strip() for k,v in row.items()})
            if len(out)>5000: raise ValueError('Maximum 5,000 rows.')
        if not out: raise ValueError('CSV has no data rows.')
        return out
    except (TypeError, UnicodeError, csv.Error) as e:
        raise ValueError('Choose a valid UTF-8 CSV file.') from e

def integer(s, name, low, high):
    if not re.fullmatch(r'\d+', str(s)): raise ValueError(f'Invalid {name}: {s!r}.')
    n=int(s)
    if not low <= n <= high: raise ValueError(f'{name} must be between {low} and {high}.')
    return n

def dependencies(s):
    items=[x for x in re.split(r'[|;,\s]+',s.strip()) if x]
    if any(not re.fullmatch(r'\d+(?:CH)?',x) for x in items): raise ValueError('Invalid prerequisite/corequisite code.')
    return list(dict.fromkeys(items))

def catalog(encoded):
    items=records(encoded, {'code','name','credits','prerequisites','difficulty'})
    result=[]; seen=set()
    for r in items:
        code=r['code']
        if not re.fullmatch(r'\d+',code) or code in seen or not r['name']: raise ValueError(f'Invalid or duplicate catalog course: {code}.')
        seen.add(code)
        result.append(dict(code=code,name=repair_name(r['name']),credits=integer(r['credits'],'credits',0,30),difficulty=integer(r['difficulty'],'difficulty',1,5),prerequisites=dependencies(r['prerequisites']),corequisites=dependencies(r.get('corequisites','')),category=r.get('category') or None))
    missing={x for c in result for x in c['prerequisites']+c['corequisites'] if x not in seen and not re.fullmatch(r'\d+CH',x)}
    if missing: raise ValueError('Missing catalog dependencies: '+', '.join(sorted(missing)[:10]))
    return result

def time(s):
    if not re.fullmatch(r'(?:[01]\d|2[0-3]):[0-5]\d',s): raise ValueError(f'Invalid time: {s}.')
    return s

def timetable(encoded):
    items=records(encoded, {'term','code','section','days','start','end'})
    result=[];seen=set();terms=set()
    for r in items:
        key=(r['term'],r['code'],r['section'])
        if not r['term'] or not re.fullmatch(r'\d+',r['code']) or not r['section'] or key in seen: raise ValueError(f'Invalid or duplicate timetable section: {key}.')
        seen.add(key);terms.add(r['term'])
        days=r['days'].split('|') if r['days'] else []
        if days and (any(x not in DAYS for x in days) or len(set(days))!=len(days)): raise ValueError(f'Invalid meeting days: {r["days"]}.')
        start,end=r['start'],r['end']
        if days or start or end:
            if not days or not start or not end or time(start)>=time(end): raise ValueError(f'Invalid meeting time for {r["code"]}.')
        result.append(dict(term=r['term'],code=r['code'],section=r['section'],days=days,start=start or None,end=end or None,seats=integer(r['seats'],'seats',0,100000) if r.get('seats') else None,credits=integer(r['credits'],'credits',0,30) if r.get('credits') else None))
    if len(terms)!=1: raise ValueError('Upload a timetable for exactly one term.')
    return result

def combine(current, catalog_csv=None, timetable_csv=None):
    courses=catalog(catalog_csv) if catalog_csv else current['courses']
    sections=timetable(timetable_csv) if timetable_csv else current['sections']
    term=sections[0]['term'] if sections else current['term']
    lookup={c['code']: c for c in courses}
    matching=[];skipped=0
    for section in sections:
        c=lookup.get(section['code'])
        if not c: skipped+=1;continue
        if section.get('credits') not in (None,c['credits']): raise ValueError('Catalog/timetable credits differ for '+section['code'])
        matching.append({**section,'credits':c['credits']})
    if not matching: raise ValueError('No matching timetable sections. Select the matching catalog and timetable.')
    return {'term':term,'courses':courses,'sections':matching},skipped
