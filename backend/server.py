"""Local-only Masar gateway. No Firebase Admin key or Storage required."""
import base64, datetime, hashlib, hmac, io, json, os, secrets, subprocess, time
from pathlib import Path
import httpx
import pymupdf as fitz
from PIL import Image
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Request, Depends
from fastapi.responses import JSONResponse
from backend.web_entry import mount_website
from backend import admin_data, plan_import, firebase_auth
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
DATA={k:admin_data.repair_dataset(v) for k,v in DATA.items()}
BASE_DATA=DATA.copy()
POINTS={'A':4,'A-':3.7,'B+':3.3,'B':3,'B-':2.7,'C+':2.3,'C':2,'C-':1.7,'D+':1.3,'D':1,'F':0}
GRADES=set(POINTS)|{'W','I','P','IP','EX'}
app=FastAPI(title='Masar local API',docs_url=None,redoc_url=None)
app.add_middleware(CORSMiddleware,allow_origins=['http://localhost:8000','http://127.0.0.1:8000'],allow_methods=['GET','POST'],allow_headers=['Authorization','Content-Type'])
def fail(code,msg): raise HTTPException(code,msg)
@app.exception_handler(HTTPException)
async def error(req,e): return JSONResponse({'message':e.detail},status_code=e.status_code)
@app.middleware('http')
async def size_limit(request,call_next):
    if request.method=='POST':
        try: 
            if int(request.headers.get('content-length','0'))>12_000_000: return JSONResponse({'message':'File too large'},413)
        except ValueError: return JSONResponse({'message':'Invalid request'},400)
    response = await call_next(request)
    if response.headers.get('content-type', '').split(';')[0] == 'application/json':
        response.headers['content-type'] = 'application/json; charset=utf-8'
    return response
def auth(request:Request):
    authorization=request.headers.get('authorization','')
    if not authorization.startswith('Bearer '): fail(401,'Sign in first.')
    token=authorization[7:]
    if not token: fail(401,'Sign in first.')
    try:
        return firebase_auth.verifier.verify(token, PROJECT),token
    except firebase_auth.AuthError as exc:
        # Log a safe diagnostic category only, never an ID token or password.
        firebase_auth.logger.warning("Firebase verification failed: %s",exc.reason)
        fail(exc.status,str(exc))
def dataset(p,user):
    k=p.get('dataset','primary')
    if k not in BASE_DATA: fail(400,'Unknown dataset.')
    r=fs(user,'GET',f'masar_catalogs/{k}')
    if r.status_code==200:
        try:
            value=json.loads(r.json()['fields']['payload']['stringValue'])
            if not isinstance(value,dict) or not isinstance(value['courses'],list) or not isinstance(value['sections'],list) or not isinstance(value['term'],str): raise ValueError()
            DATA[k]=admin_data.repair_dataset(value)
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
    try: return firebase_auth.google_request(method,DB+'/'+p,headers={'Authorization':'Bearer '+user[1]},timeout=20,**kwargs)
    except (httpx.HTTPError,ImportError,OSError): fail(502,'Firestore is unreachable. Check the internet connection and HTTPS certificate settings.')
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
    # Latest reviewed attempt per course; official totals reconcile administrative statuses.
    hours=sum(codes[c] for c,g in latest.items() if g in POINTS)
    points=sum(codes[c]*POINTS[g] for c,g in latest.items() if g in POINTS)
    return {'confirmed':True,'attempts':clean,'gpa':round(points/hours,2) if hours else None,'gpaQualityPoints':round(points,2),'gpaCountedCredits':hours,'completedCredits':sum(codes[c] for c,g in latest.items() if g in POINTS and POINTS[g]>=1),'saved':[]}
def n8n(endpoint,payload,timeout=75):
    if not KEY:fail(503,'Set MASAR_N8N_KEY in backend/.env to match the existing n8n Header Auth credential.')
    try:
        r=httpx.post(N8N+'/'+endpoint,headers={'X-Masar-Internal-Key':KEY},json=payload,timeout=timeout)
        if r.status_code in (401,403): fail(502,'n8n rejected the internal webhook credential.')
        r.raise_for_status();j=r.json()
        if isinstance(j,list) and len(j)==1:j=j[0]
        if not isinstance(j,dict) or not isinstance(j.get('ok'),bool):raise ValueError()
        return j
    except (httpx.HTTPError,ValueError,ImportError):fail(502,'n8n returned an unavailable or invalid response.')
def engine(payload):
    try:return json.loads(subprocess.run(['node',str(ROOT/'engine.cjs')],input=json.dumps(payload),text=True,encoding="utf-8",capture_output=True,check=True,timeout=12).stdout)
    except Exception:fail(502,'Local academic validation failed. Install Node.js 20+.')
