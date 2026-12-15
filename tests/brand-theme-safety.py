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
 page.evaluate("document.querySelector('#authScreen').classList.add('hidden');document.querySelector('#appScreen').classList.remove('hidden');document.querySelector('#bottomNav').classList.remove('hidden');document.documentElement.classList.add('dark')")
 dark=page.locator('#appScreen').evaluate('(e)=>getComputedStyle(e).backgroundColor'); page.locator('#darkToggle').click(); light=page.locator('#appScreen').evaluate('(e)=>getComputedStyle(e).backgroundColor')
 assert dark!=light,(dark,light);assert page.locator('#darkToggle').get_attribute('aria-label')=='Switch to dark mode'
 # Specific screenshot-reported elements must have dark ink on the light surface.
 page.wait_for_timeout(500)
 style=page.evaluate("""()=>{let label=document.querySelector('#appScreen section[aria-label="Find a student"]>label'),hint=document.querySelector('#appScreen section[aria-label="Find a student"] p'),search=document.querySelector('#dashboardSearch');return [getComputedStyle(label).color,getComputedStyle(hint).color,getComputedStyle(search).color,getComputedStyle(search).backgroundColor]}""")
 assert style[0]=='rgb(23, 33, 58)' and style[1]=='rgb(82, 96, 121)' and style[2]=='rgb(23, 33, 58)' and style[3]=='rgb(255, 255, 255)',style

 page.evaluate("document.querySelector('#appScreen').classList.add('hidden');document.querySelector('#settingsScreen').classList.remove('hidden')")
 assert page.get_by_text('Have an activation code?',exact=True).is_visible();assert page.locator('#activateBtn').count()==1;assert page.locator('#manualCode').count()==1;page.locator('.activation-card summary').click()
 result=page.evaluate("""async()=>{user={id:'fake'};sb={rpc:async()=>({data:'used'})};const m=[];toast=x=>m.push(x);document.querySelector('#manualCode').value='FB-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';await activateManual();return {m,disabled:document.querySelector('#activateBtn').disabled}}""");assert 'already used' in result['m'][0].lower() and not result['disabled']
 logo=page.request.get('https://feebook.test/icon-192.png') if False else None
 assert not errors,errors
 print('PASS mocked browser: dark/light visibly differ, toggle label, single-use activation message, no console exceptions')
 b.close()
