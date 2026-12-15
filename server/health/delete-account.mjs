// Candidate replacement for the shared deletion endpoint, not deployed.
// Dependencies are trusted Auth adapters, never supplied by a request.
const response = (status, body) => new Response(JSON.stringify(body), {
  status, headers: {'content-type':'application/json','cache-control':'no-store'},
});
export function createDeleteAccountHandler({authenticate, reauthenticate, revokeSessions, deleteUser}) {
  return async request => {
    if (request.method !== 'POST') return response(405,{error:'method'});
    const match = /^Bearer ([^\s]+)$/i.exec(request.headers.get('authorization') ?? '');
    if (!match || match[1].length > 16384) return response(401,{error:'unauthorized'});
    try {
      const identity = await authenticate(match[1]);
      if (!identity?.id || !identity.email) return response(401,{error:'unauthorized'});
      const declared = Number(request.headers.get('content-length') ?? 0);
      if (declared > 8192 || !request.body) return response(400,{error:'confirmation'});
      const reader = request.body.getReader();
      const decoder = new TextDecoder('utf-8',{fatal:true});
      let size=0, raw='';
      try {
        while (true) {
          const {done,value}=await reader.read();
          if (done) break;
          size += value.byteLength;
          if (size>8192) { await reader.cancel(); return response(400,{error:'confirmation'}); }
          raw += decoder.decode(value,{stream:true});
        }
        raw += decoder.decode();
      } finally { reader.releaseLock(); }
      const input = JSON.parse(raw);
      if (!input || typeof input!=='object' || Array.isArray(input) ||
          Object.keys(input).some(k=>!['confirm','password'].includes(k)) ||
          input.confirm!=='EXCLUIR CONTA MIAU' || typeof input.password!=='string' ||
          !input.password || input.password.length>1024) return response(400,{error:'confirmation'});
      const fresh = await reauthenticate(identity,input.password);
      if (!fresh || fresh.id!==identity.id || !fresh.token) return response(403,{error:'reauthentication'});
      // Global logout first; if it fails, do not delete the account. If
      // deletion fails after logout, the user must sign in again to retry.
      if (!await revokeSessions(fresh.token)) return response(503,{error:'revocation_failed'});
      if (!await deleteUser(identity.id)) return response(502,{error:'delete_failed'});
      return response(200,{deleted:true});
    } catch { return response(503,{error:'request_failed'}); }
  };
}
