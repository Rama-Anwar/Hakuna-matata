"""Local-only Masar gateway. No Firebase Admin key or Storage required."""
import base64, hashlib, hmac, io, json, os, re, secrets, subprocess, time, unicodedata
from pathlib import Path
import httpx, jwt
import pymupdf as fitz
from PIL import Image
from cryptography import x509
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Request, Depends
from fastapi.responses import JSONResponse
from backend.web_entry import mount_website
from backend import admin_data
from fastapi.middleware.cors import CORSMiddleware

ROOT=Path(__file__).resolve().parent
load_dotenv(ROOT/'.env')
PROJECT=os.getenv('FIREBASE_PROJECT_ID','hakuna-matata-b7a27')
WEB_KEY=os.getenv('FIREBASE_WEB_API_KEY','AIzaSyB_VsMXNoXndjl4Z7mUV-6x8glstKn2qwA')
N8N=os.getenv('MASAR_N8N_BASE','https://n8n-team.nuqta-ai.tech/webhook').rstrip('/')
KEY=os.getenv('MASAR_N8N_KEY','')
SECRET=os.getenv('MASAR_STATE_SECRET','')
DB=f'https://firestore.googleapis.com/v1/projects/{PROJECT}/databases/(default)/documents'
DATA={k:json.loads((ROOT/'data'/f'{k}.json').read_text(encoding='utf-8')) for k in ['primary','alternate']}
BASE_DATA=DATA.copy()
POINTS={'A':4,'A-':3.7,'B+':3.3,'B':3,'B-':2.7,'C+':2.3,'C':2,'C-':1.7,'D+':1.3,'D':1,'F':0}
GRADES=set(POINTS)|{'W','I','P','IP','EX'}
app=FastAPI(title='Masar local API',docs_url=None,redoc_url=None)
app.add_middleware(CORSMiddleware,allow_origins=['http://localhost:8000','http://127.0.0.1:8000'],allow_methods=['GET','POST'],allow_headers=['Authorization','Content-Type'])
certs={}; cert_exp=0
def fail(code,msg): raise HTTPException(code,msg)
@app.exception_handler(HTTPException)
async def error(req,e): return JSONResponse({'message':e.detail},status_code=e.status_code)
@app.middleware('http')
async def size_limit(request,call_next):
    if request.method=='POST':
        try: 
            if int(request.headers.get('content-length','0'))>12_000_000: return JSONResponse({'message':'File too large'},413)
        except ValueError: return JSONResponse({'message':'Invalid request'},400)
    return await call_next(request)
def auth(request:Request):
    global certs,cert_exp
    token=request.headers.get('authorization','').removeprefix('Bearer ')
    if not token: fail(401,'Sign in first.')
    try:
        header=jwt.get_unverified_header(token)
        if header.get('alg')!='RS256': raise ValueError()
        if time.time()>cert_exp or header.get('kid') not in certs:
            r=httpx.get('https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com',timeout=10);r.raise_for_status()
            certs=r.json();cert_exp=time.time()+min(3600,int(re.search(r'max-age=(\d+)',r.headers.get('cache-control','max-age=300')).group(1)))
        public=x509.load_pem_x509_certificate(certs[header['kid']].encode()).public_key()
        claims=jwt.decode(token,public,algorithms=['RS256'],audience=PROJECT,issuer=f'https://securetoken.google.com/{PROJECT}',options={'require':['exp','iat','sub','auth_time']})
        if not claims['sub'] or len(claims['sub'])>128 or '/' in claims['sub'] or claims['auth_time']>time.time()+60: raise ValueError()
        return claims['sub'],token
    except Exception: fail(401,'Firebase session could not be verified. Sign in again.')
def dataset(p,user):
    k=p.get('dataset','primary')
    if k not in BASE_DATA: fail(400,'Unknown dataset.')
    r=fs(user,'GET',f'masar_catalogs/{k}')
    if r.status_code==200:
        try:
            value=json.loads(r.json()['fields']['payload']['stringValue'])
            if not isinstance(value,dict) or not isinstance(value['courses'],list) or not isinstance(value['sections'],list) or not isinstance(value['term'],str): raise ValueError()
            DATA[k]=value
        except (KeyError,TypeError,ValueError): fail(503,'Published academic data is invalid. Ask an admin to re-upload.')
    elif r.status_code in (403,404): DATA[k]=BASE_DATA[k]
    else: fail(503,'Could not load the published academic dataset.')
    return k
