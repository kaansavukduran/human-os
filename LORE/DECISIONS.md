# DECISIONS: what was decided, why, and what was rejected?
Kabul ve ret kararları, tarihli, yalnız eklenir. Tam metin: [project_state/DECISIONS.md](../project_state/DECISIONS.md) (validator ve geçmiş ona bağlı).
Kurallar: silme, SUPERSEDED işaretle; giriş ≤ 5 satır; sahip kararında "Sahip: Kaan". Yeni giriş bu dosyanın sonuna eklenir.
Eski kayıtlar: [01 ADR-IMPL-002, D-003…D-013](decisions/01_ADR-IMPL-002_D-013.md) · [02 D-014…D-027](decisions/02_D-014_D-027.md) · [03 D-028…D-040](decisions/03_D-028_D-040.md) · [04 D-041…D-054](decisions/04_D-041_D-054.md).
Kaynakta D-001, D-002 ve ADR-IMPL-001 girişi yok; D-029 iki kez kullanılmış (D-029a/b).

## D-055 · 2026-12-03 · KABUL
Karar: Kasa açıkken parola değişimi aynı veri anahtarını yeni parolayla yeniden sarar; önce şu anki parola dosyadaki parola yuvasını bu oturumun anahtarına açmalı (S001, G-33).
Neden: Açık bırakılmış uygulamada biri şu anki parolayı bilmeden parola koyamasın; başka anahtardan geri konmuş yuva sessizce değiştirilmesin.
Reddedilen: Her satırı yeni anahtarla yeniden şifrelemek (D-062'de ayrı iş); yuva setini doğrulamak (D-064'te).
Kısıt/Etki: Yalnız satır 1, geçici dosya + yeniden adlandırmayla değişir; önceki kopya ve yedekler eski parolayla açılır. Ek: D-064.

## D-056 · 2026-12-03 · KABUL
Karar: Şifreli kasayı aynı anda tek süreç açar: boş `<vault>.open-lock` dosyasında özel OS kilidi; her yeniden adlandırmadan sonra dart:ffi ile POSIX klasör fsync (S002, G-40, G-77).
Neden: İki pencere aynı kasaya yazıyordu; Windows'ta kasanın kendisini kilitlemek uygulamanın kendi okumasını engeller.
Reddedilen: Kasa dosyasını kilitlemek; süreç kimliği/zaman yazan kilit dosyası; her kilit hatasında kapalı kalmak (kilitsiz ağ paylaşımı kişiyi dışarıda bırakırdı); `package:ffi`.
Kısıt/Etki: Kilitsiz dosya sistemi, dışarıda yapılan kopya ve S002 öncesi sürümler kilitsiz kalır (G-40 kısmen açık); Windows'ta klasör fsync yok.

## D-057 · 2026-12-03 · KABUL
Karar: Metin dosyasından ölçümler: onaylanan tek parti sıradan ölçüm kaydı, köken `imported`, dosya adı `source_id`'de; hiçbir şey dönüştürülmez, tahmin edilmez, yargılanmaz (I001, G-31).
Neden: Kişi ölçümlerini toplu getirebilsin; önizleme her satırı "eklenecek" ya da tek nedenle "atlandı" diye yazmadan hiçbir şey yazılmaz.
Reddedilen: Saatsiz tarihi 12:00 saymak (sahip kararıyla kaldırıldı: uydurma saat, FR-92); birim dönüştürmek (G-43).
Kısıt/Etki: Yalnız uygulamanın bildiği tür ve birimler; kopya ve sınır dışı satır atlanır; satır renkle yargılanmaz. Ek: D-059, D-060.

