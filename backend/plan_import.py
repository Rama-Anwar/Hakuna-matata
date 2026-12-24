"""In-memory, catalog-grounded study-plan extraction (including Arabic PDF tables)."""
import re
import unicodedata
import pymupdf as fitz

DIGITS = str.maketrans('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', '01234567890123456789')
ARABIC_GRADES = {'أ':'A','ا':'A','ب':'B','ج':'C','د':'D','ه':'F','هـ':'F'}
SCALE = {'A','A-','B+','B','B-','C+','C','C-','D+','D','F','W','I','P','IP','EX'}

def normalize(text):
    return unicodedata.normalize('NFKC', text).translate(DIGITS)

def grade_token(text):
    text=normalize(text).strip().replace('ـ','')
    if 'تدرس' in text:
        return (None,'In progress / ambiguous') if '/' in text else ('IP','In progress (IP)')
    if 'معفى' in text or 'معفي' in text: return 'EX','Exempt (EX)'
    if text in ('منسحب','انسحاب'): return 'W','Withdrawn (W)'
    if text in ('غير مكتمل','ناقص'): return 'I','Incomplete (I)'
    if text in SCALE: return text,text
    m=re.fullmatch(r'([+-]?)([أابجده])([+-]?)',text)
    if m:
        g=ARABIC_GRADES[m[2]]+(m[1] or m[3])
        return (g,g) if g in SCALE else (None,g+' (not in guide scale)')
    if text=='A+': return None,'A+ (not in guide scale)'
    return None,None

def code_for(raw,known):
    val=normalize(raw)
    if val in known: return val
    # Many Arabic PDFs expose Arabic-Indic numbers in visual RTL order.
    if re.fullmatch(r'\d{8,}',val) and any(c in raw for c in '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹') and val[::-1] in known:
        return val[::-1]
    return None

def read_document(raw, ext, ocr):
    if ext!='pdf': return [],ocr(raw)
    pages=[];texts=[]
    with fitz.open(stream=raw,filetype='pdf') as doc:
        if len(doc)>8: raise ValueError('At most 8 PDF pages.')
        if len(doc)<1: raise ValueError('PDF contains no pages.')
        for p in doc:
            txt=p.get_text()
            if not re.search(r'\d{8,}',txt):
                texts.append(ocr(p.get_pixmap(matrix=fitz.Matrix(2,2)).tobytes('png')))
            else:
                texts.append(txt)
                pages.append((p.rect.width,p.rect.height,p.get_text('words')))
    return pages,'\n'.join(texts)

def arabic_table(pages,known):
    anchors=[]
    for width,height,words in pages:
        for w in words:
            code=code_for(w[4],known)
            x=w[0]/width
            # The two code columns of the Arabic plan layout. Equivalent-course
            # annotations sit in the middle of each column, not at the anchors.
            if code and re.search('[٠-٩۰-۹]',w[4]) and (0.43<=x<=0.55 or 0.85<=x<=0.98):
                anchors.append((width,height,words,w,code))
    if len(anchors)<3: return None
    rows=[];unattempted=0
    for width,height,words,w,code in anchors:
        y=(w[1]+w[3])/2; x=w[0]
        tokens=[v for v in words if abs((v[1]+v[3])/2-y)<height*0.0045 and x-width*.35<=v[0]<=x-width*.243]
        values=[]
        for v in tokens:
            value=normalize(v[4]).strip()
            if not value or re.fullmatch(r'[\d\s]+',value): continue
            values.append(value)
        grade,source=None,None
        normalized=' '.join(values)
        if 'تدرس/' in normalized: grade,source=None,'Ambiguous in-progress / grade'
        elif 'معفى' in normalized or 'معفي' in normalized: grade,source='EX','Exempt (EX)'
        else:
            candidates=[grade_token(v) for v in values]
            candidates=[c for c in candidates if c[1] is not None]
            if len(candidates)==1: grade,source=candidates[0]
            elif len(candidates)>1: source='Multiple grade markings'
        if source is None:
            if not values: unattempted+=1; continue
            # Unknown symbols in the grade cell must be reviewed rather than guessed.
            source='Unrecognized grade marking'
        rows.append({'code':code,'grade':grade,'sourceGrade':source,'needsReview':True})
    return rows, len(anchors), unattempted

def linear(text,known):
    # Match complete numeric tokens, never names/IDs outside the supplied catalog.
    matches=[]
    for m in re.finditer(r'(?<!\d)\d{4,}(?!\d)',text):
        code=code_for(m.group(),known)
        if code: matches.append((m,code))
    rows=[]
    for i,(m,code) in enumerate(matches):
        chunk=normalize(text[m.end():matches[i+1][0].start() if i+1<len(matches) else len(text)][:180])
        grades=re.findall(r'(?<![A-Za-z])(?:A[+-]?|B[+-]?|C[+-]?|D\+?|F|W|IP|I|P|EX)(?![A-Za-z+\-])',chunk)
        grade,source=grade_token(grades[0]) if len(grades)==1 else (None,None)
        rows.append({'code':code,'grade':grade,'sourceGrade':source or 'Review grade','needsReview':True})
    return rows,len(matches),0

def extract_candidates(raw,ext,datasets,preferred,ocr):
    pages,text=read_document(raw,ext,ocr)
    candidates={}
    for key,data in datasets.items():
        known={c['code'] for c in data['courses']}
        candidates[key]=arabic_table(pages,known) or linear(text,known)
    key=max(candidates,key=lambda k:(candidates[k][1],k==preferred))
    rows,matched,unattempted=candidates[key]
    return key,rows[:300],matched,unattempted