def is_admin(user):
    r=fs(user,'GET',f'masar_admins/{user[0]}')
    if r.status_code in (403,404): return False
    if r.status_code != 200: fail(503,'Could not verify Firebase account role.')
    return r.json().get('fields',{}).get('active',{}).get('booleanValue') is True
def admin_required(user=Depends(auth)):
    if not is_admin(user): fail(403,'Administrator account required.')
    return user
@app.post('/api/admin/validate')
def admin_validate(p:dict,user=Depends(admin_required)):
    try:
        kind=p.get('kind')
        if kind not in ('catalog','timetable'): fail(400,'Unknown CSV type.')
        items=(admin_data.catalog if kind=='catalog' else admin_data.timetable)(p.get('csvBase64'))
        return {'rows':len(items)}
    except (ValueError,TypeError) as e: fail(400,str(e))
@app.post('/api/admin/save')
def admin_save(p:dict,user=Depends(admin_required)):
    k=dataset(p,user)
    if not p.get('catalogBase64') and not p.get('timetableBase64'): fail(400,'Upload at least one CSV first.')
    try: value,skipped=admin_data.combine(DATA[k],p.get('catalogBase64'),p.get('timetableBase64'))
    except (ValueError,TypeError) as e: fail(400,str(e))
    raw=json.dumps(value,ensure_ascii=False,separators=(',',':'))
    if len(raw.encode('utf-8'))>700000: fail(413,'Normalized dataset exceeds the Firestore document limit.')
    r=fs(user,'PATCH',f'masar_catalogs/{k}',json={'fields':{'payload':{'stringValue':raw}}})
    if r.status_code not in (200,201): fail(403 if r.status_code==403 else 503,'Could not save dataset in Firestore. Check admin role and rules.')
    DATA[k]=value
    return {'courses':len(value['courses']),'sections':len(value['sections']),'skipped':skipped,'term':value['term']}

def path(user,k): return f'masar_students/{user[0]}/records/{k}'
def signature(p,s):
    if len(SECRET)<32: fail(503,'Set MASAR_STATE_SECRET in backend/.env first.')
    return hmac.new(SECRET.encode(),(p+'\n'+s).encode(),hashlib.sha256).hexdigest()
def fs(user,method,p,**kwargs):
    try: return httpx.request(method,DB+'/'+p,headers={'Authorization':'Bearer '+user[1]},timeout=15,**kwargs)
    except (httpx.HTTPError,ImportError): fail(502,'Firestore is unreachable.')
def read(user,k):
    p=path(user,k);r=fs(user,'GET',p)
    if r.status_code==404:return {},None
    if r.status_code!=200:fail(503,'Firestore access failed. Check published rules.')
    j=r.json();f=j['fields'];s=f['payload']['stringValue']
    if not hmac.compare_digest(signature(p,s),f.get('signature',{}).get('stringValue','')): fail(409,'Record integrity check failed. Delete the invalid record in Firebase Console or restore its original local secret.')
    return json.loads(s),j['updateTime']
def write(user,k,state,version):
    p=path(user,k);s=json.dumps(state,ensure_ascii=False,separators=(',',':'))
    if len(s.encode())>700000:fail(413,'Record too large.')
    r=fs(user,'PATCH',p,params={'currentDocument.updateTime':version} if version else {'currentDocument.exists':'false'},json={'fields':{'payload':{'stringValue':s},'signature':{'stringValue':signature(p,s)}}})
    if r.status_code not in (200,201):fail(409 if r.status_code in (409,412) else 503,'Firestore save failed; reload and try again.')
def snapshot(k,state):
    return {**DATA[k],'confirmed':state.get('confirmed',False),'attempts':state.get('attempts',[]),'gpa':state.get('gpa'),'completedCredits':state.get('completedCredits',0),'gpaCountedCredits':state.get('gpaCountedCredits'),'gpaQualityPoints':state.get('gpaQualityPoints'),'overloadApproved':False,'graduationExceptionVerified':False}
