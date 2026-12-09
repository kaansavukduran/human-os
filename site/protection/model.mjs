// The truth the figure shows, in one place. Every number here is read from
// the app's code; the comment names the line. Nothing in the page states a
// number that is not in this file.
//
// human_health_os/lib/src/data/crypto/vault_crypto.dart
//   :5-6   Argon2id v1.3 at the OWASP minimum cost
//   :7-8   ChaCha20-Poly1305, 256-bit key, 96-bit nonce, 128-bit tag
//   :48-50 defaultMemoryKib 19456, defaultIterations 2, defaultParallelism 1
//   :59    a fresh 16-byte salt for every new key slot
// human_health_os/lib/src/data/crypto/recovery_key.dart
//   :1-2   recovery key: 160 random bits, 32 base32 characters, 8 groups of 4
// human_health_os/lib/src/data/local/vault_envelope.dart
//   :8-23  line 1 = vault id + key slots + MAC (envelope version 2)
//   :25-27 one random 256-bit data key seals the lines; the file holds it
//          only wrapped (Argon2id from the passphrase, and from the recovery key)
//   :169   MAC key label "hhos-vault-enc line-1 key-slot set MAC v2"
//   :175-215 HMAC-SHA-256 over every slot in order, key = HKDF-SHA-256(data key)
//   :642   randomBytes(32): the data key of a new vault
//   :693   a slot list the key does not prove: KEY_SLOTS_CHANGED, key dropped
//   :771   locking drops the data key, its bytes overwritten with zeros
//   :1469-1541 rotateDataKey: new data key (:1516), same passphrase and the
//          new recovery key wrapped with fresh salts, every entry sealed again
// LORE/DATA.md:53 nothing is written before the vault is created or unlocked
// project_state/DECISIONS.md D-062 (rotation), D-064 (slot-set MAC)

export const TRUTH = {
  dataKeyBits: 256,
  recoveryKeyBits: 160,
  recoveryGroups: 8,
  argon: { memoryKib: 19456, iterations: 2, parallelism: 1, saltBytes: 16 },
  aead: "ChaCha20-Poly1305",
  mac: "HMAC-SHA-256",
  macKey: "HKDF-SHA-256",
  slots: ["passphrase", "recovery"],
  refusal: "KEY_SLOTS_CHANGED",
};

export const MIB = TRUTH.argon.memoryKib / 1024; // 19

const A = TRUTH.argon;

