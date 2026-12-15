from pathlib import Path
import subprocess,tempfile
s=(Path(__file__).resolve().parents[1]/'app.html').read_text()
filter_fn=s[s.index('function dashboardMatchingStudents()'):s.index('\nfunction filterDashboard()')]
reminder_fn=s[s.index('function updateReminderLanguage()'):s.index('function validateReminderPreview(event)')]
js=r'''const assert = require('assert');
const fields={dashboardSearch:{value:''},dashboardStatusFilter:{value:'all'},reminderLanguage:{value:'hinglish'},reminderText:{textContent:''},openReminderLink:{href:''}};
const document={getElementById:id=>fields[id]};
const students=[{id:'a',name:'Asha',batch_name:'A'},{id:'b',name:'Bina',batch_name:'B'},{id:'c',name:'Chirag',batch_name:'A'}];
const paid={a:0,b:50,c:100},balance={a:100,b:50,c:0};
const getPaid=id=>paid[id],getStudentBalance=id=>balance[id];
let reminderPreview={studentName:'Asha',teacherName:'Teacher',monthName:'January 2026',amount:50,phone:'9876543210'};
''' + filter_fn + '\n' + reminder_fn + r'''
assert.equal(dashboardMatchingStudents().length,3);
fields.dashboardStatusFilter.value='needs-followup';assert.deepEqual(dashboardMatchingStudents().map(s=>s.id),['a','b']);
fields.dashboardSearch.value='Bina';assert.deepEqual(dashboardMatchingStudents().map(s=>s.id),['b']);
fields.dashboardSearch.value='';fields.dashboardStatusFilter.value='paid';assert.deepEqual(dashboardMatchingStudents().map(s=>s.id),['c']);
for (const [lang,expected] of [['hinglish','Namaste'],['hindi','नमस्ते'],['english','Hello']]) {
 fields.reminderLanguage.value=lang;updateReminderLanguage();assert(fields.reminderText.textContent.includes(expected));assert(fields.reminderText.textContent.includes('₹50'));assert(decodeURIComponent(fields.openReminderLink.href).includes(fields.reminderText.textContent));
}
console.log('PASS monthly follow-up filters, search and Hinglish/Hindi/English reminder previews');
'''
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'test.js';p.write_text(js);subprocess.run(['node',str(p)],check=True)