def compute(k,attempts):
    codes={c['code']:c['credits'] for c in DATA[k]['courses']}
    if not isinstance(attempts,list) or not 1<=len(attempts)<=300:fail(400,'Add course attempts and review them in chronological order.')
    clean=[];latest={}
    for a in attempts:
        if not isinstance(a,dict) or a.get('code') not in codes or a.get('grade') not in GRADES:fail(400,'Resolve all course codes and grades before confirming.')
        code,g=a['code'],a['grade'];clean.append({'code':code,'grade':g});latest[code]=g
    # Repeated courses and administrative statuses require reconciliation; GPA-base only when unambiguous.
    if len(latest)!=len(clean) or any(g in {'W','I','IP','EX','P'} for g in latest.values()):
        fail(400,'Repeated or administrative-status attempts need official reconciliation. The hackathon gateway supports unambiguous graded records only.')
    hours=sum(codes[c] for c,g in latest.items() if g in POINTS)
    points=sum(codes[c]*POINTS[g] for c,g in latest.items() if g in POINTS)
    if not hours:fail(400,'No GPA-counted credits found.')
    return {'confirmed':True,'attempts':clean,'gpa':round(points/hours,2),'gpaQualityPoints':round(points,2),'gpaCountedCredits':hours,'completedCredits':sum(codes[c] for c,g in latest.items() if g in POINTS and POINTS[g]>=1),'saved':[]}
def n8n(endpoint,payload):
    if not KEY:fail(503,'Set MASAR_N8N_KEY in backend/.env to match the existing n8n Header Auth credential.')
    try:
        r=httpx.post(N8N+'/'+endpoint,headers={'X-Masar-Internal-Key':KEY},json=payload,timeout=75)
        if r.status_code in (401,403): fail(502,'n8n rejected the internal webhook credential.')
        r.raise_for_status();j=r.json()
        if isinstance(j,list) and len(j)==1:j=j[0]
        if not isinstance(j,dict) or not isinstance(j.get('ok'),bool):raise ValueError()
        return j
    except (httpx.HTTPError,ValueError,ImportError):fail(502,'n8n returned an unavailable or invalid response.')
def engine(payload):
    try:return json.loads(subprocess.run(['node',str(ROOT/'engine.cjs')],input=json.dumps(payload),text=True,encoding="utf-8",capture_output=True,check=True,timeout=12).stdout)
    except Exception:fail(502,'Local academic validation failed. Install Node.js 20+.')
def sanitize(message,k):
    # Allow only academic vocabulary and known catalog words; reject rather than leak unknown tokens.
    if not isinstance(message,str) or not message.strip() or len(message)>1000:fail(400,'Enter a short academic question.')
    if re.search(r'[@/\\]|https?|\b\d{5,}\b',message,re.I):
        known={c['code'] for c in DATA[k]['courses']}
        if '@' in message or '/' in message or '\\' in message or re.search('https?',message,re.I) or any(n not in known for n in re.findall(r'\b\d{5,}\b',message)):fail(400,'Remove links, emails, phone and student numbers before asking.')
    # Unknown words could contain names or other identifiers; reject rather than forward.
    def tokens(t): return set(re.findall(r"[\w]+",unicodedata.normalize('NFKC',t).lower(),re.UNICODE))
    vocabulary=tokens("i me my we our you your can could should would what if how when where why is are was were do does did have has had a an the and or with without for in on at to from of by about not no yes please want need like help explain tell show find get take taking register registration registered course courses class classes lecture lectures lab labs tutorial timetable schedule schedules semester term summer fall spring credit credits hour hours study plan academic guide rule rules regulation regulations article articles gpa average grade grades major degree university graduate graduation prerequisite prerequisites corequisite corequisites required optional elective electives eligible eligibility blocked conditional offered seats seat availability available unavailable full maximum minimum max min load overload probation fail failed failing pass passed passing retake repeat repeated withdraw withdrawal incomplete conflict clash overlap compact balanced easy difficult hard difficulty morning afternoon evening early late start end free day days sunday monday tuesday wednesday thursday friday saturday sun mon tue wed thu fri sat avoid prefer preference preferences priority progress gaps gap between after before until only exactly around under above least most change replace postpone simulation projection calculate expected impact unlock independent computer programming math mathematics english arabic data science software engineering system systems network networks operating algorithms structure structures database databases theory project training عملي نظري مساق مساقات مادة مواد ساعة ساعات تسجيل أسجل سجل اسجل بدي بدّي اريد أريد ادرس أدرس فصل الفصل الصيفي صيفي محاضرة محاضرات بدون ما مش لا نعم اذا إذا شو كيف متى ليش هل ممكن بقدر اقدر أقدر لازم افضل أفضل الخميس الاحد الأحد الاثنين الإثنين الثلاثاء الاربعاء الأربعاء الجمعة السبت فاضي فارغ صباح صباحا مساء مساءً الساعة الساعه ثمانية ثمانيه تسعة تسعه من الى إلى قبل بعد بين وانا وأنا انا أنا لي عندي علي على عن في مع بدون كل هاي هذا هذه شوفي شوف تخصص جامعة طالب طلبة معدل المعدل تراكمي نجاح ناجح رسوب راسب اعادة إعادة انسحاب جدول الجدول شروط شرط متطلبات متطلب سابقة سابق متزامن متزامنة عدد حد أدنى اقصى أقصى مسموح مشروط مرشد ارشاد إرشاد طالب ساعات معتمدة معتمد انجح أنجح ارسب أرسب الدوام يوم أيام ايام لو كان بديش وقت وقتي بقدرش اذا بتقدر إذا ممكن")
    vocabulary |= tokens(' '.join(c['name'] for c in DATA[k]['courses']))
    guide=ROOT.parent/'assets'/'guide.json'
    if guide.exists():vocabulary |= tokens(' '.join(a['title']+' '+a['quote'] for a in json.loads(guide.read_text(encoding='utf-8'))))
    known_codes={c['code'] for c in DATA[k]['courses']}
    for word in tokens(message):
        if word in vocabulary or word in known_codes or word.isdigit() and len(word)<=2:continue
        # Grade symbols and common Arabic conjunction prefixes.
        if word.upper() in GRADES or (word.startswith(('و','ب','لل')) and word[1:] in vocabulary):continue
        fail(400,'For privacy, use only academic terms and course names/codes. Remove personal details or rephrase the question.')
    return message
