import {useEffect,useState} from 'react';
import {Link,useParams} from 'react-router-dom';
import {CAMPUS,W,enc,useWF} from '../core';
import {liveProcesses,liveProcess,isLiveConfigured} from '../../lib/data/live';
import type {ProcessGuide,ProcessStep} from '../../lib/types';
import {catalog,floorLabel} from '../data/mapCatalog';
import {Bar,Tabs} from '../ui/chrome';
import {CampusMap} from './Map';

const downloads='https://wvsu.edu.ph/resources/downloadable/';
const pdf='https://wvsu.edu.ph/files/pdf/downloads/';
export function processGroup(p:ProcessGuide){const name=(p.id+' '+p.name).toLowerCase();return /scholar|subsidy|financial|grant|tes\b/.test(name)?'Scholarships & assistance':/organization|activity|accreditation|permit/.test(name)?'Student activities':/dormitory|housing|health/.test(name)?'Student services':'Academic requests';}
function samples():ProcessGuide[]{return Object.entries(W.processes).map(([id,p]:[string,any])=>({id,name:p.title,summary:p.intro,beforeYouStart:'Demo guide. Confirm actual requirements and office order with the university.',requirements:[{position:1,kind:'note',text:'Sample procedure for demonstration.'}],steps:p.steps.map((s:any,i:number)=>({position:i+1,title:s.title,action:[s.body,...(s.fields||[])].filter(Boolean).join('\n')})),isDemo:true}));}
export function processLinks(p:ProcessGuide){
 const links:{title:string;url:string}[]=[];
 const add=(title:string,path:string)=>links.push({title,url:pdf+path});
 if(p.id==='leave_of_absence')add('Leave of Absence · REG-SOI-02-F07','registrar/WVSU-REG-SOI-02-F07.pdf');
 if(p.id==='within_campus_activity_permit'||p.id==='activity')add('Within-campus Permit B','osa/WVSU-OSA-SOI-02-F01.pdf');
 if(p.id==='off_campus_activity_permit'||p.id==='activity')add('Off-campus Permit B','osa/WVSU-OSA-SOI-02-F03.pdf');
 if(p.id.includes('campus_activity_permit')||p.id==='activity')add('Parent / guardian consent','osa/WVSU-OSA-SOI-02-F02.pdf');
 if(p.id==='within_campus_activity_permit')add('Permit to use physical facilities','admin/WVSU-ADM-SOI-01-F01.pdf');
 if(p.id==='student_organization_accreditation')add('Organization accreditation · F01–F08','osa/WVSU-OSA-SOI-03-F01.pdf');
 if(p.source?.toLowerCase().includes('student handbook'))add('Student Handbook · 2022 edition','osa/2022-student-handbook.pdf');
 links.push({title:'Official WVSU downloads and forms',url:downloads});return links;
}
export function processOffices(step:ProcessStep){
 const text=(step.title+' '+step.action).toLowerCase(),ids=step.officePlaceId?[step.officePlaceId]:[
  ...(/registrar|admission and records/.test(text)?['office-administration-f1-registrar']:[]),
  ...(/student affairs|\bosa\b/.test(text)?['office-hometel-f2-office-of-the-student-affairs']:[])];
 return ids.flatMap(id=>{const room=catalog.rooms.find(r=>r.id===id),building=catalog.buildings.find(b=>b.id===room?.building_id);return room&&building?[{id,name:room.name,building:building.app,floor:room.floor,shape:W.places[building.app]?.shape,buildingName:W.places[building.app]?.name,route:`/map/place/${building.app}?room=${enc(id)}`}]:[];});
}
function useGuides(id?:string){
 const {demo}=useWF(),[records,setRecords]=useState<ProcessGuide[]>([]),[error,setError]=useState(''),[loading,setLoading]=useState(true),[version,setVersion]=useState(0);
 useEffect(()=>{let active=true;setLoading(true);setError('');
 const request=demo?Promise.resolve(samples().filter(p=>!id||p.id===id)):!isLiveConfigured?Promise.reject(new Error('Connect to Supabase to view process guides.')):id?liveProcess(id).then(p=>p?[p]:[]):liveProcesses('');
 request.then(rows=>{if(active)setRecords(rows);}).catch(()=>{if(active)setError('Could not load process guides. Check your connection and retry.');}).finally(()=>{if(active)setLoading(false);});return()=>{active=false;};
 },[demo,id,version]);return{records,error,loading,retry:()=>setVersion(v=>v+1),demo};
}
export function ProcessList({query}:{query:string}){
 const {records,error,loading,retry,demo}=useGuides(),[group,setGroup]=useState('All guides'),[search,setSearch]=useState(query);
 useEffect(()=>setSearch(query),[query]);
 if(loading)return <p role="status">Loading process guides…</p>;
 if(error)return <div className="card stack"><p role="alert">{error}</p><button className="btn outline" onClick={retry}>Retry</button></div>;
 const groups=[...new Set(records.map(processGroup))].sort(),filtered=records.filter(p=>(group==='All guides'||processGroup(p)===group)&&[p.name,p.summary,p.beforeYouStart,...p.requirements.map(r=>r.text),...p.steps.flatMap(s=>[s.title,s.action])].join(' ').toLowerCase().includes(search.toLowerCase()));
 return <div className="stack gap-16"><div className="row"><h2 className="h2 grow">Process guides</h2><button className="link" onClick={retry}>Refresh</button></div><p className="small">{records.length} {demo?'sample':'published'} guides · Requirements, forms and office maps</p>
 <label className="field"><input aria-label="Search process guides" value={search} onChange={e=>setSearch(e.target.value)} placeholder="Search requirements, forms or offices"/></label>
 <div className="chips">{['All guides',...groups].map(g=><button className="chip" aria-pressed={group===g} key={g} onClick={()=>setGroup(g)}>{g}</button>)}</div>
 {!filtered.length&&<p className="note info">No matching guides. Try another search or category.</p>}
 {groups.map(g=>filtered.some(p=>processGroup(p)===g)&&<section key={g} className="stack gap-12"><h3 className="h3">{g}</h3>{filtered.filter(p=>processGroup(p)===g).sort((a,b)=>a.name.localeCompare(b.name)).map(p=><Link key={p.id} to={`/directory/process/${enc(p.id)}`} className="card stack gap-8"><h3 className="h3">{p.name} →</h3><p className="small">{p.summary}</p><span className="small">{p.steps.length} steps · {p.requirements.filter(r=>r.kind==='document').length} documents · {demo?'Sample':'Published'}</span></Link>)}</section>)}
 </div>;
}
export function ProcessDetails(){
 const {id=''}=useParams(),{records,error,loading,retry,demo}=useGuides(id),{S,set}=useWF();const p=records[0];
 const [prepared,setPrepared]=useState<number[]>([]);
 const offices=p?[...new Map(p.steps.flatMap(processOffices).map(o=>[o.id,o])).values()]:[],done=S.procDone[id]||[];
 return <section className={`view${S.signed?' has-tabs':''}`}><Bar title="Process guide" back="/directory?tab=processes" backLabel="Processes"/><div className="scroll" style={{top:60}}><div className="pad stack gap-16" style={{maxWidth:720,margin:'auto',paddingBottom:28}}>
 {loading?<p role="status">Loading process guide…</p>:error?<><p role="alert">{isLiveConfigured?error:"This process guide is unavailable."}</p><button onClick={retry}>Retry</button></>:!p?<p>This process guide is unavailable.</p>:<>
 <header className="card stack gap-12" style={{background:'var(--navy)',color:'white'}}><p className="eyebrow" style={{color:'var(--gold)'}}>{processGroup(p)}{demo?' · SAMPLE GUIDE':''}</p><h1 className="h1" style={{color:'white'}}>{p.name}</h1><p>{p.summary}</p><p>{p.steps.length} steps · {offices.length} mapped offices</p></header>
 <div className="card stack gap-8"><h2 className="h3">Your progress · {p.steps.filter(s=>done.includes(s.position)).length} / {p.steps.length}</h2><progress style={{width:'100%'}} value={p.steps.filter(s=>done.includes(s.position)).length} max={p.steps.length||1}/></div>
 {p.beforeYouStart&&<section className="note info"><p>{p.beforeYouStart}</p></section>}
 <h2 className="h2">Documents to prepare</h2>{p.requirements.filter(r=>r.kind==='document').map(r=><label key={r.position} className="card row"><input type="checkbox" checked={prepared.includes(r.position)} onChange={()=>setPrepared(a=>a.includes(r.position)?a.filter(v=>v!==r.position):[...a,r.position])}/><span>{r.text}</span></label>)}
 {id==='transcript'&&(demo?<p className="note info">Open WVSU Ticketon is available in Live Mode.</p>:<a className="btn outline" href={W.links.ticketon} target="_blank" rel="noopener noreferrer">Open WVSU Ticketon</a>)}
 <h2 className="h2">Official forms & references</h2><p className="small">Forms are supplementary references. Obtain personal documents from the issuing office.</p>{processLinks(p).map(r=><a key={r.url} className="card row" href={r.url} target="_blank" rel="noopener noreferrer"><span className="grow">{r.title}</span><span>Open ↗</span></a>)}
 {!!offices.length&&<h2 className="h2">Where to go</h2>}{offices.map(o=>{const shape=CAMPUS.shapes.find((s:any)=>s.name===o.shape);return <article key={o.id} className="card" style={{padding:0,overflow:'hidden'}}><div style={{height:160,overflow:'hidden',position:'relative',isolation:'isolate'}}><CampusMap focus={o.shape} sel={o.shape} noNeedle vb={shape?[shape.cx-90,shape.cy-50,180,100]:undefined}/></div><div className="stack gap-8" style={{padding:16,background:'white',position:'relative'}}><h3 className="h3">{o.name}</h3><p className="small">{o.buildingName} · {floorLabel(o.floor)}</p><Link className="btn outline" to={o.route}>View {o.name} on map</Link></div></article>;})}
 {p.requirements.some(r=>r.kind==='note')&&<details className="card"><summary className="h3">Important notes</summary>{p.requirements.filter(r=>r.kind==='note').map(r=><p key={r.position} className="small" style={{marginTop:12}}>{r.text}</p>)}</details>}
 <h2 className="h2">Follow the steps</h2>{p.steps.map((s,i)=><article key={s.position} className="card stack gap-12"><h3 className="h3">{i+1}. {s.title}</h3><p className="body">{s.action}</p>{processOffices(s).map(o=><Link key={o.id} className="btn outline" to={o.route}>{o.name} · map</Link>)}<label className="row"><input type="checkbox" checked={done.includes(s.position)} onChange={()=>set(d=>{const a=d.procDone[id]||[];d.procDone[id]=a.includes(s.position)?a.filter(v=>v!==s.position):[...a,s.position];})}/>Mark completed</label></article>)}
 {p.source&&<section className="card stack gap-8"><h2 className="h3">Source reference</h2><p className="small">{p.source}</p></section>}
 </>}
 </div></div>{S.signed&&<Tabs on="Directory"/>}</section>;
}
