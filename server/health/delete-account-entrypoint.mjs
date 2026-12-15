// Candidate STAGING-ONLY adapter for the shared deletion contract.
// Never deploy over the production function without independent review,
// verified Auth behavior and regression tests across every Miau app.
import {createDeleteAccountHandler} from './delete-account.mjs';

const origin= Deno.env.get('SUPABASE_URL')?.replace(/\/$/,'');
const publicKey=Deno.env.get('SUPABASE_ANON_KEY');
const adminKey=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
const staging=Deno.env.get('MIAU_ALLOW_STAGING_ACCOUNT_DELETE')==='true';
if (!staging || !origin || !publicKey || !adminKey ||
    new URL(origin).protocol!=='https:' ||
    new URL(origin).hostname==='gpdlrimrskohvgcanuod.supabase.co') {
  throw new Error('Deletion adapter requires a separate staging project');
}
const auth=(path, options={}, privileged=false)=>fetch(origin+'/auth/v1/'+path,{
  ...options,redirect:'error',signal:AbortSignal.timeout(10000),
  headers:{apikey:privileged?adminKey:publicKey,'content-type':'application/json',...options.headers},
});
function claims(token) {
  try {
    const segment=token.split('.')[1];
    return JSON.parse(atob(segment.replace(/-/g,'+').replace(/_/g,'/')));
  } catch {return null;}
}
Deno.serve(createDeleteAccountHandler({
  authenticate:async token=>{
    const r=await auth('user',{headers:{authorization:'Bearer '+token}});
    if(!r.ok)return null;
    const user=await r.json();
    const c=claims(token);
    if(!c || c.sub!==user.id || c.iss!==origin+'/auth/v1' ||
      c.aud!=='authenticated' || c.role!=='authenticated' ||
      !Number.isFinite(c.exp) || c.exp<=Date.now()/1000 || user.is_anonymous===true ||
      typeof c.session_id!=='string' || !user.email) return null;
    const mfa=Array.isArray(user.factors)&&user.factors.some(f=>f.status==='verified');
    if(mfa&&c.aal!=='aal2')return null;
    return {id:user.id,email:user.email};
  },
  reauthenticate:async (u,password)=>{
    const r=await auth('token?grant_type=password',{method:'POST',body:JSON.stringify({email:u.email,password})});
    if(!r.ok)return null;
    const fresh=await r.json();
    if(fresh.user?.id!==u.id || typeof fresh.access_token!=='string')return null;
    return {id:u.id,token:fresh.access_token};
  },
  revokeSessions:async token=>(await auth('logout?scope=global',{method:'POST',headers:{authorization:'Bearer '+token}})).ok,
  deleteUser:async id=>(await auth('admin/users/'+encodeURIComponent(id),{
    method:'DELETE',headers:{authorization:'Bearer '+adminKey},
  },true)).ok,
}));