@app.get('/api/config')
def config():return {'firebaseProjectId':PROJECT,'firebaseApiKey':WEB_KEY,'n8nConfigured':bool(KEY)}
@app.post('/api/profile')
def profile(p:dict,user=Depends(auth)):
    k=dataset(p,user);s,_=read(user,k);return {'snapshot':snapshot(k,s),'saved':s.get('saved',[]),'advisorRequested':s.get('advisorRequested',False),'isAdmin':is_admin(user)}
@app.post('/api/plan/confirm')
def confirm(p:dict,user=Depends(auth)):
    k=dataset(p,user)
    if p.get('reviewed') is not True: fail(400,'Explicitly confirm the reviewed plan.')
    s,v=read(user,k);new=compute(k,p.get('attempts'))
    # Printed totals required for reconciliation, no invented GPA.
    try:
        if abs(float(p['reportedGpa'])-new['gpa'])>0.02 or int(p['reportedCredits'])!=new['completedCredits']:fail(400,'Calculated GPA/credits differ from your official report. Correct the course attempts before confirming.')
    except (KeyError,ValueError,TypeError):fail(400,'Enter the GPA and completed credits printed on your official plan.')
    write(user,k,new,v);return {'snapshot':snapshot(k,new),'saved':[]}
@app.post('/api/plan/delete')
def delete(p:dict,user=Depends(auth)):
    k=dataset(p,user)
    if p.get('confirmed') is not True:fail(400,'Confirm deletion.')
    r=fs(user,'DELETE',path(user,k))
    if r.status_code not in (200,204,404):fail(503,'Could not delete.')
    return {'snapshot':snapshot(k,{}),'saved':[]}
def ocr(raw):
    try:
        with Image.open(io.BytesIO(raw)) as im:
            if im.width*im.height>20_000_000:fail(413,'Image too large.')
            buf=io.BytesIO();im.convert('RGB').save(buf,format='PNG')
        langs=subprocess.run(['tesseract','--list-langs'],capture_output=True,text=True,encoding='utf-8',errors='replace',timeout=5).stdout.split()
        r=subprocess.run(['tesseract','stdin','stdout','-l','eng+ara' if 'ara' in langs else 'eng'],input=buf.getvalue(),capture_output=True,timeout=30,check=True)
        return r.stdout.decode('utf-8','replace')
    except HTTPException:raise
    except Exception:fail(422,'Image OCR needs Tesseract installed; add courses manually if extraction fails.')
