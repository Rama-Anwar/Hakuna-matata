import base64
import unittest
from unittest.mock import patch
import httpx
import pymupdf as fitz
from fastapi import HTTPException
from fastapi.testclient import TestClient
from backend import server as s, plan_import

class PlanImport(unittest.TestCase):
 def test_arabic_two_column_reversal_and_future_rows(self):
  a='7701011101';b='7701011102';c='7701011103'
  # Simulated PDF text-layer words (visual RTL digits and grade symbol).
  ar=lambda code:code[::-1].translate(str.maketrans('0123456789','٠١٢٣٤٥٦٧٨٩'))
  word=lambda x,y,t:(x,y,x+12,y+6,t,0,0,0)
  words=[word(569,170,ar(a)),word(398,170,'+ﺏ'),word(417,170,'٣'),
         word(288,170,ar(b)),word(129,170,'ﺃ'),word(138,170,'٣'),
         word(569,190,ar(c)),word(417,190,'٣')]
  rows,n,blank=plan_import.arabic_table([(612,792,words)],{a,b,c})
  self.assertEqual((n,blank),(3,1))
  self.assertEqual([(r['code'],r['grade']) for r in rows],[(a,'B+'),(b,'A')])
  self.assertIsNone(plan_import.grade_token('+أ')[0])
  self.assertEqual(plan_import.grade_token('تدرس')[0],'IP')
 def test_pdf_automatches_alternate_and_survives_n8n_failure(self):
  with fitz.open() as pdf:
   page=pdf.new_page();page.insert_text((72,72),'7701011101 National Education B')
   raw=pdf.tobytes()
  s.app.dependency_overrides[s.auth]=lambda:('test-student','test-token')
  try:
   with patch.object(s,'fs',return_value=httpx.Response(404)),patch.object(s,'n8n',side_effect=HTTPException(502,'offline')):
    r=TestClient(s.app).post('/api/plan/extract',json={'dataset':'primary','extension':'pdf','fileBase64':base64.b64encode(raw).decode()})
    self.assertEqual(r.status_code,200,r.text)
    data=r.json();self.assertEqual(data['dataset'],'alternate')
    self.assertEqual(data['rows'][0]['grade'],'B')
    self.assertFalse(data['aiDraftVerified'])
  finally:
   s.app.dependency_overrides.clear()
   s.DATA.update(s.BASE_DATA)
 def test_in_progress_not_counted_in_gpa(self):
  result=s.compute('alternate',[{'code':'7701011101','grade':'B'},{'code':'7701011102','grade':'IP'}])
  self.assertEqual(result['gpa'],3)
  self.assertEqual(result['completedCredits'],3)
