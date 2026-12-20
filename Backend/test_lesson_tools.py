import copy,unittest
import learning,server
import test_teaching

class LessonNotationTests(unittest.TestCase):
 def test_provider_enforces_free_budget_and_rejects_paid_models(self):
  from unittest.mock import patch
  learning.setup(vars(server))
  fixture={'choices':[{'message':{'content':'{"answer":"4"}'}}]}
  with patch.dict('os.environ',{'OPENROUTER_MODEL':'nvidia/nemotron-3.5-super-vl:free','OPENROUTER_API_KEY':'synthetic-test-key'}),patch.object(learning.ai_transport,'request',return_value=fixture) as request:
   with learning.output_contract({'answer':'4'}):self.assertEqual(learning.provider('fixture','JSON',{}),{'answer':'4'})
   body=request.call_args.args[0]
   self.assertEqual(body['provider']['max_price'],{'prompt':0,'completion':0,'request':0})
   self.assertTrue(body['provider']['require_parameters'])
   self.assertEqual(body['response_format']['type'],'json_schema')
  with patch.dict('os.environ',{'OPENROUTER_MODEL':'paid/model'}),patch.object(learning.ai_transport,'request') as request:
   with self.assertRaises(server.APIError):learning.provider('fixture','JSON',{})
   request.assert_not_called()
 def test_strict_schema_keeps_questions_at_root_and_resets_context(self):
  example={'teaching':{'version':2,'sections':[{'title':'Kavram','body':'Açıklama'}]},'questions':[{'prompt':'Soru','options':['a','b','c','d'],'correct':0} for _ in range(5)]}
  schema=learning.output_schema(example)
  self.assertIn('questions',schema['required']);self.assertFalse(schema['additionalProperties'])
  questions=schema['properties']['questions'];self.assertEqual(questions['minItems'],5)
  self.assertEqual(questions['items']['properties']['options']['minItems'],4)
  self.assertEqual(schema['properties']['teaching']['properties']['sections']['items']['properties']['body']['minLength'],450)
  with learning.output_contract(example):self.assertIsNotNone(learning.OUTPUT_CONTRACT.get())
  self.assertIsNone(learning.OUTPUT_CONTRACT.get())
 def test_nested_question_alias_preserves_all_questions(self):
  question={'prompt':'Soru','options':['1','2','3','4'],'correct':0}
  raw={'teaching':{'questions':[question]}}
  clean=learning.normalize_lesson(raw)
  self.assertEqual(clean['questions'],[question]);self.assertNotIn('questions',clean['teaching'])
  self.assertIn('questions',raw['teaching'])
 def test_latex_json_preserves_bare_and_already_escaped_commands(self):
  import json
  equation=r'$$x=\frac{1}{2}+\sqrt{4}\times2\mathrm{m}$$'
  self.assertEqual(learning.decode_lesson_json(json.dumps({'answer':equation}))['answer'],equation)
  raw='{"answer":"'+equation+'"}'
  self.assertEqual(learning.decode_lesson_json(raw)['answer'],equation)
  self.assertEqual(learning.decode_lesson_json(r'{"answer":"İlk satır\nİkinci satır","ok":true}')['answer'],'İlk satır\nİkinci satır')
  with self.assertRaises(json.JSONDecodeError):learning.decode_lesson_json('{"answer":"unfinished')
 def test_plain_math_is_formatted_without_changing_existing_tex_or_other_subjects(self):
  plain={'teaching':{'concept':'Genel denklem ax² + bx + c = 0 biçimindedir.'}}
  self.assertIn('$ax^{2} + bx + c = 0$',learning.format_lesson_math(plain,'Matematik')['teaching']['concept'])
  for formula in [r'$ax^{2}+bx+c=0$',r'$$x=\frac{1}{2}$$',r'\(x^{2}=4\)',r'\[x^{2}=4\]']:
   rich={'teaching':{'concept':formula}}
   self.assertEqual(learning.format_lesson_math(rich,'Matematik'),rich)
  self.assertEqual(learning.format_lesson_math(plain,'Tarih'),plain)
  original={'questions':[{'prompt':'f(x)=2x+1 için f(3) nedir?','options':['7','1','2','3'],'correct':0}]}
  result=learning.format_lesson_math(original,'Matematik')
  self.assertEqual(result['questions'][0]['options'],original['questions'][0]['options'])
  self.assertEqual(learning.presentation_math_text(result['questions'][0]['prompt']),original['questions'][0]['prompt'])
  self.assertEqual(learning.format_lesson_math(result,'Matematik'),result)
 def test_subject_formatting_covers_pip_sections_and_preserves_code(self):
  raw={'answer':'Kök x = (-b ± √(b²-4ac))/(2a) ile bulunur.','sections':[{'body':'Dönüşüm v = 100 / 20 ile hesaplanır.\n```python\nx = 100 / 20\n```'}]}
  result=learning.format_lesson_math(raw,'Fizik')
  self.assertIn(r'\frac{-b \pm  \sqrt{b^{2}-4ac}}{2a}',result['answer'])
  self.assertIn(r'$v = \frac{100}{20}$',result['sections'][0]['body'])
  self.assertIn('```python\nx = 100 / 20\n```',result['sections'][0]['body'])
 def test_latex_does_not_disable_independent_numeric_answer_check(self):
  for formula,expected in [(r'\frac{x+1}{2}',2),(r'x^{2}+1',10),(r'\sqrt{x+1}',2)]:
   prompt='$f(x)='+formula+r'$ için x=3 ise sonuç nedir?'
   data={'lessons':[{'questions':[{'prompt':prompt,'options':['97','98','99','100'],'correct':2,'explanation':'Yanlış model yanıtı'}]}]}
   checked=learning.check_course_math(copy.deepcopy(data));q=checked['lessons'][0]['questions'][0]
   self.assertEqual(float(q['options'][q['correct']]),expected,formula)
   self.assertEqual(q['prompt'],prompt)
 def test_nested_fraction_cleanup_is_bounded_and_never_executes_input(self):
  self.assertIn('((1)/(2))',learning.presentation_math_text(r'\frac{1}{2}'))
  self.assertIn('__import__',learning.presentation_math_text('__import__("os").system("test")'))
  self.assertLessEqual(len(learning.presentation_math_text('x'*5000)),3000)
 def test_rich_teaching_validation_preserves_formulas(self):
  from test_lesson_depth import deep_teaching
  teaching=deep_teaching();teaching['example']['prompt']=r'$$x=\frac{-b\pm\sqrt{b^{2}-4ac}}{2a}$$'
  result=learning.validate_teaching(teaching)
  self.assertEqual(result['example']['prompt'],teaching['example']['prompt'])
  self.assertEqual(len(result['sections']),4)

class SubjectLessonAPITests(unittest.TestCase):
 setUpClass=classmethod(test_teaching.TeachingTests.setUpClass.__func__);tearDownClass=classmethod(test_teaching.TeachingTests.tearDownClass.__func__)
 setUp=test_teaching.TeachingTests.setUp;request=test_teaching.TeachingTests.request;register=test_teaching.TeachingTests.register
 course=test_teaching.TeachingTests.course;fixture=test_teaching.TeachingTests.fixture;teaching=test_teaching.TeachingTests.teaching
 def test_lesson_payload_has_its_real_subject_and_no_answer_key(self):
  course=self.course();cid=course['id'];lid=course['lessons'][0]['id']
  status,value=self.request('GET','/courses/'+cid+'/lessons/'+lid,auth=self.student)
  self.assertEqual(status,200,value);self.assertEqual(value['subject'],'Matematik')
  self.assertNotIn('correct',value['questions'][0]);self.assertNotIn('explanation',value['questions'][0])
