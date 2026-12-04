import { createCipheriv, createDecipheriv, randomBytes } from "node:crypto";
const developmentKey = randomBytes(32);
const cookieName = "wayfinder_admin";
const rpcNames = new Set(["save_wayfinder_place","save_wayfinder_faculty","delete_wayfinder_faculty","wayfinder_admin_list_processes","wayfinder_admin_save_process","wayfinder_admin_list_users","wayfinder_admin_delete_user","wayfinder_admin_audit","wayfinder_admin_delete_place","wayfinder_admin_set_role","wayfinder_admin_map_list","wayfinder_admin_map_save", "wayfinder_admin_list_people", "save_wayfinder_person", "delete_wayfinder_person"]);
const pendingRefresh = new Map();
function failure(status,message){return Object.assign(new Error(message),{status});}
export function createAdminHandler(env=process.env) {
 const production=env.NODE_ENV === "production" || Boolean(env.VERCEL);
 const url=(env.SUPABASE_URL || env.VITE_SUPABASE_URL || "").replace(/\/$/, "");
 const anon=env.SUPABASE_ANON_KEY || env.VITE_SUPABASE_ANON_KEY;
 const key=env.ADMIN_SESSION_SECRET && /^[a-f0-9]{64}$/i.test(env.ADMIN_SESSION_SECRET) ? Buffer.from(env.ADMIN_SESSION_SECRET,"hex") : production ? null : developmentKey;
 function seal(session){const iv=randomBytes(12),cipher=createCipheriv("aes-256-gcm",key,iv);const data=Buffer.concat([cipher.update(JSON.stringify(session)),cipher.final()]);return Buffer.concat([iv,cipher.getAuthTag(),data]).toString("base64url");}
 function unseal(raw){try{const b=Buffer.from(raw,"base64url");const decipher=createDecipheriv("aes-256-gcm",key,b.subarray(0,12));decipher.setAuthTag(b.subarray(12,28));const s=JSON.parse(Buffer.concat([decipher.update(b.subarray(28)),decipher.final()]).toString());return s.deadline>Date.now()?s:null;}catch{return null;}}
 function cookie(res,session){res.setHeader("Set-Cookie",`${cookieName}=${session?seal(session):""}; Path=/api/admin; HttpOnly; SameSite=Strict; Max-Age=${session?Math.max(0,Math.floor((session.deadline-Date.now())/1000)):0}${production?"; Secure":""}`);}
 async function upstream(path,session,method="GET",body,contentType="application/json"){
  return fetch(`${url}${path}`,{method,headers:{apikey:anon,...(session?{Authorization:`Bearer ${session.access_token}`} : {}),"Content-Type":contentType},body,signal:AbortSignal.timeout(20000),redirect:"error"});
 }
 async function member(s){const r=await upstream("/rest/v1/rpc/is_wayfinder_admin",s,"POST","{}");if(!r.ok || await r.json()!==true)throw failure(403,"Administrator access is no longer active.");}
 function sessionData(auth,deadline){if(!auth.access_token||!auth.refresh_token||!auth.user?.id)throw failure(502,"Invalid authentication response.");return {access_token:auth.access_token,refresh_token:auth.refresh_token,expires_at:auth.expires_at || Math.floor(Date.now()/1000)+(auth.expires_in||3600),user:{id:auth.user.id,email:auth.user.email},deadline};}
 async function refresh(s){if(s.expires_at>Date.now()/1000+90)return s;let pending=pendingRefresh.get(s.refresh_token);if(!pending){pending=(async()=>{const r=await upstream("/auth/v1/token?grant_type=refresh_token",null,"POST",JSON.stringify({refresh_token:s.refresh_token}));if(!r.ok)throw failure(401,"Your session expired. Please sign in again.");return sessionData(await r.json(),s.deadline);})();pendingRefresh.set(s.refresh_token,pending);pending.finally(()=>{const timer=setTimeout(()=>pendingRefresh.delete(s.refresh_token),10000);timer.unref?.();}).catch(()=>{});}return pending;}
 async function bodyOf(req,limit){if(req.body!==undefined){const b=Buffer.isBuffer(req.body)?req.body:Buffer.from(typeof req.body==="string"?req.body:JSON.stringify(req.body));if(b.length>limit)throw failure(413,"Upload exceeds the allowed size.");return b;}let length=0;const chunks=[];for await(const part of req){length+=part.length;if(length>limit)throw failure(413,"Upload exceeds the allowed size.");chunks.push(part);}return Buffer.concat(chunks);}
 return async function handler(req,res){
  res.setHeader("Cache-Control","no-store");res.setHeader("Content-Type","application/json");res.setHeader("X-Content-Type-Options","nosniff");
  try{
   if(!url||!anon||!key||production&&!env.APP_ORIGIN)throw failure(503,"Admin server is not configured. Set the Supabase settings, APP_ORIGIN and ADMIN_SESSION_SECRET.");
   const expected=production ? new URL(env.APP_ORIGIN).origin : `http://${req.headers.host}`;
   if(req.headers["x-wayfinder-admin"]!=="1" || req.headers.origin && req.headers.origin!==expected || req.headers["sec-fetch-site"]==="cross-site")throw failure(403,"This request must come from the WayFinder portal.");
   if(!production&&!/^(localhost|127\.0\.0\.1)(:\d+)?$/.test(req.headers.host||""))throw failure(403,"Local admin sessions require localhost.");
   const parsed=new URL(req.url,expected),path=parsed.pathname.replace(/^\/api\/admin\//,"");
   const raw=(req.headers.cookie||"").split(";").map(v=>v.trim()).find(v=>v.startsWith(cookieName+"="))?.slice(cookieName.length+1);
   let session=raw?unseal(raw):null;
   const send=(status,data)=>{res.statusCode=status;res.end(JSON.stringify(data));};
   if(path==="logout" && req.method==="POST"){cookie(res,null);if(session){const r=await upstream("/auth/v1/logout?scope=local",session,"POST");if(!r.ok&&r.status!==401)throw failure(502,"Sign-out could not be confirmed. Please retry.");}return send(200,{ok:true});}
   if(path==="login" && req.method==="POST"){
    let input;try{input=JSON.parse((await bodyOf(req,16384)).toString());}catch{throw failure(400,"Enter an email and password.");}
    if(typeof input.email!=="string"||typeof input.password!=="string")throw failure(400,"Enter an email and password.");
    const r=await upstream("/auth/v1/token?grant_type=password",null,"POST",JSON.stringify({email:input.email,password:input.password}));
    if(!r.ok)throw failure(r.status===429?429:401,"Sign-in failed. Check your credentials or try again later.");
    session=sessionData(await r.json(),Date.now()+8*60*60*1000);await member(session);cookie(res,session);return send(200,{user:session.user,expires_at:session.expires_at});
   }
   if(!session)throw failure(401,"Please sign in to the admin portal.");
   const previous=session;session=await refresh(session);await member(session);if(session!==previous)cookie(res,session);
   if(path==="session"&&req.method==="GET")return send(200,{user:session.user,expires_at:session.expires_at});
   let destination;
   if(path.startsWith("rest/")){
    const resource=path.slice(5);if(req.method==="GET"&&["wayfinder_admin_places","wayfinder_admin_faculty"].includes(resource) || req.method==="POST"&&resource.startsWith("rpc/")&&rpcNames.has(resource.slice(4)))destination="/rest/v1/"+resource+parsed.search;
   }else if(req.method==="POST"&&/^storage\/building-photos\/[a-zA-Z0-9][a-zA-Z0-9_-]{0,199}\/[a-f0-9-]+\.(png|jpg|webp)$/.test(path))destination="/storage/v1/object/"+path.slice(8);
   if(!destination)throw failure(404,"Admin endpoint not found.");
   const storage=path.startsWith("storage/");const contentType=storage?req.headers["content-type"]:"application/json";
   if(storage&&!["image/png","image/jpeg","image/webp"].includes(contentType))throw failure(400,"Choose a PNG, JPG or WEBP image.");
   const data=req.method==="POST"?await bodyOf(req,storage?4*1024*1024:1024*1024):undefined;
   const result=await upstream(destination,session,req.method,data,contentType);res.statusCode=result.status;res.end(await result.text());
  }catch(error){if(error.status===401||error.status===403)cookie(res,null);res.statusCode=error.status||502;res.end(JSON.stringify({message:error.status?error.message:"The admin service is temporarily unavailable. Try again."}));}
 };
}
