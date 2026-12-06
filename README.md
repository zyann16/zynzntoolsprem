# ZYANXAN AM TOOLS — Neo-Brutalism

Website statis untuk GitHub + Vercel, dengan Supabase Anonymous Authentication (tanpa halaman login/daftar), profile dengan upload foto, role OWNER/USER, status PREMIUM, Global Chat realtime, pengumuman, request fitur, pengaturan banner, kontak owner, dan limit harian.

## Penting: status fitur
- Tidak ada halaman login maupun register. Pengunjung otomatis dibuatkan sesi anonim Supabase saat pertama membuka website.
- Dashboard, Global Chat, Profile, dan Request Fitur dapat digunakan tanpa mengetik email/password.
- Username dan foto profil dapat diatur dari menu Profile.
- Aktifkan Anonymous Sign-Ins pada Supabase Authentication sebelum deploy.
- Role: OWNER dan USER. Semua akun baru otomatis USER; hanya UUID yang dipasang manual oleh pemilik melalui SQL Editor yang menjadi OWNER. PREMIUM adalah status tambahan di `profiles.premium`, bukan role.
- OWNER: pengaturan pengumuman/banner/kontak/limit, kelola seluruh user, premium, dan request fitur.
- USER: memakai fitur dan mengirim request/chat.
- Alight Motion QSR endpoint disimpan di Vercel serverless functions. API key tidak berada di browser.
- HD Foto, HD Video, dan AI ZYANXAN sudah memiliki halaman UI, tetapi belum dihubungkan ke API karena belum ada endpoint gratis yang dikonfirmasi. Jangan mengisi endpoint berbayar jika targetnya seluruh tools gratis.

## 1. Supabase
1. Buka Supabase project yang sudah dibuat.
2. Masuk SQL Editor.
3. Jalankan seluruh isi `supabase-zyanxan-am-tools.sql` satu kali.
4. Buka Authentication → Sign In / Providers (atau User Signups), aktifkan **Allow anonymous sign-ins / Anonymous Sign-Ins**. Tidak perlu mengaktifkan form Email login/register.
5. Buka Project Settings → API. Salin Project URL dan publishable key (atau anon key lama).
6. Edit `supabase-config.js`:
   - `url`: Project URL.
   - `anonKey`: publishable/anon key.
   Jangan pernah menaruh `service_role` key di sini.
7. Buka website setelah deploy; sesi anonim akan dibuat otomatis.
8. Buka Supabase → Authentication → Users, cari pengguna anonim pertama milik owner dan salin UUID-nya.
9. Di SQL Editor jalankan perintah berikut dengan UUID akun owner:

```sql
insert into public.user_roles(user_id, role)
values ('UUID-AKUN-OWNER', 'OWNER')
on conflict (user_id) do update set role = 'OWNER';
```

Index database hanya mengizinkan satu akun OWNER. Setelah role OWNER dipasang, menu Owner otomatis muncul hanya pada akun tersebut. Jangan berikan UUID owner atau akses dashboard Supabase kepada orang lain.

## 2. Vercel Environment Variables
Tambahkan pada Vercel → Project → Settings → Environment Variables:

| Variable | Value |
|---|---|
| `QSR_API_BASE_URL` | `https://api.qsr.web.id` |
| `QSR_API_KEY` | API key QSR milik pemilik website |
| `SUPABASE_URL` | Project URL Supabase |
| `SUPABASE_ANON_KEY` | Publishable/anon key Supabase |

`SUPABASE_ANON_KEY` di Vercel digunakan server untuk memvalidasi token sesi dan memanggil RPC limit. Kunci ini bukan service role. Jangan pernah memasukkan service_role key ke frontend.

Setelah menambahkan Environment Variables, lakukan Redeploy.

