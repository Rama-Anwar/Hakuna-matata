"""Run an authenticated upload smoke test against the local running gateway.

Requires actual Firebase credentials entered privately at runtime; never prints
tokens, passwords, report contents or student identifiers. --publish changes the
chosen shared dataset; without it only CSV validation and PDF draft are tested.
"""
import argparse
import base64
from getpass import getpass
from pathlib import Path
import httpx

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--catalog',required=True,type=Path)
    parser.add_argument('--timetable',required=True,type=Path)
    parser.add_argument('--plan',required=True,type=Path)
    parser.add_argument('--dataset',choices=['primary','alternate'],default='alternate')
    parser.add_argument('--publish',action='store_true',help='Actually publish the selected files to Firestore.')
    args=parser.parse_args()
    base='http://127.0.0.1:8000/api'
    config=httpx.get(base+'/config',timeout=15)
    config.raise_for_status()
    key=config.json()['firebaseApiKey']
    def signin(label):
        email=input(label+' Firebase email: ').strip()
        password=getpass(label+' password: ')
        result=httpx.post('https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword',params={'key':key},json={'email':email,'password':password,'returnSecureToken':True},timeout=20)
        if result.status_code!=200: raise SystemExit(label+' Firebase sign-in failed (HTTP '+str(result.status_code)+').')
        return result.json()['idToken']
    def post(endpoint,token,fields):
        r=httpx.post(base+endpoint,headers={'Authorization':'Bearer '+token},json={'dataset':args.dataset,**fields},timeout=90)
        if r.status_code!=200:
            raise SystemExit(endpoint+' failed (HTTP '+str(r.status_code)+'): '+str(r.json().get('message','Request failed')))
        return r.json()
    def encoded(path,limit):
        if not path.is_file() or path.stat().st_size>limit: raise SystemExit('Invalid or too-large sample: '+path.name)
        return base64.b64encode(path.read_bytes()).decode('ascii')
    catalog=encoded(args.catalog,1_000_000);timetable=encoded(args.timetable,1_000_000);plan=encoded(args.plan,8_000_000)
    admin=signin('Admin')
    if not post('/profile',admin,{})['isAdmin']: raise SystemExit('Account is not an active Firebase admin.')
    print('PASS admin role')
    for kind,data in [('catalog',catalog),('timetable',timetable)]:
        result=post('/admin/validate',admin,{'kind':kind,'csvBase64':data})
        print('PASS',kind,'rows:',result['rows'])
    if args.publish:
        result=post('/admin/save',admin,{'catalogBase64':catalog,'timetableBase64':timetable})
        loaded=post('/profile',admin,{})['snapshot']
        assert len(loaded['courses'])==result['courses'] and len(loaded['sections'])==result['sections']
        print('PASS live Firestore save/reload:',result['courses'],'courses,',result['sections'],'sections,',result['skipped'],'unmatched')
    else: print('Dry run: no academic dataset was published. Use --publish to save.')
    student=signin('Student')
    if post('/profile',student,{})['isAdmin']: raise SystemExit('Use a non-admin student account.')
    result=post('/plan/extract',student,{'extension':args.plan.suffix.lstrip('.').lower(),'fileBase64':plan})
    if not result['rows']: raise SystemExit('PDF returned no attempted courses.')
    print('PASS student PDF draft:',len(result['rows']),'attempted courses;',result['dataset'],'dataset; AI cross-check:',result.get('aiDraftVerified',False))
    print('No student draft saved. Review every grade before confirming on the website.')

if __name__=='__main__':
    main()
