# Mahur Takip · Supabase Kurulumu

Sırayla yapın. Her adım bir öncekine bağlı.

## 1. Proje oluştur
1. https://supabase.com/dashboard → **New project**
2. İsim: `mahur-takip` · Bölge: **Central EU (Frankfurt)** · güçlü bir veritabanı şifresi (bir yere not edin)
3. Proje açılınca **Project Settings → API Keys** (veya **Data API**):
   - **Project URL** → `https://xxxx.supabase.co`
   - **Publishable key** → `sb_publishable_...`
   Bu ikisini Claude'a verin (bunlar gizli değildir, uygulamanın içine yazılır).
   **Secret / service_role anahtarını kimseyle paylaşmayın, uygulamaya yazmayın.**

## 2. Tabloları ve güvenliği kur
1. Sol menü **SQL Editor → New query**
2. `supabase/kurulum.sql` dosyasının tamamını yapıştırın → **Run**
3. Altta `Kurulum tamam · zamanlayici_sayisi = 2` görmelisiniz.

## 3. E-posta girişi (yalnızca aile)
1. **Authentication → Sign In / Providers**
   - **Email**: açık
   - **Allow new users to sign up**: **KAPALI** (dışarıdan kimse hesap açamaz)
   - **Confirm email**: açık kalabilir
2. **Authentication → Users → Add user → Create new user**
   - Her aile üyesi için e-posta + şifre girin, **Auto Confirm User** işaretli olsun.
3. Aynı e-postaları aile listesine ekleyin (SQL Editor'de, e-postaları değiştirip çalıştırın):
   ```sql
   insert into public.mahur_family (email) values
     ('anne@ornek.com'),
     ('baba@ornek.com')
   on conflict do nothing;
   ```
   Hesabı olsa bile bu listede olmayan biri hiçbir kaydı göremez ve bildirim açamaz.
4. **Authentication → URL Configuration → Site URL**: `https://erkamimam.github.io/mahur-takip/`
   (şifre sıfırlama e-postaları bu adrese yönlenir)

## 4. Bildirim fonksiyonu
1. Sol menü **Edge Functions → Deploy a new function → Via Editor**
2. Fonksiyon adı tam olarak: `mahur-push`
3. Editördeki örnek kodu silin, `supabase/functions/mahur-push/index.ts` içeriğini yapıştırın → **Deploy**
4. Fonksiyonun **Details / Settings** sekmesi → **Verify JWT** (Enforce JWT verification) → **KAPALI** → Save
   Kimlik ve aile kontrolünü fonksiyonun kendisi yapar; açık kalırsa zamanlayıcı çağrıları reddedilir.
5. Gizli anahtar eklemenize gerek yok: `SUPABASE_URL` ve sunucu anahtarı Supabase tarafından otomatik verilir.

## 5. Telefonda deneme
1. Uygulamayı GitHub Pages'ten açın (bildirim `localhost` dışında yalnızca **https** üzerinde çalışır).
2. **iPhone:** Safari → Paylaş → **Ana Ekrana Ekle**, uygulamayı ana ekrandan açın (iOS 16.4+).
   **Android:** Chrome yeterli; istenirse "Ana ekrana ekle".
3. Aile e-postasıyla giriş yapın.
4. Sağ üstteki **🔕** simgesine dokunun → izin verin → birkaç saniye içinde **"🔔 Uyku bildirimi açıldı"** deneme bildirimi gelmeli.
5. Bundan sonra Mahur uyandıktan sonra, yaşına göre uyku aralığı yaklaşınca bildirim gelir
   (22:00 – 07:00 arası sessiz).

## Sorun olursa
- **Zamanlayıcı çalışıyor mu?** SQL Editor:
  ```sql
  select status, return_message, start_time
  from cron.job_run_details
  where jobid in (select jobid from cron.job where jobname = 'mahur-uyku-bildirimi')
  order by start_time desc limit 10;
  ```
  Hiç kayıt yoksa: henüz bildirimi açan telefon yok (bu normal, boşuna istek atılmaz).
- **Fonksiyon günlüğü:** Edge Functions → mahur-push → **Logs**
- **"Bildirim için aile girişi gerekli"** hatası: e-posta `mahur_family` listesinde değil ya da oturum süresi dolmuş.