export const STRINGS = {
  tr: {
    lang: "tr",
    other: { href: "en.html", label: "English", lang: "en" },
    pageTitle: "Verin nasıl korunuyor? · Human OS",
    title: "Verin nasıl korunuyor?",
    figTitle: "Verin nasıl korunuyor",
    lead: "Human OS bir sağlık uygulamasıdır ve kayıtlarını yalnızca senin cihazında tutar. Şifreli kasa sürümlerinde (masaüstü ve telefon için hazırlık ve yayın derlemeleri) kayıtlar aşağıdaki küçük kasadaki gibi saklanır. Kadranı çevir, anahtarı kullan, mührü boz ya da anahtarı yenile.",
    hint: "Kadrana ya da anahtara dokun",
    label:
      "Tezgâh üzerinde küçük bir kasa. Ön yüzde şifre kadranı (parola yuvası), anahtar kilidi (kurtarma anahtarı yuvası) ve tel ile kurşun mühürlü bir yuva listesi plakası var; alttaki çekmecede kayıt kartları duruyor. İki sürgü çekmeceyi kilitliyor. Kurtarma anahtarı tezgâhta, kasanın sağında yatıyor.",
    stage:
      "Kasa. 1 ya da D: kadranı çevir (parola). 2 ya da K: kurtarma anahtarını kullan. T: mührü boz ya da onar. R: anahtarı yenile. Escape ya da L: kilitle.",
    buttons: { dial: "Kadranı çevir", key: "Kurtarma anahtarı", tamper: "Mührü boz", untamper: "Mührü onar", rotate: "Anahtarı yenile", lock: "Kilitle" },
    readout: {
      locked: "kilitli · çekmece kapalı",
      dialing: `parola · Argon2id ${MIB} MiB`,
      keying: `kurtarma · Argon2id ${MIB} MiB`,
      openPass: "parola yuvası açtı",
      openKey: "kurtarma yuvası açtı",
      refused: "reddedildi · liste değişti",
      broken: "mühür bozuk · kilitli",
      rotating: "yenileniyor",
      rotated: "yenilendi · yeni anahtarlar",
      locking: "kilitleniyor",
    },
    detail: {
      locked: "Kilitli. Kasa açılmadan hiçbir şey okunmaz ve yazılmaz.",
      dialing: `Parola → Argon2id (${MIB} MiB bellek, ${A.iterations} geçiş, ${A.parallelism} şerit, yuvaya özgü ${A.saltBytes} baytlık tuz) parola yuvasını açan anahtarı türetir.`,
      openPass: `Parola yuvası veri anahtarını verdi. Yuva listesinin HMAC-SHA-256 mührü (anahtarı veri anahtarından HKDF-SHA-256 ile türetilir) tutuyor; sürgüler çekildi, çekmece açıldı. Kilit açılmadan önce hiçbir şey yazılmadı.`,
      keying: `Kurtarma anahtarı (${TRUTH.recoveryKeyBits} bit, kurulumda bir kez gösterilir) → Argon2id kurtarma yuvasını açan anahtarı türetir.`,
      openKey: "Kurtarma yuvası aynı veri anahtarını verdi ve yuva listesi doğrulandı. Bütün kayıtları tek bir veri anahtarı mühürler.",
      tamper: "Birisi dosyanın 1. satırını uygulamanın dışında değiştirdi: yuva listesinin mührü bozuk.",
      untamper: "Yuva listesi uygulamanın yazdığı hâline döndü; mühür yeniden tutuyor.",
      refused: `Reddedildi (${TRUTH.refusal}): yuva listesi mührüyle uyuşmuyor. Anahtar bellekten atıldı, hiçbir şey yazılmadı, sürgüler kilitli kaldı.`,
      rotateRefused: `Yenileme reddedildi (${TRUTH.refusal}): yenileme yalnızca anahtarın doğruladığı bir yuva listesinden başlar.`,
      rotating: `Yenileme: parola denetlendi, yeni rastgele ${TRUTH.dataKeyBits} bitlik veri anahtarı çekildi, her kayıt onunla yeniden mühürleniyor.`,
      rotated: `Bitti: aynı parola yeni bir tuzla yeniden sarıldı, yeni bir kurtarma anahtarı kesildi (bir kez gösterilir), liste yeni anahtarın MAC'i ile mühürlendi; yeni dosya tek bir yeniden adlandırmadan önce baştan sona denetlendi. Eski kopyalar eski parola ve eski kurtarma anahtarıyla açılmaya devam eder.`,
      lock: "Kilitlendi: veri anahtarı bellekten atıldı, baytları sıfırlandı.",
    },
    keys: [
      { mark: "lit", label: "Kayıt kartları: hepsi tek bir veri anahtarıyla mühürlü" },
      { mark: "raised", label: "Kadran: parola yuvası · kilit ve anahtar: kurtarma yuvası" },
      { mark: "raised", label: "Tel mühürlü plaka: 1. satırdaki yuva listesi ve MAC'i" },
    ],
    caption: `Kasa, Human OS'un şifreli kasa dosyasını temsil eder. Çekmecedeki her kayıt rastgele tek bir ${TRUTH.dataKeyBits} bitlik veri anahtarıyla ${TRUTH.aead} kullanılarak mühürlenir. Dosyanın 1. satırı bu anahtarı iki yuvada saklar: kadran parola yuvasıdır (anahtarı parolandan Argon2id ile türetilir: ${MIB} MiB bellek, ${A.iterations} geçiş, ${A.parallelism} şerit, yuvaya özgü ${A.saltBytes} baytlık tuz); kilit kurtarma yuvasıdır (kurulumda bir kez gösterilen ${TRUTH.recoveryKeyBits} bitlik kurtarma anahtarı, o da Argon2id'den geçer). Mühürlü plaka yuva listesidir: veri anahtarından HKDF-SHA-256 ile türetilen bir anahtarla hesaplanan ${TRUTH.mac}, her yuvayı sırasıyla kapsar; bir yuvası çıkarılmış, eklenmiş, değiştirilmiş ya da düzenlenmiş liste ${TRUTH.refusal} ile reddedilir, anahtar bellekten atılır ve hiçbir şey yazılmaz. Anahtarı yenilemek yalnızca kasa açıkken ve parola denetlendikten sonra yapılır: yeni bir veri anahtarı ve yeni bir kurtarma anahtarı üretir, aynı parolayı yeni bir tuzla yeniden sarar, her kaydı yeniden mühürler ve yeni dosyayı tek bir yeniden adlandırmadan önce denetler. Kasa açılmadan hiçbir şey yazılmaz ve uygulama hiçbir yere bir şey göndermez. Sınırlar: daha önce alınmış kopyalar ve yedekler kendi parolası ve kurtarma anahtarıyla açılmaya devam eder; aynı dosyanın daha eski bir 1. satırı olduğu gibi geri konursa dosya, anahtar yenilenene kadar o eski parolayla da açılır. Web derlemeleri şifrelemez: bu sitedeki web uygulaması geliştirme sürümüdür, ekranda GELİŞTİRME SÜRÜMÜ yazar ve kayıtları yalnızca o tarayıcıda, şifresiz tutar; diğer web derlemeleri kayıtları yalnızca bellekte tutar.`,
    footer: "Bu sayfa dışarıdan hiçbir şey yüklemez ve hiçbir şeyi izlemez. Her sayı uygulamanın kodundan alınmıştır.",
  },
  en: {
    lang: "en",
    other: { href: "index.html", label: "Türkçe", lang: "tr" },
    pageTitle: "How your data is protected · Human OS",
    title: "How your data is protected",
    figTitle: "How your data is protected",
    lead: "Human OS is a health app that keeps its records only on your device. In its encrypted-vault builds (staging and production builds for desktop and phones) the records are kept like the small safe below. Turn the dial, use the key, break the seal or rotate the key.",
    hint: "Tap the dial or the key",
    label:
      "A small safe on a bench. On its front: a combination dial (the passphrase slot), a key lock (the recovery-key slot) and a slot-list plate sealed with a wire and a lead seal; the drawer below holds record cards. Two bolts lock the drawer. The recovery key lies on the bench to the right of the safe.",
    stage:
      "The safe. 1 or D: turn the dial (passphrase). 2 or K: use the recovery key. T: break or mend the seal. R: rotate the key. Escape or L: lock.",
    buttons: { dial: "Turn the dial", key: "Recovery key", tamper: "Break the seal", untamper: "Mend the seal", rotate: "Rotate the key", lock: "Lock" },
    readout: {
      locked: "locked · drawer shut",
      dialing: `passphrase · Argon2id ${MIB} MiB`,
      keying: `recovery · Argon2id ${MIB} MiB`,
      openPass: "passphrase slot opened",
      openKey: "recovery slot opened",
      refused: "refused · list changed",
      broken: "seal broken · locked",
      rotating: "rotating",
      rotated: "rotated · new keys",
      locking: "locking",
    },
    detail: {
      locked: "Locked. Nothing is read or written until the vault is unlocked.",
      dialing: `Passphrase → Argon2id (${MIB} MiB of memory, ${A.iterations} passes, ${A.parallelism} lane, a ${A.saltBytes}-byte salt of the slot's own) gives the key that opens the passphrase slot.`,
      openPass: "The passphrase slot gave the data key. The slot list's HMAC-SHA-256 (its key derived from the data key with HKDF-SHA-256) matches, so the bolts retract and the drawer opens. Nothing was written before this.",
      keying: `Recovery key (${TRUTH.recoveryKeyBits} bits, shown once at setup) → Argon2id gives the key that opens the recovery slot.`,
      openKey: "The recovery slot gave the same data key and the slot list checks out. One data key seals every record.",
      tamper: "Someone changed line 1 of the file outside the app: the seal on the slot list is broken.",
      untamper: "The slot list is back as the app wrote it; the seal matches again.",
      refused: `Refused (${TRUTH.refusal}): the slot list does not match its MAC. The key is dropped, nothing is written, the bolts stay locked.`,
      rotateRefused: `Rotation refused (${TRUTH.refusal}): a rotation starts only from a slot list the key proves.`,
      rotating: `Rotation: the passphrase was checked, a new random ${TRUTH.dataKeyBits}-bit data key was drawn, and every record is being sealed again under it.`,
      rotated: "Done: the same passphrase wrapped again with a fresh salt, a new recovery key cut (shown once), the list sealed with the new key's MAC; the new file was checked end to end before one rename. Older copies still open with the old passphrase and the old recovery key.",
      lock: "Locked: the data key is dropped from memory, its bytes overwritten with zeros.",
    },
    keys: [
      { mark: "lit", label: "Record cards: all sealed with one data key" },
      { mark: "raised", label: "Dial: passphrase slot · lock and key: recovery slot" },
      { mark: "raised", label: "Wire-sealed plate: the slot list on line 1 and its MAC" },
    ],
    caption: `The safe stands for a Human OS encrypted vault file. Every record in the drawer is sealed with one random ${TRUTH.dataKeyBits}-bit data key using ${TRUTH.aead}. Line 1 of the file keeps that key in two slots: the dial is the passphrase slot (its key derived from your passphrase with Argon2id: ${MIB} MiB of memory, ${A.iterations} passes, ${A.parallelism} lane, a ${A.saltBytes}-byte salt per slot); the lock is the recovery slot (the ${TRUTH.recoveryKeyBits}-bit recovery key shown once at setup, also through Argon2id). The sealed plate is the slot list: an ${TRUTH.mac} under a key derived from the data key with HKDF-SHA-256 covers every slot in order, so a list with a slot removed, added, swapped or edited is refused (${TRUTH.refusal}), the key is dropped and nothing is written. Rotating the key, only while the vault is open and after the passphrase is checked, makes a new data key and a new recovery key, wraps the same passphrase again with a fresh salt, seals every record again and checks the new file before one rename. Nothing is written before the vault is unlocked, and the app sends nothing anywhere. Limits: copies and backups made earlier keep opening with their own passphrase and recovery key; an older line 1 of the same file, put back whole, also opens it with that older passphrase until the key is rotated. Web builds do not encrypt: the web app on this site is the development build, says DEVELOPMENT BUILD on screen and keeps entries unencrypted in that browser only; other web builds keep entries in memory only.`,
    footer: "This page loads nothing from elsewhere and tracks nothing. Every number comes from the app's code.",
  },
};
