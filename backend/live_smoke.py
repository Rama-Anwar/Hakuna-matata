"""Developer smoke test. Uses real Firebase; n8n is real unless --mock-ai is selected.
Creates/deletes ONLY randomized test accounts and their own academic records.
No credentials, ID tokens, passwords or student data are printed.
Run from project root: python -m backend.live_smoke
"""
import argparse, base64, json, os, secrets, subprocess, sys
from pathlib import Path
from unittest.mock import patch
import pymupdf as fitz
import httpx
from fastapi.testclient import TestClient
# A random HMAC key protects only throwaway QA accounts; never touch real user documents.
os.environ["MASAR_STATE_SECRET"] = secrets.token_hex(32)
from backend import server as s

def verify(response, label, expected=200):
    if response.status_code != expected:
        # Never print request headers, secrets, tokens or upstream response.
        raise RuntimeError(f"{label}: HTTP {response.status_code}; expected {expected}")
    print(f"PASS {label}: HTTP {expected}", flush=True)
    return response.json() if 'application/json' in response.headers.get('content-type','') else None

def auth_api(action, body):
    r=httpx.post(f"https://identitytoolkit.googleapis.com/v1/accounts:{action}",params={"key":s.WEB_KEY},json=body,timeout=30)
    if r.status_code!=200:
        raise RuntimeError(f"Firebase {action}: HTTP {r.status_code}")
    return r.json()

def auth(a): return {"Authorization":"Bearer "+a["idToken"]}

def mock_n8n(endpoint,payload):
    if endpoint=="masar-plan-draft":
        return {"ok":True,"kind":"study_plan_draft","rows":[{"line":i,"code":line.split()[0],"grade":line.split()[-1],"warnings":[]} for i,line in enumerate(payload["lines"])]}
    op=payload["operation"]
    if op=="generate_schedule":
        engine=(s.ROOT/"engine.cjs").read_text(encoding='utf-8').split("const fs=require('fs');")[0]
        js=engine+'\nconst x=JSON.parse(require("fs").readFileSync(0,"utf8"));process.stdout.write(JSON.stringify(schedules(x.snapshot,x.confirmedPreferences)));'
        return json.loads(subprocess.run(["node","-e",js],input=json.dumps(payload),text=True,encoding="utf-8",capture_output=True,check=True,timeout=30).stdout)
    if op=="chat":
        kind="interpretation" if "register" in payload["message"].lower() else "guide_answer"
        return {"ok":True,"kind":kind}
    return {"ok":True,"kind":op}