def course_rows(raw,ext,k):
    if ext=='pdf':
        try:
            with fitz.open(stream=raw,filetype='pdf') as doc:
                if len(doc)>8:fail(413,'At most 8 PDF pages.')
                texts=[]
                for page in doc:
                    txt=page.get_text()
                    if len(re.findall(r'\d{8,}',txt))<1:txt=ocr(page.get_pixmap(matrix=fitz.Matrix(2,2)).tobytes('png'))
                    texts.append(txt)
                txt='\n'.join(texts)
        except HTTPException:raise
        except Exception:fail(422,'PDF could not be read.')
    else:txt=ocr(raw)
    txt=unicodedata.normalize('NFKC',txt).translate(str.maketrans('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹','01234567890123456789'))
    names={c['code']:c['name'] for c in DATA[k]['courses']}
    matches=list(re.finditer(r'(?<!\d)(?:'+'|'.join(sorted(names,key=len,reverse=True))+r')(?!\d)',txt))
    result=[]
    for i,m in enumerate(matches):
        chunk=txt[m.end():matches[i+1].start() if i+1<len(matches) else len(txt)][:180]
        grades=re.findall(r'(?<![A-Za-z])(?:A-|B[+-]?|C[+-]?|D\+?|A|F|W|IP|I|P|EX)(?![A-Za-z+\-])',chunk)
        grade=grades[0] if len(grades)==1 else None
        result.append({'code':m.group(),'grade':grade})
    return result[:300],names
@app.post('/api/plan/extract')
def extract(p:dict,user=Depends(auth)):
    k=dataset(p,user)
    if p.get('extension') not in ('pdf','png','jpg','jpeg','webp'):fail(400,'Unsupported file.')
    try:raw=base64.b64decode(p.get('fileBase64',''),validate=True)
    except Exception:fail(400,'Invalid file.')
    if len(raw)>8_000_000:fail(413,'At most 8 MB.')
    rows,names=course_rows(raw,p['extension'],k)
    if not rows:return {'rows':[],'message':'No known course codes found. Add courses manually or select the other dataset.'}
    # Only canonical catalog names/codes and candidate grades leave the local gateway.
    result=n8n('masar-plan-draft',{'anonymized':True,'lines':[f"{a['code']} {names[a['code']]} {a['grade'] or '?'}" for a in rows],'catalogCodes':list(names)})
    # AI validates OCR candidates, but cannot introduce a code/grade not present in the local source.
    verified=result.get('ok') is True and result.get('kind')=='study_plan_draft' and isinstance(result.get('rows'),list)
    result_rows=result.get('rows',[]) if verified else []
    unresolved=0
    for i,a in enumerate(rows):
        candidates=[r for r in result_rows if isinstance(r,dict) and type(r.get('line')) is int and r['line']==i]
        match=candidates[0] if len(candidates)==1 else {}
        if not match or match.get('code')!=a['code'] or match.get('grade')!=a['grade'] or match.get('warnings'):
            a['grade']=None
            a['needsReview']=True
        if a['grade'] is None:unresolved+=1
    return {'rows':rows,'aiDraftVerified':verified,'message':f"AI cross-check complete: {len(rows)} detected rows, {unresolved} need grade review. Review every row and add any missing courses; OCR can miss entries." if verified else 'The AI draft could not be verified. All detected rows require manual grade review.'}
