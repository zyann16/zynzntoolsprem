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
    if (!validEmail(email)) return sendJson(res, 400, { status: false, message: 'Alamat email tidak valid.' });
    const result = await callQsr('/alight/send', { email });
    return sendJson(res, 200, result);
  } catch (error) {
    const status = error.statusCode || (error.name === 'TimeoutError' ? 504 : 400);
    return sendJson(res, status, { status: false, message: error.name === 'TimeoutError' ? 'Yj API terlalu lama merespons. Coba lagi.' : error.message || 'Gagal mengirim Magic Link.' });
  }
};
