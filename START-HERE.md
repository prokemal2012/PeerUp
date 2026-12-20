# Open the updated PeerUp app

Keep using this `PeerUp-Native` folder. All future updates are applied here, without new project copies or delivery ZIPs.

1. Open PeerUp.xcodeproj in Xcode, select an iPhone simulator and press Command-R. Physical installation requires your Apple signing team.
2. Keep the updated Start Network Backend.command running. Other devices must be on the Mac’s local network.
3. Sign in through native Clerk fields and finish the existing learning-profile onboarding.
4. On Home, choose Öğrenme yolumu oluştur. Set the subject, level and practice difficulty. The roadmap saves first; each lesson prepares on entry and is cached.
5. Read the concept, reveal example steps, try the independent problem, ask for hints, then take its five-question check. Written AI feedback is optional and preserves your input on errors.
6. To teach, open Eğitmen başvurusu. Complete the four steps, subject questions and teaching example. AI gives a recommendation and feedback; a coordinator reviews it before granting tutoring access.
7. A coordinator can see AI scores and the actual teaching example in the existing coordinator panel. The owner can grant that role to an enrolled Clerk user with Backend/server.py --promote-clerk-user.
8. Open Profil > Kapağı değiştir, choose or upload a cover, then press Kapağı kaydet. It saves directly to your profile. Use Profili düzenle > Profili kaydet for other profile changes.
9. Open an educator's Puanlar ve yorumlar page to inspect ratings and filter recent comments. Puan ver ve yorum yaz appears when you have a completed learning session with that educator; select the session, choose stars and submit your review.

Save/create/submit actions stay above the bottom dock. If course creation is disabled, describe a goal of at least 12 characters and enable AI sharing consent. Educator application steps show validation messages and scroll to errors. You can dismiss the keyboard by scrolling or using Bitti.

10. In Ayarlar, use custom learning preferences, the reduced-motion switch or cache control. New DM requests require consent by default; the messaging preference can change that.
11. Failed messages offer Yeniden dene or Kaldır. New typing stays intact during delivery. Load older history with Önceki mesajları yükle. Review voice recordings before sending.

The server uses http://Kemal-MacBook-Air.local:8787. Existing private configuration, users and records are preserved. See Verification.md for tests, live sample checks and limitations.
