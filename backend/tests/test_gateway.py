import os, unittest, json
import httpx
from unittest.mock import patch
from fastapi.testclient import TestClient
os.environ['MASAR_STATE_SECRET']='test-only-'+'a'*48
from backend import server as s
class Gateway(unittest.TestCase):
 def setUp(self):
  self.client=TestClient(s.app)
  self.state={}; self.version=None
  def read(user,k):return self.state.copy(),self.version
  def write(user,k,state,version):self.state=state.copy();self.version='1'
  self.patches=[patch.object(s,'read',read),patch.object(s,'write',write),patch.object(s,'fs',return_value=httpx.Response(404)),patch.object(s,'SECRET','test-only-'+'a'*48)]
  for p in self.patches:p.start()
  s.app.dependency_overrides[s.auth]=lambda:('test-user','fake-test-token')
 def tearDown(self):
  for p in self.patches:p.stop()
  s.app.dependency_overrides.clear()
 def confirm(self):
  return self.client.post('/api/plan/confirm',json={'reviewed':True,'attempts':[{'code':'1910011100','grade':'B'}],'reportedGpa':'3','reportedCredits':'3'})
 def test_config(self):self.assertEqual(self.client.get('/api/config').json()['firebaseProjectId'],'hakuna-matata-b7a27')
 def test_profile_empty(self):self.assertFalse(self.client.post('/api/profile',json={}).json()['snapshot']['confirmed'])
 def test_confirm_persist(self):
  self.assertEqual(self.confirm().status_code,200);self.assertEqual(self.client.post('/api/profile',json={}).json()['snapshot']['gpa'],3)
 def test_mismatched_totals(self):self.assertEqual(self.client.post('/api/plan/confirm',json={'reviewed':True,'attempts':[{'code':'1910011100','grade':'B'}],'reportedGpa':'4','reportedCredits':'3'}).status_code,400)
 def test_unknown_course(self):self.assertEqual(self.client.post('/api/plan/confirm',json={'reviewed':True,'attempts':[{'code':'123','grade':'B'}]}).status_code,400)
 def test_no_confirmation(self):self.assertEqual(self.client.post('/api/agent',json={'operation':'eligibility'}).status_code,400)
 def test_privacy(self):self.assertEqual(self.client.post('/api/agent',json={'message':'my email is user@example.com'}).status_code,400)
 def test_unknown_name(self):self.assertEqual(self.client.post('/api/agent',json={'message':'my name is Testperson'}).status_code,400)
 def test_agent_route(self):
  self.confirm()
  with patch.object(s,'n8n',return_value={'ok':True,'kind':'eligibility'}) as f:
   r=self.client.post('/api/agent',json={'operation':'eligibility','snapshot':{'gpa':4},'uid':'wrong'})
   self.assertEqual(r.status_code,200);self.assertTrue(r.json()['ok']);payload=f.call_args.args[1];self.assertEqual(payload['snapshot']['gpa'],3);self.assertNotIn('uid',payload);self.assertNotIn('token',payload)
 def test_no_invalid_schedule(self):
  self.confirm()
  with patch.object(s,'n8n',return_value={'ok':True,'kind':'schedule_results','exact':True,'schedules':[{'sections':[{'code':'fake','section':'1'}]}]}):
   self.assertEqual(self.client.post('/api/agent',json={'operation':'generate_schedule','confirmedPreferences':{'conditions':{'targetCredits':12}}}).status_code,502)
 def test_extract_ai_cross_check(self):
  import pymupdf as fitz
  import base64
  with fitz.open() as pdf:
   page=pdf.new_page();page.insert_text((72,72),'1910011100 Intro to Programming B')
   encoded=base64.b64encode(pdf.tobytes()).decode()
  with patch.object(s,'n8n',return_value={'ok':True,'kind':'study_plan_draft','rows':[{'line':0,'code':'1910011100','grade':'B','warnings':[]}]}):
   r=self.client.post('/api/plan/extract',json={'extension':'pdf','fileBase64':encoded})
   self.assertEqual(r.status_code,200);self.assertEqual(r.json()['rows'][0]['grade'],'B')
  with patch.object(s,'n8n',return_value={'ok':True,'kind':'study_plan_draft','rows':[{'line':0,'code':'1910011100','grade':'A','warnings':[]}]}):
   r=self.client.post('/api/plan/extract',json={'extension':'pdf','fileBase64':encoded})
   self.assertIsNone(r.json()['rows'][0]['grade'])
 def test_signatures(self):self.assertNotEqual(s.signature('u1','data'),s.signature('u2','data'))
 def test_missing_token(self):
  s.app.dependency_overrides.clear()
  self.assertEqual(self.client.post('/api/profile',json={}).status_code,401)
 def test_missing_n8n_key(self):
  with patch.object(s,'KEY',''):self.assertEqual(self.client.post('/api/agent',json={'message':'What is the minimum credit load?'}).status_code,503)
if __name__=='__main__':unittest.main()