## 3. GitHub + Vercel
1. Ekstrak ZIP.
2. Upload semua ISI folder project ke root repository GitHub. Pastikan `index.html`, `style.css`, `app.js`, `supabase-config.js`, `api/`, `assets/`, dan file SQL/README ada di root.
3. Hubungkan repository ke Vercel atau tunggu auto-deploy jika sudah terhubung.
4. Isi Environment Variables seperti di atas lalu Redeploy.
5. Buka website, atur username pada Profile, lalu tes Global Chat tanpa login/register.

## 4. Alight Motion QSR
`POST /api/alight/send` dan `POST /api/alight/verify` memerlukan sesi anonim Supabase otomatis. Sebelum memanggil QSR, backend memvalidasi bearer token ke Supabase dan menjalankan RPC `consume_daily_usage()` untuk memeriksa limit harian. OWNER dan akun PREMIUM tidak terkena limit standar; USER biasa mengikuti limit yang ditetapkan OWNER.

## 5. Global Chat
Tabel `global_chat_messages` menyimpan pesan. Nama, role, dan status premium ditentukan oleh trigger database, bukan input dari browser. Realtime diaktifkan untuk pesan baru. RLS membatasi akses baca/tulis ke sesi anonim Supabase yang sudah dibuat otomatis. Tabel lama `chat_user_roles` dimigrasikan: VIP menjadi status PREMIUM; role ADMIN lama diturunkan menjadi USER.

## 6. Catatan sebelum publik
- Pastikan Anonymous Sign-Ins aktif dan konfigurasi CAPTCHA/anti-spam sesuai kebutuhan publik.
- Aktifkan CAPTCHA/anti-spam di Supabase jika chat dibuka untuk publik luas.
- Limit harian saat ini diterapkan pada endpoint QSR Alight Motion. Modul HD Foto/HD Video/AI belum memiliki backend/API aktif.
- Status FREE berarti website tidak mengenakan biaya dari pemilik website. API pihak ketiga dapat memiliki kuota, kebijakan, atau biaya sendiri; verifikasi dahulu sebelum mengaktifkannya.


## Tanpa login/register
Website memakai Supabase Anonymous Sign-In. Aktifkan fitur Anonymous Sign-Ins pada Authentication settings. Sesi anonim tersimpan di browser/perangkat; jika data browser dihapus atau pengguna pindah perangkat, identitas anonim dapat hilang. OWNER ditetapkan satu kali melalui UUID sesi anonim di SQL Editor. Jangan membagikan service_role key.


## ZYANXAN AI Hybrid (OpenRouter)

AI ZYANXAN uses `POST /api/ai/chat`. The browser sends the current Supabase access token and recent conversation messages. The server verifies the token with Supabase Auth before calling OpenRouter. The OpenRouter key is never included in frontend JavaScript.

### Vercel Environment Variables

Add under **Project → Settings → Environment Variables** for Production (and Preview/Development if needed):

- `OPENROUTER_API_KEY` — secret API key from OpenRouter.
- `OPENROUTER_MODEL` — exact model slug selected from the OpenRouter model catalog.
- `OPENROUTER_SITE_URL` — optional public website URL for attribution.
- Keep existing `SUPABASE_URL` and `SUPABASE_ANON_KEY` unchanged.
- Keep existing QSR variables unchanged.

After saving variables, redeploy. Do not add `OPENROUTER_API_KEY` to `supabase-config.js`, `app.js`, or frontend-exposed variables.

### AI modes

- **AI Chat**: general conversation.
- **Website Assistant**: answers using the website facts documented in `api/ai/chat.js`.

Chat history is held in page memory only. It resets on refresh or when Chat Baru is selected. The endpoint verifies the Supabase session but does not consume the existing daily usage quota for other tools. Set an OpenRouter key budget/limit and choose a model with suitable pricing before enabling public access.

No new Supabase SQL migration is required. The AI addition does not intentionally change Alight Motion, Global Chat, OWNER/USER roles, profile, or existing Supabase SQL logic.
