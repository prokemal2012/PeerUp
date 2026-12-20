import copy,unittest
from unittest.mock import patch
import learning,server

def deep_teaching():
 paragraphs=[
  'Bir fonksiyon her girdiye yalnızca bir çıktı atayan kuraldır. Bir makine benzetmesi kullanabiliriz: sayı makineye girer, belirlenen işlemler uygulanır ve bir sonuç çıkar. Aynı girdiyi aynı kurala tekrar verdiğinde aynı sonuç oluşur. f(x)=2x+1 kuralında x girdiyi temsil eder; f ise kuralın adıdır. Örneğin girdi 3 olduğunda önce ikiyle çarpar, sonra bir eklersin. Bu yüzden çıktı 7 olur. Girdi ile çıktı birbirinin yerine kullanılamaz; başlangıçta hangi değerin verildiğini belirlemek gerekir.',
  'Parantezdeki sayı, kuraldaki x harfinin yerine yazılmalıdır. f(4) ifadesi f ile 4 sayısının çarpımı değildir. Bu ifadeyi f(x)=2x+1 kuralında kullanırsak 2×4+1 elde ederiz. İşlem önceliği gereği önce çarpma yapılır ve 8 bulunur. Sonra bir eklenir: 9. Çıktıyı geri kontrol etmek için yerine koyma adımını ve işlem sırasını ayrı ayrı yazabiliriz. Bu alışkanlık kural karmaşıklaştığında veya girdi negatif olduğunda oluşabilecek hataları fark etmene yardımcı olur.',
  'Bazen çıktı verilir ve girdiyi bulman istenir. Bu durumda kuralı bir denklem olarak ele alırız. f(x)=2x+1 için çıktı 11 olsun: 2x+1=11. Önce her iki taraftan 1 çıkarılır; çünkü son uygulanan işlemin tersini yapıyoruz. 2x=10 kalır. Sonra her iki tarafı 2’ye böleriz ve x=5 bulunur. Bulduğumuz girdiyi asıl kurala yerleştirmek sonucun kontrolüdür: 2×5+1=11. İşlemleri ters çevirirken sırayı da tersine çevirmek gerekir.',
  'Fonksiyonları günlük hayatta toplam ücret hesaplamak için kullanabiliriz. Bir takside başlangıç ücreti 20 TL ve kilometre başına ücret 8 TL ise toplam maliyet f(x)=20+8x olur. Burada x gidilen kilometredir; çıktı toplam TL tutarıdır. Beş kilometre için önce 8×5=40 hesaplanır, sonra başlangıç ücreti eklenerek 60 TL bulunur. Birimleri belirtmek neyi hesapladığını anlamanı sağlar. Bu basit model bekleme süresi veya ek ücret içermediğinden, gerçek bir tarifenin yalnızca verilen koşullarını temsil eder.'
 ]
 return {'version':2,'concept':'Fonksiyonlar bir girdiyi belirli bir kurala göre çıktıya dönüştürür. Bu kurallarla hem verilen girdinin sonucunu hesaplayabilir hem bir sonucun hangi girdiden oluştuğunu bulabiliriz. İşlem sırasını ve birimleri açıklamak neden doğru sonuca ulaştığımızı anlamamızı sağlar.','objectives':['Girdi, kural ve çıktıyı birbirinden ayırt et.','Bir fonksiyonun değerini gerekçeli adımlarla hesapla.','Verilen çıktıdan girdiyi bul ve sonucu kontrol et.'],'sections':[{'title':title,'body':body,'check':'Bu fikri kendi cümlelerinle açıkla ve bir örnek ver.','answer':'Girdiyi belirler, kurala yerleştirir, işlem sırasını uygular ve çıktıyı kontrol ederim.'} for title,body in zip(['Girdi ve çıktı','Yerine koyma','İşlemi tersine çevirme','Günlük hayat modeli'],paragraphs)],'example':{'prompt':'f(x)=2x+1 için f(3) nedir?','steps':['Girdi 3 olduğu için x yerine 3 yaz: 2×3+1.','Önce çarpma işlemini yap: 2×3=6.','Sonra bir ekle: 6+1=7. Kural bu sırayı gerektirir.'],'answer':'f(3)=7.'},'additionalExamples':[{'prompt':'f(x)=3x-4 ve f(x)=8 ise girdi nedir?','steps':['Çıktıyı yerine yaz: 3x-4=8.','Her iki tarafa dört ekle: 3x=12. Son işlemi tersine çeviriyoruz.','Her iki tarafı üçe böl: x=4. Yerine koyarak 3×4-4=8 olduğunu kontrol et.'],'answer':'Girdi 4.'}],'practice':{'prompt':'f(x)=2x+1 için f(5) değerini gerekçesiyle bul.','hints':['Önce girdinin hangi sayı olduğunu belirle.','Çarpma ile toplama işlemlerinin sırasını düşün.'],'answer':'2×5+1=11; önce çarp, sonra topla.'},'misconception':{'wrong':'f(3) ifadesini f ile 3 sayısının çarpımı sanmak.','correction':'f kuralın adıdır. Parantezdeki 3, x yerine konulacak girdidir.'},'recap':['Önce girdiyi ve istenen çıktıyı belirle.','Girdiyi kuralın bütün x yerlerine koy.','İşlem sırasını koru ve birimleri kontrol et.'],'transfer':{'prompt':'Bir üyelikte 50 TL sabit ücret ve ziyaret başına 15 TL ödeniyor. Dört ziyarette toplam ne ödersin? Kuralı da yaz.','hints':['Sabit ücret ile ziyaret sayısına bağlı ücreti ayır.'],'answer':'f(x)=50+15x. Dört ziyaret için f(4)=50+60=110 TL.'}}

