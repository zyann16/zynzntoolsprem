const API_BASE_URL = (process.env.QSR_API_BASE_URL || 'https://api.qsr.web.id').replace(/\/+$/, '');

function sendJson(res, status, payload) {
  res.status(status).setHeader('Content-Type', 'application/json; charset=utf-8');
  res.setHeader('Cache-Control', 'no-store');
  return res.end(JSON.stringify(payload));
}

function readBody(req) {
  if (req.body && typeof req.body === 'object') return Promise.resolve(req.body);
  if (typeof req.body === 'string') {
    try { return Promise.resolve(JSON.parse(req.body)); }
    catch { return Promise.reject(new Error('Format JSON tidak valid.')); }
  }
  return new Promise((resolve, reject) => {
    let raw = '';
    req.on('data', chunk => {
      raw += chunk;
      if (raw.length > 12000) {
        reject(new Error('Ukuran permintaan terlalu besar.'));
        req.destroy();
      }
    });
    req.on('end', () => {
      try { resolve(raw ? JSON.parse(raw) : {}); }
      catch { reject(new Error('Format JSON tidak valid.')); }
    });
    req.on('error', reject);
  });
}

function validEmail(email) {
  return typeof email === 'string' && email.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
}

async function callQsr(path, params) {
  const apiKey = process.env.QSR_API_KEY;
  if (!apiKey) {
    const error = new Error('Konfigurasi QSR_API_KEY belum tersedia di Vercel.');
    error.statusCode = 500;
    throw error;
  }

  const url = new URL(`${API_BASE_URL}${path}`);
  url.searchParams.set('apikey', apiKey);
  for (const [key, value] of Object.entries(params)) url.searchParams.set(key, value);

  const response = await fetch(url, {
    method: 'GET',
    headers: { Accept: 'application/json' },
    signal: AbortSignal.timeout(15000)
  });

  const raw = await response.text();
  let data;
  try { data = JSON.parse(raw); }
  catch { data = { message: raw.slice(0, 1000) || 'Respons API tidak dapat dibaca.' }; }

  if (!response.ok) {
    const error = new Error(data?.message || `Yj API merespons HTTP ${response.status}.`);
    error.statusCode = 502;
    throw error;
  }
  return data;
}

module.exports = { sendJson, readBody, validEmail, callQsr };
