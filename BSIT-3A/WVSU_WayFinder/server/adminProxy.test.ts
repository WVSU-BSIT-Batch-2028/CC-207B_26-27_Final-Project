// @vitest-environment node
import {afterEach,describe,it,expect,vi} from "vitest";
import {createAdminHandler} from "./adminProxy.mjs";
const env={NODE_ENV:"production",APP_ORIGIN:"https://app.test",ADMIN_SESSION_SECRET:"ab".repeat(32),SUPABASE_URL:"https://db.test",SUPABASE_ANON_KEY:"anon"};
const auth={access_token:"private-access",refresh_token:"private-refresh",expires_at:Math.floor(Date.now()/1000)+3600,user:{id:"admin",email:"admin@test"}};
function response(data:unknown,status=200){return new Response(JSON.stringify(data),{status});}
async function call(handler:any,path:string,method="GET",body?:unknown,cookie?:string,headers:Record<string,string>={}){const result:any={headers:{},statusCode:200,setHeader(k:string,v:string){this.headers[k]=v;},end(v:string){this.body=v;}};await handler({url:"/api/admin/"+path,method,body,headers:{host:"app.test",origin:"https://app.test","x-wayfinder-admin":"1",cookie,...headers}},result);return result;}
afterEach(()=>vi.unstubAllGlobals());
describe("HTTP-only admin proxy",()=>{
 it("encrypts cookies, never returns tokens, authenticates REST and blocks arbitrary targets",async()=>{
  const fetchMock=vi.fn(async(input:any,init:any)=>{if(String(input).includes("/token"))return response(auth);expect(init.headers.Authorization).toBe("Bearer private-access");return response(String(input).includes("is_wayfinder_admin")?true:[]);});vi.stubGlobal("fetch",fetchMock);
  const handler=createAdminHandler(env);const login=await call(handler,"login","POST",{email:"admin@test",password:"password"});expect(login.statusCode).toBe(200);expect(login.body).not.toMatch(/private-|access_token|refresh_token/);
  const cookie=login.headers["Set-Cookie"];expect(cookie).toContain("HttpOnly");expect(cookie).toContain("Secure");expect(cookie).toContain("SameSite=Strict");expect(cookie).not.toContain("private-");
  expect((await call(handler,"session","GET",undefined,cookie)).statusCode).toBe(200);
  expect((await call(handler,"rest/wayfinder_admin_places?limit=25","GET",undefined,cookie)).body).toBe("[]");
  expect((await call(handler,"rest/auth.users","GET",undefined,cookie)).statusCode).toBe(404);
  expect((await call(handler,"rest/rpc/arbitrary_function","POST",{},cookie)).statusCode).toBe(404);
  expect((await call(handler,"session","GET",undefined,cookie+"tampered",{origin:"https://evil.test"})).statusCode).toBe(403);
  expect((await call(handler,"session","GET",undefined,"wayfinder_admin=bad")).statusCode).toBe(401);
 });
 it("rejects non-admin logins and revoked sessions",async()=>{
  let allowed=true;vi.stubGlobal("fetch",vi.fn(async(input:any)=>response(String(input).includes("/token")?auth:allowed)));
  const handler=createAdminHandler(env),login=await call(handler,"login","POST",{email:"a",password:"p"});allowed=false;
  expect((await call(handler,"session","GET",undefined,login.headers["Set-Cookie"])).statusCode).toBe(403);
  const denied=await call(handler,"login","POST",{email:"a",password:"p"});expect(denied.statusCode).toBe(403);expect(denied.headers["Set-Cookie"]).toContain("Max-Age=0");
 });
 it("refreshes server-side and clears the cookie on logout",async()=>{
  vi.stubGlobal("fetch",vi.fn(async(input:any)=>{const u=String(input);return response(u.includes("grant_type=password")?{...auth,expires_at:1}:u.includes("grant_type=refresh_token")?{...auth,access_token:"new-private"}:true);}));
  const handler=createAdminHandler(env),login=await call(handler,"login","POST",{email:"a",password:"p"});const session=await call(handler,"session","GET",undefined,login.headers["Set-Cookie"]);expect(session.statusCode).toBe(200);expect(session.headers["Set-Cookie"]).toBeTruthy();expect(session.body).not.toContain("new-private");
  const logout=await call(handler,"logout","POST",undefined,session.headers["Set-Cookie"]);expect(logout.headers["Set-Cookie"]).toContain("Max-Age=0");
 });
 it("fails closed without a production secret and rejects cross-origin and missing CSRF headers",async()=>{
  expect((await call(createAdminHandler({...env,ADMIN_SESSION_SECRET:""}),"session")).statusCode).toBe(503);
  expect((await call(createAdminHandler(env),"login","POST",{},undefined,{"x-wayfinder-admin":""})).statusCode).toBe(403);
 });
});
