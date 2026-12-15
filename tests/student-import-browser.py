from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[1]
with sync_playwright() as p:
 b=p.chromium.launch(executable_path='/opt/playwright/browsers/chromium-1247/chrome-linux64/chrome',headless=True,args=['--no-sandbox'])
 page=b.new_page(viewport={'width':390,'height':844});errors=[];page.on('pageerror',lambda e:errors.append(str(e)))
 def route(r):
  u=r.request.url
  if u.startswith('https://feebook.test/'):
   path=u.split('?',1)[0].removeprefix('https://feebook.test/') or 'index.html'
   if path=='api/config':r.fulfill(status=200,content_type='application/json',body='{"url":"https://mock.invalid","key":"fake"}');return
   f=(root/path).resolve()
   if str(f).startswith(str(root)) and f.is_file():
    typ={'html':'text/html','css':'text/css','png':'image/png','json':'application/json'}.get(f.suffix[1:],'application/octet-stream');r.fulfill(status=200,content_type=typ,body=f.read_bytes());return
  if 'supabase-js' in u:r.fulfill(status=200,content_type='text/javascript',body="window.supabase={createClient:()=>({auth:{onAuthStateChange:()=>{},getSession:async()=>({data:{session:null}})}})}");return
  r.abort()
 page.route('**/*',route);page.goto('https://feebook.test/app.html',wait_until='domcontentloaded');page.locator('#authScreen').wait_for(state='visible')
 page.evaluate("document.querySelector('#authScreen').classList.add('hidden');document.querySelector('#studentsScreen').classList.remove('hidden');document.querySelector('#studentsScreen details').open=true;user={id:'fake'};window._requests=[];sb={rpc:async(n,p)=>{window._requests.push(p);return window._requests.length===1?{error:{message:'offline'}}:{data:{status:'already_imported',count:p.p_rows.length}}}};window._invalidations=[];cacheInvalidate=(key)=>window._invalidations.push(key);renderStudents=async()=>{};toast=()=>{}")
 with page.expect_download() as template_event:
  page.get_by_text('Download blank CSV template').click()
 assert Path(template_event.value.path()).read_bytes()==b'name,parent_phone,monthly_fee,batch_name\r\n'
 data=b'name,parent_phone,monthly_fee,batch_name\r\n"A, Example",9876543210,2500.25,"Batch A"\r\nTest B,,1,B\r\n'
 page.locator('#studentCsvFile').set_input_files({'name':'students.csv','mimeType':'text/csv','buffer':data})
 page.get_by_text('2 rows to add.',exact=False).wait_for(state='visible')
 page.locator('#studentCsvConfirm').check();page.locator('#studentCsvSave').click()
 assert 'not confirmed' in page.locator('#studentCsvStatus').inner_text().lower()
 page.locator('#studentCsvSave').click()
 assert '2 students imported' in page.locator('#studentCsvStatus').inner_text()
 assert 'students_fake' in page.evaluate('window._invalidations') and any(x.startswith('dashboard_fake_') for x in page.evaluate('window._invalidations'))
 req=page.evaluate('window._requests');assert len(req)==2 and req[0]['p_request_id']==req[1]['p_request_id'] and req[0]['p_rows'][0]['name']=='A, Example'
 malformed=b'name,parent_phone,monthly_fee,batch_name\nOne,,12.345,A\n'
 page.locator('#studentCsvFile').set_input_files({'name':'bad.csv','mimeType':'text/csv','buffer':malformed})
 page.get_by_text('Row 2:',exact=False).wait_for(state='visible');assert page.locator('#studentCsvSave').is_disabled()
 assert not errors,errors
 print('PASS mocked CSV import: quoted name, preview, explicit confirmation, uncertain retry uses same ID, invalid fee rejected')
 b.close()
