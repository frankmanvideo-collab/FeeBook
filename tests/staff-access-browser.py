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
 page.evaluate("""()=>{document.querySelector('#authScreen').classList.add('hidden');document.querySelector('#settingsScreen').classList.remove('hidden');document.querySelector('#staffOwnerList').closest('details').open=true;user={id:'owner'};window.confirm=()=>true;window.calls=[];sb={rpc:async(name,args)=>{window.calls.push({name,args});if(name==='institution_list_branches')return {data:[{id:'b1',name:'Branch A'}]};if(name==='institution_owner_staff_list')return {data:[{branch_id:'b1',branch_name:'Branch A',staff_id:'s1',staff_email:'<b>staff</b>'}]};if(name==='institution_pending_staff_invites')return {data:[{invite_id:'i1',branch_name:'Branch A',expires_at:'tomorrow'}]};if(name==='institution_create_staff_invite')return {data:{code:'secret-code'}};if(name==='institution_staff_branches')return {data:[{owner_id:'o1',branch_id:'b1',branch_name:'Branch A'}]};if(name==='institution_staff_branch_summary')return {data:[{branch_name:'Branch A',student_count:1,fees:100,recorded_payments:50,shown_due:50,shown_overpayment:0}]};return {data:null};}};}""")
 page.locator('#staffOwnerLoad').click();page.get_by_text('<b>staff</b>',exact=False).wait_for(state='visible');assert page.locator('#staffOwnerList b').count()==0
 page.locator('#staffInviteBranch').select_option('b1');page.locator('#staffInviteCreate').click();page.get_by_text('secret-code',exact=False).wait_for(state='visible')
 page.get_by_text('Revoke',exact=True).click();page.wait_for_function("window.calls.some(x=>x.name==='institution_revoke_staff')")
 page.locator('#staffLoadButton').click();page.get_by_text('Choose a branch and month.').wait_for(state='visible');page.locator('#staffSharedBranch').select_option('0');page.locator('#staffReportButton').click();page.get_by_text('1 active students',exact=False).wait_for(state='visible')
 page.evaluate("resetStaffAccess()")
 assert not page.locator('#staffInviteSecret').inner_text() and not page.locator('#staffReport').inner_text()
 assert not errors,errors
 print('PASS mocked staff UI: owner invite, safe member rendering, revoke, branch-only report, session clearing')
 b.close()