def run(mock_ai=False,firebase_only=False):
    if not (mock_ai or firebase_only) and not s.KEY:
        print("Set the private n8n shared key using backend/setup.py before running the full smoke test.")
        return 2
    accounts=[]; failed=False
    c=TestClient(s.app)
    def create():
        email="masar-qa-"+secrets.token_hex(8)+"@example.invalid";password=secrets.token_urlsafe(24)
        a=auth_api("signUp",{"email":email,"password":password,"returnSecureToken":True});accounts.append(a)
        print("PASS live Firebase signup",flush=True)
        return email,password,a
    def post(label,path,p,a,expected=200):return verify(c.post(path,json=p,headers=auth(a)),label,expected)
    try:
        verify(c.get("/"),"Flutter static website")
        verify(c.get("/main.dart.js"),"Compiled Flutter application")
        verify(c.post("/api/profile",json={}),"Unauthenticated gateway denied",401)
        email,password,a=create()
        post("Authenticated profile","/api/profile",{},a)
        record=json.loads((s.ROOT.parent/"assets"/"demo_snapshot.json").read_text(encoding='utf-8'))
        attempts=record["attempts"]
        post("Confirm and persist study plan","/api/plan/confirm",{"reviewed":True,"attempts":attempts,"reportedGpa":str(record["gpa"]),"reportedCredits":str(record["completedCredits"])},a)
        b=auth_api("signInWithPassword",{"email":email,"password":password,"returnSecureToken":True})
        print("PASS live Firebase sign-in",flush=True)
        profile=post("Reload persisted plan after sign-in","/api/profile",{},b)
        assert profile["snapshot"]["confirmed"] and profile["snapshot"]["gpa"]==record["gpa"]
        if not firebase_only:
            print("AI mode:", "MOCKED n8n, real Firebase" if mock_ai else "LIVE n8n and Firebase",flush=True)
            def expect(op,msg,kind,extra=None):
                result=post(kind,"/api/agent",{"operation":op,"message":msg,**(extra or {})},b)
                assert result.get("ok") and result.get("kind")==kind, f"{kind}: incorrect result"
                return result
            context=patch.object(s,"n8n",mock_n8n) if mock_ai else patch.object(s,"n8n",wraps=s.n8n)
            with context:
                expect("chat","What is the minimum credit load?","guide_answer")
                expect("chat","I want to register 12 credit hours.","interpretation")
                expect("eligibility","Check course eligibility","eligibility")
                expect("what_if","What happens if I postpone course 1910011100?","what_if",{"courseCode":"1910011100","scenario":"postpone"})
                expect("gpa_simulation","Project GPA with grade A in course 1910011110","gpa_simulation",{"courseCode":"1910011110","grade":"A"})
                # Original document generated in memory, not written or uploaded to Storage.
                with fitz.open() as pdf:
                    page=pdf.new_page(); page.insert_text((72,72),"1910011100 Introduction to Programming B")
                    draft=post("Study-plan PDF extraction","/api/plan/extract",{"extension":"pdf","fileBase64":base64.b64encode(pdf.tobytes()).decode()},b)
                assert draft["aiDraftVerified"] and draft["rows"][0]["code"]=="1910011100"
                result=expect("generate_schedule","Generate my confirmed schedule","schedule_results",{"confirmedPreferences":{"conditions":{"targetCredits":12},"preferences":{"compact":True}}})
                saved=post("Save independently validated schedule","/api/schedules/save",{"runId":result["runId"],"index":0,"acceptAlternative":result.get("exact") is not True},b)
                assert len(saved["saved"])==1
                profile=post("Reload saved schedule from live Firestore","/api/profile",{},b)
                assert len(profile["saved"])==1
                post("Save private advisor-review draft","/api/advisor/request",{},b)
        _,_,other=create()
        url=s.DB+"/masar_students/"+a["localId"]+"/records/primary"
        assert httpx.get(url,headers=auth(other),timeout=30).status_code==403
        print("PASS cross-account access denied",flush=True)
        assert httpx.get(url,timeout=30).status_code in (401,403)
        print("PASS anonymous access denied",flush=True)
        post("Delete QA academic record","/api/plan/delete",{"confirmed":True},b)
        assert not post("Confirm deleted record is absent","/api/profile",{},b)["snapshot"]["confirmed"]
    except Exception as ex:
        failed=True
        # All expected exceptions contain only a step name or status; avoid arbitrary exception details.
        print("FAIL smoke test:",type(ex).__name__,str(ex)[:150] if isinstance(ex,(AssertionError,RuntimeError)) else "See failed step above.",flush=True)
    finally:
        for a in accounts:
            try:
                httpx.delete(s.DB+"/masar_students/"+a["localId"]+"/records/primary",headers=auth(a),timeout=30)
                auth_api("delete",{"idToken":a["idToken"]})
                print("PASS QA account cleanup",flush=True)
            except Exception:
                failed=True; print("WARNING: QA account cleanup failed. Check Firebase Authentication for masar-qa accounts.",flush=True)
    print("SMOKE TEST "+("FAILED" if failed else "PASSED"),flush=True)
    return 1 if failed else 0

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mock-ai",action="store_true",help="Mock n8n only; real Firebase.")
    parser.add_argument("--firebase-only",action="store_true",help="Test only the Firebase-backed features.")
    args=parser.parse_args();sys.exit(run(args.mock_ai,args.firebase_only))
