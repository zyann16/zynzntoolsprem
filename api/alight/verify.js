const { authenticateAndConsume } = require('../_lib/auth');
const { sendJson, readBody, validEmail, callQsr } = require('../_lib/qsr');

module.exports = async function handler(req, res) {
  if (req.method !== 'POST') {
    res.setHeader('Allow', 'POST');
    return sendJson(res, 405, { status: false, message: 'Gunakan metode POST.' });
  }
  try {
    await authenticateAndConsume(req);
    const body = await readBody(req);
    const email = String(body.email || '').trim();
    const link = String(body.link || '').trim();
    if (!validEmail(email)) return sendJson(res, 400, { status: false, message: 'Alamat email tidak valid.' });
    if (!link || link.length > 8000) return sendJson(res, 400, { status: false, message: 'Magic Link wajib diisi dan maksimal 8.000 karakter.' });
    let parsedLink;
    try { parsedLink = new URL(link); }
    catch { return sendJson(res, 400, { status: false, message: 'Format Magic Link tidak valid. Tempel tautan lengkap dari email.' }); }
    if (parsedLink.protocol !== 'https:') return sendJson(res, 400, { status: false, message: 'Magic Link harus menggunakan HTTPS.' });
    const result = await callQsr('/alight/verify', { email, link });
    return sendJson(res, 200, result);
  } catch (error) {
    const status = error.statusCode || (error.name === 'TimeoutError' ? 504 : 400);
    return sendJson(res, status, { status: false, message: error.name === 'TimeoutError' ? 'Yj API terlalu lama merespons. Coba lagi.' : error.message || 'Gagal memverifikasi Magic Link.' });
  }
};