class LessonDepthTests(unittest.TestCase):
 def test_rich_teaching_roundtrip_and_legacy_compatibility(self):
  data=deep_teaching();clean=learning.validate_teaching(data);self.assertEqual(clean,data);self.assertGreaterEqual(sum(len(s['body']) for s in clean['sections']),1800)
  legacy={k:data[k] for k in ('concept','example','practice','misconception')};self.assertNotIn('version',learning.validate_teaching(legacy))
 def test_rejects_shallow_repetitive_or_incomplete_teaching(self):
  for mode in ('short','repeated','objectives','example','transfer','recap'):
   data=deep_teaching()
   if mode=='short':data['sections'][0]['body']='Sadece bir tanım.'
   elif mode=='repeated':data['sections'][1]=copy.deepcopy(data['sections'][0])
   elif mode=='objectives':data['objectives']=[]
   elif mode=='example':data['additionalExamples']=[]
   elif mode=='recap':data['recap']=[]
   else:data['transfer'].pop('hints')
   with self.subTest(mode=mode),self.assertRaises(server.APIError):learning.validate_teaching(data)
 def test_standalone_new_lessons_require_six_full_sections(self):
  short={'title':'Konu','summary':'Hedef','sections':[{'title':'Kavram','body':'Kısa açıklama','check':'Düşün'}]*3,'points':['a','b','c'],'checkQuestions':['x','y']}
  with patch.dict('os.environ',{'OPENROUTER_API_KEY':'test-placeholder'}),patch.object(learning,'provider',return_value=short):
   with self.assertRaises(server.APIError):learning.generate('fixture','lesson','Matematik','Fonksiyonlar')

 def test_provider_aliases_merge_without_inventing_or_dropping_content(self):
  teaching=deep_teaching();core={k:teaching[k] for k in ('concept','example','practice','misconception')}
  q=lambda i:{'prompt':f'Girdi sorusu {i}','options':['1','2','3','4'],'correct':0,'explanation':'Kurala koy ve hesapla.'}
  raw=dict(title='Konu',goal='Kuralı kullan',body='Özet',minutes=25,teaching=core,questions=[q(0)],additionalQuestions=[q(i) for i in range(1,5)])
  raw.update({k:v for k,v in teaching.items() if k not in core})
  clean=learning.validate_lesson(raw);self.assertEqual(len(clean['questions']),5);self.assertEqual(clean['teaching'],teaching)
  raw['additionalQuestions'].append(q(5))
  with self.assertRaises(server.APIError):learning.validate_lesson(raw)
 def test_independent_review_must_fix_duplicate_draft_choices(self):
  from test_teaching import TeachingTests
  lesson=TeachingTests().fixture()['lessons'][0];lesson['id']='fixture-depth-lesson'
  draft=copy.deepcopy(lesson);draft['questions'][0]['options'][1]=draft['questions'][0]['options'][0]
  bad={'verified':True,'lessons':[dict(draft,index=0)]}
  with patch.object(learning,'provider',side_effect=[draft,bad,bad]):
   with self.assertRaises(server.APIError):learning.generate_lesson('fixture','Matematik','Kuralı öğrenmek istiyorum','Başlangıç','Dengeli',[lesson],0)
  valid={'verified':True,'lessons':[dict(lesson,index=0)]}
  with patch.object(learning,'provider',side_effect=[draft,valid]):
   result=learning.generate_lesson('fixture','Matematik','Kuralı öğrenmek istiyorum','Başlangıç','Dengeli',[lesson],0)
  self.assertTrue(all(len(set(q['options']))==4 for q in result['questions']))