def validate_message(message):
    # Validate request shape and size only; accept natural-language text as entered.
    if not isinstance(message,str) or not message.strip() or len(message)>1000:
        fail(400,'Enter a question of up to 1000 characters.')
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
    # Student-reviewed printed totals are authoritative; do not invent GPA-base credits.
    try:
        gpa=float(p['reportedGpa']); credits=int(p['reportedCredits'])
        if not 0 <= gpa <= 4 or not 0 <= credits <= 500 or float(p['reportedCredits']) != credits: raise ValueError()
    except (KeyError,ValueError,TypeError,OverflowError):fail(400,'Enter the GPA and completed credits printed on your official plan.')
    if new['gpa'] is None or abs(gpa-new['gpa'])>0.02 or credits!=new['completedCredits']:
        new['gpaCountedCredits']=None; new['gpaQualityPoints']=None
    new['gpa']=gpa; new['completedCredits']=credits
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
@app.post('/api/plan/extract')
def extract(p:dict,user=Depends(auth)):
    k=dataset(p,user)
    if p.get('extension') not in ('pdf','png','jpg','jpeg','webp'):fail(400,'Unsupported file.')
    try:raw=base64.b64decode(p.get('fileBase64',''),validate=True)
    except Exception:fail(400,'Invalid file.')
    if len(raw)>8_000_000:fail(413,'At most 8 MB.')
    # Load both active catalogs so a report can select its matching dataset.
    for other in BASE_DATA:
        if other!=k: dataset({'dataset':other},user)
    try:
        matched,rows,known_count,unattempted=plan_import.extract_candidates(raw,p['extension'],DATA,k,ocr)
    except HTTPException: raise
    except (ValueError,RuntimeError,TypeError): fail(422,'The report could not be read. Choose a valid PDF or supported image.')
    if not rows:return {'rows':[],'dataset':matched,'message':'No attempted courses could be read. Check the selected report or add courses manually.'}
    names={c['code']:c['name'] for c in DATA[matched]['courses']}
    # Only canonical catalog names/codes and candidate grades leave the local gateway.
    # Local extraction remains usable if the AI service is not configured or is unavailable.
    try:
        result=n8n('masar-plan-draft',{'anonymized':True,'lines':[f"{a['code']} {names[a['code']]} {a['grade'] or '?'}" for a in rows],'catalogCodes':list(names)},timeout=25)
    except HTTPException:
        result={}
    verified=result.get('ok') is True and result.get('kind')=='study_plan_draft' and isinstance(result.get('rows'),list)
    result_rows=result.get('rows',[]) if verified else []
    for i,a in enumerate(rows):
        if verified:
            candidates=[r for r in result_rows if isinstance(r,dict) and type(r.get('line')) is int and r['line']==i]
            match=candidates[0] if len(candidates)==1 else {}
            if not match or match.get('code')!=a['code'] or match.get('grade')!=a['grade'] or match.get('warnings'):
                a['grade']=None
        a['needsReview']=True
    unresolved=sum(a['grade'] is None for a in rows)
    message=f"{len(rows)} attempted courses extracted; {unattempted} blank/unattempted rows excluded. {unresolved} grades need manual resolution."
    if matched!=k:message+=f" Matched the {matched} dataset."
    message+=' AI cross-check complete; review every row.' if verified else ' AI cross-check unavailable; local candidates are retained for manual review.'
    return {'rows':rows,'dataset':matched,'matchedCodes':known_count,'unattempted':unattempted,'aiDraftVerified':verified,'message':message}
@app.post('/api/agent')
def agent(p:dict,user=Depends(auth)):
    k=dataset(p,user);s,v=read(user,k);snap=snapshot(k,s)
    op=p.get('operation','chat')
    if op not in ['chat','eligibility','generate_schedule','what_if','gpa_simulation']:fail(400,'Invalid operation.')
    if op!='chat' and not snap['confirmed']:fail(400,'Confirm your study plan first.')
    payload={'anonymized':True,'operation':op,'language':'ar' if p.get('language')=='ar' else 'en','message':validate_message(p.get('message','')) if op=='chat' else 'Check course eligibility','snapshot':snap if snap['confirmed'] else None}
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
    if op=='gpa_simulation':
        # Run deterministic GPA arithmetic locally, including reviewed records
        # whose exact GPA denominator is unavailable.
        estimated=snap['gpaCountedCredits'] is None or snap['gpaQualityPoints'] is None
        if estimated:
            hours=snap['completedCredits']
            if not hours or snap['gpa'] is None: fail(400,'Enter official GPA and credits before projecting.')
            snap={**snap,'gpaCountedCredits':hours,'gpaQualityPoints':snap['gpa']*hours}
        result=engine({'op':op,'snapshot':snap,'code':code,'grade':grade})
        if result.get('ok') and estimated:
            result.update(estimatedBase=True,note='Approximate projection: uses official completed credits as a proxy for GPA-counted credits and rounded official GPA. Actual GPA may differ.')
        return result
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
    saved=s.get('saved',[])
    if not saved:fail(400,'Save a schedule first.')
    request_id=f"{user[0]}_{k}"
    submitted=datetime.datetime.now(datetime.timezone.utc).isoformat()
    request_data={'studentRef':user[0][-6:],'dataset':k,'schedule':saved[-1],'status':'pending','submittedAt':submitted}
    r=fs(user,'PATCH',f'masar_advisor_requests/{request_id}',json={'fields':{'ownerUid':{'stringValue':user[0]},'payload':{'stringValue':json.dumps(request_data,ensure_ascii=False,separators=(',',':'))}}})
    if r.status_code not in (200,201):fail(503,'Could not submit the advisor review request.')
    s['advisorRequested']=True;write(user,k,s,v)
    return {'advisorRequested':True,'message':'Advisor review request submitted.'}