## D-058 · 2026-12-04 · KABUL
Karar: Yarıda kesilmiş bir ClinVar dosyası uyarıyla kısmen okunmaz, bütünüyle reddedilir (U049): .gz'nin son üyesi bitmemişse ya da düz metnin son satırı satır sonu olmadan ve başlıktan az alanla bitiyorsa; dosyadan hiçbir şey sayılmaz, gösterilmez, "dosyayı yeniden indir" denir.
Neden: Eksik ≠ sıfır: kesimden sonraki bir varyant "ClinVar kaydı yok" gibi görünürdü; uyarının yanında gösterilen kısmi sayı da sıfır gibi okunur. Doğru çözüm yeniden indirmektir.
Reddedilen: Uyarıyla kısmi sonuç; yalnız dosyanın son 8 baytını (trailer) okumak (çok üyeli gzip'te yanlış); satır sonunu tek başına şart koşmak (satır sonsuz biten bütün dosyayı reddeder).
Kısıt/Etki: Tam üye sınırında, satır sonunda veya son alanın içinde kesilmiş dosya bütün dosyadan ayırt edilemez; DNA dosyası okuyucusu sıkıştırılmış dosyayı zaten reddeder, etkilenmez.

## D-059 · 2026-12-04 · KABUL
Karar: Ölçüm dosyası (D-057'ye ek, I002) saniyeli saati (`YYYY-MM-DD HH:MM:SS`) ve ISO 8601'i (`T`, bölgesiz, `Z` ya da `+03:00`) okur. Saniye yazıldığı gibi saklanır, HH:MM'ye saniye eklenmez; bölgesiz saat cihazın saatidir; bölgeli satır kesin andır, o an saklanır, önizleme cihaz saatiyle gösterir ve bölge farklıysa açıkça söyler. Geliştirme web deposu bir partiyi tek yazmada yazar (`BatchLogSink`).
Neden: Yaygın dışa aktarımlar atlanıyordu (inceleme F-9); bölgeli saati sessizce yerel saymak anı kaydırırdı. Web deposu her satırda bütün metni yeniden yazıyordu (F-7: O(n²), kota yarıda dolabilirdi).
Reddedilen: Saniye kesrini yuvarlamak ya da kesmek (FR-92: uydurma/yitik kesinlik); kesri saklamak (web DateTime milisaniyede durur, hiçbir ekran göstermez); yalnız sıfırlardan oluşan kesir (`.000`) tam saniye okunur, diğerleri atlanır. `+0300`, `+03` biçimleri okunmaz.
Kısıt/Etki: Saat değişimi, gelecek (5 dk, saniyesiyle) ve 1900 öncesi kuralları aynen geçerli; yalnız tarih hâlâ atlanır. Yeni alan/şema/göç yok. Web partisi ya hep ya hiç yazılır; şifreli kasa ve masaüstü günlüğü satır satır yazmaya devam eder; development dışı web yalnız bellek.

## D-060 · 2026-12-05 · KABUL
Karar: İçe aktarılan ölçüm partisi her depoda ya hep ya hiç kaydedilir (I003): masaüstü development günlüğü ve şifreli kasa partiyi geçici dosyaya yazıp tek yeniden adlandırmayla değiştirir, kasa satırları ardışık numarayla mühürler, bellek ve web deposu tek yazmadır; yazma bir yerde başarısız olursa günlük bayt bayt aynı kalır, ekran hiçbir şeyin kaydedilmediğini ve zaman çizelgesinin değişmediğini söyler. `-00:00` UTC anı olarak tutulur, önizleme yerel saat diliminin bilinmediğini söyler; saniyeli eski saat dilimi (`+00:19:32`, cihazın 1910 öncesi İstanbul +01:56:56'sı) anı saniyesiyle tam tutar ve adını söyler.
Neden: Partinin yarısı kişinin onaylamadığı bir durumdur (I001 F-6); yeniden adlandırma dart:io'nun her dosya sisteminde sunduğu tek atomik adımdır. `-00:00` ve saniyeli ofset kesin bir an belirtir; atlamak doğru ölçümü kaybettirir, dakikaya kesmek anı kaydırırdı (I002 L-1, L-3).
Reddedilen: Tek yazma + hata olunca kırpma (çökme ya da kırpma hatası parçayı bırakır); günlükte geri alma kaydı (yeni biçim); kısmi kaydı saymak; `-00:00`'ı atlamak; saniyeli ofseti atlamak; 15 dakikalık adım dışı dakika ofsetlerini kabul etmek.
Kısıt/Etki: İçe aktarma başına günlüğün bir kopyası; silinemeyen geçici dosya bir sonraki yazmaya kadar kalır; elle girişte saniyeli ofset hâlâ dakikaya kesilir (ayrı iş). Depolama kuralları aynı: düz metin yalnız development, diğerleri kilit açıldıktan sonra yalnız şifreli kasa, development dışı web yalnız bellek. Yeni alan/şema/göç yok.

## D-061 · 2026-12-05 · KABUL
Karar: Askıda kalan disk yazması sınırlıdır (S003, S002 R-6): 2 sn sonra her sayfada "Hâlâ kaydediliyor" şeridi, 20 sn sonra "Kaydetme durdu"; kart kaydın "kaydedilmiş de olabilir, kaydedilmemiş de" olduğunu söyler, oturum sonraki kayıtları hiçbir şey yazmadan reddeder. Kilit en çok 5 sn bekler, depoyu kapatır, anahtarı hemen sıfırlar ve kapıyı gösterir; kasa kilidi askıdaki yazma bitene kadar tutulur, kapı "Disk bekleniyor" der. Her yazma kendi `<log>.<16 hex>.tmp` dosyasını oluşturur ve yalnız onu adlandırır; günlük yalnız kopyalanan baytları birebir tutarken değiştirilir; artıklar açılışta (kasa kilidi altında) silinir. Elle girilen HH:MM, cihaz saatinin tam HH:MM:00 gösterdiği andır; saniyeli eski ofset (1910 öncesi İstanbul +01:56:56) dahil, içe aktarılan satırla aynı an.
Neden: Askıdaki yazma kuyruğu, kilidi ve kapatmayı sonsuza dek tutuyordu; zaman aşımını "yazılmadı" saymak da "kaydedildi" saymak da yanlış olurdu. Sabit geçici ad artığın günlüğün yerine geçmesine izin veriyordu; uzunluk denetimi aynı uzunlukta değişimi görmüyordu. Dakikaya kesme anı kaydırıp içe aktarmayla çift tespitini bozuyordu.
Reddedilen: Yazmayı iptal etmek (dart:io yapamaz); kapatınca kasa kilidini bırakmak (ikinci açılış geç yazmayla karışır); otomatik yeniden deneme; artıklar için biçim değişikliği (G-78); elle girişte dakika kesmesi.
Kısıt/Etki: Hiç bitmeyen yazma kasa kilidini uygulama kapanana dek tutar; yalnız giriş hatası yakalayan ekranlar şeride güvenir. Yeni alan/şema/göç/bağımlılık yok. Depolama kuralları aynı: düz metin yalnız development, diğerleri kilit açıldıktan sonra yalnız şifreli kasa, development dışı web yalnız bellek.

## D-062 · 2026-12-08 · KABUL
Karar: Kasa açıkken "Ayarlar > Parola ve anahtar > Anahtarı yenile": parola dosyadaki yuvayla denetlenir, yeni kurtarma anahtarı bir kez gösterilip iki grubu yazdırılır, her satır yeni rastgele veri anahtarıyla yeniden mühürlenir; yeni dosya yanına yazılır, diskten geri okunup denetlenir, tek yeniden adlandırmayla yerine geçer (S005, G-33).
Neden: S001 aynı anahtarı yeniden sarıyordu; dosyanın her kopyası o anahtarla açılırdı. Eski kurtarma anahtarı uygulamada tutulmaz, yeni anahtarı saramaz.
Reddedilen: Kurtarma yuvasını yeniden sarmak (eski kurtarma anahtarı gerekir); kurtarma yuvasını düşürmek; satır satır yerinde döndürmek (çökme iki anahtarı karıştırır); okunamayan satırı olduğu gibi taşımak ya da düşürmek (`VAULT_NOT_WHOLE`).
Kısıt/Etki: Çökmede eski ya da yeni dosya kalır, parola ikisini de açar; önceki yedek ve kopyalar eski parola ve eski kurtarma anahtarıyla açılır; bütün kasa bellekte işlenir. G-33 kapandı. Ek: D-063, D-064.

## D-063 · 2026-12-09 · KABUL
Karar: Her eklemeden önce kasanın boyutu ve satır 1'i karşılaştırılır; görünüm tercihleri döndürmeyle tek kuyruğu paylaşır ve her yazma kendi geçici dosyasını kullanır (S006, D-062'ye ek).
Neden: Kilitsiz dosya sisteminde başka penceredeki aynı boyutlu döndürme görülmüyordu, satır eski anahtarla mühürlenebilirdi; tercih yazması döndürmeyle yarışıyordu.
Reddedilen: Her eklemede bütün dosyayı okumak; satır 1'in özeti (satır kısa, karşılaştırmak yeter).
Kısıt/Etki: Ekleme başına bir kısa okuma daha; denetim ile ekleme arasında kilitsiz pencere hâlâ döndürebilir (G-40).

## D-064 · 2026-12-09 · KABUL
Karar: Zarf `hhos-vault-enc` sürüm 2: satır 1'de `mac` = HMAC-SHA-256(HKDF-SHA-256(veri anahtarı, kendi etiketi); biçim, sürüm, kasa kimliği, şifre, yuva sayısı, sırayla her yuva), alanlar uzunlukla çerçeveli. Yeni yuvalar işaretli AAD `hhos-vault-enc/2|<kasa>|key:<tür>|in-mac-set` taşır; değişmiş liste `KEY_SLOTS_CHANGED`, hiçbir şey yazılmaz (S007, S008, G-39).
Neden: Yuvalar tek tek kasaya bağlıydı, küme olarak değil: dosyaya yazabilen biri yuva silip eski kopyadan yuva geri koyabiliyordu. Sırrı olmayan birinin yapamayacağı tek kanıt veri anahtarı altındaki MAC'tir.
Reddedilen: Satır 1'i veri anahtarının kendisiyle mühürlemek (alt anahtar ayırır); paroladan türeyen MAC anahtarı; ikinci Argon2id; sürüm 1'i reddetmek (kilitlenme); kurtarmada eksik yuvayı sormadan geri eklemek.
Kısıt/Etki: Sürüm 1 açılır, parola açılışında MAC eklenir ve açan yuva aynı türetilmiş anahtarla v2'ye bağlanır (S008); v2'ye bağlı yuva taşıyan ya da oturumun MAC'ini gördüğü MAC'siz satır 1 reddedilir (sürüm düşürme yok). Kurtarma listeyi yalnız kişi "Anahtar listesini yeniden kur ve aç" derse kurar. Açık kalan: aynı anahtarın eski bütün satır 1'i ya da MAC'i silinip geri konmuş göç öncesi parola yuvası o kopyanın parolasıyla açılır (döndürme bitirir). D-016, D-055, D-062, D-063'e ek.
