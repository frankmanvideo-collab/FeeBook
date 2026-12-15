from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[1]
def luminance(rgb):
 values=[int(v)/255 for v in rgb.removeprefix('rgb(').removesuffix(')').split(',')]
 a=[v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4 for v in values]
 return .2126*a[0]+.7152*a[1]+.0722*a[2]
def ratio(a,b):
 x,y=sorted([luminance(a),luminance(b)]);return (y+.05)/(x+.05)
with sync_playwright() as p:
 b=p.chromium.launch(executable_path='/opt/playwright/browsers/chromium-1247/chrome-linux64/chrome',headless=True,args=['--no-sandbox']); page=b.new_page(viewport={'width':390,'height':844})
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
 for mode in ['dark','light']:
  page.evaluate("""(mode)=>{document.documentElement.classList.toggle('dark',mode==='dark');for(const x of document.querySelectorAll('.screen-transition,#authScreen'))x.classList.add('hidden');document.querySelector('#reportsScreen').classList.remove('hidden');document.querySelector('#repMonth').textContent='December 2026';document.querySelector('#repSummary').innerHTML='<p class="text-slate-500 dark:text-dark-muted">1 paid · 1 pending</p>';document.querySelector('#repTable').innerHTML='<p class="text-slate-700 dark:text-dark-text">Student summary</p><div class="report-student-row"><span class="text-slate-700 dark:text-dark-text">Asha</span> <span class="text-red-600">₹0 / ₹5000</span></div>';}""",mode)
  checks=[('#reportsScreen>h2','#reportsScreen'),('.report-intro','#reportsScreen'),('.report-jump a','#reportsScreen'),('#repMonth','#reportsScreen'),('#repSummary p','#repSummary'),('#repTable p','#repTable'),('.report-student-row span','#repTable'),('.report-student-row .text-red-600','#repTable')]
  for fg,bg in checks:
   c=page.locator(fg).first.evaluate('(e)=>getComputedStyle(e).color');bgc=page.locator(bg).first.evaluate('(e)=>getComputedStyle(e).backgroundColor');val=ratio(c,bgc);assert val>=4.5,(mode,fg,c,bgc,val)
  page.evaluate("""()=>{document.querySelector('#reportsScreen').classList.add('hidden');document.querySelector('#settingsScreen').classList.remove('hidden');document.querySelector('#proCard').innerHTML='<div class="plan-summary"><div><p>YOUR PLAN</p><h3>Free</h3><p>Your essentials are ready</p></div></div><a class="plan-upgrade-link" href="/#pricing">Explore premium plans <span>→</span></a>';}""")
  for fg,bg in [('#settingsScreen>h2','#settingsScreen'),('#proCard h3','#proCard'),('#proCard p','#proCard'),('.plan-upgrade-link','.plan-upgrade-link')]:
   c=page.locator(fg).first.evaluate('(e)=>getComputedStyle(e).color');bgc=page.locator(bg).first.evaluate('(e)=>getComputedStyle(e).backgroundColor');val=ratio(c,bgc);assert val>=4.5,(mode,fg,c,bgc,val)
 print('PASS reports and settings contrast in light and dark modes')
 b.close()
