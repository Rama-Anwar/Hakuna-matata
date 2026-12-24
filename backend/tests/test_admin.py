import base64
import json
import unittest
from unittest.mock import patch
import httpx
from fastapi.testclient import TestClient
from backend import server as s

def b64(text):return base64.b64encode(text.encode()).decode()
catalog=b64('code,name,credits,prerequisites,difficulty,category\n123,Course,3,,2,major\n')
timetable=b64('term,code,section,days,start,end,credits\n2026-2,123,1,Sun|Tue,10:00,11:00,3\n2026-2,999,1,,,,3\n')
class Admin(unittest.TestCase):
 def setUp(self):
  self.client=TestClient(s.app)
  self.admin=False
  self.docs={}
  self.calls=[]
  def fs(user,method,path,**kw):
   self.calls.append((method,path))
   if path.startswith('masar_admins/'):
    return httpx.Response(200,json={'fields':{'active':{'booleanValue':True}}}) if self.admin else httpx.Response(404)
   if path.startswith('masar_catalogs/'):
    if method=='GET':return httpx.Response(200,json=self.docs[path]) if path in self.docs else httpx.Response(404)
    self.docs[path]=kw['json'];return httpx.Response(200,json=kw['json'])
   return httpx.Response(404)
  self.patch=patch.object(s,'fs',side_effect=fs);self.patch.start()
  s.app.dependency_overrides[s.auth]=lambda:('test-uid','fake-token')
 def tearDown(self):
  self.patch.stop();s.app.dependency_overrides.clear();s.DATA.update(s.BASE_DATA)
 def test_student_denied(self):
  r=self.client.post('/api/admin/save',json={'catalogBase64':catalog,'timetableBase64':timetable,'isAdmin':True})
  self.assertEqual(r.status_code,403)
  self.assertFalse(self.docs)
  self.assertEqual(self.client.post('/api/admin/validate',json={'kind':'catalog','csvBase64':catalog}).status_code,403)
 def test_admin_validates_saves_and_student_reads(self):
  self.admin=True
  self.assertEqual(self.client.post('/api/admin/validate',json={'kind':'catalog','csvBase64':catalog}).json()['rows'],1)
  r=self.client.post('/api/admin/save',json={'catalogBase64':catalog,'timetableBase64':timetable})
  self.assertEqual(r.status_code,200,r.text)
  self.assertEqual(r.json()['skipped'],1)
  self.assertEqual(r.json()['sections'],1)
  self.admin=False; s.DATA.update(s.BASE_DATA)
  r=self.client.post('/api/profile',json={})
  self.assertFalse(r.json()['isAdmin'])
  self.assertEqual(r.json()['snapshot']['courses'][0]['code'],'123')
 def test_bad_csv(self):
  self.admin=True
  r=self.client.post('/api/admin/validate',json={'kind':'catalog','csvBase64':b64('x,y\n1,2')})
  self.assertEqual(r.status_code,400)
  self.assertFalse(self.docs)
 def test_unauthenticated_denied(self):
  s.app.dependency_overrides.clear()
  self.assertEqual(self.client.post('/api/admin/save',json={}).status_code,401)