@app.post('/api/agent')
def agent(p:dict,user=Depends(auth)):
    k=dataset(p,user);s,v=read(user,k);snap=snapshot(k,s)
    op=p.get('operation','chat')
    if op not in ['chat','eligibility','generate_schedule','what_if','gpa_simulation']:fail(400,'Invalid operation.')
    if op!='chat' and not snap['confirmed']:fail(400,'Confirm your study plan first.')
    payload={'anonymized':True,'operation':op,'language':'ar' if p.get('language')=='ar' else 'en','message':sanitize(p.get('message',''),k) if op=='chat' else 'Check course eligibility','snapshot':snap if snap['confirmed'] else None}
    if op=='generate_schedule':
        pref=p.get('confirmedPreferences')
        if not isinstance(pref,dict):fail(400,'Confirm schedule preferences first.')
        c=pref.get('conditions',{});f=pref.get('preferences',{})
        # Explicit allowlist: never pass arbitrary nested properties to n8n.
        if type(c.get('targetCredits')) is not int or not 1<=c['targetCredits']<=18:fail(400,'Select a permitted credit target, at most 18 credits.')
        def ls(d,key,allowed):
            vals=d.get(key,[])
            if not isinstance(vals,list) or any(x not in allowed for x in vals):fail(400,'Invalid schedule preference.')
            return vals
        codes={a['code'] for a in snap['courses']};days={'Sun','Mon','Tue','Wed','Thu','Fri','Sat'};times={f'{h:02}:{m:02}' for h in range(24) for m in range(60)}
        c2={'targetCredits':c['targetCredits'],'excludedDays':ls(c,'excludedDays',days),'requiredCourses':ls(c,'requiredCourses',codes),'excludedCourses':ls(c,'excludedCourses',codes),'excludedStartTimes':ls(c,'excludedStartTimes',times)}
        for key in ('earliestStart','latestEnd'):
            if c.get(key) is not None and c[key] not in times:fail(400,'Invalid time.')
            c2[key]=c.get(key)
        if c.get('maxDailyMinutes') is not None and (type(c['maxDailyMinutes']) is not int or not 1<=c['maxDailyMinutes']<=1440):fail(400,'Invalid duration.')
        c2['maxDailyMinutes']=c.get('maxDailyMinutes')
        pref={'conditions':c2,'preferences':{'freeDays':ls(f,'freeDays',days),**{x:f.get(x) is True for x in ['compact','minimizeGaps','balanced','prioritizeProgress']}}}
        payload.update(message='Generate my confirmed schedule',confirmedPreferences=pref)
    elif op in ('what_if','gpa_simulation'):
        code=p.get('courseCode');grade=p.get('grade');scenario=p.get('scenario')
        if code not in {a['code'] for a in snap['courses']}:fail(400,'Select a known course.')
        if op=='what_if' and scenario not in {'fail','pass','postpone'}:fail(400,'Invalid scenario.')
        if op=='gpa_simulation' and grade not in POINTS:fail(400,'Invalid grade.')
        payload['message']=f'What happens if I {scenario} course {code}?' if op=='what_if' else f'Project GPA with grade {grade} in course {code}'
    result=n8n('masar-agent',payload)
    if result.get('ok') and op=='generate_schedule':
        result=engine({'op':'validate','snapshot':snap,'preferences':pref,'result':result})
        if not result.get('ok'):fail(502,'AI schedule failed independent registration validation.')
        run=secrets.token_hex(12);result['runId']=run;s['run']={'id':run,'result':result,'dataHash':hashlib.sha256(json.dumps(DATA[k],sort_keys=True).encode()).hexdigest()};write(user,k,s,v)
    elif result.get('ok') and op in ('eligibility','what_if','gpa_simulation'):
        checked=engine({'op':op,'snapshot':snap,'code':p.get('courseCode'),'scenario':p.get('scenario'),'grade':p.get('grade')})
        result={**checked,'sources':result.get('sources',[]),'language':payload['language']}
    return result
@app.post('/api/schedules/save')
def save(p:dict,user=Depends(auth)):
    k=dataset(p,user);s,v=read(user,k);run=s.get('run',{});i=p.get('index')
    result=run.get('result',{});opts=result.get('schedules',[])
    if p.get('runId')!=run.get('id') or run.get('dataHash')!=hashlib.sha256(json.dumps(DATA[k],sort_keys=True).encode()).hexdigest() or type(i) is not int or not 0<=i<len(opts):fail(409,'Generate a fresh schedule.')
    if result.get('exact') is not True and p.get('acceptAlternative') is not True:fail(400,'Accept the alternative explicitly.')
    saved=s.get('saved',[]);saved.append(opts[i]);s['saved']=saved[-10:];write(user,k,s,v);return {'saved':s['saved']}
@app.post('/api/advisor/request')
def advisor(p:dict,user=Depends(auth)):
    k=dataset(p,user);s,v=read(user,k)
    if not s.get('saved'):fail(400,'Save a schedule first.')
    s['advisorRequested']=True;write(user,k,s,v);return {'advisorRequested':True,'message':'Review draft saved privately; no advisor contacted.'}
mount_website(app, ROOT.parent / 'dist')
