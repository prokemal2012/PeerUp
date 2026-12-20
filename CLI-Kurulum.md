Firebase, Resend, telefon doğrulama ve bulut kurulumu için yeni ayrıntılı rehber: [Firebase-Setup.md](Firebase-Setup.md). Mevcut yerel hesaplar korunur; sağlayıcı kurulumu tamamlanana kadar bulut dağıtımı etkin değildir.

# PeerUp · Terminal kurulumu

```sh
cd "/Users/kemaldemirsen/Documents/Codex/2026-10-10/us/outputs/PeerUp-Native"
npx --yes clerk@latest auth login
npx --yes clerk@latest init --app app_3KW9tXPwlTgSv9vvqyZ8Q5je7hq
npx --yes clerk@latest doctor
./"Configure Clerk.command"
./"Restart Backend.command"
```

1. İlk komuttan sonra tarayıcıda Clerk hesabına girişini tamamla.
2. SwiftUI projesi hazır; CLI web framework sorarsa yeni Next.js projesi oluşturma. Native SDK zaten entegre.
3. Clerk Dashboard’da Native API’yi aç ve `com.peerup.student.demo` bundle kimliğini kendi Apple App ID prefix’inle kaydet.
4. Dashboard → API Keys → **Publishable key** değerini Configure komutuna yapıştır. Secret key girme.
5. Restart komutu yalnızca bu projenin yerel sunucusunu durdurur ve yeni ayarlarla başlatır. Terminali açık tut.
6. Xcode’da PeerUp.xcodeproj dosyasını aç, iPhone simulator seç ve ⌘R’ye bas. Gerçek cihaz için kendi signing team’ini seç.

Sosyal giriş/passkey için Dashboard ayarlarına ek olarak webcredentials associated domain gerekir; ayrıntılar PeerUp-Native/Clerk-Setup.md dosyasında. Canlı Clerk girişi, sen bu ayarları tamamlayana kadar doğrulanmış değildir. Backend şu anda 8787 portunda yerel hesap modunda çalışıyor.
