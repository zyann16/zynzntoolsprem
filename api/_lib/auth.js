const SUPABASE_URL = (process.env.SUPABASE_URL || '').replace(/\/+$/, '');
const SUPABASE_ANON_KEY = process.env.SUPABASE_ANON_KEY || '';

async function authenticateAndConsume(req) {
  const header = req.headers.authorization || req.headers.Authorization || '';
  const token = header.startsWith('Bearer ') ? header.slice(7).trim() : '';
  if (!token) {
    const e = new Error('Login diperlukan untuk menggunakan fitur ini.'); e.statusCode = 401; throw e;
  }
  if (!SUPABASE_URL || !SUPABASE_ANON_KEY) {
    const e = new Error('Konfigurasi SUPABASE_URL dan SUPABASE_ANON_KEY belum dipasang di Vercel.'); e.statusCode = 500; throw e;
  }
  const userRes = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
    headers: { apikey: SUPABASE_ANON_KEY, Authorization: `Bearer ${token}` },
    signal: AbortSignal.timeout(10000)
  });
  if (!userRes.ok) { const e = new Error('Sesi login tidak valid. Silakan login kembali.'); e.statusCode = 401; throw e; }
  const usageRes = await fetch(`${SUPABASE_URL}/rest/v1/rpc/consume_daily_usage`, {
    method: 'POST', headers: { apikey: SUPABASE_ANON_KEY, Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' }, body: '{}', signal: AbortSignal.timeout(10000)
  });
  const usage = await usageRes.json().catch(() => ({}));
  if (!usageRes.ok) { const e = new Error(usage.message || 'Tidak dapat memeriksa limit harian.'); e.statusCode = 429; throw e; }
  if (usage && usage.allowed === false) { const e = new Error(`Limit harian habis (${usage.used}/${usage.limit}). Coba lagi besok atau hubungi owner.`); e.statusCode = 429; throw e; }
  return { user: await userRes.json(), usage };
}
module.exports = { authenticateAndConsume };
