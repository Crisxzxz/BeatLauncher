const origin = "https://crisxzxz.github.io";
const cors = {"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"};
const respond = (status: number, body: object) => new Response(JSON.stringify(body), {status, headers:{...cors,"Content-Type":"application/json","Cache-Control":"no-store"}});
Deno.serve(async req => {
 if(req.method==="OPTIONS") return new Response(null,{status:204,headers:cors});
 if(req.method!=="POST") return respond(405,{message:"Method not allowed"});
 if(req.headers.get("origin") && req.headers.get("origin")!==origin) return respond(403,{message:"Invalid origin"});
 const jwt=req.headers.get("authorization");
 if(!jwt || !/^Bearer [A-Za-z0-9._-]+$/i.test(jwt))return respond(401,{message:"Guest session required"});
 try {
  const url=Deno.env.get("SUPABASE_URL"), anon=Deno.env.get("SUPABASE_ANON_KEY"), service=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!url||!anon||!service)return respond(503,{message:"Registration unavailable"});
  const userRes=await fetch(url+"/auth/v1/user",{headers:{apikey:anon,Authorization:jwt}});
  if(!userRes.ok)return respond(401,{message:"Guest session expired. Try again."});
  const user=await userRes.json();
  if(!user.id||user.is_anonymous!==true||user.email)return respond(409,{message:"This session already has an account. Sign out before registering another."});
  if(Number(req.headers.get("content-length")||0)>4096)return respond(413,{message:"Request too large"});
  const raw=await req.text();if(raw.length>4096)return respond(413,{message:"Request too large"});
  let body;try{body=JSON.parse(raw);}catch{return respond(400,{message:"Invalid request"});}
  const username=typeof body.username==="string"?body.username.trim().toLowerCase():"", password=body.password;
  if(!/^[a-z0-9_]{3,20}$/.test(username)||!/[a-z0-9]/.test(username))return respond(400,{message:"Use 3–20 letters, numbers or underscores."});
  const clean=username.replace(/[013457]/g,(c: string)=>({"0":"o","1":"i","3":"e","4":"a","5":"s","7":"t"}[c]||c)).replace(/[^a-z]/g,"");
  if(/fuck|shit|bitch|cunt|nigger|nigga|faggot|whore|puta|puto|mierda|pendejo|cabron|joder|verga|maricon|imbecil|idiota|retard|nazi/.test(clean))return respond(400,{message:"Choose a different username."});
  if(typeof password!=="string"||password.length<8||new TextEncoder().encode(password).length>72)return respond(400,{message:"Password must be at least 8 characters and at most 72 UTF-8 bytes."});
  const adminHeaders={apikey:service,Authorization:"Bearer "+service,"Content-Type":"application/json"};
  const slot=await fetch(url+"/rest/v1/rpc/bl_username_slot95",{method:"POST",headers:adminHeaders,body:JSON.stringify({p_player:user.id})});
  if(!slot.ok)return respond(503,{message:"Registration temporarily unavailable"});
  if(await slot.json()!==true)return respond(429,{message:"Too many attempts. Try again later."});
  const alias=username+"@accounts.beatlauncher.invalid";
  // Convert only the verified guest's own account; the user ID and progress remain unchanged.
  const upgrade=await fetch(url+"/auth/v1/admin/users/"+encodeURIComponent(user.id),{method:"PUT",headers:adminHeaders,body:JSON.stringify({email:alias,password,email_confirm:true})});
  if(!upgrade.ok){const err=await upgrade.json().catch(()=>({}));const code=String(err.error_code||err.code||"");if(upgrade.status===422||upgrade.status===400){if(/email_exists|user_already_exists|identity_already_exists/.test(code)||/already.*(registered|exists)|duplicate/i.test(String(err.msg||err.message||"")))return respond(409,{message:"Username already taken. Choose another."});return respond(400,{message:"Could not create account. Choose a different username or stronger password."});}return respond(503,{message:"Registration temporarily unavailable"});}
  const upgraded=await upgrade.json();if(upgraded.id!==user.id||upgraded.email!==alias)return respond(503,{message:"Account update could not be verified"});
  return respond(200,{ok:true});
 } catch {return respond(503,{message:"Registration temporarily unavailable"});}
});