@app.post('/api/advisor/status')
def advisor_status(p:dict,user=Depends(auth)):
    # No catalog fetch is needed for this optional, UID-scoped read.
    k=p.get('dataset','primary')
    if not isinstance(k,str) or k not in BASE_DATA:fail(400,'Unknown dataset.')
    request_id=f"{user[0]}_{k}"
    def unavailable(message):
        # Older web builds request this endpoint at login. Return an explicit
        # unavailable status (never pretend a failed read is empty or approved).
        return {'available':False,'status':'unavailable','message':message}
    try:
        r=fs(user,'GET',f'masar_advisor_requests/{request_id}')
    except HTTPException as exc:
        if exc.status_code==502:return unavailable('Advisor feedback is temporarily unavailable. Try again later.')
        raise
    if r.status_code==404:return {}
    if r.status_code==403:return unavailable('Advisor feedback is temporarily unavailable. Publish the latest Masar Firestore security rules and retry.')
    if r.status_code!=200:return unavailable('Advisor feedback is temporarily unavailable. Try again later.')
    fields=r.json().get('fields',{})
    if fields.get('ownerUid',{}).get('stringValue')!=user[0]:fail(403,'Not your advisor request.')
    try:
        item=json.loads(fields['payload']['stringValue'])
        if not isinstance(item,dict):raise ValueError()
        return item
    except (KeyError,TypeError,ValueError):return unavailable('Advisor feedback is invalid.')

@app.post('/api/admin/advisor-requests/review')
def admin_review_advisor_request(p:dict,user=Depends(admin_required)):
    request_id=p.get('id')
    message=p.get('advisorMessage','')
    if not isinstance(request_id,str) or not request_id or len(request_id)>200:fail(400,'Invalid request ID.')
    if not isinstance(message,str) or len(message)>5000:fail(400,'Feedback must be 5000 characters or fewer.')
    r=fs(user,'GET',f'masar_advisor_requests/{request_id}')
    if r.status_code==404:fail(404,'Advisor request not found.')
    if r.status_code!=200:fail(503,'Could not load advisor request.')
    fields=r.json().get('fields',{})
    try:item=json.loads(fields['payload']['stringValue'])
    except (KeyError,TypeError,ValueError):fail(503,'Advisor request is invalid.')
    item['status']='approved'
    item['advisorMessage']=message.strip()
    item['reviewedAt']=datetime.datetime.now(datetime.timezone.utc).isoformat()
    payload=json.dumps(item,ensure_ascii=False,separators=(',',':'))
    saved=fs(user,'PATCH',f'masar_advisor_requests/{request_id}',json={'fields':{'ownerUid':fields['ownerUid'],'payload':{'stringValue':payload}}})
    if saved.status_code not in (200,201):fail(503,'Could not save advisor review.')
    return {'ok':True,'request':item}

@app.post('/api/admin/advisor-requests')
def admin_advisor_requests(p:dict,user=Depends(admin_required)):
    r=fs(user,'GET','masar_advisor_requests',params={'pageSize':100})
    if r.status_code==404:return {'requests':[]}
    if r.status_code==403:fail(503,'Could not load advisor review requests. Publish the latest Masar Firestore security rules and retry.')
    if r.status_code!=200:fail(503,'Could not load advisor review requests. Try again later.')
    requests=[]
    for doc in r.json().get('documents',[]):
        try:
            item=json.loads(doc['fields']['payload']['stringValue'])
            item['id']=doc['name'].rsplit('/',1)[-1]
            requests.append(item)
        except (KeyError,TypeError,ValueError):
            continue
    requests.sort(key=lambda x:x.get('submittedAt',''),reverse=True)
    return {'requests':requests}
mount_website(app, ROOT.parent / 'dist')
