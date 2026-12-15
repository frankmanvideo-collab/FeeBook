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
 page.evaluate("""()=>{document.querySelector('#authScreen').classList.add('hidden');document.querySelector('#reportsScreen').classList.remove('hidden');document.querySelector('#institutionReport').closest('details').open=true;user={id:'owner'};students=[{id:'stu1',name:'Test Student',batch_name:'A'}];window.calls=[];window.confirm=()=>true;requireNoLocalPendingForReport=()=>true;sb={rpc:async(name,args)=>{window.calls.push({name,args});if(name==='institution_list_branches')return {data:[{id:'branch1',name:'<img src=x>'}]};if(name==='institution_student_assignments')return {data:[{student_id:'stu1',branch_id:'branch1'}]};if(name==='institution_branch_summary')return {data:[{branch_name:'<img src=x>',student_count:1,fees:100,recorded_payments:50,shown_due:50,shown_overpayment:0}]};return {data:null};}};}""")
 page.locator('#institutionLoad').click();page.get_by_text('1 active students',exact=False).wait_for(state='visible')
 assert page.locator('#institutionReport img').count()==0
 assert '<img src=x>' in page.locator('#institutionReport').inner_text()
 assert '<img src=x>' in page.locator('#institutionStudent').inner_text()
 page.locator('#institutionStudent').select_option('stu1');page.locator('#institutionBranch').select_option('branch1');page.locator('#institutionAssign').click()
 page.wait_for_function("window.calls.some(x=>x.name==='institution_assign_student')")
 assert not errors,errors
 print('PASS mocked branch UI: report, assignment, current branch and escaped names')
 b.close()
