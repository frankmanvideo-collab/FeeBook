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
 page.evaluate("document.querySelector('#authScreen').classList.add('hidden');document.querySelector('#reportsScreen').classList.remove('hidden')")
 result=page.evaluate("""async()=>{user={id:'fake'};sb={rpc:async(name,args)=>({data:[{batch_name:' =HYPERLINK(1)' ,student_count:2,fees:'300.00',recorded_payments:'200.00',shown_due:'150.00',shown_overpayment:'50.00'}]})};toast=()=>{};await loadSchoolBatchSummary();return document.getElementById('schoolBatchSummary').textContent;}""")
 assert '150.00' in result and '=HYPERLINK(1)' in result,result
 assert page.locator('#schoolBatchSummary script').count()==0
 assert page.locator('#downloadBatchCsv').is_enabled()
 with page.expect_download() as event:
  page.locator('#downloadBatchCsv').click()
 download=event.value
 data=Path(download.path()).read_bytes().decode('utf-8-sig')
 assert "\"' =HYPERLINK(1)\"" in data,data
 assert 'prior arrears' in data and '150.00' in data,data
 assert download.suggested_filename.startswith('feebook-batches-')
 result=page.evaluate("""()=>{user={id:'other'};downloadSchoolBatchCsv();return document.querySelector('#downloadBatchCsv').disabled}""")
 assert result is True
 assert not errors,errors
 print('PASS mocked batch UI: CSV download, formula guard, financial disclaimer, account-switch stale guard')
 b.close()
