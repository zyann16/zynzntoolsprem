const OPENROUTER_URL = 'https://openrouter.ai/api/v1/chat/completions';
const WEBSITE_CONTEXT = `Kamu adalah ZYANXAN AI, asisten resmi di website ZYANXAN AM TOOLS.
Informasi website yang diketahui:
- Website memiliki Dashboard, Alight Motion, HD Foto, HD Video, AI ZYANXAN, Global Chat, Profile, Pengumuman, Request Fitur, Hubungi Owner, dan Menu Owner.
- Fitur Alight Motion memakai backend QSR melalui endpoint internal /api/alight/send dan /api/alight/verify.
- Supabase dipakai untuk sesi pengguna, profil, role OWNER/USER, global chat, pengumuman, dan request fitur.
- HD Foto dan HD Video pada versi project ini masih berupa antarmuka yang menunggu integrasi endpoint penyedia.
- Menu Owner hanya tersedia untuk role OWNER.
- AI Chat adalah percakapan umum. Website Assistant membantu menjelaskan fitur dan panduan website.
Aturan:
- Jawab dalam Bahasa Indonesia yang jelas, ramah, dan ringkas kecuali pengguna meminta bahasa lain.
- Jangan mengarang status API, harga, kuota, endpoint, atau fitur yang belum tersedia.
- Jika informasi tidak diketahui, katakan belum ada informasinya.
- Jangan pernah meminta atau menampilkan password, token sesi, API Key, service_role key, atau rahasia lain.
- Jangan mengaku bisa mengubah database, akun, role, atau menjalankan tools secara langsung.
- Untuk pertanyaan di luar website, tetap bantu secara umum dengan aman.`;
function sendJson(res, status, payload) { res.statusCode=status; res.setHeader('Content-Type','application/json; charset=utf-8'); res.setHeader('Cache-Control','no-store'); res.end(JSON.stringify(payload)); }
module.exports = async function handler(req,res) {
  if(req.method!=='POST') return sendJson(res,405,{error:'Method tidak diizinkan.'});
  const apiKey=process.env.OPENROUTER_API_KEY, model=process.env.OPENROUTER_MODEL;
  const supabaseUrl=(process.env.SUPABASE_URL||'').replace(/\/+$/,''), supabaseKey=process.env.SUPABASE_ANON_KEY;
  if(!apiKey||!model) return sendJson(res,503,{error:'Konfigurasi OPENROUTER_API_KEY atau OPENROUTER_MODEL belum dipasang di Vercel.'});
  if(!supabaseUrl||!supabaseKey) return sendJson(res,503,{error:'Konfigurasi Supabase backend belum lengkap di Vercel.'});
  const auth=req.headers.authorization||'', token=auth.startsWith('Bearer ')?auth.slice(7).trim():'';
  if(!token) return sendJson(res,401,{error:'Sesi pengguna tidak ditemukan. Muat ulang website.'});
  try {
    const userResponse=await fetch(`${supabaseUrl}/auth/v1/user`,{headers:{apikey:supabaseKey,Authorization:`Bearer ${token}`},signal:AbortSignal.timeout(10000)});
    if(!userResponse.ok) return sendJson(res,401,{error:'Sesi tidak valid. Muat ulang website.'});
    const user=await userResponse.json(); if(!user||!user.id) return sendJson(res,401,{error:'Pengguna tidak terverifikasi.'});
    const body=req.body&&typeof req.body==='object'?req.body:{}; const mode=body.mode==='website'?'website':'chat';
    if(!Array.isArray(body.messages)||body.messages.length<1||body.messages.length>12) return sendJson(res,400,{error:'Format percakapan tidak valid.'});
    const messages=[];
    for(const item of body.messages){ if(!item||!['user','assistant'].includes(item.role)||typeof item.content!=='string') return sendJson(res,400,{error:'Isi pesan tidak valid.'}); const content=item.content.trim(); if(!content||content.length>2000) return sendJson(res,400,{error:'Setiap pesan maksimal 2.000 karakter.'}); messages.push({role:item.role,content}); }
    if(messages[messages.length-1].role!=='user') return sendJson(res,400,{error:'Pesan terakhir harus berasal dari pengguna.'});
    const systemPrompt=mode==='website'?WEBSITE_CONTEXT+'\nMode aktif: Website Assistant. Prioritaskan panduan penggunaan website ZYANXAN AM TOOLS.':'Kamu adalah ZYANXAN AI, asisten percakapan yang ramah dan membantu. Jawab dalam Bahasa Indonesia secara jelas, akurat, dan aman. Jangan meminta atau membocorkan kredensial rahasia. Jika pertanyaan tentang fitur website ZYANXAN, gunakan hanya fakta yang diketahui berikut: '+WEBSITE_CONTEXT;
    const origin=req.headers.origin||process.env.OPENROUTER_SITE_URL||'';
    const headers={Authorization:`Bearer ${apiKey}`,'Content-Type':'application/json','X-OpenRouter-Title':'ZYANXAN AM TOOLS'};
    if(origin&&/^https?:\/\//i.test(origin)) headers['HTTP-Referer']=origin;
    const aiResponse=await fetch(OPENROUTER_URL,{method:'POST',headers,body:JSON.stringify({model,messages:[{role:'system',content:systemPrompt},...messages],temperature:0.7,max_tokens:700,provider:{allow_fallbacks:true}}),signal:AbortSignal.timeout(45000)});
    const result=await aiResponse.json().catch(()=>({}));
    if(!aiResponse.ok){const detail=result?.error?.message||result?.message||'';const msg=aiResponse.status===401?'API Key OpenRouter ditolak. Periksa OPENROUTER_API_KEY.':aiResponse.status===402?'Kredit OpenRouter tidak mencukupi atau model memerlukan pembayaran.':aiResponse.status===429?'Batas permintaan OpenRouter tercapai. Coba lagi nanti.':`Layanan AI sedang bermasalah (HTTP ${aiResponse.status}).`;console.error('OpenRouter request failed:',aiResponse.status,String(detail).slice(0,300));return sendJson(res,aiResponse.status===429?429:502,{error:msg});}
    const reply=result?.choices?.[0]?.message?.content; if(typeof reply!=='string'||!reply.trim()) return sendJson(res,502,{error:'Model AI tidak mengirim jawaban teks.'});
    return sendJson(res,200,{reply:reply.trim(),model:result.model||model});
  } catch(error){console.error('ZYANXAN AI error:',error);const timeout=error&&(error.name==='TimeoutError'||error.name==='AbortError');return sendJson(res,timeout?504:500,{error:timeout?'Permintaan AI terlalu lama. Coba lagi.':'Terjadi kesalahan pada server AI.'});}
};
