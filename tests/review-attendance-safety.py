from pathlib import Path
import subprocess,tempfile
s=(Path(__file__).resolve().parents[1]/'app.html').read_text()
assert 'const yesterdayByStudent' not in s
assert "const prefilled = 0;" in s
bulk=s[s.index('function markUnmarkedPresent()'):s.index('\nasync function saveAttendance()')]
save=s[s.index('async function saveAttendance()'):s.index('\n',s.index('\n}',s.index('async function saveAttendance()'))+2)]
js=r'''const assert=require('assert');
const el={attDate:{value:'2026-12-10'},attBatch:{value:'A'},attProgress:{textContent:''},attList:{innerHTML:''},saveAttBtn:{disabled:false,textContent:''}};
const document={getElementById:k=>el[k]||null}; const user={id:'teacher'};const dashboardIsReady=()=>true;
let attendanceSaving=false,attendanceReadyKey='teacher|2026-12-10|A',attendanceStudents=[{id:'a',name:'A'},{id:'b',name:'B'}],attState={a:'absent',other:'present'},attendanceDirtyStudents=new Set(),attendanceBaseline=new Map([['a','absent'],['other','present']]),attendancePrefilled=0,attendanceLoadSequence=1;
let accepted=true, sent=null; const confirm=()=>accepted,toast=()=>{},show=()=>{},renderAttendancePage=()=>{},updateAttendanceProgress=()=>{};
const sb={from:()=>({upsert:async(rows)=>{sent=rows;return {error:null}}})};
''' + bulk + '\n' + save + r'''
(async()=>{accepted=false;markUnmarkedPresent();assert.equal(attState.b,undefined);accepted=true;markUnmarkedPresent();assert.equal(attState.a,'absent');assert.equal(attState.b,'present');assert.deepEqual([...attendanceDirtyStudents],['b']);await saveAttendance();assert.deepEqual(sent,[{student_id:'b',teacher_id:'teacher',date:'2026-12-10',status:'present'}]);assert.equal(attendanceDirtyStudents.size,0);console.log('PASS attendance: no yesterday prefill; confirm bulk; keep existing marks; save only changed selected students');})().catch(e=>{console.error(e);process.exit(1)});
'''
with tempfile.TemporaryDirectory() as t:
 p=Path(t)/'test.js';p.write_text(js);subprocess.run(['node',str(p)],check=True)
