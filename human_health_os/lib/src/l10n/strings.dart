/// Minimal EN/TR string table for the shell. Moves to ARB files with
/// `flutter gen-l10n` once screens carry real content (canonical data never
/// changes with locale; only labels do).
library;

import 'package:flutter/widgets.dart';

import '../application/heartbeat_service.dart' show ImportSkip;
import '../application/input_error.dart';
import '../config/app_config.dart' show BuildProfile;
import '../domain/ports/health_repository.dart';
import '../domain/ports/storage_status.dart';
import '../domain/records/health_record.dart';
import '../app/appearance_scope.dart';
import '../domain/settings/appearance.dart';
import '../domain/settings/date_style.dart';
import '../domain/units/display_units.dart';
import '../features/today/backup_file_picker.dart' show maxBrowserBackupBytes;
import 'casing.dart';

enum AppLang { en, tr }

/// The typed-date patterns of help lines and errors (U045). A line never
/// breaks inside the date: a word joiner (U+2060, drawn as nothing) follows
/// each hyphen. The hyphens stay ordinary hyphens, since the bundled fonts
/// have no non-breaking hyphen (U+2011). The date and the time may go on
/// two lines, between them, when both do not fit on one.
const String ymdEn = 'YYYY-\u2060MM-\u2060DD';

/// A machine ID ("MP-CORE-DERIVED-1") with a word joiner after each hyphen,
/// so a line never breaks inside it (U046, as the date patterns above).
String unbrokenId(String id) => id.replaceAll('-', '-\u2060');

/// A file name kept whole on its line (U047, Q011 FU-2): [unbrokenId] for
/// its hyphens, and a no-break space for each space. For display only: the
/// name kept in a record's provenance stays the plain name as chosen. A
/// name wider than the whole line still breaks, where it must.
String unbrokenFileName(String name) =>
    unbrokenId(name).replaceAll(' ', '\u00A0');
const String ymdTr = 'YYYY-\u2060AA-\u2060GG';
const String ymdHmEn = '$ymdEn HH:MM';
const String ymdHmTr = '$ymdTr SS:DD';

/// The USDA plant-chemicals site's own English button, quoted verbatim in
/// both languages so the person finds it on that English-only site; the
/// Turkish text glosses it (U046).
const String usdaCsvButton = 'Download these results as: CSV';

/// The outside genetics sites' own English menu, filter and column labels
/// and file names (Q010, as [usdaCsvButton]): quoted verbatim in both
/// languages so the person finds them on those English-only sites; the
/// Turkish text glosses each one. Everything around them is our own words
/// and fully Turkish. NCBI dbSNP's menu path to a Summary file:
const String dbsnpSendToPath = 'Send to > File > Format: Summary > Create File';

/// NCBI dbSNP's format choice, named again when a file is refused.
const String dbsnpSummaryFormat = 'Format: Summary';

/// UniProt's filter, button, format and column labels.
const String uniprotReviewed = 'Reviewed';
const String uniprotDownload = 'Download';
const String uniprotFormatTsv = 'Format: TSV';
const String uniprotGeneNames = 'Gene Names';
const String uniprotProteinNames = 'Protein names';
const String uniprotFunction = 'Function [CC]';
const String uniprotEntry = 'Entry';

/// ClinVar's own file names on its download site.
const String clinvarSummaryGz = 'variant_summary.txt.gz';
const String clinvarSummaryTxt = 'variant_summary.txt';

AppLang langOf(BuildContext context) {
  final code = Localizations.maybeLocaleOf(context)?.languageCode;
  return code == 'tr' ? AppLang.tr : AppLang.en;
}

/// The two 12-hour markers every displayed time uses (U028): the pure
/// domain formatter writes AM/PM; the app sets the markers of the chosen
/// language (Turkish ÖÖ/ÖS) where it knows the locale.
(String, String) displayDayPeriods = ('AM', 'PM');

/// [formatWhen] with the 12-hour markers of the displayed language.
String formatWhenShown(DateTime local, DateOrder order, ClockStyle clock) =>
    formatWhen(
      local,
      order,
      clock,
      am: displayDayPeriods.$1,
      pm: displayDayPeriods.$2,
    );

class S {
  const S(this.lang, {this.units = UnitSystem.metric});

  final AppLang lang;

  /// Display units chosen in Settings (values are shown as typed; US units
  /// add a converted value beside them).
  final UnitSystem units;

  static S of(BuildContext context) => S(
    langOf(context),
    units:
        AppearanceScope.watch(context, AppearanceAspect.display)?.units ??
        UnitSystem.metric,
  );

  /// ", about 159.6 lb" for a screen reader when US units are chosen.
  String convertedSpoken(double value, String? unit) {
    final c = convertedFor(value, unit, units);
    return c == null
        ? ''
        : ', ${_t('about', 'yaklaşık')} ${decimalIn(lang, c.substring(2))}';
  }

  /// " (≈ 159.6 lb)" beside a typed value when US units are chosen.
  String converted(double value, String? unit) {
    final c = convertedFor(value, unit, units);
    return c == null ? '' : ' (${decimalIn(lang, c)})';
  }

  String _t(String en, String tr) => lang == AppLang.tr ? tr : en;

  /// The typed-date pattern in this language, whole on one line (U045).
  String get _ymd => _t(ymdEn, ymdTr);
  String get _ymdHm => _t(ymdHmEn, ymdHmTr);
  String get dateHelperYmd => _ymd;

  String get appTitle => 'Human OS';
  String get more => _t('More', 'Diğer');
  String get notBuiltYet => _t('Not built yet', 'Henüz yok');

  /// Any area whose records could not be read (AIONIA v1.2): said in words,
  /// with Try again, never a spinner forever.
  String get readFailed => _t(
    'Your records could not be read just now. Nothing was changed.',
    'Kayıtların şu an okunamadı. Hiçbir şey değiştirilmedi.',
  );
  String get tryAgain => _t('Try again', 'Tekrar dene');

  /// Shown for a planned destination; the Forge id stays a developer field
  /// (destinations.dart) and is never printed (U028).
  String get plannedLater =>
      _t('Planned for a later version', 'İleriki bir sürümde gelecek');
  String get noRecordsYet => _t('No records yet', 'Henüz kayıt yok');
  String get thisBuild => _t('This build', 'Bu sürüm');
  String get aboutTitle => _t('About Human OS', 'Human OS hakkında');
  String get aboutHint => _t(
    'Version, build details and what works on this device',
    'Sürüm, yapı ayrıntıları ve bu cihazda neler çalışıyor',
  );
  String get profile => _t('Build profile', 'Sürüm türü');

  /// The build profile as shown to a person (never the raw enum name).
  String profileName(BuildProfile p) => switch (p) {
    BuildProfile.development => _t('DEVELOPMENT', 'GELİŞTİRME'),
    BuildProfile.staging => _t('STAGING', 'TEST'),
    BuildProfile.production => _t('PRODUCTION', 'YAYIN'),
  };

  /// The 12-hour markers (morning, afternoon) of this language.
  (String, String) get dayPeriods =>
      lang == AppLang.tr ? ('ÖÖ', 'ÖS') : ('AM', 'PM');

  /// The sample shown for the 12-hour clock choice in Settings.
  String get clock12Sample => '8:05 ${dayPeriods.$2}';

  /// "Technical detail: CODE" on its own line under a message (U028): the
  /// sentence stays in the person's language; the code helps support.
  String technicalDetail(String code) =>
      _t('Technical detail: $code', 'Teknik ayrıntı: $code');
  String get version => _t('Version', 'Sürüm');

  /// A build fact that was not passed to the build (`APP_VERSION` and the
  /// others default to `unknown`), in the person's language (U046).
  String buildFact(String value) =>
      value == 'unknown' ? _t('unknown', 'bilinmiyor') : value;
  String get platform => _t('Platform', 'Platform');
  String get sourceRevision => _t('Source revision', 'Kaynak kodu sürümü');
  String get flutterVersion => _t('Flutter', 'Flutter');
  String get dartVersion => _t('Dart', 'Dart');
  String get recordSchema => _t('Record schema', 'Kayıt şeması');
  String get capabilities =>
      _t('Capabilities on this device', 'Bu cihazda neler çalışıyor');
  // The clinical disclaimer comes first: it is what a screen reader says
  // first.
  String get devBanner => _t(
    'Not for clinical decisions · DEVELOPMENT BUILD · test use only',
    'Klinik karar için değildir · GELİŞTİRME SÜRÜMÜ · yalnızca deneme amaçlı',
  );
  String get stagingBanner => _t(
    'Not for clinical decisions · STAGING BUILD · test use only',
    'Klinik karar için değildir · TEST SÜRÜMÜ · yalnızca deneme amaçlı',
  );
  // Shorter one-line forms for a narrow or large-text banner (U035); the
  // whole sentence above stays its spoken label and its tooltip.
  String get devBannerMedium => _t(
    'DEVELOPMENT BUILD · not for clinical decisions',
    'GELİŞTİRME SÜRÜMÜ · klinik karar için değildir',
  );
  String get stagingBannerMedium => _t(
    'STAGING BUILD · not for clinical decisions',
    'TEST SÜRÜMÜ · klinik karar için değildir',
  );
  String get devBannerShort => _t('DEVELOPMENT BUILD', 'GELİŞTİRME SÜRÜMÜ');
  String get stagingBannerShort => _t('STAGING BUILD', 'TEST SÜRÜMÜ');
  String get yourData => _t('Your data', 'Verilerin');
  String get available => _t('Available', 'Kullanılabilir');
  String get notImplemented => _t('Not built yet', 'Henüz yok');
  String get unsupported => _t('Not on this platform', 'Bu platformda yok');
  String get notRequired => _t('Not required', 'Gerekmiyor');
  String get savingOff => _t('Saving off', 'Kayıt kapalı');
  String get startupFailedTitle =>
      _t('Human OS could not start', 'Human OS başlatılamadı');
  String get startupFailedBody => _t(
    'Nothing was changed on disk. Close and reopen the app; if this keeps happening, keep the message below for a bug report.',
    'Diskte hiçbir şey değiştirilmedi. Uygulamayı kapatıp yeniden aç; tekrar olursa aşağıdaki mesajı hata bildirimi için sakla.',
  );
  // Areas outside the primary navigation: some built, some still planned
  // (each planned one says so on its own screen).
  String get plannedGroup => _t('More areas', 'Diğer alanlar');

  // Persistence heartbeat (F002): body weight
  String get weightTitle => _t('Body weight', 'Vücut ağırlığı');
  String get weightField => _t('Weight (kg)', 'Ağırlık (kg)');
  String get save => _t('Save', 'Kaydet');
  String get saved => _t('Saved', 'Kaydedildi');
  String get noWeightYet => _t(
    'No weight recorded yet. Type it in the field and press Save.',
    'Henüz ağırlık kaydı yok. Değeri alana yaz ve Kaydet\'e bas.',
  );
  String get latest => _t('Latest', 'Son');
  String get history => _t('History', 'Geçmiş');
  String get enteredAs => _t('entered as', 'girilen değer:');

  /// What a form says when its save did not finish (U052, S003): a rule's
  /// or the store's own words. A write whose outcome is unknown
  /// (`STORAGE_NOT_RESPONDING`) "may or may not be saved"; a refused one
  /// (`STORAGE_STOPPED`, `VAULT_LOCKED`, `VAULT_WRITE_FAILED` …) "nothing
  /// was written"; any other failure promises nothing either way
  /// (`SAVE_FAILED`).
  String saveError(Object error) => switch (error) {
    InputError(:final code) ||
    RecordValidationError(:final code) ||
    StorageWriteRefused(:final code) ||
    StorageNotResponding(:final code) => inputError(code),
    _ => inputError('SAVE_FAILED'),
  };

  String inputError(String code) => switch (code) {
    'FUTURE_TIME' => _t('This date is in the future.', 'Bu tarih gelecekte.'),
    'FOOD_NUTRIENT_NOT_A_NUMBER' => _t(
      'Type each label value as a number, e.g. 12 or 12,5.',
      'Her etiket değerini sayı olarak yaz, ör. 12 ya da 12,5.',
    ),
    'NOT_A_WHOLE_NUMBER' => _t(
      'Type a whole number, e.g. 30.',
      'Tam sayı yaz, ör. 30.',
    ),
    'ACTIVITY_MINUTES_RANGE' => _t(
      'Minutes go from 1 to 1440 (a day).',
      'Dakika 1 ile 1440 (bir gün) arasında olmalı.',
    ),
    'ACTIVITY_STEPS_RANGE' => _t(
      'Steps go from 1 to 200000.',
      'Adım 1 ile 200000 arasında olmalı.',
    ),
    'FOOD_LABEL_BASIS_REQUIRED' => _t(
      'Say what the label values are per (for example per 100 g).',
      'Etiket değerlerinin neye göre olduğunu seç (ör. 100 g için).',
    ),
    'PLANNED_NOT_DONE' => _t(
      'A plan that was carried out is a new entry: add it as done. Correct changes only what was wrong.',
      'Gerçekleşen bir plan yeni bir kayıttır: onu yapıldı olarak ekle. Düzelt yalnızca yanlış olanı değiştirir.',
    ),
    'CHECKIN_EMPTY' => _t(
      'Pick at least one of energy, mood or stress.',
      'Enerji, ruh hâli ya da stresten en az birini seç.',
    ),
    'SLEEP_WAKE_NOT_AFTER_BED' => _t(
      'The waking time has to come after the going-to-bed time.',
      'Uyanma saati yatma saatinden sonra olmalı.',
    ),
    'SLEEP_TOO_LONG' => _t(
      'From bed to waking has to be less than 24 hours; add a date to the going-to-bed time if it was another day.',
      'Yatmadan uyanmaya 24 saatten az olmalı; başka bir gündeyse yatma saatine tarih ekle.',
    ),
    'NO_CHANGE' => _t('Nothing to change.', 'Değişecek bir şey yok.'),
    'UNIT_CHOICE_REQUIRED' => _t(
      'Choose the unit your meter shows: mg/dL or mmol/L. It is kept as chosen and never converted. Nothing was saved.',
      'Cihazının gösterdiği birimi seç: mg/dL ya da mmol/L. Seçtiğin gibi saklanır, asla çevrilmez. Hiçbir şey kaydedilmedi.',
    ),
    'NOT_MEASURED_WITH_VALUE' => _t(
      'Leave the value empty for "not measured", or untick it to save the value.',
      '"Ölçülmedi" için değeri boş bırak ya da değeri kaydetmek için işareti kaldır.',
    ),
    'NOT_MEASURED_NOT_OFFERED' => _t(
      '"Not measured" cannot be saved here. To take back a reading, use "Entered in error".',
      '"Ölçülmedi" burada kaydedilemez. Bir ölçümü geri almak için onu "Yanlışlıkla girildi" olarak işaretle.',
    ),
    'TEXT_TOO_LONG' => _t(
      'This text is too long (at most 300 characters).',
      'Bu metin çok uzun (en çok 300 karakter).',
    ),
    'EMPTY' => _t(
      'Enter a value. Empty is not saved as 0.',
      'Bir değer gir. Boş değer 0 olarak kaydedilmez.',
    ),
    'NOT_A_NUMBER' => _t(
      'Use digits, e.g. 78.4 or 78,4.',
      'Rakam kullan, ör. 78.4 ya da 78,4.',
    ),
    'OUT_OF_RANGE' => _t(
      'Weight must be between 0 and 700 kg.',
      'Ağırlık 0 ile 700 kg arasında olmalı.',
    ),
    'AMBIGUOUS_SEPARATOR' => _t(
      'Is that a decimal point or a thousands separator? Write thousands without a separator (150000) and decimals with one digit group, e.g. 7.5.',
      'Bu ondalık ayırıcı mı, binlik ayırıcı mı? Binlikleri ayırıcısız yaz (150000), ondalığı ör. 7,5 gibi yaz.',
    ),
    // Lab values that are not plain numbers (F004-S2, D-043).
    'VALUE_HAS_COMPARATOR' => _t(
      'This value starts with a sign such as <. Choose "Below or above a limit" above.',
      'Bu değer < gibi bir işaretle başlıyor. Yukarıdan "Bir sınırın altı ya da üstü"nü seç.',
    ),
    'UNIT_IN_VALUE' => _t(
      'Type only the number here and the unit in "Unit as printed".',
      'Buraya yalnız sayıyı, birimi "Raporda yazan birim" alanına yaz.',
    ),
    'CENSORED_NEEDS_COMPARATOR' => _t(
      'Start with the sign as printed: <, <=, > or >= (≤ and ≥ also work), e.g. < 5.',
      'Raporda yazan işaretle başla: <, <=, > ya da >= (≤ ve ≥ de olur), ör. < 5.',
    ),
    'CENSORED_NEEDS_NUMBER' => _t(
      'Add the number after the sign, e.g. < 5 or > 1000.',
      'İşaretten sonra sayıyı ekle, ör. < 5 ya da > 1000.',
    ),
    'COMPARATOR_UNCLEAR' => _t(
      'Use one sign before the number: <, <=, >, >=, ≤ or ≥.',
      'Sayıdan önce tek bir işaret kullan: <, <=, >, >=, ≤ ya da ≥.',
    ),
    'LIMIT_HAS_SPACE' => _t(
      'Type the number after the sign without spaces, e.g. < 1000 or < 5,4.',
      'İşaretten sonraki sayıyı boşluksuz yaz, ör. < 1000 ya da < 5,4.',
    ),
    'TEXT_IS_A_NUMBER' => _t(
      'This is a number. Choose "Number" above so it is kept as one.',
      'Bu bir sayı. Sayı olarak kalması için yukarıdan "Sayı"yı seç.',
    ),
    'TEXT_IS_CENSORED' => _t(
      'This is a sign and a number. Choose "Below or above a limit" above.',
      'Bu bir işaret ve sayı. Yukarıdan "Bir sınırın altı ya da üstü"nü seç.',
    ),
    // More from the lab report (F004-S3, D-045): about the typing only,
    // never about the result.
    'REPORT_TIME_NEEDS_DATE' => _t(
      'Type the date the lab printed too: $_ymdHm, e.g. 2026-03-10 14:30.',
      'Laboratuvarın yazdığı tarihi de yaz: $_ymdHm, ör. 2026-03-10 14:30.',
    ),
    'REPORT_BEFORE_SAMPLE' => _t(
      'The report time is before the sample date. Check both dates.',
      'Rapor zamanı numune tarihinden önce. İki tarihi de kontrol et.',
    ),
    'INTERVAL_NEEDS_BOUND' => _t(
      'Add the low or the high number as printed, or leave the reference interval fields empty.',
      'Raporda yazan alt ya da üst sayıyı ekle ya da referans aralığı alanlarını boş bırak.',
    ),
    'INTERVAL_UNIT_REQUIRED' => _t(
      'Add the unit printed with the reference interval, e.g. mg/dL. A number without its unit is not kept.',
      'Referans aralığıyla yazan birimi ekle, ör. mg/dL. Birimi olmayan sayı saklanmaz.',
    ),
    'INTERVAL_LOW_ABOVE_HIGH' => _t(
      'The low number is larger than the high number. Check that the two were not swapped.',
      'Alt sayı üst sayıdan büyük. İkisinin yer değiştirmediğini kontrol et.',
    ),
    'INTERVAL_BOUND_HAS_SIGN' => _t(
      'Type only the number. For a range printed as "< 130", put 130 in High and leave Low empty.',
      'Yalnız sayıyı yaz. "< 130" gibi yazan bir aralık için 130\'u Üst alanına yaz, Alt\'ı boş bırak.',
    ),
    'INTERVAL_BOUND_HAS_UNIT' => _t(
      'Type only the number here and the unit in "Unit of the interval".',
      'Buraya yalnız sayıyı, birimi "Aralığın birimi" alanına yaz.',
    ),
    'INTERVAL_BOUND_HAS_SPACE' => _t(
      'Type the number without spaces, e.g. 4,0 or -2.',
      'Sayıyı boşluksuz yaz, ör. 4,0 ya da -2.',
    ),
    'LAB_ANALYTE_EMPTY' => _t(
      'Enter the test name as printed.',
      'Raporda yazan test adını gir.',
    ),
    'DATE_INVALID' => _t(
      'Use the date format $_ymd, e.g. 2026-10-03.',
      'Tarihi $_ymd biçiminde yaz, ör. 2026-10-03.',
    ),
    'TARGET_NOT_FOUND' => _t(
      'This entry no longer exists here.',
      'Bu kayıt artık burada yok.',
    ),
    'TARGET_NOT_CURRENT' => _t(
      'Only the current version can be changed; reopen the timeline.',
      'Yalnız güncel sürüm değiştirilebilir; zaman çizelgesini yeniden aç.',
    ),
    'TARGET_WRONG_KIND' => _t(
      'This entry is of another kind; correct it from its own row.',
      'Bu kayıt başka türden; kendi satırından düzelt.',
    ),
    // Measurements (F007): 0 is never stored for a value not known.
    'NOT_POSITIVE' || 'VALUE_NOT_POSITIVE' => _t(
      'Enter a number greater than 0. Nothing was saved.',
      'Sıfırdan büyük bir sayı gir. Hiçbir şey kaydedilmedi.',
    ),
    'BP_ORDER' => _t(
      'The upper number (systolic) must be larger than the lower number (diastolic). Were the two swapped?',
      'Büyük tansiyon (sistolik) küçük tansiyondan (diyastolik) büyük olmalı. İkisi yer mi değiştirdi?',
    ),
    // Time entry (F007 slice 2): what is wrong with the entry, never with
    // the person or the body.
    'OUT_OF_DEFINITION' => _t(
      'A percentage cannot be above 100. Nothing was saved.',
      'Yüzde 100\'ü geçemez. Hiçbir şey kaydedilmedi.',
    ),
    'TIME_FORMAT' => _t(
      'Write the time on a 24-hour clock as $_ymdHm or HH:MM, e.g. 2026-11-07 07:30 or 07:30.',
      'Zamanı 24 saatlik düzende $_ymdHm ya da SS:DD yaz, ör. 2026-11-07 07:30 ya da 07:30.',
    ),
    'TIME_TOO_OLD' => _t(
      'Enter a date from the year 1900 on.',
      '1900 yılından sonraki bir tarih gir.',
    ),
    'TIME_DOES_NOT_EXIST' => _t(
      'That clock time did not exist (the clock moved forward then). Type another time.',
      'Bu saat yoktu (saat o gün ileri alındı). Başka bir saat yaz.',
    ),
    'TIME_AMBIGUOUS' => _t(
      'That clock time happened twice (the clock moved back). Type the full date and time, then the offset of the hour you mean: $_ymdHm +HH:MM.',
      'Bu saat iki kez yaşandı (saat geri alındı). Tam tarih ve saati, ardından kastettiğin saatin farkını yaz: $_ymdHm +SS:DD.',
    ),
    'CONTEXT_TOO_LONG' => _t(
      'Keep the note to at most 500 characters.',
      'Notu en fazla 500 karakterle sınırla.',
    ),
    'CHECKPOINT_FAILED' => _t(
      'Not saved: this entry changes the record format, and a backup of your earlier data could not be made first. Nothing was written; check the free space and try again.',
      'Kaydedilmedi: bunu kaydetmek kayıt biçimini değiştiriyor ve önce eski verilerinin yedeği alınamadı. Hiçbir şey yazılmadı; boş alanı kontrol edip tekrar dene.',
    ),
    // Record rules the form cannot break; shown with their code if a bug
    // ever lets one through.
    'VALUE_NOT_FINITE' ||
    'UNIT_NOT_SUPPORTED' ||
    'KIND_NEEDS_NEWER_SCHEMA' ||
    'FIELD_NEEDS_NEWER_SCHEMA' ||
    'BP_HAS_NO_QUANTITY' ||
    'DETAILS_MISMATCH' ||
    'CONTEXT_NOT_SUPPORTED' ||
    'CONTEXT_EMPTY' => _t(
      'Not saved: this entry breaks a record rule ($code). Nothing was written.',
      'Kaydedilmedi: bu kayıt kurallardan birine uymuyor ($code). Hiçbir şey yazılmadı.',
    ),
    // Also after a restore that failed half-way: no promise of restored data.
    'RESTART_REQUIRED' => _t(
      'Not saved: a restore ran in this session. Restart Human OS first.',
      'Kaydedilmedi: bu oturumda bir geri yükleme çalıştı. Önce uygulamayı yeniden başlat.',
    ),
    'VAULT_READ_ONLY' => _t(
      'Not saved: your saved data is open read-only (see the note above).',
      'Kaydedilmedi: kayıtlı verilerin salt okunur açık (yukarıdaki nota bak).',
    ),
    'VAULT_MISSING' => _t(
      'Not saved: the data file is no longer in its folder. Nothing was written; restart Human OS.',
      'Kaydedilmedi: veri dosyası artık klasöründe değil. Hiçbir şey yazılmadı; uygulamayı yeniden başlat.',
    ),
    'VAULT_CHANGED' => _t(
      'Not saved: the data file now holds another vault (replaced by another window or program). Nothing was written; restart Human OS.',
      'Kaydedilmedi: veri dosyasında artık başka bir kasa var (başka bir pencere ya da program değiştirmiş). Hiçbir şey yazılmadı; uygulamayı yeniden başlat.',
    ),
    // S007, G-39: line 1's key list, read again before this save, is not
    // proven by this session's key. S008: says what helps next.
    'KEY_SLOTS_CHANGED' => _t(
      'Not saved: the list of keys at the start of the data file was changed outside Human OS. Nothing was written. $keySlotsChangedWayOn',
      'Kaydedilmedi: veri dosyasının başındaki anahtar listesi Human OS dışında değiştirilmiş. Hiçbir şey yazılmadı. $keySlotsChangedWayOn',
    ),
    'VAULT_WRITE_REFUSED' => _t(
      'Not saved: the data file could not be opened for writing (another program may be using it, or its permissions changed). Nothing was written; try again.',
      'Kaydedilmedi: veri dosyası yazmak için açılamadı (başka bir program kullanıyor olabilir ya da izinleri değişmiş olabilir). Hiçbir şey yazılmadı; tekrar dene.',
    ),
    // S003: a write the disk did not finish in time; its outcome is unknown.
    'STORAGE_NOT_RESPONDING' => _t(
      'Not confirmed: the disk did not answer in time, so this entry may or may not be saved. Nothing more can be saved in this session; close Human OS and open it again to see what was kept.',
      'Doğrulanamadı: disk zamanında yanıt vermedi; bu kayıt kaydedilmiş de olabilir, kaydedilmemiş de. Bu oturumda başka bir şey kaydedilemez; neyin tutulduğunu görmek için Human OS\'u kapatıp yeniden aç.',
    ),
    // U052: the app lock closed the vault before this write began.
    'VAULT_LOCKED' => _t(
      'Not saved: Human OS was locked before this could be written. Nothing was written; unlock it and enter this again.',
      'Kaydedilmedi: bu yazılamadan Human OS kilitlendi. Hiçbir şey yazılmadı; kilidi açıp bunu yeniden gir.',
    ),
    // Q016: the store refused the write and kept what it had (a full
    // browser store; a desktop batch that failed part way, I003).
    'VAULT_WRITE_FAILED' => _t(
      'Not saved: the storage could not take this entry; it may be full. Nothing was written, and what was saved before is unchanged.',
      'Kaydedilmedi: depolama bu kaydı alamadı; dolu olabilir. Hiçbir şey yazılmadı, daha önce kaydedilenler değişmedi.',
    ),
    // S003: refused at once after such a write; nothing reaches the disk.
    'STORAGE_STOPPED' => _t(
      'Not saved: the disk stopped answering earlier in this session. Nothing was written; close Human OS and open it again.',
      'Kaydedilmedi: disk bu oturumda daha önce yanıt vermeyi bıraktı. Hiçbir şey yazılmadı; Human OS\'u kapatıp yeniden aç.',
    ),
    // The write may have reached the file before the failure (e.g. a flush
    // that failed afterwards), so the text promises nothing either way.
    'SAVE_FAILED' => _t(
      'Storage failed: this entry may not be saved. Try again; if it later shows up twice, mark one copy entered in error.',
      'Depolama hata verdi: bu kayıt yazılmamış olabilir. Tekrar dene; daha sonra iki kez görünürse birini yanlışlıkla girildi olarak işaretle.',
    ),
    _ => _t('This value could not be saved.', 'Bu değer kaydedilemedi.'),
  };

  /// Why entries are or are not saved; null when there is nothing to say.
  String? storageNotice(
    StorageReason? reason, {
    String? detail,
    required String profile,
  }) => switch (reason) {
    null || StorageReason.saving => null,
    StorageReason.profilePolicy => _t(
      'This $profile browser build does not save health data: it never stores them unencrypted, and encrypted browser storage is not built yet. Entries last until Human OS closes.',
      'Bu $profile tarayıcı sürümü sağlık verisi kaydetmez: onları asla şifresiz saklamaz ve şifreli tarayıcı depolaması henüz hazır değil. Yazdıkların Human OS kapanana kadar kalır.',
    ),
    StorageReason.sessionOnly when detail == 'LOCKED_VAULT_KEPT' => _t(
      'Your encrypted vault stays locked and untouched. Nothing from this session is saved; entries last until Human OS closes.',
      'Şifreli kasan kilitli ve dokunulmamış olarak kalıyor. Bu oturumda hiçbir şey kaydedilmez; yazdıkların Human OS kapanana kadar kalır.',
    ),
    StorageReason.sessionOnly => _t(
      'You chose not to save anything in this session; entries last until Human OS closes.',
      'Bu oturumda hiçbir şey kaydetmemeyi seçtin; yazdıkların Human OS kapanana kadar kalır.',
    ),
    StorageReason.platformNotBuilt => _t(
      'Saving on this platform is not built yet. Entries are kept only until Human OS closes.',
      'Bu platformda kayıt henüz hazır değil. Yazdıkların yalnız Human OS kapanana kadar tutulur.',
    ),
    StorageReason.dataDirInvalid => _t(
      '${detail ?? 'The data folder setting'} must be an absolute folder path. Nothing is saved until it is fixed; entries last until Human OS closes.',
      '${detail ?? 'Veri klasörü ayarı'} mutlak bir klasör yolu olmalı. Düzeltilene kadar hiçbir şey kaydedilmez; yazdıkların Human OS kapanana kadar kalır.',
    ),
    StorageReason.browserBlocked => _t(
      'This browser blocks local storage. Entries are kept only until Human OS closes.',
      'Bu tarayıcı yerel depolamayı engelliyor. Yazdıkların yalnız Human OS kapanana kadar tutulur.',
    ),
    StorageReason.vaultUnreadable
        when detail == 'VAULT_NEWER' ||
            detail == 'RECORD_SCHEMA_NEWER' ||
            detail == 'ENVELOPE_NEWER' =>
      _t(
        'Your saved data was written by a newer version of Human OS, so this version does not open it. Nothing was changed on disk; update the app to see it. New entries are not saved: they last only until Human OS closes.',
        'Kayıtlı verilerin uygulamanın daha yeni bir sürümüyle yazılmış; bu sürüm onları açmaz. Diskte hiçbir şey değiştirilmedi; görmek için uygulamayı güncelle. Yeni yazdıkların kaydedilmez: yalnız Human OS kapanana kadar kalır.',
      ),
    StorageReason.vaultUnreadable => _t(
      'Your saved data could not be opened. Nothing was changed on disk. Until this is fixed, new entries are not saved: they last only until Human OS closes.\n${technicalDetail(detail ?? 'unknown error')}',
      'Kayıtlı verilerin açılamadı. Diskte hiçbir şey değiştirilmedi. Bu düzelene kadar yeni yazdıkların kaydedilmez: yalnız Human OS kapanana kadar kalır.\n${technicalDetail(detail ?? 'bilinmeyen hata')}',
    ),
    StorageReason.vaultReadOnly => _t(
      'Your saved data uses an older format. It is shown as it is, but new entries are not saved until an upgrade with a backup exists in a later version. The file was not changed.',
      'Kayıtlı verilerin eski bir biçimde. Olduğu gibi gösteriliyor, ama ileriki bir sürümde yedekli bir yükseltme gelene kadar yeni kayıtlar saklanmaz. Dosya değiştirilmedi.',
    ),
  };

  String storageNote(StorageNote n) => switch (n.kind) {
    StorageNoteKind.movedLegacyFolder => _t(
      'Your development data moved to the new folder ${n.detail}.',
      'Geliştirme verilerin yeni klasöre taşındı: ${n.detail}.',
    ),
    StorageNoteKind.legacyFolderLeft => _t(
      'An older data folder still exists at ${n.detail}. It was left untouched; the app uses the new folder.',
      'Eski bir veri klasörü hâlâ ${n.detail} konumunda. Ona dokunulmadı; uygulama yeni klasörü kullanıyor.',
    ),
    StorageNoteKind.legacyFolderInUse => _t(
      'Your data stays in ${n.detail} because it could not be moved to the new folder name.',
      'Verilerin yeni klasör adına taşınamadığı için ${n.detail} konumunda kalıyor.',
    ),
  };

  String loadWarning(LoadWarning w) => switch (w.kind) {
    LoadWarningKind.lastEntryIncomplete => _t(
      'The last saved entry was incomplete (probably an interrupted save) and was skipped. Earlier entries are intact.',
      'Son kayıt yarım kalmış (muhtemelen kaydetme yarıda kesildi) ve atlandı. Önceki kayıtlar sağlam.',
    ),
    LoadWarningKind.entryUnreadable => _t(
      'Saved entry ${w.line} could not be read and was skipped. The file was not changed.',
      '${w.line}. kayıt okunamadı ve atlandı. Dosya değiştirilmedi.',
    ),
    LoadWarningKind.entryInvalid => _t(
      'Saved entry ${w.line} breaks a record rule (${w.code}) and was skipped. The file was not changed.',
      '${w.line}. kayıt kurallardan birine uymuyor (${w.code}) ve atlandı. Dosya değiştirilmedi.',
    ),
    LoadWarningKind.entryMissing => _t(
      'Entry ${w.line} is missing from the encrypted vault: it was removed from the file, or a save that failed never reached it. Nothing replaces it; any other problem found is listed here.',
      '${w.line}. kayıt şifreli kasada yok: dosyadan çıkarılmış ya da başarısız bir kayıt dosyaya hiç ulaşmamış. Yerine hiçbir şey konmadı; bulunan başka sorunlar da burada listelenir.',
    ),
  };

  /// What kind of truth a record is. Never collapsed (planned ≠ completed).
  String recordState(RecordState v) => switch (v) {
    RecordState.observed => _t('Observed', 'Gözlendi'),
    RecordState.reported => _t('Reported', 'Bildirildi'),
    RecordState.planned => _t('Planned', 'Planlandı'),
    RecordState.completed => _t('Completed', 'Tamamlandı'),
    RecordState.derived => _t('Derived', 'Türetildi'),
    RecordState.modelled => _t('Model estimate', 'Model tahmini'),
    RecordState.assumed => _t('Assumed', 'Varsayıldı'),
    RecordState.unknown => _t('State unknown', 'Durum bilinmiyor'),
  };

  /// A record's state said on its row (R025, model output ≠ observed
  /// fact): null for what was observed or reported (a device's own
  /// estimate keeps its own wording in its name), else a short chip.
  String? recordStateOnRow(RecordState v) => switch (v) {
    RecordState.observed || RecordState.reported => null,
    RecordState.derived => _t('Worked out', 'Hesaplandı'),
    _ => recordState(v),
  };

  String provenanceKind(ProvenanceKind v) => switch (v) {
    ProvenanceKind.manual => _t('Manual entry', 'Elle giriş'),
    ProvenanceKind.device => _t('Device', 'Cihaz'),
    ProvenanceKind.provider => _t('Care provider', 'Sağlık kurumu'),
    ProvenanceKind.document => _t('Document', 'Belge'),
    ProvenanceKind.api => _t('Connected service', 'Bağlı servis'),
    ProvenanceKind.derived => _t('Derived', 'Türetildi'),
    ProvenanceKind.modelled => _t('Model', 'Model'),
    ProvenanceKind.imported => _t('Imported', 'İçe aktarıldı'),
    ProvenanceKind.unknown => _t('Source unknown', 'Kaynak bilinmiyor'),
  };

  /// A value that does not exist is named, never shown as a number.
  String valueStatus(ValueStatus v) => switch (v) {
    ValueStatus.present => _t('Value', 'Değer'),
    ValueStatus.notReported => _t('Not reported', 'Bildirilmedi'),
    ValueStatus.notMeasured => _t('Not measured', 'Ölçülmedi'),
    ValueStatus.notApplicable => _t('Not applicable', 'Geçerli değil'),
    ValueStatus.unknown => _t('Unknown', 'Bilinmiyor'),
  };

  // Timeline (F003)
  String get showHidden => _t(
    'Show deleted and withdrawn',
    'Silinenleri ve geri çekilenleri göster',
  );
  String get showHiddenHelp => _t(
    'Records you deleted or marked as entered in error stay in history; switch this on to see them.',
    'Sildiğin ya da yanlışlıkla girildi diye işaretlediğin kayıtlar geçmişte kalır; görmek için bunu aç.',
  );
  String get versionsDisagree => _t('Versions disagree', 'Sürümler çelişiyor');
  String get versions => _t('Versions', 'Sürümler');
  String get enteredOn => _t('entered', 'kayıt zamanı:');
  String get cancel => _t('Cancel', 'Vazgeç');

  /// The device capability texts (written in English in the pure core) in
  /// the chosen language; an unknown text is shown as it is.
  String capText(String en) => lang == AppLang.tr ? (_capTr[en] ?? en) : en;
  static const Map<String, String> _capTr = {
    'Local health records': 'Yerel sağlık kayıtları',
    'Key protection': 'Anahtar koruması',
    'Health platform': 'Sağlık platformu',
    'Network': 'Ağ',
    'Android connection planned for a later version.':
        'Android bağlantısı ileriki bir sürümde gelecek.',
    'iOS connection planned for a later version.':
        'iOS bağlantısı ileriki bir sürümde gelecek.',
    'No HealthKit or Health Connect on this platform. Typing entries works now; importing from other health apps is not built.': 'Bu platformda HealthKit ya da Health Connect yok. Elle kayıt şimdi çalışıyor; başka sağlık uygulamalarından aktarma henüz hazır değil.',
    'Browser: no system key store, and encrypted browser storage is not built yet.': 'Tarayıcı: sistem anahtar deposu yok ve şifreli tarayıcı depolaması henüz hazır değil.',
    'Your passphrase protects the encrypted vault (staging, production and portable builds). The system key store is not used yet.': 'Parolan şifreli kasayı korur (test, yayın ve taşınabilir sürümler). Sistem anahtar deposu henüz kullanılmıyor.',
    'Not required. This build makes no network calls.':
        'Gerekmiyor. Bu sürüm hiçbir ağ isteği yapmaz.',
    'Saved in an encrypted vault on this device (Argon2id + ChaCha20-Poly1305). It opens only with your passphrase or recovery key.': 'Bu cihazda şifreli bir kasada saklanır (Argon2id + ChaCha20-Poly1305). Yalnız parolan ya da kurtarma anahtarınla açılır.',
    'Saved in a file on this device. Not encrypted (development build only).': 'Bu cihazda bir dosyada saklanır. Şifreli değil (yalnız geliştirme sürümü).',
    'Saved in this browser. The browser may clear it; not encrypted yet (development build).': 'Bu tarayıcıda saklanır. Tarayıcı silebilir; henüz şifreli değil (geliştirme sürümü).',
    'Not saved in this browser build: health data are never stored unencrypted, and encrypted browser storage is not built yet.': 'Bu tarayıcı sürümünde saklanmaz: sağlık verisi asla şifresiz saklanmaz ve şifreli tarayıcı depolaması henüz hazır değil.',
    'Not saved in this session: you chose not to save anything. The encrypted vault, if any, is untouched.': 'Bu oturumda saklanmaz: hiçbir şey kaydetmemeyi seçtin. Varsa şifreli kasaya dokunulmadı.',
    'Not saved: the data folder setting is not an absolute path.':
        'Saklanmaz: veri klasörü ayarı tam bir yol değil.',
    'Not saved: this browser blocks local storage.':
        'Saklanmaz: bu tarayıcı yerel depolamayı engelliyor.',
    'Not saved: the saved data could not be opened and was left untouched.':
        'Saklanmaz: kayıtlı veri açılamadı ve olduğu gibi bırakıldı.',
    'Saved data is shown read-only: its format needs an upgrade, which comes with backups in a later version.': 'Kayıtlı veri yalnız okunur gösterilir: biçiminin yükseltilmesi gerekiyor; bu, ileriki bir sürümde yedeklerle gelecek.',
    'Not saved on this platform yet: entries last only until Human OS closes.': 'Bu platformda henüz saklanmaz: yazdıkların yalnız Human OS kapanana kadar kalır.',
    'Not saved right now: entries last only until Human OS closes.':
        'Şu an saklanmaz: yazdıkların yalnız Human OS kapanana kadar kalır.',
  };
  String get saveCorrection => _t('Save correction', 'Düzeltmeyi kaydet');

  String recordKind(RecordKind k) => switch (k) {
    RecordKind.bodyWeight => _t('Body weight', 'Vücut ağırlığı'),
    RecordKind.labResult => _t('Lab result', 'Tahlil sonucu'),
    RecordKind.waistCircumference => _t('Waist circumference', 'Bel çevresi'),
    RecordKind.restingHeartRate => _t('Resting heart rate', 'Dinlenme nabzı'),
    RecordKind.bloodPressure => _t('Blood pressure', 'Tansiyon'),
    RecordKind.height => _t('Height', 'Boy'),
    RecordKind.bodyTemperature => _t('Body temperature', 'Vücut sıcaklığı'),
    RecordKind.oxygenSaturation => _t(
      'Oxygen saturation (SpO2)',
      'Oksijen satürasyonu (SpO2)',
    ),
    RecordKind.respiratoryRate => _t('Respiratory rate', 'Solunum hızı'),
    RecordKind.medicationItem => _t(
      'Medicine or supplement',
      'İlaç ya da takviye',
    ),
    RecordKind.medicationPlan => _t('Plan', 'Plan'),
    RecordKind.medicationIntake => _t('Dose', 'Doz'),
    RecordKind.sleepNight => _t('Night', 'Uyku gecesi'),
    RecordKind.feelingCheckIn => _t('How I feel', 'Nasıl hissediyorum'),
    RecordKind.foodEntry => _t('Food or drink', 'Yiyecek ya da içecek'),
    RecordKind.activityEntry => _t('Activity', 'Aktivite'),
    RecordKind.conditionEntry => _t(
      'Condition or symptom',
      'Durum ya da belirti',
    ),
    RecordKind.preventiveEntry => _t(
      'Preventive item',
      'Koruyucu sağlık kaydı',
    ),
    RecordKind.documentReference => _t('Document', 'Belge'),
    RecordKind.capillaryGlucose => _t(
      'Blood glucose (finger-prick meter)',
      'Kan şekeri (parmaktan ölçüm)',
    ),
    RecordKind.bodyFatPercentage => _t(
      'Body fat, as the device showed',
      'Vücut yağı, cihazın gösterdiği',
    ),
  };

  // Documents (F010 slice 1): a reference to a document the person keeps,
  // each field as typed. The app never reads, opens, uploads or stores the
  // document.
  String get docTitle => _t('Documents', 'Belgeler');
  String get docIntro => _t(
    'A list of the health documents you keep: what each one is and where you keep it. Human OS never reads, opens, uploads or stores the document itself; it keeps only what you type here.',
    'Sakladığın sağlık belgelerinin listesi: her birinin ne olduğu ve nerede durduğu. Human OS belgenin kendisini asla okumaz, açmaz, yüklemez ya da saklamaz; yalnızca buraya yazdıklarını tutar.',
  );
  String get docAdd => _t('Add a document', 'Belge ekle');
  String get docCorrectTitle => _t('Correct this entry', 'Bu kaydı düzelt');
  String get docNone => _t(
    'Nothing recorded yet. To start, add a document you keep and where you keep it.',
    'Henüz kayıt yok. Başlamak için sakladığın bir belgeyi ve nerede durduğunu ekle.',
  );
  String get docTitleField => _t(
    'Title, in your words (e.g. blood test report)',
    'Başlık, kendi sözlerinle (ör. kan tahlili raporu)',
  );
  String get docDate => _t(
    'Date on the document (optional, e.g. 2025-03)',
    'Belgenin tarihi (isteğe bağlı, ör. 2025-03)',
  );
  String get docIssuer => _t(
    'Who issued it (optional, e.g. a clinic)',
    'Kimin verdiği (isteğe bağlı, ör. bir klinik)',
  );
  String get docWhere => _t(
    'Where you keep it (optional, e.g. paper folder at home)',
    'Nerede saklıyorsun (isteğe bağlı, ör. evdeki dosyada)',
  );
  String get docNatureLabel => _t('Kind of document', 'Belge türü');
  String docNature(DocumentType t) => switch (t) {
    DocumentType.labReport => _t('lab report', 'tahlil raporu'),
    DocumentType.letter => _t('letter from a doctor', 'doktor yazısı'),
    DocumentType.prescription => _t('prescription', 'reçete'),
    DocumentType.imaging => _t('imaging', 'görüntüleme'),
    DocumentType.vaccinationCard => _t('vaccination card', 'aşı kartı'),
    DocumentType.other => _t('other', 'diğer'),
  };
  String docLine(DocumentReferenceDetails d) => [
    d.title,
    docNature(d.nature),
    if (d.date != null) _t('dated: ${d.date}', 'tarihi: ${d.date}'),
    if (d.issuer != null) _t('from: ${d.issuer}', 'veren: ${d.issuer}'),
    if (d.whereKept != null)
      _t('kept: ${d.whereKept}', 'saklandığı yer: ${d.whereKept}'),
  ].join(' · ');

  // Preventive (F009 slice 2): vaccinations, screenings and check-ups as the
  // person names them; planned is never done; no result is kept; nothing is
  // recommended, scheduled or reminded.
  String get prevTitle => _t(
    'Vaccinations, screenings, check-ups',
    'Aşılar, taramalar, kontroller',
  );
  String get prevIntro => _t(
    'As you name them: done, planned or not sure, with who it comes from. Human OS recommends nothing, keeps no schedule and sends no reminders. A screening is kept without its result.',
    'Senin adlandırdığın gibi: yapıldı, planlandı ya da emin değilim, kimden geldiğiyle birlikte. Human OS hiçbir şey önermez, takvim tutmaz ve hatırlatma göndermez. Taramaların sonucu kaydedilmez.',
  );
  String get prevAdd => _t('Add an item', 'Kayıt ekle');
  String get prevCorrectTitle => _t('Correct this entry', 'Bu kaydı düzelt');
  String get prevNone => _t(
    'Nothing recorded yet. To start, add a vaccination, a screening or a check-up.',
    'Henüz kayıt yok. Başlamak için bir aşı, tarama ya da kontrol ekle.',
  );
  String get prevName => _t(
    'What it is, in your words (e.g. tetanus vaccine)',
    'Ne olduğu, kendi sözlerinle (ör. tetanoz aşısı)',
  );
  String get prevWhen => _t(
    'When (optional, e.g. 2024-05 or last spring)',
    'Ne zaman (isteğe bağlı, ör. 2024-05 ya da geçen bahar)',
  );
  String get prevNatureLabel => _t('It is a', 'Bu bir');
  String prevNature(PreventiveType t) => switch (t) {
    PreventiveType.vaccination => _t('vaccination', 'aşı'),
    PreventiveType.screening => _t('screening', 'tarama'),
    PreventiveType.checkup => _t('check-up', 'kontrol'),
    PreventiveType.other => _t('other', 'diğer'),
  };
  String get prevStatusLabel => _t('Status', 'Durumu');
  String prevStatus(PreventiveStatus t) => switch (t) {
    PreventiveStatus.done => _t('done', 'yapıldı'),
    PreventiveStatus.planned => _t('planned', 'planlandı'),
    PreventiveStatus.unsure => _t('not sure', 'emin değilim'),
  };
  String get prevSourceLabel => _t('It comes from', 'Kaynağı');
  String prevLine(PreventiveEntryDetails d) => [
    d.name,
    prevNature(d.nature),
    '$prevStatusLabel: ${prevStatus(d.status)}',
    condSource(d.source),
    if (d.when != null)
      switch (d.status) {
        PreventiveStatus.planned => _t(
          'planned for: ${d.when}',
          'planlanan zaman: ${d.when}',
        ),
        PreventiveStatus.done => _t(
          'done: ${d.when}',
          'yapıldığı zaman: ${d.when}',
        ),
        PreventiveStatus.unsure => _t('when: ${d.when}', 'zaman: ${d.when}'),
      },
  ].join(' · ');

  // Conditions (F009 slice 1): as the person names them, with who they come
  // from; a self-report is not a confirmed diagnosis; nothing is coded.
  String get condTitle =>
      _t('Conditions and symptoms', 'Durumlar ve belirtiler');
  String get condIntro => _t(
    'In your own words, with who it comes from. Human OS confirms nothing and suggests no diagnosis; what you record is your account.',
    'Kendi sözlerinle, kimden geldiğiyle birlikte. Human OS hiçbir şeyi doğrulamaz ve tanı önermez; kaydettiğin senin anlatımındır.',
  );
  String get condAdd =>
      _t('Add a condition or symptom', 'Durum ya da belirti ekle');
  String get condCorrectTitle => _t('Correct this entry', 'Bu kaydı düzelt');
  String get condNone => _t(
    'Nothing recorded yet. To start, add a condition or a symptom in your words.',
    'Henüz kayıt yok. Başlamak için bir durumu ya da belirtiyi kendi sözlerinle ekle.',
  );
  String get condName =>
      _t('What it is, in your words', 'Ne olduğu, kendi sözlerinle');
  String get condSince =>
      _t('Since when (optional)', 'Ne zamandan beri (isteğe bağlı)');
  String get condSinceHelp =>
      _t('E.g. 2019 or 2024-05', 'Ör. 2019 ya da 2024-05');
  // The sheet asks plain questions (U037); the saved line keeps its words.
  String get condAskNature =>
      _t('Condition or symptom?', 'Durum mu, belirti mi?');
  String get condAskTime => _t('Is it still there?', 'Hâlâ sürüyor mu?');
  String get condAskSource => _t('Where it comes from', 'Nereden geliyor');
  String condNature(ConditionType t) => switch (t) {
    ConditionType.condition => _t('condition', 'durum'),
    ConditionType.symptom => _t('symptom', 'belirti'),
  };
  String get condTimeLabel => _t('It is', 'Durumu');
  String condTime(ConditionTime t) => switch (t) {
    ConditionTime.current => _t('current', 'sürüyor'),
    ConditionTime.past => _t('in the past', 'geçmişte kaldı'),
    ConditionTime.unsure => _t('not sure', 'emin değilim'),
  };
  String condSource(ConditionSource c) => switch (c) {
    ConditionSource.selfReported => _t('my own account', 'kendi anlatımım'),
    ConditionSource.toldByClinician => _t(
      'what a clinician told me',
      'bir hekimin bana söylediği',
    ),
    ConditionSource.fromDocument => _t(
      'a document I was given',
      'bana verilen bir belge',
    ),
  };
  String condLine(ConditionEntryDetails d) => [
    d.name,
    condNature(d.nature),
    '$condTimeLabel: ${condTime(d.time)}',
    condSource(d.source),
    if (d.since != null) _t('since ${d.since}', 'başlangıç: ${d.since}'),
  ].join(' · ');

  // Activity (F007 slice 6): typed by hand; minutes and steps as whole
  // numbers; nothing estimated (no calories), nothing summed with devices.
  String get actTitle => _t('Activity', 'Aktivite');
  String get actIntro => _t(
    'Walks, workouts and steps, typed by hand. Leave minutes or steps empty if you do not know them. Nothing is estimated or added up.',
    'Yürüyüş, antrenman ve adımlar, elle yazılır. Dakikayı ya da adımı bilmiyorsan boş bırak. Hiçbir şey tahmin edilmez ya da toplanmaz.',
  );
  String get actAdd => _t('Add an activity', 'Aktivite ekle');
  String get actCorrectTitle =>
      _t('Correct this activity', 'Bu aktiviteyi düzelt');
  String get actNone => _t(
    'Nothing recorded yet. To start, add a walk or a workout.',
    'Henüz kayıt yok. Başlamak için bir yürüyüş ya da antrenman ekle.',
  );
  String get actWhat => _t(
    'What it was (e.g. walk, cycling)',
    'Ne olduğu (ör. yürüyüş, bisiklet)',
  );
  String get actMinutes => _t('Minutes (optional)', 'Dakika (isteğe bağlı)');
  String get actSteps => _t('Steps (optional)', 'Adım (isteğe bağlı)');
  String actLine(ActivityEntryDetails d) => [
    d.what,
    if (d.minutes != null) _t('${d.minutes} min', '${d.minutes} dk'),
    if (d.steps != null) _t('${d.steps} steps', '${d.steps} adım'),
  ].join(' · ');

  // Nutrition (F007 slice 5): what was eaten as typed; nutrients only as
  // copied from a label; a nutrient not given is missing, never zero.
  String get foodTitle => _t('Nutrition', 'Beslenme');
  String get foodIntro => _t(
    'What you ate or drank, in your words. Copy nutrients from a label if you like; one left empty is not known, not zero. Nothing is added up.',
    'Ne yediğin ya da içtiğin, kendi sözlerinle. İstersen besin değerlerini etiketten kopyala; boş bırakılan bilinmiyor demektir, sıfır değil. Hiçbir şey toplanmaz.',
  );
  String get foodAdd => _t('Add food or drink', 'Yiyecek ya da içecek ekle');
  String get foodCorrectTitle => _t('Correct this entry', 'Bu kaydı düzelt');
  String get foodNone => _t(
    'Nothing recorded yet. To start, add a meal or a drink in your words.',
    'Henüz kayıt yok. Başlamak için bir öğünü ya da içeceği kendi sözlerinle ekle.',
  );
  String get foodWhat => _t('What it was', 'Ne olduğu');
  String get foodAmount => _t(
    'How much (optional, e.g. 1 bowl, 250 g)',
    'Ne kadar (isteğe bağlı, ör. 1 kase, 250 g)',
  );
  String get foodWhen => _t('When', 'Ne zaman');
  String get foodWhenHelp =>
      _t('HH:MM, or $_ymdHm; blank = now', 'SS:DD ya da $_ymdHm; boş = şimdi');
  String get foodLabelTitle =>
      _t('From the label (optional)', 'Etiketten (isteğe bağlı)');
  String get foodLabelHelp => _t(
    'Copy each number exactly as printed, in the unit shown here; leave a field empty if the label uses another unit. These are the label\'s numbers, not what you ate.',
    'Her sayıyı yazdığı gibi, burada gösterilen birimle kopyala; etiket başka bir birim kullanıyorsa alanı boş bırak. Bunlar etiketin sayıları, yediğin miktar değil.',
  );
  String get foodPer => _t('The label values are', 'Etiket değerleri');
  String foodBasis(LabelBasis b) => switch (b) {
    LabelBasis.per100g => _t('per 100 g', '100 g için'),
    LabelBasis.per100ml => _t('per 100 ml', '100 ml için'),
    LabelBasis.perServing => _t('per serving', 'porsiyon başına'),
    LabelBasis.perPack => _t('per pack', 'paket başına'),
    LabelBasis.notStated => _t(
      'not stated on the label',
      'etikette belirtilmemiş',
    ),
  };

  /// A nutrient's field label, with its unit (read aloud too).
  String foodNutrientField(PrintedNutrient n) =>
      '${foodNutrient(n)} (${printedNutrientUnit(n)})';
  String foodNutrient(PrintedNutrient n) => switch (n) {
    PrintedNutrient.energyKcal => _t('Energy', 'Enerji'),
    PrintedNutrient.energyKj => _t('Energy', 'Enerji'),
    PrintedNutrient.protein => _t('Protein', 'Protein'),
    PrintedNutrient.carbohydrate => _t('Carbohydrate', 'Karbonhidrat'),
    PrintedNutrient.fat => _t('Fat', 'Yağ'),
    PrintedNutrient.fibre => _t('Fibre', 'Lif'),
    PrintedNutrient.salt => _t('Salt', 'Tuz'),
  };
  String foodLine(FoodEntryDetails d) {
    final label = [
      for (final n in PrintedNutrient.values)
        if (d.nutrients[n] != null)
          '${foodNutrient(n)} ${d.nutrients[n]} ${printedNutrientUnit(n)}',
    ];
    return [
      d.what,
      ?d.amount,
      if (label.isNotEmpty)
        '${_t('label', 'etiket')} ${d.per == null ? '' : '(${foodBasis(d.per!)}) '}'
            '${label.join(', ')}',
    ].join(' · ');
  }

  // How I feel (F007 slice 4): the person's own levels, never a score or a
  // diagnosis; a level not picked is not given.
  String get feelTitle => _t('How you feel', 'Nasıl hissediyorsun');
  String get medsStopConfirmTitle =>
      _t('Stop this plan?', 'Bu plan bırakılsın mı?');
  String get medsStopConfirmBody => _t(
    'The plan is kept in history as stopped. “Follow the plan again” brings it back.',
    'Plan geçmişte bırakıldı olarak kalır. “Plana yeniden başla” ile geri gelir.',
  );
  String get feelCorrectTitle => _t('Correct this check-in', 'Bu kaydı düzelt');
  String get feelIntro => _t(
    'Your own words for now. Pick any of the three; nothing is scored.',
    'Şu an için kendi seçimin. Üçünden istediğini seç; hiçbir şey puanlanmaz.',
  );
  String get feelSave => _t('Save', 'Kaydet');
  String get feelOpen => _t('Record how you feel', 'Nasıl hissettiğini kaydet');
  String get feelNone => _t('Nothing recorded yet.', 'Henüz kayıt yok.');
  String get feelEnergy => _t('Energy', 'Enerji');
  String get feelMood => _t('Mood', 'Ruh hâli');
  String get feelStress => _t('Stress', 'Stres');

  /// The person's own word for each level: one set per question, so a level
  /// never reads as a lab-style high or low.
  String feelWord(FeelingQuestion q, SelfLevel l) => switch ((q, l)) {
    (FeelingQuestion.energy, SelfLevel.low) => _t('drained', 'bitkin'),
    (FeelingQuestion.energy, SelfLevel.medium) => _t('steady', 'dengeli'),
    (FeelingQuestion.energy, SelfLevel.high) => _t('lively', 'dinç'),
    (FeelingQuestion.mood, SelfLevel.low) => _t('down', 'keyifsiz'),
    (FeelingQuestion.mood, SelfLevel.medium) => _t('even', 'idare eder'),
    (FeelingQuestion.mood, SelfLevel.high) => _t('bright', 'keyifli'),
    (FeelingQuestion.stress, SelfLevel.low) => _t('calm', 'sakin'),
    (FeelingQuestion.stress, SelfLevel.medium) => _t('tense', 'gergin'),
    (FeelingQuestion.stress, SelfLevel.high) => _t('overwhelmed', 'çok gergin'),
  };
  String feelQuestion(FeelingQuestion q) => switch (q) {
    FeelingQuestion.energy => feelEnergy,
    FeelingQuestion.mood => feelMood,
    FeelingQuestion.stress => feelStress,
  };
  String feelLine(SelfLevel? energy, SelfLevel? mood, SelfLevel? stress) => [
    if (energy != null)
      '$feelEnergy: ${feelWord(FeelingQuestion.energy, energy)}',
    if (mood != null) '$feelMood: ${feelWord(FeelingQuestion.mood, mood)}',
    if (stress != null)
      '$feelStress: ${feelWord(FeelingQuestion.stress, stress)}',
  ].join(' · ');

  // Sleep (F007 slice 3): two typed times and, if given, how waking felt.
  // Time in bed is not time asleep; nothing is scored.
  String get sleepTitle => _t('Sleep', 'Uyku');
  String get sleepIntro => _t(
    'When you went to bed and when you woke up. The time between them is time in bed, not time asleep.',
    'Ne zaman yattığın ve ne zaman uyandığın. Aradaki süre yatakta geçen süredir, uykuda geçen süre değil.',
  );
  String get sleepAdd => _t('Add a night', 'Gece ekle');
  String get sleepCorrectTitle => _t('Correct this night', 'Bu geceyi düzelt');
  String get sleepNone =>
      _t('No nights recorded yet.', 'Henüz gece kaydı yok.');
  String get sleepBed => _t('Went to bed', 'Yattım');
  String get sleepBedHelp => _t('HH:MM, or $_ymdHm', 'SS:DD ya da $_ymdHm');
  String get sleepWoke => _t('Woke up', 'Uyandım');
  String get sleepWokeHelp =>
      _t('HH:MM, or $_ymdHm; blank = now', 'SS:DD ya da $_ymdHm; boş = şimdi');
  String get saveFailed => _t(
    'This could not be saved. Nothing was written.',
    'Bu kaydedilemedi. Hiçbir şey yazılmadı.',
  );
  String get sleepSaveFailed => _t(
    'The night could not be saved. Nothing was written.',
    'Gece kaydedilemedi. Hiçbir şey yazılmadı.',
  );
  String get sleepFeeling => _t(
    'How you felt on waking (optional)',
    'Uyanınca nasıl hissettin (isteğe bağlı)',
  );
  String sleepFeelingLabel(WakeFeeling f) => switch (f) {
    WakeFeeling.rested => _t('Rested', 'Dinlenmiş'),
    WakeFeeling.okay => _t('So-so', 'İdare eder'),
    WakeFeeling.tired => _t('Tired', 'Yorgun'),
  };
  String sleepSpan(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes % 60;
    return _t('$h h $m min in bed', 'yatakta $h sa $m dk');
  }

  String sleepLine(String bed, String up, Duration span, WakeFeeling? f) => [
    _t('bed $bed, up $up', 'yatış $bed, uyanış $up'),
    sleepSpan(span),
    if (f != null) sleepFeelingLabel(f),
  ].join(' · ');

  // Medicines and supplements (F008): the person's own words, never a drug
  // database, a dose rule or an interaction check. A plan is not an intake.
  String get medsTitle =>
      _t('Medicines and supplements', 'İlaçlar ve takviyeler');
  String get medsIntro => _t(
    'Write down what you use, how it is meant to be taken, and each dose you actually took or skipped. A plan never counts as a dose taken. Human OS checks nothing about a product and gives no dose advice.',
    'Kullandıklarını, nasıl kullanılacağını ve gerçekten aldığın ya da atladığın her dozu yaz. Bir plan hiçbir zaman alınmış doz sayılmaz. Human OS bir ürün hakkında hiçbir şey denetlemez ve doz önerisi vermez.',
  );
  String get medsNone => _t(
    'Nothing added yet. Add a medicine or supplement to start.',
    'Henüz bir şey eklenmedi. Başlamak için bir ilaç ya da takviye ekle.',
  );
  String get medsAdd =>
      _t('Add a medicine or supplement', 'İlaç ya da takviye ekle');
  String get medsName => _t('Name (as on the pack)', 'Adı (kutudaki gibi)');
  String get medsCategory => _t('Kind', 'Türü');
  String medsCategoryLabel(MedicationCategory c) => switch (c) {
    MedicationCategory.medicine => _t('Medicine', 'İlaç'),
    MedicationCategory.supplement => _t('Supplement', 'Takviye'),
    MedicationCategory.other => _t('Other', 'Diğer'),
  };
  String get medsIngredients =>
      _t('Active ingredients (optional)', 'Etken maddeler (isteğe bağlı)');
  String get medsStrength =>
      _t('Strength (optional)', 'Etken madde miktarı (isteğe bağlı)');
  String get medsStrengthHelp =>
      _t('As printed, e.g. 500 mg', 'Kutuda yazdığı gibi, ör. 500 mg');
  String get medsForm => _t('Form (optional)', 'Şekil (isteğe bağlı)');
  String get medsFormHelp => _t('E.g. tablet, drops', 'Ör. tablet, damla');
  String get medsSectionMore =>
      _t('Details (optional)', 'Ayrıntılar (isteğe bağlı)');
  String get medsSave => _t('Save', 'Kaydet');
  String get medsPlanAdd => _t('Write the plan', 'Planı yaz');
  String get medsPlanSchedule =>
      _t('How it is meant to be taken', 'Nasıl kullanılacağı');
  String get medsPlanScheduleHelp => _t(
    'In your words, e.g. 1 tablet every morning',
    'Kendi sözlerinle, ör. her sabah 1 tablet',
  );
  String get medsPlanChange => _t('Change the plan', 'Planı değiştir');
  String get medsPlanSource =>
      _t('Where the plan comes from', 'Planın kaynağı');
  String medsPlanSourceLabel(PlanSource p) => switch (p) {
    PlanSource.prescribed => _t('Prescribed', 'Reçeteyle'),
    PlanSource.ownChoice => _t('My own choice', 'Kendi seçimim'),
    PlanSource.unknown => _t('Not given', 'Belirtilmedi'),
  };
  String medsMoreDoses(int n) => _t(
    '$n earlier doses are on the Timeline',
    '$n önceki doz Zaman çizelgesinde',
  );
  String get medsNoPlan => _t('No plan written', 'Plan yazılmadı');
  String medsPlanStateLabel(PlanState p) => switch (p) {
    PlanState.active => _t('active', 'geçerli'),
    PlanState.paused => _t('paused', 'duraklatıldı'),
    PlanState.stopped => _t('stopped', 'bırakıldı'),
  };
  String medsPlanLineState(String schedule, String source, String state) => _t(
    'Plan ($state): $schedule ($source)',
    'Plan ($state): $schedule ($source)',
  );
  String get medsPause => _t('Pause the plan', 'Planı duraklat');
  String get medsStop => _t('Stop the plan', 'Planı bırak');
  String get medsResume => _t('Follow the plan again', 'Plana yeniden başla');
  String get medsDose => _t('Record a dose', 'Doz kaydet');
  String get medsDoseTaken => _t('Taken', 'Alındı');
  String get medsDoseSkipped => _t('Skipped', 'Atlandı');
  String get medsDoseAmount => _t('Amount (optional)', 'Miktar (isteğe bağlı)');
  String get medsDoseAmountHelp => _t('E.g. 1 tablet', 'Ör. 1 tablet');
  String get medsDoseWhen => _t('When (optional)', 'Ne zaman (isteğe bağlı)');
  String get medsDoseWhenHelp =>
      _t('$_ymdHm · empty = now', '$_ymdHm · boş = şimdi');
  String get medsDoseStatusLabel => _t('This dose was', 'Bu doz');

  // The calmer card (U037): today first, the plan after it. Each button
  // only opens the dose sheet; nothing is recorded until Save.
  String get medsTookIt => _t('I took it', 'Aldım');
  String get medsSkippedIt => _t('I skipped it', 'Atladım');
  String medsToday(int taken, int skipped) => _t(
    'Today: $taken taken, $skipped skipped',
    'Bugün: $taken alındı, $skipped atlandı',
  );
  String get medsTodayNone =>
      _t('Today: no dose recorded', 'Bugün: doz kaydı yok');
  String medsDoseCounts(int taken, int skipped) => _t(
    'Doses you recorded: $taken taken, $skipped skipped',
    'Kaydettiğin dozlar: $taken alındı, $skipped atlandı',
  );
  String get medsNoDoses => _t(
    'No dose recorded yet. The plan alone is not counted as taken.',
    'Henüz doz kaydedilmedi. Plan tek başına alınmış sayılmaz.',
  );
  String medsDoseLine(String when, bool taken, String? amount) => _t(
    '$when · ${taken ? 'taken' : 'skipped'}${amount == null ? '' : ' · $amount'}',
    '$when · ${taken ? 'alındı' : 'atlandı'}${amount == null ? '' : ' · $amount'}',
  );

  // Measurements (F007): kept exactly as typed, never judged.
  String get measurementsTitle => _t('Measurements', 'Ölçümler');
  String get systolicField => _t(
    'Systolic, the upper number (mmHg)',
    'Büyük tansiyon, sistolik (mmHg)',
  );
  String get diastolicField => _t(
    'Diastolic, the lower number (mmHg)',
    'Küçük tansiyon, diyastolik (mmHg)',
  );
  String measurementField(RecordKind k) => switch (k) {
    RecordKind.restingHeartRate => _t(
      'Resting heart rate (bpm)',
      'Dinlenme nabzı (atım/dk)',
    ),
    RecordKind.waistCircumference => _t(
      'Waist circumference (cm)',
      'Bel çevresi (cm)',
    ),
    RecordKind.height => _t('Height (cm)', 'Boy (cm)'),
    RecordKind.bodyTemperature => _t(
      'Body temperature (°C)',
      'Vücut sıcaklığı (°C)',
    ),
    RecordKind.oxygenSaturation => _t(
      'Oxygen saturation, SpO2 (%)',
      'Oksijen satürasyonu, SpO2 (%)',
    ),
    RecordKind.respiratoryRate => _t(
      'Respiratory rate (breaths/min)',
      'Solunum hızı (soluk/dk)',
    ),
    RecordKind.capillaryGlucose => _t(
      'Blood glucose, as the meter showed',
      'Kan şekeri, cihazın gösterdiği',
    ),
    RecordKind.bodyFatPercentage => _t(
      'Body fat (%), as the device showed',
      'Vücut yağı (%), cihazın gösterdiği',
    ),
    _ => recordKind(k),
  };

  /// A neutral one-line hint that names what is measured (null: none).
  String? measurementHint(RecordKind k) => switch (k) {
    RecordKind.height => _t(
      'A new height is a new entry, not a correction of an old one.',
      'Yeni bir boy ölçümü yeni bir kayıttır, eskisinin düzeltmesi değil.',
    ),
    RecordKind.bodyTemperature => _t(
      'Write where you measured (mouth, ear, armpit) in the note.',
      'Nerede ölçtüğünü (ağız, kulak, koltuk altı) nota yaz.',
    ),
    RecordKind.oxygenSaturation => _t(
      'A reading from a pulse oximeter. Blood-gas results are not stored here.',
      'Nabız oksimetresinden okunan değer. Kan gazı sonuçları burada saklanmaz.',
    ),
    RecordKind.capillaryGlucose => _t(
      'The number on your finger-prick meter, e.g. 95 (mg/dL) or 5.3 (mmol/L). A lab report\'s glucose goes in Labs.',
      'Parmaktan ölçen cihazındaki sayı, ör. 95 (mg/dL) ya da 5,3 (mmol/L). Tahlil raporundaki glukoz Tahliller\'e girilir.',
    ),
    RecordKind.bodyFatPercentage => _t(
      'The number your scale or device showed, e.g. 24.5. It is the device\'s estimate, not an exact measurement.',
      'Tartının ya da cihazının gösterdiği sayı, ör. 24,5. Bu cihazın tahminidir, kesin bir ölçüm değildir.',
    ),
    _ => null,
  };

  /// The unit choice of a kind with more than one unit (D-048).
  String get glucoseUnitLabel =>
      _t('Unit your meter shows', 'Cihazının gösterdiği birim');

  /// Inside the value field while no unit is chosen yet.
  String get unitNotChosen => _t('unit?', 'birim?');
  String get glucoseUnitHelp => _t(
    'Kept as you choose it; never converted into the other unit.',
    'Seçtiğin gibi saklanır; asla diğer birime çevrilmez.',
  );

  /// Meal timing of a capillary glucose, as chosen; never interpreted.
  String get glucoseTimingLabel =>
      _t('Relative to eating (optional)', 'Yemekle ilişkisi (isteğe bağlı)');
  String glucoseTiming(GlucoseTiming t) => switch (t) {
    GlucoseTiming.fasting => _t('Fasting', 'Aç karnına'),
    GlucoseTiming.afterMeal => _t('After a meal', 'Yemekten sonra'),
    GlucoseTiming.other => _t('Other time', 'Başka bir zaman'),
  };

  /// Under a trend whose readings use more than one unit (D-048): only one
  /// unit is drawn; the others are listed and never converted.
  String trendOtherUnits(String unit, int n) => _t(
    'The chart draws the readings in $unit. $n saved in another unit are listed after the chart and are never converted.',
    'Grafik $unit cinsinden ölçümleri çizer. Başka birimle kaydedilen $n ölçüm aşağıda listelenir ve asla çevrilmez.',
  );

  /// Shown when a backup was made for an entry that was then not saved.
  String checkpointKept(String where) => _t(
    'Not saved. A backup of your earlier data was made first and is at $where.',
    'Kaydedilmedi. Önce önceki verilerinin yedeği alındı, şurada: $where.',
  );

  String get whenField => _t('When (optional)', 'Ne zaman (isteğe bağlı)');
  String get whenHint => _t(
    'Device time, $_ymdHm or HH:MM; empty = now',
    'Cihaz saati, $_ymdHm ya da SS:DD; boş = şimdi',
  );
  String measuredAtLabel(String when) => _t('measured $when', 'ölçüm: $when');

  /// A version whose measured time differs from the version it corrects
  /// (G-48).
  String timeCorrected(String from, String to) => _t(
    'time corrected from $from to $to',
    'ölçüm zamanı $from yerine $to olarak düzeltildi',
  );
  String get correctWhenField => _t('When it was measured', 'Ölçüm zamanı');
  String get correctWhenNotMeasuredField => _t(
    'When you noted it was not measured',
    'Ölçülmediğini not ettiğin zaman',
  );
  String get correctWhenNotMeasuredHint => _t(
    '$_ymdHm, your device\'s time. Change it if you noted this at another time; the earlier version is kept.',
    '$_ymdHm, cihazının saati. Bunu başka bir zamanda not ettiysen değiştir; önceki sürüm saklanır.',
  );
  String get correctNotMeasuredValueHint => _t(
    'Leave empty to keep it as "Not measured", or type the value you measured.',
    '"Ölçülmedi" olarak kalması için boş bırak ya da ölçtüğün değeri yaz.',
  );
  String get correctWhenHint => _t(
    '$_ymdHm, your device\'s time. Change it only if the reading was taken at another time; the earlier version is kept.',
    '$_ymdHm, cihazının saati. Yalnızca ölçüm başka bir zamanda yapıldıysa değiştir; önceki sürüm saklanır.',
  );
  String notMeasuredOn(String when) =>
      _t('Not measured $when', 'Ölçülmedi: $when');
  String get presetKeepTime => _t('Keep this time', 'Bu zamanı koru');
  String get notMeasuredToggle => _t('I did not measure this', 'Bunu ölçmedim');
  String get notMeasuredHelp => _t(
    'Saved as "Not measured" at the time under More details (now if empty). It is not a value and never counts as zero.',
    '"Ölçülmedi" olarak, Daha fazla ayrıntı altındaki zamanla (boşsa şimdi) kaydedilir. Bir değer değildir, asla sıfır sayılmaz.',
  );
  String savedAtLabel(String when) => _t('saved $when', 'kayıt: $when');
  String get contextField => _t('Note (optional)', 'Not (isteğe bağlı)');
  String get contextHelp =>
      _t('E.g. sitting, left arm', 'Ör. oturarak, sol kol');
  String get saveMeasurement => _t('Save measurement', 'Ölçümü kaydet');
  String get measurementNotYet => _t('Not recorded yet', 'Henüz kayıt yok');
  String get addMeasurement => _t('Add a measurement', 'Ölçüm ekle');
  String get yourNotes => _t(
    'Your earlier notes (choose one to use it)',
    'Önceki notların (kullanmak için birini seç)',
  );
  String get moreDetails => _t('More details', 'Daha fazla ayrıntı');
  String get timePresetsLabel => _t('Quick pick', 'Hızlı seçim');
  String get presetNow => _t('Now', 'Şimdi');
  String get presetHourAgo => _t('1 hour ago', '1 saat önce');
  String get presetMorning => _t('This morning 08:00', 'Bu sabah 08:00');
  String get presetYesterdayEvening => _t('Yesterday 20:00', 'Dün 20:00');
  String get numberPadShow => _t('Show number pad', 'Sayı tuşlarını göster');
  String get numberPadHide => _t('Hide number pad', 'Sayı tuşlarını gizle');
  String get numberPadDelete =>
      _t('Delete last character', 'Son karakteri sil');
  String get numberPadDecimal => _t('Decimal separator', 'Ondalık ayırıcı');
  String numberPadDigit(int d) => _t('Digit $d', '$d rakamı');

  /// The weekday and date shown at the top of Today.
  String dateLine(DateTime d) {
    const enDays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const trDays = [
      'Pazartesi',
      'Salı',
      'Çarşamba',
      'Perşembe',
      'Cuma',
      'Cumartesi',
      'Pazar',
    ];
    const enMonths = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const trMonths = [
      'Ocak',
      'Şubat',
      'Mart',
      'Nisan',
      'Mayıs',
      'Haziran',
      'Temmuz',
      'Ağustos',
      'Eylül',
      'Ekim',
      'Kasım',
      'Aralık',
    ];
    return _t(
      '${enDays[d.weekday - 1]}, ${d.day} ${enMonths[d.month - 1]}',
      '${d.day} ${trMonths[d.month - 1]} ${trDays[d.weekday - 1]}',
    );
  }

  // One short line for the whole section (U036), not a sentence per tile.
  String get measurementsNote => _t(
    'Choose one to add a value. Kept as typed, with its time; never judged, and an empty field is never saved as 0.',
    'Eklemek için birini seç. Yazdığın gibi, zamanıyla saklanır; yorumlanmaz, boş alan asla 0 sayılmaz.',
  );
  String moreMeasurements(int n) =>
      _t('More measurements ($n)', 'Diğer ölçümler ($n)');
  String get fewerMeasurements => _t('Fewer measurements', 'Daha az ölçüm');
  String checkpointSaved(String where, {String? value}) => _t(
    '${value == null ? 'Saved' : 'Saved: $value'}. Before saving this entry, a backup of your earlier data was saved at $where: older versions of Human OS cannot open the new record format.',
    '${value == null ? 'Kaydedildi' : 'Kaydedildi: $value'}. Kaydetmeden önce eski verilerinin yedeği şuraya alındı: $where. Uygulamanın eski sürümleri yeni kayıt biçimini açamaz.',
  );

  /// The save confirmation of a measurement, read back with its unit
  /// ("Saved: 5,4 mmol/L"; D-048).
  String savedValue(String value) => _t('Saved: $value', 'Kaydedildi: $value');
  String get contextLabel => _t('note', 'not');

  /// A unit as shown (storage keeps the canonical unit).
  String unit(String u) => switch (u) {
    'bpm' => _t('bpm', 'atım/dk'),
    'breaths/min' => _t('breaths/min', 'soluk/dk'),
    _ => u,
  };

  /// A unit as a screen reader should say it.
  String spokenUnit(String u) => switch (u) {
    'mmHg' => _t('millimetres of mercury', 'milimetre cıva'),
    'bpm' => _t('beats per minute', 'dakikada atım'),
    'cm' => _t('centimetres', 'santimetre'),
    'kg' => _t('kilograms', 'kilogram'),
    '°C' => _t('degrees Celsius', 'santigrat derece'),
    '%' => _t('percent', 'yüzde'),
    'breaths/min' => _t('breaths per minute', 'dakikada soluk'),
    'mg/dL' => _t('milligrams per decilitre', 'desilitrede miligram'),
    'mmol/L' => _t('millimoles per litre', 'litrede milimol'),
    _ => u,
  };
  String spokenBloodPressure(String systolic, String diastolic) => _t(
    'systolic $systolic, diastolic $diastolic',
    'sistolik $systolic, diyastolik $diastolic',
  );
  String spokenLatest(
    String kind,
    String value,
    String when,
    String source, {
    String? saved,
  }) => _t(
    '$kind: $value, measured $when${saved == null ? '' : ', saved $saved'}, $source',
    '$kind: $value, ölçüm zamanı $when${saved == null ? '' : ', kaydedilme zamanı $saved'}, $source',
  );

  // Worked out from your records (U029, D-039): a number and how it was
  // worked out; never a category, band or advice.
  String get derivedTitle =>
      _t('Worked out from your records', 'Kayıtlarından hesaplananlar');
  String get derivedTileHint => _t(
    'Numbers a formula works out from what you recorded, with the records used',
    'Bir formülün kaydettiklerinden hesapladığı sayılar ve kullanılan kayıtlar',
  );
  String get derivedIntro => _t(
    'Each number here is worked out by a formula from your own records. It is '
        'a calculation, not a measurement. No label or advice is added.',
    'Buradaki her sayı, kendi kayıtlarından bir formülle hesaplanır. Bir '
        'ölçüm değil, bir hesaplamadır. Etiket ya da öneri eklenmez.',
  );
  String get derivedNotMeasured =>
      _t('worked out, not measured', 'hesaplandı, ölçülmedi');
  String derivedModelName(String modelId) => switch (modelId) {
    'DERIVED-BMI-1' => _t('Body mass index (BMI)', 'Vücut kitle indeksi (VKİ)'),
    'DERIVED-WAIST_HEIGHT_RATIO-1' => _t(
      'Waist-to-height ratio',
      'Bel-boy oranı',
    ),
    // An unknown model is never titled by its machine ID (U046).
    _ => _t('A worked-out number', 'Hesaplanan bir sayı'),
  };
  String derivedUnit(String? unit) => switch (unit) {
    'kg/m2' => 'kg/m²',
    '1' || null => _t('ratio, no unit', 'oran, birimsiz'),
    _ => unit,
  };
  // The machine IDs stay, as the record of which formula made a number,
  // but only under "Technical details", never as a title (U046).
  String derivedPack(String version) => _t(
    'Formulas built into the app, version $version',
    'Uygulamanın kendi formülleri, sürüm $version',
  );
  String get derivedDetailsTitle =>
      _t('Technical details', 'Teknik ayrıntılar');
  String derivedModelIdLabel(String version) => _t(
    'Formula ID, version\u00A0$version',
    'Formül kimliği, sürüm\u00A0$version',
  );
  String derivedPackIdLabel(String version) => _t(
    'Formula set ID, version\u00A0$version',
    'Formül seti kimliği, sürüm\u00A0$version',
  );
  String get derivedUsedTitle => _t('Records used', 'Kullanılan kayıtlar');
  String derivedUsedLine(String kind, String value, String when) =>
      '$kind: $value · $when';
  String get derivedLimitsTitle => _t('Limitations', 'Sınırlamalar');
  String get derivedNoLimitations =>
      _t('The model lists none.', 'Model bir sınırlama belirtmiyor.');

  /// The engine's limitation text; a Turkish wording for the known ones,
  /// the engine's own words otherwise.
  String derivedLimitation(String text) => lang == AppLang.en
      ? text
      : switch (text) {
          'Number only; no diagnostic category is assigned by this formula.' =>
            'Yalnızca bir sayı; bu formül tanısal bir kategori atamaz.',
          'No universal good/bad threshold is bundled with this formula.' =>
            'Bu formülle birlikte evrensel bir iyi/kötü eşiği gelmez.',
          _ => text,
        };
  String derivedNeeds(List<String> kinds) =>
      _t('needs: ${kinds.join(', ')}', 'eksik: ${kinds.join(', ')}');
  String derivedUnresolved(List<String> kinds) => _t(
    'not worked out: choose one of two versions on the Timeline first: '
        '${kinds.join(', ')}',
    'hesaplanmadı: önce Zaman çizelgesinde iki sürümden birini seç: '
        '${kinds.join(', ')}',
  );
  String derivedRefused(String code) => _t(
    'not worked out: the formula did not accept these records ($code)',
    'hesaplanmadı: formül bu kayıtları kabul etmedi (kod: $code)',
  );
  String derivedDaysApart(int days) => _t(
    'These records were measured $days ${days == 1 ? 'day' : 'days'} apart; '
        'each date is shown.',
    'Bu ölçümler arasında $days gün var; her birinin tarihi gösteriliyor.',
  );
  String derivedSpoken(String name, String value, String unit) => _t(
    '$name: $value $unit, worked out, not measured',
    '$name: $value $unit, hesaplandı, ölçülmedi',
  );

  // Genetics (G001): a list of what a raw DNA file contains; never a meaning.
  String get summaryTitle => _t('Summary for a visit', 'Muayene için özet');
  String get summaryTileHint => _t(
    'What you recorded, as typed, with dates: show it or save it to print',
    'Kaydettiklerin, yazdığın gibi ve tarihleriyle: göster ya da yazdırmak için kaydet',
  );
  String summaryCreated(String when) => _t(
    'Made with Human OS on $when',
    'Human OS ile $when tarihinde hazırlandı',
  );
  String get summaryLabs => _t('Lab results', 'Tahlil sonuçları');
  String get summaryFooterTyped => _t(
    'Values are shown exactly as the person typed them, newest first, with the time each was measured.',
    'Değerler kişinin yazdığı gibi, en yeniden başlayarak, ölçüldüğü saatle gösterilir.',
  );
  String get summaryFooterNotDiagnosis => _t(
    'Recorded by the person, not by a clinic. Human OS does not interpret or score these values.',
    'Kişinin kendisi kaydetti, bir klinik değil. Human OS bu değerleri yorumlamaz ve puanlamaz.',
  );
  String get summaryEmpty => _t(
    'Nothing recorded yet. Weights, measurements and lab results you save appear here.',
    'Henüz kayıt yok. Kaydettiğin ağırlık, ölçüm ve tahlil sonuçları burada görünür.',
  );
  String get summarySave =>
      _t('Save as a page to print', 'Yazdırmak için sayfa olarak kaydet');
  String get summarySaveNotHere => _t(
    'This build keeps data encrypted, so the summary is shown here only and is not saved as an open file.',
    'Bu sürüm verileri şifreli tutar; bu yüzden özet yalnız burada gösterilir, açık bir dosya olarak kaydedilmez.',
  );

  /// The "not measured" entries of one kind, counted, not listed (R021).
  String summaryNotMeasured(int count, String newest) => _t(
    count == 1
        ? '1 entry marked "Not measured" ($newest); not listed.'
        : '$count entries marked "Not measured", the newest $newest; not listed.',
    count == 1
        ? '"Ölçülmedi" olarak işaretli 1 kayıt var ($newest); listede gösterilmiyor.'
        : '"Ölçülmedi" olarak işaretli $count kayıt var, en yenisi $newest; listede gösterilmiyor.',
  );
  String summaryMore(int shown, int total) => _t(
    'Showing the newest $shown of $total.',
    '$total kaydın en yeni $shown tanesi gösteriliyor.',
  );
  String trendTitle(String kind) =>
      _t('$kind over time', '$kind, zaman içinde');
  String get seeOverTime => _t('See over time', 'Zaman içinde gör');
  String trendRange(String r) => switch (r) {
    'days30' => _t('30 days', '30 gün'),
    'days90' => _t('90 days', '90 gün'),
    'year' => _t('1 year', '1 yıl'),
    _ => _t('All', 'Tümü'),
  };
  String get trendNone =>
      _t('Nothing saved in this period.', 'Bu dönemde kayıt yok.');
  String get trendLegend => _t(
    'Each dot is a saved reading. A break in the line means more than 7 days without one; nothing is drawn in between. To see a reading, select it on the chart.',
    'Her nokta kaydedilmiş bir ölçümdür. Çizgideki kopukluk 7 günden uzun süre ölçüm olmadığını gösterir; arası doldurulmaz. Bir ölçümü görmek için onu grafikte seç.',
  );
  String get trendLegendBp => _t(
    'Circles: systolic. Squares: diastolic. A break in the line means more than 7 days without a reading; nothing is drawn in between. To see a reading, select it on the chart.',
    'Daireler: sistolik. Kareler: diyastolik. Çizgideki kopukluk 7 günden uzun süre ölçüm olmadığını gösterir; arası doldurulmaz. Bir ölçümü görmek için onu grafikte seç.',
  );
  String trendChartSpoken(int n, {String? unit}) => _t(
    'Chart of $n saved readings${unit == null ? '' : ' in $unit'}; every reading is listed after it.',
    '${unit == null ? '' : '$unit cinsinden '}$n kayıtlı ölçümün grafiği; her ölçüm aşağıda listelenmiştir.',
  );

  /// The axis caption over a trend chart: the one unit it draws (D-048).
  String trendAxisUnit(String unit) =>
      _t('Values in $unit', 'Değerler $unit cinsinden');
  String get trendAllPoints => _t('Every reading', 'Tüm ölçümler');
  String get phytoTitle => _t('Plant chemicals', 'Bitki kimyasalları');
  String get phytoTileHint => _t(
    'Look up a table from the USDA plant-chemicals database, offline',
    'USDA bitki kimyasalları veritabanından bir tabloyu internetsiz incele',
  );
  String get phytoHow => _t(
    'On phytochem.nal.usda.gov open a chemical, an activity or a plant, then choose "$usdaCsvButton". Load that file here: it is read on this device and not saved.',
    'phytochem.nal.usda.gov sitesinde bir madde, etki ya da bitki aç, sonra "$usdaCsvButton" (Bu sonuçları CSV olarak indir) düğmesini seç. O dosyayı buraya yükle: bu cihazda okunur ve kaydedilmez.',
  );
  String get phytoLoad => _t('Load a CSV file', 'CSV dosyası yükle');
  String phytoRefusal(String code) => switch (code) {
    'EMPTY' => _t('The file is empty.', 'Dosya boş.'),
    'XLSX' => _t(
      'This is an Excel (XLSX) file. Download the CSV version instead, or save it as CSV.',
      'Bu bir Excel (XLSX) dosyası. Bunun yerine CSV sürümünü indir ya da CSV olarak kaydet.',
    ),
    'TOO_LARGE' => _t(
      'The file is larger than 50 MB.',
      'Dosya 50 MB\'tan büyük.',
    ),
    'NOT_TABLE' => _t(
      'This does not look like a table with a header row.',
      'Bu, başlık satırı olan bir tabloya benzemiyor.',
    ),
    _ => _t('The file could not be read.', 'Dosya okunamadı.'),
  };
  String phytoLoaded(String name, int n) =>
      _t('$name: $n rows', '$name: $n satır');
  String phytoSkipped(int n) => _t(
    '$n lines had a different number of columns and are not shown.',
    '$n satırın sütun sayısı farklıydı, gösterilmiyor.',
  );
  String get phytoNote => _t(
    'Every cell is shown as the database wrote it. Most doses come from animal or cell studies (the abbreviations are explained under each row) and are not doses for people. An activity in a lab test is not proof of an effect in a person. Talk to a clinician or pharmacist before taking any supplement.',
    'Her hücre veritabanının yazdığı gibi gösterilir. Dozların çoğu hayvan ya da hücre çalışmalarından gelir (kısaltmalar her satırda açıklanır) ve insan için doz değildir. Laboratuvar testinde görülen bir etkinlik, bir insanda etkinin kanıtı değildir. Herhangi bir takviye almadan önce bir hekim ya da eczacıyla konuş.',
  );
  String get phytoSearch => _t('Search any column', 'Herhangi bir sütunda ara');
  String get phytoNone => _t('No row matches.', 'Eşleşen satır yok.');
  String phytoMore(int shown, int total) => _t(
    'Showing $shown of $total rows. Search to narrow them.',
    '$total satırın $shown tanesi gösteriliyor. Daraltmak için ara.',
  );
  String get phytoClear => _t('Close this table', 'Bu tabloyu kapat');
  String get clinvarNone => _t(
    'No ClinVar entry matches the variants in your file with this filter.',
    'Bu süzgeçle, dosyandaki varyantlarla eşleşen ClinVar kaydı yok.',
  );
  String get clinvarClearedForNewFile => _t(
    'The ClinVar results were for the previous DNA file and have been cleared. Load the ClinVar summary file again to compare it with this file.',
    'ClinVar sonuçları önceki DNA dosyası içindi ve temizlendi. Bu dosyayla karşılaştırmak için ClinVar özet dosyasını yeniden yükle.',
  );
  String clinvarMore(int shown, int total) => _t(
    'Showing $shown of $total entries.',
    '$total kaydın $shown tanesi gösteriliyor.',
  );
  String get clinvarHowWeb => _t(
    'In this browser version, unpack "$clinvarSummaryGz" first and load "$clinvarSummaryTxt". The desktop and phone apps read the .gz directly.',
    'Bu tarayıcı sürümünde önce "$clinvarSummaryGz" dosyasını aç ve çıkan "$clinvarSummaryTxt" (açılmış varyant özeti) dosyasını yükle. Bilgisayar ve telefon uygulamaları .gz dosyasını doğrudan okur.',
  );
  String get glossaryTitle => _t('Glossary', 'Sözlük');
  String get glossaryTileHint => _t(
    'Every measurement and term in plain words, and how to measure at home',
    'Her ölçüm ve terim sade bir dille; evde nasıl ölçülür',
  );
  String get glossarySearch => _t('Search a term', 'Bir terim ara');
  String get glossaryNone => _t('No term matches.', 'Eşleşen terim yok.');
  String get glossaryUnit => _t('Unit', 'Birim');
  String get glossaryHow => _t('How to measure at home', 'Evde nasıl ölçülür');
  String get aboutMeasurement =>
      _t('About this measurement', 'Bu ölçüm hakkında');
  String get guideTitle =>
      _t('Body and specialties', 'Vücut ve uzmanlık alanları');
  String get guideTileHint => _t(
    'What each body system does and which doctors care for it',
    'Her vücut sisteminin ne yaptığı ve hangi hekimlerin ilgilendiği',
  );
  String get guideIntro => _t(
    'Choose a body system to see what it does, its main parts, which medical specialties care for it, and what you can record for it here.',
    'Bir vücut sistemini seç: ne yaptığını, ana parçalarını, hangi tıp uzmanlıklarının ilgilendiğini ve burada onunla ilgili ne kaydedebileceğini gör.',
  );
  String get guideParts => _t('Main parts', 'Ana parçalar');
  String get guideWhoCares => _t('Who looks after it', 'Kim ilgilenir');
  String get guideFirstStop => _t(
    'Not sure where to go? Family medicine is the usual first stop. In an emergency call 112.',
    'Nereye gideceğinden emin değil misin? Olağan ilk adres aile hekimidir. Acil durumda 112\'yi ara.',
  );
  String get guideInHumanOs =>
      _t('You can record here', 'Burada kaydedebileceklerin');
  String get guideNotAdvice => _t(
    'A general guide written for Human OS. It does not diagnose and does not replace a clinician.',
    'Human OS için yazılmış genel bir rehber. Tanı koymaz ve hekimin yerini tutmaz.',
  );
  String get guideSourcesTitle =>
      _t('Sources of the structure', 'Yapının kaynakları');
  String firstStep(int n, int of) => _t('Step $n of $of', 'Adım $n / $of');
  String get firstWelcomeTitle => _t('What Human OS does', 'Human OS ne yapar');
  String get firstWelcomeBody => _t(
    'A place for your own health numbers: weight, blood pressure, lab results and more. You type them in, and find them again with their dates. Human OS does not judge values or give medical advice.',
    'Kendi sağlık sayıların için bir yer: ağırlık, tansiyon, tahlil sonuçları ve daha fazlası. Onları sen girersin ve tarihleriyle yeniden bulursun. Human OS değerleri yargılamaz ve tıbbi tavsiye vermez.',
  );
  String get firstPrivateTitle =>
      _t('It stays on this device', 'Bu cihazda kalır');
  String get firstPrivateBody => _t(
    'Human OS works without the internet. Nothing you enter is sent anywhere. Make a backup from "Your data" on Today to keep a copy.',
    'Human OS internetsiz çalışır. Girdiğin hiçbir şey bir yere gönderilmez. Bir kopya saklamak için Bugün ekranındaki "Verilerin" bölümünden yedek al.',
  );
  String get firstLookTitle => _t('Choose how it looks', 'Görünüşünü seç');
  String get firstLookBody => _t(
    'You can change all of this later in Settings (top right).',
    'Bunların hepsini daha sonra Ayarlar\'dan (sağ üst) değiştirebilirsin.',
  );
  String get firstThen => _t(
    'Later, on Today, type a first number, for example your weight, and press Save.',
    'Daha sonra Bugün ekranında ilk sayını, örneğin ağırlığını yaz ve Kaydet\'e bas.',
  );
  String get firstMoreInSettings => _t(
    'Colour, text size, units and more are in Settings.',
    'Renk, yazı boyutu, birimler ve daha fazlası Ayarlar\'da.',
  );
  String get firstNext => _t('Next', 'İleri');
  String get fieldDetailsShow => _t('What to type here', 'Ne yazılır?');
  String get fieldDetailsHide => _t('Hide the details', 'Ayrıntıyı gizle');
  String get fieldMoreShow => _t('More about this', 'Bu ne demek?');

  /// What a screen reader says for a details toggle: the toggle and the
  /// field it belongs to (several toggles on one sheet stay apart).
  String fieldDetailsFor(String toggle, String field) => '$toggle: $field';

  // U038: the machinery of a record (where it came from, when it was
  // saved, what else the report printed) sits behind a quiet "Details".
  String get detailsShow => _t('Details', 'Ayrıntılar');
  String get detailsHide => _t('Hide details', 'Ayrıntıları gizle');

  /// Day headers on the Timeline (U038), in plain words.
  String get dayToday => _t('Today', 'Bugün');
  String get dayYesterday => _t('Yesterday', 'Dün');
  String get fontPreviewShow => _t('See each font', 'Her yazı tipini gör');
  String get fontPreviewHide =>
      _t('Hide the font samples', 'Yazı tipi örneklerini gizle');
  String get firstBack => _t('Back', 'Geri');
  String get firstSkip => _t('Skip', 'Atla');
  String get firstStart => _t('Start', 'Başla');
  String get firstShowAgain =>
      _t('Show the introduction again', 'Tanıtımı yeniden göster');
  String get settingsTitle => _t('Settings', 'Ayarlar');
  String get settingsDeviceScope => _t(
    'These choices apply on this device, not across an account.',
    'Bu tercihler bu cihazda geçerlidir, hesabın tamamına uygulanmaz.',
  );
  String get settingsInterfaceScale => _t('Interface scale', 'Arayüz ölçeği');
  String interfacePercent(int n) => _t('$n%', '%$n');
  String get interfaceScaleNote => _t(
    '80–200%. Text, buttons, icons and spacing scale together. The slider moves in steps of 5. On a narrow screen, scroll sideways if needed. Text size above is independent.',
    '%80–%200. Yazılar, düğmeler, simgeler ve boşluklar birlikte ölçeklenir. Kaydırıcı 5 puanlık adımlarla ilerler. Dar ekranda gerekirse yana kaydır. Yukarıdaki yazı boyutu ayarı bağımsızdır.',
  );
  // A word joiner after the dash: the range never breaks at it (U044).
  String get interfaceExact =>
      _t('Exact scale (80–\u2060200)', 'Ölçeği elle gir (80–\u2060200)');
  String get interfaceInvalid => _t(
    'Enter a whole number from 80 to 200, for example 135.',
    '80 ile 200 arasında bir tam sayı yaz, örneğin 135.',
  );
  String get interfaceApply => _t('Apply scale', 'Ölçeği uygula');
  String get interfaceReset => _t('Reset scale to 100%', 'Ölçeği %100 yap');
  String get discoveryTitle => _t('Explore Human OS', 'Human OS keşfi');
  String get discoveryEnabled =>
      _t('Show discovery progress', 'Keşif ilerlemesini göster');
  String get discoveryNote => _t(
    'Optional: counts opening these three tools once. No health values or daily streaks are scored. Turn off here or in Settings; your records and progress stay.',
    'İsteğe bağlı: bu üç aracı birer kez açmanı sayar. Sağlık değerlerine veya günlük serilere puan verilmez. Buradan ya da Ayarlar’dan kapatabilirsin; kayıtların ve ilerlemen korunur.',
  );
  String get discoveryNoteInSettings => _t(
    'Optional: counts opening these three tools once. No health values or daily streaks are scored. Turning it off keeps your records and progress.',
    'İsteğe bağlı: bu üç aracı birer kez açmanı sayar. Sağlık değerlerine veya günlük serilere puan verilmez. Kapatınca kayıtların ve ilerlemen korunur.',
  );
  String discoveryCount(int n) =>
      _t('$n / 3 tools explored', '$n / 3 araç keşfedildi');
  String discoveryStep(DiscoveryStep step) => switch (step) {
    DiscoveryStep.settings => _t('Open Settings', 'Ayarları aç'),
    DiscoveryStep.glossary => _t(
      'Open a glossary entry',
      'Bir sözlük maddesini aç',
    ),
    DiscoveryStep.howTo => _t('Open the usage guide', 'Kullanım rehberini aç'),
  };
  String get discoveryVisited => _t('Opened', 'Açıldı');
  String get discoveryHide =>
      _t('Turn off discovery progress', 'Keşif ilerlemesini kapat');
  String get settingsLanguage => _t('Language', 'Dil');
  String get settingsTheme => _t('Light or dark', 'Açık veya koyu');
  String get settingsAccent => _t('Colour', 'Renk');
  String get settingsTextSize => _t('Text size', 'Yazı boyutu');
  String get settingsSystem => _t('Same as this device', 'Bu cihazla aynı');
  String get settingsLight => _t('Light', 'Açık');
  String get settingsDark => _t('Dark', 'Koyu');
  String get settingsLarger => _t('Larger', 'Daha büyük');
  String get settingsLargest => _t('Largest', 'En büyük');
  String accentName(AccentChoice c) => switch (c) {
    AccentChoice.teal => _t('Teal', 'Petrol yeşili'),
    AccentChoice.blue => _t('Blue', 'Mavi'),
    AccentChoice.purple => _t('Purple', 'Mor'),
    AccentChoice.green => _t('Green', 'Yeşil'),
    AccentChoice.graphite => _t('Graphite', 'Grafit'),
  };
  String get settingsPalette => _t('Palette', 'Renk paleti');
  String paletteName(PaletteChoice p) => switch (p) {
    PaletteChoice.standard => _t('Standard', 'Standart'),
    PaletteChoice.matrix => _t('Matrix', 'Matrix'),
    PaletteChoice.axolotl => _t('Axolotl', 'Aksolotl'),
    PaletteChoice.trans => _t('Trans', 'Trans'),
  };

  /// Under "Light or dark" while a palette other than Standard is chosen
  /// (U046): the palette sets the look, the chips keep a choice for later.
  String themeUnderPalette(String name) => _t(
    'The $name palette (below) sets light or dark now. The choice ticked '
        'here is kept and used again when you pick Standard.',
    'Açık ya da koyu görünümü şu an aşağıdaki $name paleti belirliyor. '
        'Burada işaretli seçim saklanır, Standart\'ı seçince yeniden '
        'kullanılır.',
  );
  String paletteNote(String name) => _t(
    '$name has its own light or dark look; your theme and accent choices are kept for Standard.',
    '$name paletinin kendi açık ya da koyu görünümü var; tema ve renk seçimlerin Standart için saklanır.',
  );

  /// A sample number on a palette preview (not a health value).
  String get paletteSample => _t('72.4', '72,4');
  String get settingsSpacing => _t('Spacing', 'Yoğunluk');
  String get settingsFont => _t('Font', 'Yazı tipi');
  String get settingsMotionAndAion => _t('Motion and Aion', 'Hareket ve Aion');
  String get settingsUnits => _t('Units', 'Birimler');
  String get settingsDates => _t('Date and time', 'Tarih ve saat');
  String get datesNote => _t(
    'Changes how dates and times are shown. When you type a time, the format stays $_ymdHm.',
    'Tarih ve saatlerin nasıl gösterildiğini değiştirir. Bir saat yazarken biçim $_ymdHm olarak kalır.',
  );
  String get unitsMetric => _t('kg, cm, °C', 'kg, cm, °C');
  String get unitsUs => _t('Also show lb, in, °F', 'lb, inç, °F de göster');
  String get unitsNote => _t(
    'You always type in kg, cm and °C, and that is what is saved. With US units a converted value is shown beside it, marked ≈.',
    'Her zaman kg, cm ve °C ile yazarsın ve kaydedilen budur. ABD birimleri seçiliyse yanında ≈ işaretli, dönüştürülmüş bir değer gösterilir.',
  );
  String get fontLegible => _t(
    'Easy to read (Atkinson Hyperlegible)',
    'Kolay okunur (Atkinson Hyperlegible)',
  );
  String get fontDyslexic =>
      _t('For dyslexia (OpenDyslexic)', 'Disleksi için (OpenDyslexic)');
  String get fontLexend =>
      _t('Wide letters (Lexend)', 'Geniş harfler (Lexend)');
  String get fontPreviewNote => _t(
    'Each font, with Turkish letters:',
    'Her yazı tipi, Türkçe harflerle:',
  );
  String get settingsReduceMotion => _t(
    'Less motion: pages open without sliding',
    'Daha az hareket: sayfalar kaymadan açılır',
  );
  String get settingsWideSpacing => _t(
    'More space between letters, words and lines',
    'Harfler, sözcükler ve satırlar arasında daha fazla boşluk',
  );
  String get settingsComfortable => _t('Comfortable', 'Ferah');
  String get settingsCompact => _t('Compact', 'Sıkı');
  String get settingsContrast => _t('Contrast', 'Kontrast');
  String get settingsHighContrast => _t(
    'Stronger contrast (darker text and edges)',
    'Güçlü kontrast (daha koyu yazı ve kenarlar)',
  );
  String get settingsStart =>
      _t('Open the app on', 'Uygulama şu ekranla açılsın');
  String startScreenName(StartScreen x) => switch (x) {
    StartScreen.today => _t('Today', 'Bugün'),
    StartScreen.timeline => _t('Timeline', 'Zaman çizelgesi'),
    StartScreen.labs => _t('Labs', 'Tahliller'),
  };
  String get settingsToday => _t('Today screen', 'Bugün ekranı');
  String get settingsTiles => _t(
    'Measurement tiles: tick to show, arrows to reorder',
    'Ölçüm kutuları: göstermek için işaretle, sırayı oklarla değiştir',
  );
  String settingsMoveUp(String what) =>
      _t('Move $what up', 'Yukarı taşı: $what');
  String settingsMoveDown(String what) =>
      _t('Move $what down', 'Aşağı taşı: $what');
  String get settingsSections => _t('Sections', 'Bölümler');
  String todaySectionName(TodaySection x) => switch (x) {
    TodaySection.sleep => _t('Sleep', 'Uyku'),
    TodaySection.feeling => _t('How you feel', 'Nasıl hissediyorsun'),
    TodaySection.tools => _t(
      'Tools: for a visit, read a file',
      'Araçlar: muayene için, dosya oku',
    ),
    TodaySection.yourData => _t('Your data (backups)', 'Verilerin (yedekler)'),
  };
  String get settingsCheckInsFirst => _t(
    'Sleep and How you feel at the top of Today',
    'Uyku ve Nasıl hissediyorsun Bugün ekranının en üstünde',
  );
  String get settingsMeasurementsFirst => _t(
    'Measurements before the weight card',
    'Ölçümler ağırlık kartından önce',
  );
  String get settingsUpdatesTitle =>
      _t('Updates and about', 'Güncellemeler ve hakkında');
  String settingsInstalledVersion(String version, String revision) => _t(
    'Installed version: $version (source revision $revision)',
    'Yüklü sürüm: $version (kaynak kodu sürümü $revision)',
  );
  String get settingsUpdatesHow => _t(
    'Human OS does not look for newer versions by itself; it sends nothing to the internet. Newer versions are listed on this page; open it in a browser and compare the version number:',
    'Human OS yeni sürüm olup olmadığına kendisi bakmaz; internete hiçbir şey göndermez. Yeni sürümler bu sayfada listelenir; tarayıcıda aç ve sürüm numarasını karşılaştır:',
  );
  String get settingsUpdatesKeepData => _t(
    'Before installing another version, make a backup from Your data on Today.',
    'Başka bir sürüm kurmadan önce Bugün ekranındaki Verilerin bölümünden yedek al.',
  );
  String get aionAlt => _t(
    'Aion, the Human OS character, waving',
    'Aion, Human OS karakteri, el sallıyor',
  );
  String get settingsShowAion => _t(
    'Show Aion, the Human OS character',
    'Human OS karakteri Aion\'u göster',
  );
  String get settingsPadOpen => _t(
    'Open the number pad in every measurement',
    'Her ölçümde sayı tuşları açık başlasın',
  );
  String get settingsResetToday =>
      _t('Reset Today to default', 'Bugün ekranını varsayılana döndür');
  String get allTilesHidden => _t(
    'All measurement tiles are hidden. Choose them in Settings (top right).',
    'Tüm ölçüm kutuları gizli. Ayarlar\'dan (sağ üst) seçebilirsin.',
  );
  String get settingsSaved => _t(
    'Changes apply at once and are kept on this device.',
    'Değişiklikler hemen uygulanır ve bu cihazda saklanır.',
  );
  String get settingsSessionOnly => _t(
    'Changes apply at once. This build keeps them until Human OS closes.',
    'Değişiklikler hemen uygulanır. Bu sürüm onları Human OS kapanana kadar tutar.',
  );
  String get settingsSaveFailed => _t(
    'The change applies now but could not be saved; it lasts until Human OS closes.',
    'Değişiklik şimdi uygulandı ama kaydedilemedi; Human OS kapanana kadar geçerli.',
  );
  String get howToTitle =>
      _t('How to use Human OS', 'Human OS nasıl kullanılır');
  String get howToTileHint => _t(
    'Add, find and fix a value, add a lab result, keep a copy',
    'Değer ekle, bul ve düzelt, tahlil sonucu ekle, kopya sakla',
  );
  List<(String, String)> get howToSteps => [
    (
      _t('Add a number', 'Bir sayı ekle'),
      _t(
        'On Today, choose a tile such as Blood pressure. Type the value, or press "Show number pad" and use its digits. Then press "Save measurement".',
        'Bugün ekranında Tansiyon gibi bir kutuyu seç. Değeri yaz ya da "Sayı tuşlarını göster"e basıp rakamları kullan. Sonra "Ölçümü kaydet"e bas.',
      ),
    ),
    (
      _t('Say when it was measured', 'Ne zaman ölçüldüğünü söyle'),
      _t(
        'Open "More details" and choose a quick pick such as "1 hour ago", or type the time. Empty means now.',
        '"Daha fazla ayrıntı"yı aç ve "1 saat önce" gibi bir hazır seçeneğe bas ya da saati yaz. Boş bırakırsan şimdi sayılır.',
      ),
    ),
    (
      _t('Find it again', 'Yeniden bul'),
      _t(
        'Timeline lists everything you saved, with the time it was measured.',
        'Zaman çizelgesi kaydettiğin her şeyi ölçüldüğü saatle listeler.',
      ),
    ),
    (
      _t('Fix a mistake', 'Bir hatayı düzelt'),
      _t(
        'On the Timeline, open the entry and press Correct. The old value is kept as history and the new one is shown.',
        'Zaman çizelgesinde kaydı aç ve Düzelt\'e bas. Eski değer geçmiş olarak saklanır, yenisi gösterilir.',
      ),
    ),
    (
      _t('Add a lab result', 'Bir tahlil sonucu ekle'),
      _t(
        'On Labs, type the test name, value, unit and range exactly as the report prints them.',
        'Tahliller ekranında test adını, değeri, birimi ve aralığı raporda yazdığı gibi gir.',
      ),
    ),
    (
      _t('Keep a copy', 'Bir kopya sakla'),
      _t(
        'Under "Your data" on Today, press "Create backup". Keep the file somewhere safe.',
        'Bugün ekranındaki "Verilerin" bölümünde "Yedek oluştur"a bas. Dosyayı güvenli bir yerde sakla.',
      ),
    ),
  ];
  String get howToNote => _t(
    'Human OS records what you enter and shows it back. It does not judge values or give medical advice.',
    'Human OS girdiğini kaydeder ve sana geri gösterir. Değerleri yargılamaz, tıbbi tavsiye vermez.',
  );
  String get geneticsTitle => _t('Genetics', 'Genetik');
  String get toolsGroupApp =>
      _t('For a visit and your numbers', 'Muayene ve hesaplamalar için');
  String get toolsGroupFiles => _t('Read a file', 'Dosya oku');
  String get geneticsTileHint => _t(
    'Read a raw DNA file (23andMe, AncestryDNA, MyHeritage, FamilyTreeDNA) on this device',
    'Ham bir DNA dosyasını (23andMe, AncestryDNA, MyHeritage, FamilyTreeDNA) bu cihazda oku',
  );
  String get geneticsIntro => _t(
    'See which variants your raw DNA file contains. Everything stays on this device.',
    'Ham DNA dosyanın hangi varyantları içerdiğini gör. Her şey bu cihazda kalır.',
  );
  String get geneticsNoticeTitle =>
      _t('Before you load a file', 'Dosyayı yüklemeden önce');
  List<String> get geneticsNotices => [
    _t(
      'Your genome identifies you for life and cannot be changed like a password.',
      'Genomun seni ömür boyu tanımlar ve bir şifre gibi değiştirilemez.',
    ),
    _t(
      'It also says things about relatives who did not choose to share it.',
      'Paylaşmayı seçmemiş akrabaların hakkında da bilgi verir.',
    ),
    _t(
      'Human OS does not save the file. Your operating system may keep copies you cannot see: downloads, screenshots, device backups.',
      'Human OS dosyayı kaydetmez. İşletim sistemin görmediğin kopyalar tutabilir: indirilenler, ekran görüntüleri, cihaz yedekleri.',
    ),
    _t(
      'This is a list of what the file contains, not a medical result. A variant missing from a list says nothing about you. Talk to a clinician or genetic counsellor before acting on anything.',
      'Bu, dosyanın içeriğinin dökümüdür, tıbbi bir sonuç değildir. Listede olmayan bir varyant senin hakkında bir şey söylemez. Bir şeye göre davranmadan önce bir hekim ya da genetik danışmanla konuş.',
    ),
  ];
  String get geneticsChoose => _t('Choose a DNA file', 'DNA dosyası seç');
  String get geneticsSample =>
      _t('Try an invented sample file', 'Kurgusal bir örnek dosya dene');
  String get geneticsReading => _t('Reading the file…', 'Dosya okunuyor…');
  String geneticsLoadedFrom(String name) =>
      _t('Read from $name', '$name dosyasından okundu');
  String get geneticsSampleLoaded => _t(
    'Invented sample file: not a real person',
    'Kurgusal örnek dosya: gerçek bir kişi değil',
  );
  String get geneticsKeptOnly => _t(
    'Kept only while this page is open, or until you clear it. Not saved by Human OS.',
    'Yalnız bu sayfa açıkken ya da sen temizleyene kadar tutulur. Human OS kaydetmez.',
  );
  String get geneticsClear => _t('Clear', 'Temizle');
  String get geneticsFormat => _t('Format', 'Biçim');
  String get geneticsBuild => _t('Genome build', 'Genom sürümü');
  String get geneticsBuildNotStated =>
      _t('not stated in the file', 'dosyada belirtilmemiş');
  String get geneticsTotal =>
      _t('Variants in the file', 'Dosyadaki varyantlar');
  String get geneticsRead => _t('Called', 'Belirlenen');
  String get geneticsNotRead => _t('No call', 'Belirlenemeyen');
  String get geneticsUnreadableLines =>
      _t('Lines that could not be read', 'Okunamayan satırlar');
  String get geneticsRepeated => _t('Repeated ids', 'Tekrarlanan kimlikler');
  String get geneticsChromosomes => _t('By chromosome', 'Kromozoma göre');
  String get geneticsSearchHint => _t(
    'Search by rsID (part of it) or chromosome (1–22, X, Y, MT)',
    'rsID (bir kısmı) ya da kromozomla ara (1–22, X, Y, MT)',
  );
  String get geneticsChromosomeShort => _t('chr', 'kr');
  String get geneticsNotReadShort => _t('no call', 'belirlenemedi');
  String get geneticsPrev => _t('Previous', 'Önceki');
  String get geneticsNext => _t('Next', 'Sonraki');
  String geneticsRange(int from, int to, int total) =>
      _t('$from–$to of $total', '$from–$to / $total');
  String get geneticsNoMatches => _t(
    'No variants match. Try part of an rsID such as rs12, or a chromosome such as 7, X or MT.',
    'Eşleşen varyant yok. rsID’nin bir kısmını (rs12 gibi) ya da bir kromozomu (7, X, MT gibi) dene.',
  );
  String geneticsRefusal(String code) => switch (code) {
    'EMPTY' => _t('The file is empty.', 'Dosya boş.'),
    'UNKNOWN_FORMAT' => _t(
      'This does not look like a raw data file from 23andMe, AncestryDNA, MyHeritage or FamilyTreeDNA.',
      'Bu, 23andMe, AncestryDNA, MyHeritage ya da FamilyTreeDNA ham veri dosyasına benzemiyor.',
    ),
    'NO_VARIANTS' => _t(
      'The file has a header but no readable variants.',
      'Dosyada başlık var ama okunabilir varyant yok.',
    ),
    'MOSTLY_INVALID' => _t(
      'Most lines could not be read, so the file was not loaded.',
      'Satırların çoğu okunamadığı için dosya yüklenmedi.',
    ),
    'COMPRESSED' => _t(
      'This is a compressed file (zip or gzip). Extract it first and choose the text file inside.',
      'Bu sıkıştırılmış bir dosya (zip ya da gzip). Önce çıkar, içindeki metin dosyasını seç.',
    ),
    'NOT_TEXT' => _t(
      'This is not a plain text file.',
      'Bu düz metin bir dosya değil.',
    ),
    'TOO_LARGE' => _t(
      'The file is too large (more than 200 MB).',
      'Dosya çok büyük (200 MB üzeri).',
    ),
    'VCF' => _t(
      'VCF files are not supported yet. Choose a raw data file from a consumer service.',
      'VCF dosyaları henüz desteklenmiyor. Bir tüketici servisinden ham veri dosyası seç.',
    ),
    _ => _t('The file could not be read.', 'Dosya okunamadı.'),
  };
  String geneticsInvalidReason(String code) => switch (code) {
    'COLUMNS' => _t('wrong number of columns', 'sütun sayısı yanlış'),
    'CHROMOSOME' => _t('unknown chromosome', 'bilinmeyen kromozom'),
    'POSITION' => _t('position is not a number', 'konum bir sayı değil'),
    'ID' => _t('unreadable id', 'okunamayan kimlik'),
    'GENOTYPE' => _t('unreadable genotype', 'okunamayan genotip'),
    'PARTIAL' => _t('only one allele was read', 'yalnız bir alel okunmuş'),
    _ => code,
  };
  String geneticsInvalidLine(int line, String reason) =>
      _t('Line $line: $reason', 'Satır $line: $reason');
  String get uniprotTitle =>
      _t('Proteins from UniProt', 'UniProt\'tan proteinler');
  String get uniprotHow => _t(
    'On uniprot.org search for your genes (or "Homo sapiens" and "$uniprotReviewed"), choose "$uniprotDownload", "$uniprotFormatTsv", with the columns "$uniprotGeneNames", "$uniprotProteinNames" and "$uniprotFunction", then load the file here. It is read on this device; nothing is sent.',
    'uniprot.org\'da genlerini ara ya da "Homo sapiens" arayıp "$uniprotReviewed" (incelenmiş) kayıtlarla sınırla. "$uniprotDownload" (İndir) düğmesini seç; "$uniprotFormatTsv" (Biçim: TSV) ile "$uniprotGeneNames" (gen adları), "$uniprotProteinNames" (protein adları) ve "$uniprotFunction" (işlev) sütunlarını seçip indir, sonra dosyayı buraya yükle. Bu cihazda okunur; hiçbir şey gönderilmez.',
  );
  String get uniprotLoad =>
      _t('Load a UniProt TSV file', 'UniProt TSV dosyası yükle');
  String uniprotCounts(int kept, int skipped) => _t(
    '$kept proteins read${skipped > 0 ? '; $skipped rows not kept' : ''}.',
    '$kept protein okundu${skipped > 0 ? '; $skipped satır tutulmadı' : ''}.',
  );
  String get uniprotNote => _t(
    'Protein names and functions are UniProt\'s words (UniProt Consortium, CC BY 4.0) about each protein, not about you. Shown first: the genes named in the dbSNP and ClinVar files loaded on this page.',
    'Protein adları ve işlevleri UniProt\'un her protein için yazdıklarıdır (UniProt Consortium, CC BY 4.0); senin hakkında değildir. Önce bu sayfada yüklenen dbSNP ve ClinVar dosyalarında geçen genler gösterilir.',
  );
  String get uniprotSearch => _t(
    'Search gene, protein or accession',
    'Gen, protein ya da erişim no. ara',
  );
  String get uniprotNone => _t('No protein matches.', 'Eşleşen protein yok.');
  String get uniprotNoGenes => _t(
    'Load a dbSNP or ClinVar file on this page to see the proteins of their genes here, or search.',
    'Genlerinin proteinlerini burada görmek için bu sayfada bir dbSNP ya da ClinVar dosyası yükle ya da ara.',
  );
  String uniprotRefusal(String code) => switch (code) {
    'SPREADSHEET' => _t(
      'This looks like a spreadsheet (XLSX). Download the TSV format instead.',
      'Bu bir tablo dosyası (XLSX) gibi görünüyor. Bunun yerine TSV biçimini indir.',
    ),
    'NOT_UNIPROT' => _t(
      'This file has no "$uniprotEntry" and "$uniprotGeneNames" columns, so it is not a UniProt TSV export.',
      'Bu dosyada "$uniprotEntry" (kayıt) ve "$uniprotGeneNames" (gen adları) sütunları yok; bir UniProt TSV dışa aktarımı değil.',
    ),
    'EMPTY' => _t('The file is empty.', 'Dosya boş.'),
    _ => _t('The file could not be read.', 'Dosya okunamadı.'),
  };
  String get clinvarTitle =>
      _t('Compare with ClinVar', 'ClinVar ile karşılaştır');
  String get clinvarHow => _t(
    'Download "$clinvarSummaryGz" from ftp.ncbi.nlm.nih.gov/pub/clinvar/tab_delimited/ (about 400 MB) once, then load it here. It is read on this device, line by line, keeping only the variants in your DNA file.',
    'ftp.ncbi.nlm.nih.gov/pub/clinvar/tab_delimited/ adresinden "$clinvarSummaryGz" dosyasını (ClinVar\'ın varyant özeti, yaklaşık 400 MB) bir kez indir, sonra buraya yükle. Bu cihazda satır satır okunur ve yalnız DNA dosyandaki varyantlar tutulur.',
  );
  String get clinvarLoad =>
      _t('Load the ClinVar summary file', 'ClinVar özet dosyasını yükle');
  String clinvarReading(int n) =>
      _t('Reading… $n lines so far', 'Okunuyor… şimdiye dek $n satır');
  String clinvarRefusal(String code) => switch (code) {
    'NOT_CLINVAR' => _t(
      'This does not look like ClinVar\'s "$clinvarSummaryTxt" file.',
      'Bu, ClinVar\'ın "$clinvarSummaryTxt" (varyant özeti) dosyasına benzemiyor.',
    ),
    'GZ_HERE' => _t(
      'This build cannot unpack .gz files. Unpack it first (to "$clinvarSummaryTxt") and load that.',
      'Bu sürüm .gz dosyalarını açamıyor. Önce dosyayı aç ("$clinvarSummaryTxt" olarak) ve onu yükle.',
    ),
    'INCOMPLETE' => _t(
      'This file looks incomplete; the download may have been interrupted. Nothing from it was used. Download it again and load the new copy.',
      'Bu dosya eksik görünüyor; indirme yarıda kesilmiş olabilir. Dosyadan hiçbir şey kullanılmadı. Dosyayı yeniden indir ve yeni kopyayı yükle.',
    ),
    _ => _t('The file could not be read.', 'Dosya okunamadı.'),
  };

  /// Q013: under a refusal, when the result of an earlier complete file is
  /// still shown below it.
  String get clinvarEarlierKept => _t(
    'The results below are from the ClinVar file you loaded before.',
    'Aşağıdaki sonuçlar daha önce yüklediğin ClinVar dosyasından.',
  );
  String clinvarCounts(int lines, int found) => _t(
    '$lines lines read; $found ClinVar entries match variants in your DNA file.',
    '$lines satır okundu; $found ClinVar kaydı DNA dosyandaki varyantlarla eşleşiyor.',
  );
  String clinvarCapped(int n) => _t(
    'More than $n entries ClinVar labels "Benign" or "Likely benign" matched; the rest of those are not kept. Every other entry is kept.',
    'ClinVar\'ın "Benign" ya da "Likely benign" etiketlediği $n kayıttan fazlası eşleşti; bunların geri kalanı tutulmadı. Diğer bütün kayıtlar tutuldu.',
  );
  String get clinvarOnlyListed => _t(
    'Only where my file lists the alternate allele',
    'Yalnız dosyamın alternatif aleli listelediği yerler',
  );
  String get clinvarNote => _t(
    'ClinVar\'s labels summarise what laboratories submitted about a variant for a condition; the review status says how it was reviewed (for example criteria provided, number of submitters, expert panel). A label describes the variant, not how many copies you carry or whether it causes anything in you; that depends on both copies, inheritance, family history and a clinical assessment. Talk to a clinician or genetic counsellor before acting on anything.',
    'ClinVar\'ın etiketleri laboratuvarların bir varyant hakkında, bir durum için bildirdiklerini özetler; gözden geçirme durumu nasıl incelendiğini söyler (örneğin ölçüt sunulmuş, bildiren sayısı, uzman paneli). Bir etiket varyantı anlatır; kaç kopya taşıdığını ya da sende bir şeye yol açıp açmadığını söylemez. Bu, iki kopyaya, kalıtıma, aile öyküsüne ve klinik değerlendirmeye bağlıdır. Bir şeye göre davranmadan önce bir hekim ya da genetik danışmanla konuş.',
  );
  String clinvarAlleles(String ref, String alt, String assembly) => _t(
    'ClinVar alleles (plus strand, $assembly): $ref > $alt',
    'ClinVar alelleri (artı zincir, $assembly): $ref > $alt',
  );
  String clinvarGenotype(String g) =>
      _t('Genotype in your file: $g', 'Dosyandaki genotip: $g');
  String clinvarLetters(String allele, int showing, int letters) => _t(
    'Letters showing $allele: $showing of $letters',
    'Dosyada $allele olan harf: $showing (toplam $letters)',
  );
  String clinvarSignificance(String v) =>
      _t('ClinVar label: $v', 'ClinVar etiketi: $v');
  String clinvarReview(String v) =>
      _t('Review status: $v', 'Gözden geçirme durumu: $v');
  String clinvarConditions(String v) => _t(
    'Conditions submitters named: $v',
    'Bildirenlerin adlandırdığı durumlar: $v',
  );
  String get dbsnpTitle =>
      _t('Compare with a dbSNP file', 'Bir dbSNP dosyasıyla karşılaştır');
  String get dbsnpHow => _t(
    'On ncbi.nlm.nih.gov/snp search a gene (for example GABRB3), then choose "$dbsnpSendToPath". Load that file here: it is read on this device and compared with your file by rsID.',
    'ncbi.nlm.nih.gov/snp sitesinde bir gen ara (örneğin GABRB3), sonra sırayla "$dbsnpSendToPath" (Gönder > Dosya > Biçim: Özet > Dosya oluştur) seç. O dosyayı buraya yükle: bu cihazda okunur ve dosyanla rsID üzerinden karşılaştırılır.',
  );
  String get dbsnpLoad =>
      _t('Load a dbSNP Summary file', 'dbSNP özet dosyası yükle');
  String dbsnpRefusal(String code) => switch (code) {
    'EMPTY' => _t('The file is empty.', 'Dosya boş.'),
    'NOT_SUMMARY' => _t(
      'This does not look like a dbSNP Summary file. Choose "$dbsnpSummaryFormat" when you create it.',
      'Bu bir dbSNP özet dosyasına benzemiyor. Dosyayı oluştururken "$dbsnpSummaryFormat" (Biçim: Özet) seç.',
    ),
    _ => _t('The file could not be read.', 'Dosya okunamadı.'),
  };
  String dbsnpCounts(int all, int inFile) => _t(
    '$all variants in the dbSNP file; $inFile of them are in your DNA file.',
    'dbSNP dosyasında $all varyant var; bunların $inFile tanesi DNA dosyanda bulunuyor.',
  );
  String get dbsnpOnlyMissense => _t(
    'Only missense (changes an amino acid)',
    'Yalnız missense (bir amino asidi değiştirir)',
  );
  String get dbsnpOnlyClinical => _t(
    'Only with a clinical label in dbSNP',
    'Yalnız dbSNP\'de klinik etiketi olanlar',
  );
  String get dbsnpNote => _t(
    'Labels are dbSNP\'s words for the variant, from its sources. They are not a statement about you: what a variant means depends on both copies, inheritance and the rest of your health. Talk to a clinician or genetic counsellor before acting on anything. Human OS does not predict an effect where dbSNP gives none.',
    'Etiketler dbSNP\'nin, kaynaklarına dayanarak varyant için kullandığı sözlerdir. Senin hakkında bir ifade değildir: bir varyantın ne anlama geldiği iki kopyaya, kalıtıma ve sağlığının geri kalanına bağlıdır. Bir şeye göre davranmadan önce bir hekim ya da genetik danışmanla konuş. dbSNP bir etki belirtmediğinde Human OS kendi tahminini yapmaz.',
  );
  String get dbsnpNone => _t(
    'None of the shown variants are in your file.',
    'Gösterilen varyantların hiçbiri dosyanda yok.',
  );
  String dbsnpMore(int shown, int total) => _t(
    'Showing $shown of $total.',
    '$total varyantın $shown tanesi gösteriliyor.',
  );
  String dbsnpCall(String call, String alts) => switch (call) {
    'listsAlternate' => _t(
      'Your file lists the alternate allele $alts',
      'Dosyanda alternatif alel ($alts) var',
    ),
    'referenceOnly' => _t(
      'Your file lists only the reference allele',
      'Dosyan yalnız referans aleli listeliyor',
    ),
    'noCall' => _t(
      'No call at this position in your file',
      'Dosyanda bu konum için okuma yok',
    ),
    'otherAllele' => _t(
      'Your file lists a letter the source does not name here (a strand or build difference, or another allele); nothing is compared',
      'Dosyan, kaynağın burada adlandırmadığı bir harf listeliyor (zincir ya da sürüm farkı veya başka bir alel); karşılaştırma yapılmadı',
    ),
    _ => _t(
      'Not compared (an insertion or deletion, or A/T, C/G letters whose strand cannot be told apart)',
      'Karşılaştırılmadı (bir ekleme ya da silme, ya da zinciri ayırt edilemeyen A/T, C/G harfleri)',
    ),
  };
  String dbsnpAlleles(String ref, String alts) => _t(
    'dbSNP alleles (plus strand): $ref > $alts',
    'dbSNP alelleri (artı zincir): $ref > $alts',
  );
  String dbsnpConsequence(String c) =>
      _t('dbSNP consequence: $c', 'dbSNP işlevsel sonucu: $c');
  String dbsnpClinical(String c) => _t(
    'dbSNP clinical significance (for the rsID, not one allele): $c',
    'dbSNP klinik anlamlılık (rsID için, tek bir alel için değil): $c',
  );
  String get dbsnpNoClinical => _t(
    'dbSNP gives no clinical significance',
    'dbSNP bir klinik anlamlılık belirtmiyor',
  );
  String get geneticsPackTitle =>
      _t('Statements from a source pack', 'Bir kaynak paketinden ifadeler');
  String get geneticsPackNote => _t(
    'A pack states what its source says. An association is not a cause, and a list like this is not a diagnosis. Most of the genome is not covered: no entry here means nothing.',
    'Bir paket kaynağının söylediğini aktarır. Bir ilişki bir neden değildir ve böyle bir liste tanı değildir. Genomun çoğu kapsanmıyor: burada kayıt olmaması bir şey ifade etmez.',
  );
  String get geneticsPackSynthetic => _t(
    'INVENTED demonstration pack: not real knowledge',
    'KURGUSAL gösterim paketi: gerçek bilgi değil',
  );
  String get geneticsPackSource => _t('Source', 'Kaynak');
  String get geneticsPackLicence => _t('Licence', 'Lisans');
  String get geneticsPackLoad => _t('Load a pack file', 'Paket dosyası yükle');
  String get geneticsPackNone => _t(
    'No pack entry mentions a variant in this file.',
    'Hiçbir paket kaydı bu dosyadaki bir varyanttan söz etmiyor.',
  );
  String geneticsPackRefusal(String code) => switch (code) {
    'EMPTY' => _t('The pack file is empty.', 'Paket dosyası boş.'),
    'HEADER' => _t(
      'The pack must state its name, licence, build and strand in its header.',
      'Paket, başlığında adını, lisansını, sürümünü ve şeridini belirtmeli.',
    ),
    'STRAND' => _t(
      'Only packs on the plus strand are read.',
      'Yalnız artı şeridindeki paketler okunur.',
    ),
    'NO_ROWS' => _t('The pack has no entries.', 'Paketin kaydı yok.'),
    _ => _t('The pack could not be read.', 'Paket okunamadı.'),
  };
  String geneticsMatchKind(String kind, {String allele = ''}) => switch (kind) {
    'containsAllele' => _t(
      'The file lists allele $allele at this position',
      'Dosya bu konumda $allele alelini listeliyor',
    ),
    'doesNotMatch' => _t(
      'The file lists no $allele at this position. This says nothing about other positions.',
      'Dosya bu konumda $allele alelini listelemiyor. Bu, başka konumlar hakkında bir şey söylemez.',
    ),
    'notComparable' => _t(
      'The call here is an insertion or deletion, so it is not compared with allele $allele',
      'Buradaki okuma bir ekleme ya da silme olduğundan $allele aleliyle karşılaştırılmaz',
    ),
    'notRead' => _t(
      'No call at this position in your file',
      'Dosyanda bu konum için okuma yok',
    ),
    _ => _t(
      'Cannot be told apart by strand (A/T or C/G), so nothing is claimed',
      'Şeride göre ayırt edilemez (A/T ya da C/G), bu yüzden bir şey öne sürülmez',
    ),
  };
  String geneticsBuildNote(String note, String build) => switch (note) {
    'same' => _t('Build $build in both', 'İkisinde de sürüm $build'),
    'differs' => _t(
      'The file and the pack state different builds',
      'Dosya ve paket farklı sürümler belirtiyor',
    ),
    _ => _t('Build not stated by the file', 'Sürüm dosyada belirtilmemiş'),
  };
  String geneticsGenotypeSpoken(String? call) =>
      call == null ? _t('no call', 'belirlenemedi') : call.split('').join(', ');
  String geneticsRowSpoken(
    String rsid,
    String chr,
    int pos,
    String? call,
  ) => _t(
    '$rsid, chromosome $chr, position $pos, ${geneticsGenotypeSpoken(call)}',
    '$rsid, kromozom $chr, konum $pos, ${geneticsGenotypeSpoken(call)}',
  );

  // Labs (F004): everything is shown as the report printed it. "As printed"
  // is said once, by the area intro ("what this is"); this note keeps only
  // what the intro does not say (R016).
  String get labsNoInterpretation => _t(
    'Human OS does not interpret lab results or say whether they are good or bad.',
    'Human OS tahlil sonuçlarını yorumlamaz, iyi ya da kötü olduklarını söylemez.',
  );
  String get labAddTitle =>
      _t('Add a result from a report', 'Rapordan sonuç ekle');
  String get labAdd => _t('Add a result', 'Sonuç ekle');
  String get labCorrectTitle =>
      _t('Correct this result (new version)', 'Bu sonucu düzelt (yeni sürüm)');
  String get labAnalyte => _t('Test name as printed', 'Raporda yazan test adı');
  String get labAnalyteHelp =>
      _t('Copy it exactly, e.g. HbA1c', 'Aynen yaz, ör. HbA1c');
  String get labAnalyteDetails => _t(
    'Similar names are kept apart: Human OS never guesses that two different names are the same test.',
    'Benzer adlar ayrı tutulur: Human OS farklı iki adın aynı test olduğunu tahmin etmez.',
  );

  // Sections of the lab sheet (U037): small labels instead of paragraphs.
  String get labSectionAlso =>
      _t('Also on the report (optional)', 'Raporda ayrıca (isteğe bağlı)');
  String get labValue => _t('Value', 'Değer');
  String get labNotReported =>
      _t('The report gives no value', 'Raporda değer yok');
  String get labUnit =>
      _t('Unit as printed (optional)', 'Raporda yazan birim (isteğe bağlı)');
  String get labUnitHelp =>
      _t('Empty if the report prints none', 'Raporda yoksa boş bırak');
  String get labUnitDetails => _t(
    'An empty unit stays "not given". Human OS never guesses a unit.',
    'Boş birim "verilmedi" olarak kalır. Human OS birim tahmin etmez.',
  );
  String get labSampleDate => _t('Sample date', 'Numune tarihi');
  String get labSpecimen =>
      _t('Specimen (optional)', 'Numune türü (isteğe bağlı)');
  String get labLaboratory =>
      _t('Laboratory (optional)', 'Laboratuvar (isteğe bağlı)');
  String get labFlag => _t(
    'Flag printed by the lab (optional)',
    'Laboratuvarın işareti (isteğe bağlı)',
  );
  String get labFlagHelp => _t(
    'Any mark next to the value, e.g. H, L or *',
    'Değerin yanındaki işaret, ör. H, L ya da *',
  );
  String get labRange => _t(
    'Reference range as printed (optional)',
    'Raporda yazan referans aralığı (isteğe bağlı)',
  );
  String get labRangeHelp => _t(
    'As printed, e.g. 70 - 100; not a target',
    'Yazdığı gibi, ör. 70 - 100; hedef değildir',
  );
  String labPrintedFlag(String f) =>
      _t('Lab flag: $f', 'Laboratuvar işareti: $f');
  String labPrintedRange(String r) =>
      _t('Lab\'s printed range: $r', 'Laboratuvarın yazdığı aralık: $r');
  String get labNoRangePrinted => _t('No range printed', 'Aralık yazılmamış');

  // One lab test over time (F004-S4): a view of results with the same name,
  // unit and specimen as typed. Each result keeps its own printed range and
  // flag; nothing is compared, merged or judged.
  String get labGroupsTitle =>
      _t('Same test over time', 'Aynı test, zaman içinde');
  String get labGroupsRule => _t(
    'Grouped only by the same test name, unit and specimen as typed; a unit spelled differently (mg/dL, mg/dl) stays apart. Human OS does not guess that two different names are the same test.',
    'Yalnızca aynı yazılmış test adı, birim ve numune türüyle gruplanır; farklı yazılmış bir birim (mg/dL, mg/dl) ayrı kalır. Human OS farklı iki adın aynı test olduğunu tahmin etmez.',
  );
  String labGroupLine(String label, String? unit, String? specimen, int n) =>
      '${[label, unit ?? unitNotGiven, ?specimen].join(' · ')}: '
      '${_t(n == 1 ? '1 result' : '$n results', '$n sonuç')}';
  String labGroupUnit(String? unit) => _t(
    'Unit as typed: ${unit ?? 'not given'}',
    'Yazılan birim: ${unit ?? 'verilmedi'}',
  );
  String labGroupSpecimen(String specimen) =>
      _t('Specimen as typed: $specimen', 'Yazılan numune türü: $specimen');
  String get labGroupAxisNoUnit => _t('Unit not given', 'Birim verilmedi');
  String labGroupChartSpoken(int n, String? unit, String values) {
    final count = _t(
      n == 1 ? '1 number result' : '$n number results',
      '$n sayısal sonucun',
    );
    return _t(
      'Chart of $count${unit == null ? '' : ' in $unit'}, oldest first: $values. Every result is listed after it.',
      '${unit == null ? '' : '$unit cinsinden '}$count grafiği, eskiden yeniye: $values. Her sonuç aşağıda listelenmiştir.',
    );
  }

  String get labGroupLegend => _t(
    'Each dot is one result, placed by its sample date. Dots are not joined: nothing is known between two samples. No range is drawn; each result\'s range is listed with it.',
    'Her nokta bir sonuçtur ve numune tarihine göre yerleşir. Noktalar birleştirilmez: iki numune arasında ne olduğu bilinmez. Grafikte aralık çizilmez; her sonucun aralığı kendi satırında yazılıdır.',
  );
  String get labGroupNoChart => _t(
    'No result here is a plain number, so there is no chart.',
    'Buradaki sonuçların hiçbiri düz bir sayı değil; bu yüzden grafik yok.',
  );
  String labGroupNotDrawn(String reason, int n) => switch (reason) {
    'LAB_VALUE_CENSORED' => _t(
      'Below or above a limit ($n): listed, not drawn, because the report gives a limit, not the value.',
      'Bir sınırın altı ya da üstü ($n): listelenir, çizilmez; rapor değeri değil, bir sınırı verir.',
    ),
    'LAB_VALUE_TEXT' => _t(
      'Printed as text ($n): listed, not drawn, because text is not a number.',
      'Metin olarak yazılmış ($n): listelenir, çizilmez; metin bir sayı değildir.',
    ),
    'LAB_VERSION_CONFLICT' => _t(
      'Two competing versions ($n): listed, not drawn, until one is chosen.',
      'Çelişen iki sürüm ($n): biri seçilene kadar listelenir, çizilmez.',
    ),
    _ => _t(
      'Not reported ($n): listed, not drawn; a missing value is not zero.',
      'Değer yok ($n): listelenir, çizilmez; eksik değer sıfır değildir.',
    ),
  };
  String get labGroupSameDay => _t(
    'Results on the same day overlap.',
    'Aynı günün sonuçları üst üste görünür.',
  );
  String get labGroupEvery =>
      _t('Every result, newest first', 'Tüm sonuçlar, yeniden eskiye');
  String labGroupLaboratory(String l) =>
      _t('Laboratory: $l', 'Laboratuvar: $l');
  String labGroupNameAsTyped(String name) =>
      _t('Name as typed: $name', 'Yazılan ad: $name');

  // How the value is printed (F004-S2, D-043). The words describe the
  // printed form only; nothing compares the value with a range.
  String get labKindTitle => _t('Kind of result', 'Sonucun türü');
  String labKind(LabValueKind k) => switch (k) {
    LabValueKind.number => _t('Number', 'Sayı'),
    LabValueKind.censored => _t(
      'Below or above a limit',
      'Bir sınırın altı ya da üstü',
    ),
    LabValueKind.text => _t('Text as printed', 'Raporda yazan metin'),
  };
  String labValueLabel(LabValueKind k) => switch (k) {
    LabValueKind.number => labValue,
    LabValueKind.censored => _t(
      'Sign and number as printed',
      'Raporda yazan işaret ve sayı',
    ),
    LabValueKind.text => _t('Result as printed', 'Raporda yazan sonuç'),
  };

  /// One short line under the value field (U037); [labValueDetails] has
  /// the rest, on demand.
  String labValueHelp(LabValueKind k) => switch (k) {
    LabValueKind.number => _t(
      'Only the number, e.g. 5,4 or -2',
      'Yalnız sayı, ör. 5,4 ya da -2',
    ),
    LabValueKind.censored => _t('E.g. < 5 or ≥ 90', 'Ör. < 5 ya da ≥ 90'),
    LabValueKind.text => _t(
      'Copy it exactly, e.g. Pozitif or 1+',
      'Aynen yaz, ör. Pozitif ya da 1+',
    ),
  };
  String labValueDetails(LabValueKind k) => switch (k) {
    LabValueKind.number => _t(
      'E.g. 5,4, 91 or -2. Words or a sign such as < next to the number: choose another kind above.',
      'Ör. 5,4, 91 ya da -2. Sayının yanında sözcük ya da < gibi bir işaret varsa yukarıdan başka bir tür seç.',
    ),
    LabValueKind.censored => _t(
      'E.g. < 5, <=0,1, > 1000 or ≥ 90. It is kept as a limit, never as the number itself.',
      'Ör. < 5, <=0,1, > 1000 ya da ≥ 90. Sınır olarak saklanır, sayının kendisi sayılmaz.',
    ),
    LabValueKind.text => _t(
      'E.g. Pozitif, Negatif, Reaktif değil, trace or 1+. Human OS gives it no meaning.',
      'Ör. Pozitif, Negatif, Reaktif değil, eser ya da 1+. Human OS ona bir anlam yüklemez.',
    ),
  };

  /// A censored value in words, e.g. "below 5 mg/dL (as printed: < 5)".
  String labCensoredValue(
    LabComparator c,
    String limit,
    String? unit,
    String asPrinted,
  ) {
    final n = unit == null ? limit : '$limit $unit';
    final noUnit = unit == null ? '$unitNotGiven; ' : '';
    return switch (lang) {
      AppLang.en =>
        '${switch (c) {
          LabComparator.lessThan => 'below',
          LabComparator.lessOrEqual => 'at or below',
          LabComparator.greaterThan => 'above',
          LabComparator.greaterOrEqual => 'at or above',
        }} $n (${noUnit}as printed: $asPrinted)',
      AppLang.tr =>
        '$n ${switch (c) {
          LabComparator.lessThan => 'altı',
          LabComparator.lessOrEqual => 've altı',
          LabComparator.greaterThan => 'üstü',
          LabComparator.greaterOrEqual => 've üstü',
        }} (${noUnit}raporda: $asPrinted)',
    };
  }

  /// A text value as printed, with its unit when one was printed.
  String labTextValue(String text, String? unit) => _t(
    '${unit == null ? text : '$text $unit'} (text as printed)',
    '${unit == null ? text : '$text $unit'} (raporda yazan metin)',
  );
  String get unitNotGiven => _t('unit not given', 'birim verilmedi');

  // More from the report (F004-S3, D-045): every field as printed. The
  // reference interval is said once to be neither a target nor a limit;
  // nothing compares the result with it.
  String get labMoreTitle =>
      _t('More from the report', 'Rapordaki diğer bilgiler');
  String labMoreFilled(int n) =>
      _t(n == 1 ? '1 field filled' : '$n fields filled', '$n alan dolu');
  String labMoreReportTime(String typed) =>
      _t('Report time: $typed', 'Rapor zamanı: $typed');
  String get labMoreHint => _t(
    'Optional: report time, method and reference interval.',
    'İsteğe bağlı: rapor zamanı, yöntem ve referans aralığı.',
  );
  String get labReportTime =>
      _t('Report time (optional)', 'Rapor zamanı (isteğe bağlı)');
  String get labReportTimeHelp => _t(
    '$_ymdHm, apart from the sample date',
    '$_ymdHm, numune tarihinden ayrı',
  );
  String get labMethod =>
      _t('Method as printed (optional)', 'Raporda yazan yöntem (isteğe bağlı)');
  String get labMethodHelp =>
      _t('E.g. enzymatic or HPLC', 'Ör. enzimatik ya da HPLC');
  String get labIntervalTitle => _t(
    'Reference interval as printed (optional)',
    'Raporda yazan referans aralığı (isteğe bağlı)',
  );
  String get labIntervalShort => _t(
    'A reference group\'s range: not a target, not a decision limit.',
    'Bir referans grubunun aralığı: hedef değil, karar sınırı değil.',
  );
  String get labIntervalExplain => _t(
    'The lab\'s reference interval describes a reference group. It is not a target and not a limit for decisions. Human OS never compares your value with it.',
    'Laboratuvarın referans aralığı bir referans grubunu anlatır. Hedef değildir, karar sınırı da değildir. Human OS değerini onunla hiç karşılaştırmaz.',
  );
  String get labIntervalLow => _t('Low', 'Alt');
  String get labIntervalHigh => _t('High', 'Üst');
  String get labIntervalBoundHelp =>
      _t('Only the number, e.g. 4,0', 'Yalnız sayı, ör. 4,0');
  String get labIntervalUnit => _t('Unit of the interval', 'Aralığın birimi');
  String get labIntervalPartition =>
      _t('Group as printed (optional)', 'Raporda yazan grup (isteğe bağlı)');
  String get labIntervalPartitionHelp => _t(
    'As printed, e.g. adult; never from your profile',
    'Yazdığı gibi, ör. yetişkin; profilinden alınmaz',
  );

  /// "Report time: 2026-11-03 14:20".
  String labReportTimeLine(String when) =>
      _t('Report time: $when', 'Rapor zamanı: $when');

  /// "Method as printed: HPLC".
  String labMethodLine(String m) =>
      _t('Method as printed: $m', 'Raporda yazan yöntem: $m');

  /// "Reference interval as printed: 4,0–6,0 % (Kadın 20-49 yaş)". The
  /// bounds are shown as typed; one printed bound is named as the lower or
  /// upper bound (never "low"/"high", which could read as a judgement).
  String labIntervalLine(LabReferenceInterval iv) {
    final lo = iv.lowText, hi = iv.highText;
    final String numbers;
    if (lo != null && hi != null) {
      final signed = RegExp(r'^[\-\u2212]');
      final dash = signed.hasMatch(lo) || signed.hasMatch(hi) ? ' – ' : '–';
      numbers = '$lo$dash$hi';
    } else if (lo != null) {
      numbers = '${_t('lower bound', 'alt sınır')} $lo';
    } else {
      numbers = '${_t('upper bound', 'üst sınır')} $hi';
    }
    final group = iv.partition == null ? '' : ' (${iv.partition})';
    return _t(
      'Reference interval as printed: $numbers ${iv.unit}$group',
      'Raporda yazan referans aralığı: $numbers ${iv.unit}$group',
    );
  }

  String versionsCount(int n) => _t('$n versions', '$n sürüm');

  String entryStatus(EntryStatus st) => switch (st) {
    EntryStatus.current => _t('Current', 'Güncel'),
    EntryStatus.conflict => _t('Conflict', 'Çelişki'),
    EntryStatus.deleted => _t('Deleted', 'Silindi'),
    EntryStatus.enteredInError => _t('Entered in error', 'Yanlışlıkla girildi'),
  };

  String entryStatusExplain(EntryStatus st) => switch (st) {
    EntryStatus.current => _t(
      'The newest version counts. Older versions stay below as history.',
      'En yeni sürüm geçerli. Eski sürümler aşağıda geçmiş olarak kalır.',
    ),
    EntryStatus.conflict => _t(
      'Two versions disagree and neither replaced the other. Keep the right one and mark the other as entered in error.',
      'İki sürüm çelişiyor ve biri diğerinin yerine geçmedi. Doğru olanı tut, diğerini yanlışlıkla girildi olarak işaretle.',
    ),
    EntryStatus.deleted => _t(
      'You deleted this measurement. It no longer counts anywhere and stays only in this history; completely erasing it is not built yet.',
      'Bu ölçümü sildin. Artık hiçbir yerde sayılmıyor ve yalnız bu geçmişte duruyor; tamamen silme henüz yok.',
    ),
    EntryStatus.enteredInError => _t(
      'Marked as entered in error: it never counted as a real measurement.',
      'Yanlışlıkla girildi olarak işaretlendi: hiçbir zaman gerçek bir ölçüm sayılmaz.',
    ),
  };

  String versionRole({
    required bool isFirst,
    required bool withdrawn,
    required bool current,
  }) {
    final base = isFirst
        ? _t('Original', 'İlk kayıt')
        : _t('Correction', 'Düzeltme');
    if (withdrawn) {
      return '$base · ${_t('withdrawn (entered in error)', 'geri çekildi (yanlışlıkla girildi)')}';
    }
    return current ? '$base · ${_t('current', 'güncel')}' : base;
  }

  String amendAction(AmendReason r) => switch (r) {
    AmendReason.correction => _t('Correct', 'Düzelt'),
    AmendReason.enteredInError => _t('Entered in error', 'Yanlışlıkla girildi'),
    AmendReason.deleted => _t('Delete', 'Sil'),
  };

  String amendTitle(AmendReason r) => switch (r) {
    AmendReason.correction => _t('Correct this value', 'Bu değeri düzelt'),
    AmendReason.enteredInError => _t(
      'Mark as entered in error?',
      'Yanlışlıkla girildi olarak işaretlensin mi?',
    ),
    AmendReason.deleted => _t(
      'Delete this measurement?',
      'Bu ölçüm silinsin mi?',
    ),
  };

  /// The three ways to change a record are different on purpose.
  String amendExplain(AmendReason r) => switch (r) {
    AmendReason.correction => _t(
      'Save a better value for the same measurement. The old value stays in history.',
      'Aynı ölçüm için daha doğru değeri kaydet. Eski değer geçmişte kalır.',
    ),
    AmendReason.enteredInError => _t(
      'Use this when this entry should never have been saved (for example, a whole wrong entry). It stops counting and stays in history marked as withdrawn. If it was a correction, the previous version counts again.',
      'Bu kayıt hiç kaydedilmemeliydiyse kullan (ör. baştan sona yanlış bir kayıt). Artık hesaba katılmaz ve geçmişte geri çekildi olarak kalır. Bir düzeltmeyse önceki sürüm yeniden geçerli olur.',
    ),
    AmendReason.deleted => _t(
      'Use this to remove a measurement you no longer want counted. Every version leaves your views; it stays only in history, and a later correction cannot bring it back. Completely erasing it is not built yet.',
      'Artık sayılmasını istemediğin bir ölçümü kaldırmak için kullan. Tüm sürümleri görünümlerinden çıkar; yalnız geçmişte kalır ve sonraki bir düzeltme onu geri getiremez. Tamamen silme henüz yok.',
    ),
  };

  // Your data (F005): backups and exports.
  String get dataNotAvailable => _t(
    'Backups are made from saved data. Nothing is saved in this session, so there is nothing to back up or export.',
    'Yedekler kayıtlı verilerden yapılır. Bu oturumda hiçbir şey kaydedilmiyor; yedeklenecek ya da dışa aktarılacak bir şey yok.',
  );
  String get dataEncrypted => _t(
    'Backups are encrypted like the vault: each opens only with the passphrase or recovery key the vault had when it was made.',
    'Yedekler kasa gibi şifrelidir: her biri yalnız, yapıldığı anda kasanın sahip olduğu parola ya da kurtarma anahtarıyla açılır.',
  );
  // Export from an encrypted vault (G-34, D-044): only after this warning,
  // a required confirmation and a place the person chooses.
  String get exportUnencrypted => _t(
    'Export records (JSON, not encrypted)',
    'Kayıtları dışa aktar (JSON, şifresiz)',
  );
  String get exportWarningTitle =>
      _t('Export without encryption?', 'Şifrelemeden dışa aktarılsın mı?');
  String get exportWarning => _t(
    'This file is not encrypted. Anyone who opens it can read your health records.',
    'Bu dosya şifreli değil. Onu açan herkes sağlık kayıtlarını okuyabilir.',
  );
  String get exportWhere => _t(
    'Next you choose where to save it; Human OS never saves it anywhere by itself. Keep it private and delete it when you no longer need it.',
    'Sonra nereye kaydedileceğini sen seçersin; Human OS onu hiçbir yere kendiliğinden kaydetmez. Gizli tut ve artık gerekmediğinde sil.',
  );
  String get exportUnderstand => _t(
    'I understand that this file is not encrypted',
    'Bu dosyanın şifreli olmadığını anlıyorum',
  );
  String get exportChooseWhere =>
      _t('Choose where to save', 'Nereye kaydedileceğini seç');
  String get exportCancelled => _t(
    'Export cancelled. Nothing was written.',
    'Dışa aktarma iptal edildi. Hiçbir şey yazılmadı.',
  );
  String exportedUnencrypted(int n, String name) => _t(
    'Exported $n records to the place you chose ($name). This file is not encrypted: keep it private.',
    '$n kayıt seçtiğin yere aktarıldı ($name). Bu dosya şifreli değil: gizli tut.',
  );
  // I001: measurements from a file (first slice of G-31, D-057).
  String _count(int n) {
    final digits = n.toString();
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        out.write(lang == AppLang.tr ? '.' : ',');
      }
      out.write(digits[i]);
    }
    return out.toString();
  }

  String get fileImportTitle =>
      _t('Import measurements from a file', 'Ölçümleri dosyadan içe aktar');
  String get fileImportMeasurementsExplain => _t(
    'Kept measurements in a spreadsheet? Bring them in from a text file. '
        'You see every line before anything is saved.',
    'Ölçümlerini bir tabloda mı tuttun? Onları bir metin dosyasından içeri '
        'al. Hiçbir şey kaydedilmeden önce her satırı görürsün.',
  );
  String get fileImportIntro => _t(
    'Bring in measurements you kept elsewhere, for example in a '
        'spreadsheet: weight, blood pressure, blood glucose and the other '
        'measurements listed below. Save them as a text file with one '
        'measurement on each line. You see every line before anything is '
        'saved, and nothing is saved until you say so.',
    'Başka bir yerde, örneğin bir tabloda tuttuğun ölçümleri içeri al: '
        'kilo, tansiyon, kan şekeri ve aşağıda listelenen diğer ölçümler. '
        'Onları her satırda bir ölçüm olacak şekilde bir metin dosyasına '
        'kaydet. Bir şey kaydedilmeden önce her satırı görürsün; sen onay '
        'vermeden hiçbir şey kaydedilmez.',
  );
  String get fileImportChooseFile => _t('Choose a file', 'Dosya seç');
  String get fileImportCannotWrite => _t(
    'This session cannot save right now, so a file cannot be imported.',
    'Bu oturum şu an kaydedemiyor; bu yüzden dosya içe aktarılamaz.',
  );
  String fileImportKeptWhere(StorageDescription d) => d.encrypted
      ? _t(
          'Added measurements are saved in your encrypted vault on this '
              'device.',
          'Eklenen ölçümler bu cihazdaki şifreli kasanda saklanır.',
        )
      : d.durability == StorageDurability.memoryOnly
      ? _t(
          'This build keeps entries only until Human OS closes: added '
              'measurements are not saved.',
          'Bu sürüm yazdıklarını yalnız Human OS kapanana kadar tutar: '
              'eklenen ölçümler saklanmaz.',
        )
      : _t(
          'Added measurements are saved in this development build\'s log, '
              'which is not encrypted.',
          'Eklenen ölçümler bu geliştirme sürümünün kaydına yazılır; bu '
              'kayıt şifreli değildir.',
        );
  String get fileImportFileTitle =>
      _t('What the file looks like', 'Dosya nasıl görünür');
  String get fileImportColumns => _t(
    'Each line is one measurement with four parts, in this order: date, '
        'kind, value, unit.',
    'Her satır dört parçalı bir ölçümdür, bu sırayla: tarih, tür, değer, '
        'birim.',
  );
  String get fileImportDateRule => _t(
    'Date and time: $_ymdHm (24-hour clock, the time on this device). '
        'Seconds may follow: 07:45:30; they are kept as written, and a time '
        'without them is never given any. The time is needed: Human OS saves '
        'a measurement only with the time it was taken, so a line with a date '
        'but no time is skipped.',
    'Tarih ve saat: $_ymdHm (24 saat, bu cihazın saati). Saniye de '
        'eklenebilir: 07:45:30; saniye yazıldığı gibi kaydedilir, saniyesiz '
        'bir saate saniye eklenmez. Saat gerekli: Human OS bir ölçümü yalnız '
        'alındığı saatle kaydeder; tarihi olup saati olmayan bir satır atlanır.',
  );

  /// I002: ISO 8601 times. Its examples are long unbroken words, so the
  /// guide draws this bullet with WholeWordText.
  String get fileImportIsoRule => _t(
    'ISO 8601 also works, with a T between date and time: '
        '${unbrokenId('2026-11-30')}T07:45:30. Without a time zone it is the '
        'time on this device. With one, Z (UTC) or an offset such as +03:00, '
        'the line names an exact moment: it is saved as that moment, and the '
        'preview shows it in this device\'s time and says when the file\'s '
        'zone is a different one. A fraction of a second (07:45:30.5) is '
        'skipped: Human OS keeps times to the whole second and never rounds '
        'them; .000 is read as the whole second.',
    'ISO 8601 de olur; tarih ile saat arasında T ile: '
        '${unbrokenId('2026-11-30')}T07:45:30. Saat dilimi yazılmamışsa bu '
        'cihazın saatidir. Z (UTC) ya da +03:00 gibi bir saat dilimi '
        'yazılmışsa satır kesin bir anı belirtir: o an olarak kaydedilir; '
        'önizleme onu bu cihazın saatiyle gösterir ve dosyadaki saat dilimi '
        'farklıysa bunu söyler. Saniyenin kesri olan bir saat (07:45:30.5) '
        'atlanır: Human OS saatleri tam saniyeyle tutar ve asla yuvarlamaz; '
        '.000 tam saniye olarak okunur.',
  );

  /// I002: "UTC", "UTC+03:00", "UTC−05:00" (a real minus sign). I003: an
  /// old offset with seconds keeps them: "UTC+01:56:56".
  String utcOffsetLabel(Duration d) {
    if (d == Duration.zero) return 'UTC';
    final all = d.inSeconds.abs();
    final m = all ~/ 60, sec = all % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return 'UTC${d.isNegative ? '−' : '+'}${two(m ~/ 60)}:${two(m % 60)}'
        '${sec == 0 ? '' : ':${two(sec)}'}';
  }

  /// I003 (D-060): said once when an offset in a zone note has seconds.
  String _localMeanSentence(String label) => _t(
    ' $label is an old local time with seconds (local mean time); the '
        'moment is kept exactly, to the second.',
    ' $label saniyeli eski bir yerel saattir (yerel ortalama saat); an tam '
        'olarak, saniyesiyle tutulur.',
  );

  /// I002: a line that named its zone, shown in this device's time. When
  /// the zones differ, said plainly; the moment is never shifted. I003: an
  /// offset with seconds is named as an old local time.
  String fileImportZoneNote({
    required String local,
    required Duration written,
    required Duration device,
  }) {
    final shown = unbrokenId(local);
    final w = utcOffsetLabel(written), d = utcOffsetLabel(device);
    final withSeconds = written.inSeconds % 60 != 0
        ? _localMeanSentence(w)
        : device.inSeconds % 60 != 0
        ? _localMeanSentence(d)
        : '';
    if (written == device) {
      return _t(
            'On this device\'s clock: $shown (the file\'s time zone, $w, is '
                'the same as this device\'s).',
            'Bu cihazın saatiyle: $shown (dosyadaki saat dilimi, $w, bu '
                'cihazınkiyle aynı).',
          ) +
          withSeconds;
    }
    return _t(
          'The file gives this time in $w; at that moment this device\'s '
              'time zone is $d. On this device\'s clock it is $shown. It is '
              'the same moment and is saved as that moment.',
          'Dosya bu saati $w saat dilimine göre veriyor; o anda bu cihazın '
              'saat dilimi $d. Bu cihazın saatiyle $shown. Aynı an; o an '
              'olarak kaydedilir.',
        ) +
        withSeconds;
  }

  /// I003 (D-060, I002 review L-3): `-00:00` gives the time in UTC and says
  /// the local zone is not known. It is never called this device's zone.
  String fileImportZoneUnknownNote(String local) {
    final shown = unbrokenId(local);
    return _t(
      'The file gives this time in UTC and writes −00:00, which means '
          'its local time zone is not known. On this device\'s clock it is '
          '$shown. It is saved as that moment.',
      'Dosya bu saati UTC olarak veriyor ve −00:00 yazıyor; bu, yerel '
          'saat diliminin bilinmediği anlamına gelir. Bu cihazın saatiyle '
          '$shown. O an olarak kaydedilir.',
    );
  }

  /// I003 (D-060, I002 review L-1): a line in local time at a date when
  /// this device's zone had an offset with seconds.
  String fileImportLocalMeanNote(Duration device) {
    final d = utcOffsetLabel(device);
    return _t(
      'At that moment this device\'s time zone is $d, an old local time with '
          'seconds (local mean time). The time is read in it exactly, to the '
          'second, and saved as that moment.',
      'O anda bu cihazın saat dilimi $d; saniyeli eski bir yerel saat '
          '(yerel ortalama saat). Saat buna göre tam olarak, saniyesiyle '
          'okunur ve o an olarak kaydedilir.',
    );
  }

  String get fileImportKindRule => _t(
    'Kind: one of the kinds listed below, by its English or Turkish name '
        'or by its code. Capital letters do not matter.',
    'Tür: aşağıda listelenen türlerden biri; Türkçe ya da İngilizce adıyla '
        'veya koduyla. Büyük küçük harf fark etmez.',
  );
  String get fileImportValueRule => _t(
    'Value: the number as the device showed it. Use a dot for decimals '
        '(72.4), or a comma when the parts are separated by semicolons '
        '(72,4). Blood pressure is its two numbers with a slash: 128/82. '
        'An empty value is skipped, never read as 0.',
    'Değer: cihazın gösterdiği sayı. Ondalık için nokta kullan (72.4); '
        'parçalar noktalı virgülle ayrılıyorsa virgül de olur (72,4). '
        'Tansiyon, iki sayısı arada eğik çizgiyle yazılır: 128/82. Boş bir '
        'değer atlanır, asla 0 sayılmaz.',
  );
  String get fileImportUnitRule => _t(
    'Unit: exactly the unit listed for the kind (capital letters do not '
        'matter). Human OS never converts units: a value in pounds, °F or '
        'inches is skipped, and the preview says which unit is expected.',
    'Birim: türün yanında yazan birimin aynısı (büyük küçük harf fark '
        'etmez). Human OS birimleri asla dönüştürmez: pound, °F ya da inç '
        'cinsinden bir değer atlanır ve önizleme hangi birimin beklendiğini '
        'söyler.',
  );
  String get fileImportSeparatorRule => _t(
    'Separate the four parts with commas or with semicolons, the same way '
        'on every line. A part that holds the separator goes in double '
        'quotes, for example "Body fat, as the device showed" (spreadsheet '
        'programs do this for you).',
    'Dört parçayı virgülle ya da noktalı virgülle ayır; her satırda aynı '
        'şekilde. Ayırma işaretini içeren bir parça çift tırnak içine '
        'yazılır, örneğin "Vücut yağı, cihazın gösterdiği" (tablo '
        'programları bunu kendisi yapar).',
  );
  String get fileImportHeaderRule => _t(
    'The first line may name the columns: date,kind,value,unit (or '
        'tarih;tür;değer;birim). It is not read as a measurement.',
    'İlk satır sütunların adlarını verebilir: tarih;tür;değer;birim '
        '(İngilizce adları da olur). Bu satır ölçüm olarak okunmaz.',
  );
  String get fileImportTextRule => _t(
    'Save the file as text in UTF-8 (in a spreadsheet program this is '
        'often called “CSV UTF-8”). Empty lines are ignored.',
    'Dosyayı UTF-8 metin olarak kaydet (tablo programlarında çoğu zaman '
        '“CSV UTF-8” diye geçer). Boş satırlar yok sayılır.',
  );
  String fileImportLimitRule(int rows) => _t(
    'Up to ${_count(rows)} lines and 2\u00A0MB per file. Lines after the '
        '${_count(rows)}th are not read: split a larger file and import the '
        'parts one after another. A line that is already saved is skipped, '
        'so importing a file twice never adds a measurement twice.',
    'Bir dosyada en çok ${_count(rows)} satır ve 2\u00A0MB. ${_count(rows)}. '
        'satırdan sonrası okunmaz: büyük bir dosyayı böl ve parçaları '
        'sırayla içe aktar. Zaten kayıtlı bir satır atlanır; bu yüzden bir '
        'dosyayı iki kez içe aktarmak hiçbir ölçümü iki kez eklemez.',
  );
  String get fileImportExampleTitle =>
      _t('Example: three lines', 'Örnek: üç satır');
  String get fileImportExample => _t(
    '2026-11-30 07:45,Body weight,72.4,kg\n'
        '2026-11-30 21:15,Blood pressure,128/82,mmHg\n'
        '2026-12-01 08:10,glucose.capillary,5.4,mmol/L',
    '2026-11-30 07:45;Vücut ağırlığı;72,4;kg\n'
        '2026-11-30 21:15;Tansiyon;128/82;mmHg\n'
        '2026-12-01 08:10;glucose.capillary;95;mg/dL',
  );
  String get fileImportExampleNote => _t(
    'The first line is a weight at 07:45, the second a blood pressure at '
        '21:15 that evening, the third a blood glucose written by its code. '
        'Every line has its time. With semicolons instead of commas, a decimal '
        'comma also works: 72,4.',
    'İlk satır 07:45\'teki bir kilo, ikincisi o akşam 21:15\'teki bir '
        'tansiyon, üçüncüsü koduyla yazılmış bir kan şekeri. Her satırın '
        'saati var. Virgülle ayırırsan ondalık için nokta yaz: 72.4.',
  );
  String get fileImportKindsTitle =>
      _t('Kinds and units it accepts', 'Kabul edilen türler ve birimler');

  /// Q011: a unit is never broken at its slash ("breaths/min"), and the
  /// "·" between the code and the unit stays at the end of the code's line.
  String fileImportKindDetails(String code, List<String> units) {
    final u = [for (final unit in units) unit.replaceAll('/', '/\u2060')];
    return _t(
      'Code: $code\u00A0· Unit: ${u.join(' or ')}'
          '${units.length > 1 ? ' (as your meter shows it)' : ''}',
      'Kod: $code\u00A0· Birim: ${u.join(' ya da ')}'
          '${units.length > 1 ? ' (ölçüm cihazının gösterdiği gibi)' : ''}',
    );
  }

  String fileImportKindOtherName(String name) =>
      _t('Also accepted: $name', 'Bu ad da olur: $name');
  String get fileImportReading => _t('Reading the file…', 'Dosya okunuyor…');
  String get fileImportSaving => _t('Saving…', 'Kaydediliyor…');
  String get fileImportNoFile => _t(
    'No file chosen. Nothing was saved.',
    'Dosya seçilmedi. Hiçbir şey kaydedilmedi.',
  );
  String get fileImportNoRows => _t(
    'This file has no lines to read. Nothing was saved.',
    'Bu dosyada okunacak satır yok. Hiçbir şey kaydedilmedi.',
  );
  String fileImportFileRefused(String code, String? detail) => switch (code) {
    'IMPORT_FILE_TOO_LARGE' => _t(
      'This file is larger than 2\u00A0MB. Split it into smaller files. '
          'Nothing was saved.',
      'Bu dosya 2\u00A0MB\'tan büyük. Daha küçük dosyalara böl. Hiçbir şey '
          'kaydedilmedi.',
    ),
    'BACKUP_UNREADABLE' => _t(
      'This file is not UTF-8 text. In your spreadsheet program, save it '
          'as “CSV UTF-8”. Nothing was saved.',
      'Bu dosya UTF-8 metin değil. Tablo programında “CSV UTF-8” olarak '
          'kaydet. Hiçbir şey kaydedilmedi.',
    ),
    _ => _t(
      'This file could not be read ($code). Nothing was saved.',
      'Bu dosya okunamadı ($code). Hiçbir şey kaydedilmedi.',
    ),
  };
  String fileImportFileLine(String name) => _t('File: $name', 'Dosya: $name');
  String fileImportCounts(int add, int skip) => _t(
    '${_count(add)} will be added · ${_count(skip)} skipped',
    '${_count(add)} eklenecek · ${_count(skip)} atlanacak',
  );
  String fileImportNotRead(int n, int limit) => _t(
    'The file has ${_count(n)} more lines after line ${_count(limit)}; they '
        'are not read. Split the file to bring them in.',
    'Dosyada ${_count(limit)}. satırdan sonra ${_count(n)} satır daha var; '
        'onlar okunmaz. Onları da almak için dosyayı böl.',
  );
  String get fileImportNothingToAdd => _t(
    'Nothing in this file can be added. The reason is under each line.',
    'Bu dosyadan eklenebilecek bir şey yok. Nedeni her satırın altında.',
  );
  String get fileImportPreviewNote => _t(
    'Values are saved as written, as measurements you supplied. Nothing is '
        'calculated or interpreted from them. Your file is not changed.',
    'Değerler yazıldığı gibi, senin verdiğin ölçümler olarak kaydedilir. '
        'Onlardan hiçbir şey hesaplanmaz ya da yorumlanmaz. Dosyan '
        'değiştirilmez.',
  );
  String fileImportAddButton(int n) => n == 1
      ? _t('Add 1 measurement', '1 ölçümü ekle')
      : _t('Add ${_count(n)} measurements', '${_count(n)} ölçümü ekle');
  String get fileImportCancelled =>
      _t('Nothing was saved.', 'Hiçbir şey kaydedilmedi.');
  String fileImportShowAll(int n) =>
      _t('All (${_count(n)})', 'Tümü (${_count(n)})');
  String fileImportShowAdded(int n) =>
      _t('Will be added (${_count(n)})', 'Eklenecek (${_count(n)})');
  String fileImportShowSkipped(int n) =>
      _t('Skipped (${_count(n)})', 'Atlanacak (${_count(n)})');
  String fileImportLine(int n) => _t('Line ${_count(n)}', 'Satır ${_count(n)}');
  String get fileImportWillAdd => _t('Will be added', 'Eklenecek');
  String fileImportSkipped(String reason) =>
      _t('Skipped: $reason', 'Atlanacak: $reason');
  String fileImportSkipReason(
    ImportSkip skip, {
    String kindText = '',
    String unitText = '',
    String value = '',
    List<String> expected = const [],
    double? upper,
    int? sameAs,
  }) {
    final exp = expected.join(_t(' or ', ' ya da '));
    final unit = expected.isEmpty ? '' : expected.first;
    String limit(double v) => decimalIn(
      lang,
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString(),
    );
    return switch (skip) {
      ImportSkip.columns => _t(
        'the line does not have four parts (date, kind, value, unit).',
        'satırda dört parça yok (tarih, tür, değer, birim).',
      ),
      ImportSkip.decimalCommaNeedsSemicolon => _t(
        'the value has a decimal comma, which works only when the parts are '
            'separated by semicolons. Write 72.4, or use semicolons.',
        'değerde ondalık virgül var; bu yalnız parçalar noktalı virgülle '
            'ayrıldığında olur. 72.4 yaz ya da noktalı virgül kullan.',
      ),
      ImportSkip.dateFormat => _t(
        'the date is missing or not written as $_ymdHm (seconds may '
            'follow), or as ISO 8601 with a T between date and time.',
        'tarih yok ya da $_ymdHm biçiminde (saniye de eklenebilir) veya '
            'tarih ile saat arasında T olan ISO 8601 biçiminde yazılmamış.',
      ),
      ImportSkip.dateImpossible => _t(
        'this date or time is not on the calendar.',
        'bu tarih ya da saat takvimde yok.',
      ),
      // Q013 (I002 review L-2): 24:00 has its own plain reason; [value] is
      // the line's time written as 00:00 of the next day.
      ImportSkip.endOfDay => _t(
        '24:00 is the end of the day. Human OS reads that moment only as '
            '00:00 of the next day, so this line is skipped. To add it, write '
            '$value.',
        '24:00 günün sonudur. Human OS bu anı yalnız ertesi günün 00:00\'ı '
            'olarak okur; bu yüzden bu satır atlanır. Eklemek için $value '
            'yaz.',
      ),
      ImportSkip.fractionOfSecond => _t(
        'the time has a fraction of a second. Human OS keeps times to the '
            'whole second and never rounds or cuts them, so this line is '
            'skipped. To add it, write the time to the second, for example '
            '07:45:30.',
        'saatte saniyenin bir kesri var. Human OS saatleri tam saniyeyle '
            'tutar, asla yuvarlamaz ya da kesmez; bu yüzden bu satır atlanır. '
            'Eklemek için saati saniyesine kadar yaz, örneğin 07:45:30.',
      ),
      ImportSkip.offsetImpossible => _t(
        '“$value” is not a real time zone. Time zones run from UTC\u221212:00 '
            'to UTC+14:00, in steps of 15 minutes.',
        '“$value” gerçek bir saat dilimi değil. Saat dilimleri '
            'UTC\u221212:00 ile UTC+14:00 arasındadır ve 15 dakikalık '
            'adımlarla değişir.',
      ),
      ImportSkip.timeMissing => _t(
        'the file gives no time for this measurement. Human OS saves a '
            'measurement only with the time it was taken, so add the time '
            '(HH:MM) to this line.',
        'dosyada bu ölçümün saati yok. Human OS bir ölçümü yalnız alındığı '
            'saatle kaydeder; bu satıra saati (SS:DD) ekle.',
      ),
      ImportSkip.timeDoesNotExist => _t(
        'this time did not happen here: the clock moved forward over it.',
        'bu saat burada yaşanmadı: saat ileri alınırken atlandı.',
      ),
      ImportSkip.timeAmbiguous => _t(
        'this time happened twice here when the clock moved back, so it is '
            'not clear which one is meant.',
        'saat geri alındığında bu saat burada iki kez yaşandı; hangisi '
            'olduğu belli değil.',
      ),
      ImportSkip.dateTooOld => _t(
        'the date is before 1900.',
        'tarih 1900\'den önce.',
      ),
      ImportSkip.future => _t('the date is in the future.', 'tarih ileride.'),
      ImportSkip.unknownKind =>
        kindText.isEmpty
            ? _t('the kind is missing.', 'tür yok.')
            : _t(
                '“$kindText” is not a kind Human OS knows. The kinds are '
                    'listed in the guide.',
                '“$kindText” Human OS\'un bildiği bir tür değil. Türler '
                    'rehberde listeli.',
              ),
      ImportSkip.unitMissing => _t(
        'the unit is missing. Expected: $exp.',
        'birim yok. Beklenen: $exp.',
      ),
      ImportSkip.unitNotCanonical => _t(
        '“$unitText” is not the unit Human OS keeps for this. Expected: '
            '$exp. Units are never converted.',
        '“$unitText” Human OS\'un bunun için tuttuğu birim değil. Beklenen: '
            '$exp. Birimler asla dönüştürülmez.',
      ),
      ImportSkip.emptyValue => _t(
        'the value is empty. An empty value is skipped, never read as 0.',
        'değer boş. Boş bir değer atlanır, asla 0 sayılmaz.',
      ),
      ImportSkip.notANumber => _t(
        '“$value” is not a number.',
        '“$value” bir sayı değil.',
      ),
      ImportSkip.ambiguousSeparator => _t(
        '“$value” could mean two numbers: the mark may separate thousands. '
            'Write it without that mark.',
        '“$value” iki farklı sayı olabilir: işaret binleri ayırıyor '
            'olabilir. O işaret olmadan yaz.',
      ),
      ImportSkip.bloodPressureFormat => _t(
        'blood pressure needs its two numbers with a slash between them, '
            'like 128/82.',
        'tansiyonun iki sayısı arada eğik çizgiyle yazılmalı, örneğin '
            '128/82.',
      ),
      ImportSkip.outsideLimits =>
        upper == null
            ? _t(
                'the value must be greater than 0.',
                'değer 0\'dan büyük olmalı.',
              )
            : _t(
                'the value must be greater than 0 and at most '
                    '${limit(upper)} $unit.',
                'değer 0\'dan büyük ve en çok ${limit(upper)} $unit olmalı.',
              ),
      ImportSkip.bloodPressureOrder => _t(
        'the first (upper) number must be larger than the second.',
        'ilk (büyük) sayı ikinciden büyük olmalı.',
      ),
      ImportSkip.duplicateOfRecord => _t(
        'already saved: the same kind, time, value and unit.',
        'zaten kayıtlı: aynı tür, zaman, değer ve birim.',
      ),
      ImportSkip.duplicateOfRow => _t(
        'the same as line ${_count(sameAs ?? 0)} of this file.',
        'bu dosyanın ${_count(sameAs ?? 0)}. satırıyla aynı.',
      ),
    };
  }

  String fileImportSummary(int added, int skipped) => _t(
    '${_count(added)} added, ${_count(skipped)} skipped',
    '${_count(added)} eklendi, ${_count(skipped)} atlandı',
  );
  String fileImportSummaryWhere(String file) => _t(
    'They are on your Timeline as measurements, marked “Imported” and '
        'from the file “$file”.',
    'Zaman çizelgende ölçüm olarak duruyorlar; “İçe aktarıldı” ve '
        '“$file” dosyasından geldikleri yazılı.',
  );
  String get fileImportOpenTimeline =>
      _t('See them on the Timeline', 'Zaman çizelgesinde gör');
  String get fileImportDone => _t('Done', 'Tamam');
  String fileImportSavedPartly(int saved, int total, String code) => _t(
    'The save stopped part way ($code): ${_count(saved)} of '
        '${_count(total)} measurements were saved, the others were not. '
        'Import the same file again to add the rest: the saved ones are '
        'skipped.',
    'Kaydetme yarıda kaldı ($code): ${_count(total)} ölçümden '
        '${_count(saved)} tanesi kaydedildi, diğerleri kaydedilmedi. '
        'Kalanları eklemek için aynı dosyayı yeniden içe aktar: '
        'kaydedilenler atlanır.',
  );

  /// I003: a confirmed import whose save failed. The batch is saved all or
  /// nothing on every store, so none of it was kept.
  String fileImportNothingSaved(int total, String code) => _t(
    'Nothing was saved ($code). The save could not finish, so '
        '${total == 1 ? 'the measurement was not kept' : 'none of the '
                  '${_count(total)} measurements were kept'}, and your '
        'Timeline is unchanged. You can try again.',
    'Hiçbir şey kaydedilmedi ($code). Kaydetme tamamlanamadı; bu yüzden '
        '${total == 1 ? 'ölçüm tutulmadı' : '${_count(total)} ölçümün '
                  'hiçbiri tutulmadı'} ve zaman çizelgen değişmedi. Yeniden '
        'deneyebilirsin.',
  );

  /// S003: the disk did not answer in time; the batch is all or nothing,
  /// so it is either all there or not there at all.
  String fileImportNotConfirmed(int total, String code) => _t(
    'Not confirmed ($code). The disk did not answer in time, so '
        '${total == 1 ? 'the measurement may or may not have been saved' : 'the ${_count(total)} measurements may or may not have been saved, all of them or none'}. '
        'Nothing more can be saved in this session. Close Human OS and open '
        'it again: your Timeline then shows what was kept.',
    'Doğrulanamadı ($code). Disk zamanında yanıt vermedi; bu yüzden '
        '${total == 1 ? 'ölçüm kaydedilmiş de olabilir, kaydedilmemiş de' : '${_count(total)} ölçüm ya hepsi birden kaydedildi ya da hiçbiri'}. '
        'Bu oturumda başka bir şey kaydedilemez. Human OS\'u kapatıp yeniden '
        'aç: zaman çizelgen neyin tutulduğunu gösterir.',
  );
  String importedFromFile(String name) =>
      _t('From the file “$name”', '“$name” dosyasından');

  // Bringing records of a development build into an empty encrypted vault
  // (F005-S3, G-76, D-050).
  String get importFromDevelopment => _t(
    'Bring in records from the development build',
    'Geliştirme sürümündeki kayıtları buraya getir',
  );
  String get importExplain => _t(
    'This vault holds no records yet. If you kept records in the development build, choose a backup or an export you made there. It is checked first, and you see what it holds before anything changes.',
    'Bu kasada henüz kayıt yok. Geliştirme sürümünde kayıt tuttuysan, orada aldığın bir yedeği ya da dışa aktarımı seç. Önce kontrol edilir ve bir şey değişmeden önce içinde ne olduğunu görürsün.',
  );
  String get importExplainMerge => _t(
    'If you also kept records in the development build, choose a backup or an export you made there. Records already in this vault are skipped, new ones are added, and nothing here is changed or replaced. You see the counts before anything changes.',
    'Geliştirme sürümünde de kayıt tuttuysan, orada aldığın bir yedeği ya da dışa aktarımı seç. Bu kasada zaten olan kayıtlar atlanır, yeniler eklenir; buradaki hiçbir şey değiştirilmez ya da silinmez. Bir şey değişmeden önce sayıları görürsün.',
  );

  /// The counts of the preview (F005-S4, D-053).
  String importCounts({
    required int fresh,
    required int present,
    required int conflicts,
    int competing = 0,
  }) =>
      _t(
        'New, to be added: $fresh\nAlready in this vault, skipped: $present\nDifferent from the record in this vault, blocking: $conflicts',
        'Yeni, eklenecek: $fresh\nBu kasada zaten var, atlanacak: $present\nBu kasadakinden farklı, engelliyor: $conflicts',
      ) +
      (competing == 0
          ? ''
          : _t(
              '\nCorrecting or removing a record this vault corrected or removed another way, blocking: $competing',
              '\nBu kasada başka türlü düzeltilmiş ya da kaldırılmış bir kaydı düzeltiyor ya da kaldırıyor, engelliyor: $competing',
            ));

  /// Why the preview stops (R026): records with the same identity but other
  /// content, corrections that would compete with one already in this
  /// vault, or both. Neither is ever resolved by an import.
  String importBlocked({required int conflicts, required int competing}) {
    if (competing == 0) return importConflict(conflicts);
    final compete = _t(
      'Records in the file that correct or remove a record this vault already corrected or removed another way: $competing.',
      'Bu kasada başka türlü düzeltilmiş ya da kaldırılmış bir kaydı dosyada da düzelten ya da kaldıran kayıt sayısı: $competing.',
    );
    if (conflicts == 0) {
      return '$compete ${_t('Human OS never chooses between two changes to one record, so nothing is brought in. Changes are kept forever, so records from that device can never come in here. From now on, bring in records from only one device. Nothing was changed.', 'Human OS bir kayda yapılan iki değişiklik arasında asla seçim yapmaz; bu yüzden hiçbir şey getirilmez. Değişiklikler hep saklanır; bu yüzden o cihazdan gelen kayıtlar buraya hiç getirilemez. Bundan sonra kayıtları yalnız tek bir cihazdan getir. Hiçbir şey değişmedi.')}';
    }
    return _t(
      'Records in the file with the same identity as a record in this vault but different content: $conflicts. $compete Human OS never overwrites a record and never chooses between two changes to one record, so nothing is brought in. Changes are kept forever, so records from that device can never come in here. From now on, bring in records from only one device. Nothing was changed.',
      'Dosyada bu kasadaki bir kayıtla aynı kimliğe ama farklı içeriğe sahip kayıt sayısı: $conflicts. $compete Human OS bir kaydın üzerine asla yazmaz ve bir kayda yapılan iki değişiklik arasında asla seçim yapmaz; bu yüzden hiçbir şey getirilmez. Değişiklikler hep saklanır; bu yüzden o cihazdan gelen kayıtlar buraya hiç getirilemez. Bundan sonra kayıtları yalnız tek bir cihazdan getir. Hiçbir şey değişmedi.',
    );
  }

  String get importBlockedTitle =>
      _t('These records cannot be brought in', 'Bu kayıtlar getirilemez');
  String importConflict(int n) => _t(
    'Records in the file with the same identity as a record in this vault but different content: $n. Human OS never overwrites either one, so nothing is brought in. Keep the version you want in one place (correct it there), make a new backup or export, and try again. Nothing was changed.',
    'Dosyada bu kasadaki bir kayıtla aynı kimliğe ama farklı içeriğe sahip kayıt sayısı: $n. Human OS ikisinden birinin üzerine asla yazmaz; bu yüzden hiçbir şey getirilmez. İstediğin hâli tek yerde tut (orada düzelt), yeni bir yedek ya da dışa aktarım al ve yeniden dene. Hiçbir şey değişmedi.',
  );
  String get importNothingNew => _t(
    'Every record in this file is already in this vault, exactly as saved. There is nothing to bring in. Nothing was changed.',
    'Bu dosyadaki her kayıt bu kasada zaten, kaydedildiği gibi var. Getirilecek bir şey yok. Hiçbir şey değişmedi.',
  );
  String get importHowMerge => _t(
    'The new records are added to this vault encrypted, exactly as they were saved (same entries, same corrections); the records already here stay as they are. The vault file as it is now is kept beside it, not deleted. Nothing changes until you choose Bring in.',
    'Yeni kayıtlar bu kasaya şifreli olarak, kaydedildikleri gibi eklenir (aynı girdiler, aynı düzeltmeler); buradaki kayıtlar olduğu gibi kalır. Kasa dosyasının şimdiki hâli yanında saklanır, silinmez. Getir\'i seçene kadar hiçbir şey değişmez.',
  );
  String get importClose => _t('Close', 'Kapat');
  String importedMerged(int fresh, int present, String? keptAt) =>
      _t(
        'New records added, encrypted in this vault: $fresh. Already here, skipped: $present. Close and reopen Human OS, then unlock it with your passphrase as before. The file you chose is not encrypted and was not changed: delete it yourself when you no longer need it.',
        'Bu kasaya şifreli olarak eklenen yeni kayıt: $fresh. Burada zaten olduğu için atlanan: $present. Uygulamayı kapatıp yeniden aç, sonra her zamanki parolanla kilidini aç. Seçtiğin dosya şifreli değil ve değiştirilmedi: artık gerekmediğinde onu kendin sil.',
      ) +
      (keptAt == null
          ? ''
          : _t(
              ' The vault file as it was before was kept at $keptAt.',
              ' Kasa dosyasının önceki hâli şurada saklandı: $keptAt.',
            ));
  String get chooseImportTitle => _t(
    'Choose a development backup or export',
    'Bir geliştirme sürümü yedeği ya da dışa aktarımı seç',
  );
  String get busyCheckingFile =>
      _t('Checking the file…', 'Dosya kontrol ediliyor…');
  String get busyImporting => _t('Bringing in…', 'Getiriliyor…');
  String get importTitle =>
      _t('Bring these records in?', 'Bu kayıtlar getirilsin mi?');
  String importPreview({
    required String name,
    required bool export,
    required int records,
    required int profiles,
    required String? made,
    required String? version,
  }) {
    final what = export
        ? _t('an export (JSON)', 'bir dışa aktarım (JSON)')
        : _t('a development backup', 'bir geliştirme sürümü yedeği');
    final when = made == null
        ? ''
        : version == null
        ? _t('\nMade $made.', '\nOluşturma: $made.')
        : _t(
            '\nMade $made by Human OS $version.',
            '\nOluşturma: $made, Human OS $version.',
          );
    final checked = export
        ? _t(
            'Format, version, its own counts and every record were checked (an export carries no check that its content is whole).',
            'Biçim, sürüm, kendi sayıları ve her kayıt kontrol edildi (dışa aktarım, içeriğinin eksiksiz olduğunu ayrıca göstermez).',
          )
        : _t(
            'Its content is whole and not damaged; its version and records were checked.',
            'İçeriği eksiksiz ve bozulmamış; sürümü ve kayıtları kontrol edildi.',
          );
    return _t(
      'File: $name, $what.$when\nIt holds $records records and $profiles profile. $checked',
      'Dosya: $name, $what.$when\n$records kayıt ve $profiles profil içeriyor. $checked',
    );
  }

  String importSkipped(int n) => _t(
    '$n entries in it could not be read by the development build; they are not brought in and stay in the file.',
    'İçindeki $n girdi geliştirme sürümünce okunamamıştı; getirilmez, dosyada kalır.',
  );
  String get importWarning => _t(
    'The file you chose is not encrypted. Anyone who opens it can read your health records. Human OS does not delete it for you: once the records are here, delete the file yourself, and its copies.',
    'Seçtiğin dosya şifreli değil. Onu açan herkes sağlık kayıtlarını okuyabilir. Human OS onu senin yerine silmez: kayıtlar buraya gelince dosyayı ve kopyalarını kendin sil.',
  );
  String get importHow => _t(
    'The records are written into this vault encrypted, exactly as they were saved (same entries, same corrections). The vault file as it is now is kept beside it, not deleted. Nothing changes until you choose Bring in.',
    'Kayıtlar bu kasaya şifreli olarak, kaydedildikleri gibi yazılır (aynı girdiler, aynı düzeltmeler). Kasa dosyasının şimdiki hâli yanında saklanır, silinmez. Getir\'i seçene kadar hiçbir şey değişmez.',
  );
  String get importUnderstand => _t(
    'I understand that the file stays unencrypted until I delete it',
    'Dosyanın ben silene kadar şifresiz kaldığını anlıyorum',
  );
  String get importConfirm => _t('Bring in', 'Getir');
  String get importCancelled => _t(
    'Nothing was brought in. Nothing was changed.',
    'Hiçbir şey getirilmedi. Hiçbir şey değişmedi.',
  );
  String imported(int records, int profiles, String? keptAt) =>
      _t(
        'Brought in $records records and $profiles profile, encrypted in this vault. Close and reopen Human OS, then unlock it with your passphrase as before. The file you chose is not encrypted and was not changed: delete it yourself when you no longer need it.',
        '$records kayıt ve $profiles profil bu kasaya şifreli olarak getirildi. Uygulamayı kapatıp yeniden aç, sonra her zamanki parolanla kilidini aç. Seçtiğin dosya şifreli değil ve değiştirilmedi: artık gerekmediğinde onu kendin sil.',
      ) +
      (keptAt == null
          ? ''
          : _t(
              ' The vault file as it was before (no records) was kept at $keptAt.',
              ' Kasa dosyasının önceki hâli (kayıtsız) şurada saklandı: $keptAt.',
            ));
  String importError(String code, String detail) => switch (code) {
    'IMPORT_ENCRYPTED_BACKUP' => _t(
      'This backup is encrypted: it comes from an encrypted vault, not from the development build. Restore it from the list of backups instead. Nothing was changed.',
      'Bu yedek şifreli: geliştirme sürümünden değil, şifreli bir kasadan geliyor. Onun yerine yedekler listesinden geri yükle. Hiçbir şey değişmedi.',
    ),
    'IMPORT_EMPTY' => _t(
      'This file holds no records, so there is nothing to bring in. Nothing was changed.',
      'Bu dosyada kayıt yok; getirilecek bir şey yok. Hiçbir şey değişmedi.',
    ),
    'IMPORT_PROFILE_UNSUPPORTED' => _t(
      'This file does not hold the records of exactly one person (your own profile), so it is not brought in. Nothing was changed.',
      'Bu dosya tam olarak bir kişinin (kendi profilinin) kayıtlarını içermiyor; bu yüzden getirilmedi. Hiçbir şey değişmedi.',
    ),
    'IMPORT_RECORD_INVALID' || 'IMPORT_RECORD_NOT_EXACT' => _t(
      'A record in this file does not follow the rules of this version, so nothing is brought in: no record is ever changed on the way. Nothing was changed.\n${technicalDetail(detail.isEmpty ? code : '$code $detail')}',
      'Bu dosyadaki bir kayıt bu sürümün kurallarına uymuyor; bu yüzden hiçbir şey getirilmedi: yolda hiçbir kayıt değiştirilmez. Hiçbir şey değişmedi.\n${technicalDetail(detail.isEmpty ? code : '$code $detail')}',
    ),
    'IMPORT_EXPORT_DAMAGED' => _t(
      'This export does not match its own counts or timeline; it may be damaged or edited. Nothing was changed.',
      'Bu dışa aktarım kendi sayıları ya da zaman çizelgesiyle uyuşmuyor; bozulmuş ya da düzenlenmiş olabilir. Hiçbir şey değişmedi.',
    ),
    'IMPORT_PROFILE_DIFFERENT' => _t(
      'The records in this file belong to a different profile than the one in this vault. A record keeps the profile it was saved under, and moving it would rewrite it, which Human OS never does. So nothing is brought in. Records come in only from the development build whose records this vault already holds, or into a vault that holds no records yet. Nothing was changed.',
      'Bu dosyadaki kayıtlar bu kasadakinden farklı bir profile ait. Bir kayıt kaydedildiği profilde kalır; onu taşımak kaydı yeniden yazmak olur ve Human OS bunu asla yapmaz. Bu yüzden hiçbir şey getirilmedi. Kayıtlar yalnız kayıtları bu kasada zaten olan geliştirme sürümünden ya da henüz kayıt olmayan bir kasaya getirilir. Hiçbir şey değişmedi.',
    ),
    'IMPORT_CHAIN_BROKEN' => _t(
      'A correction in this file points to a record that is neither in the file nor in this vault, so its history would be broken. Nothing is brought in. Nothing was changed.\n${technicalDetail('$code $detail')}',
      'Bu dosyadaki bir düzeltme ne dosyada ne bu kasada olan bir kaydı gösteriyor; geçmişi kopuk kalırdı. Hiçbir şey getirilmedi. Hiçbir şey değişmedi.\n${technicalDetail('$code $detail')}',
    ),
    'IMPORT_CONFLICT' => importConflict(int.tryParse(detail) ?? 1),
    'IMPORT_CORRECTIONS_COMPETE' => importBlocked(
      conflicts: 0,
      competing: int.tryParse(detail) ?? 1,
    ),
    'IMPORT_NOTHING_NEW' => importNothingNew,
    'IMPORT_TARGET_UNREADABLE' => _t(
      'This vault holds entries that cannot be read, so Human OS cannot tell whether a record would be added twice. Nothing is brought in; restore a backup of this vault first. Nothing was changed.',
      'Bu kasada okunamayan girdiler var; Human OS bir kaydın iki kez eklenip eklenmeyeceğini anlayamaz. Hiçbir şey getirilmedi; önce bu kasanın bir yedeğini geri yükle. Hiçbir şey değişmedi.',
    ),
    'IMPORT_TARGET_READ_ONLY' => _t(
      'This vault is open read-only (it holds data of an older version that has not been upgraded yet), so nothing can be added to it. Nothing was changed.',
      'Bu kasa yalnız okunur açık (henüz yükseltilmemiş eski bir sürümün verisini içeriyor); bu yüzden ona bir şey eklenemez. Hiçbir şey değişmedi.',
    ),
    'IMPORT_VAULT_CHANGED' => _t(
      'This vault changed after the file was checked (a record was saved meanwhile). Nothing was brought in, so nothing saved is lost. Try again.',
      'Dosya kontrol edildikten sonra bu kasa değişti (bu arada bir kayıt kaydedildi). Hiçbir şey getirilmedi; kaydedilen hiçbir şey kaybolmadı. Yeniden dene.',
    ),
    'IMPORT_TARGET_HAS_RECORDS' => _t(
      'This vault already holds records. Records are brought in only into a vault that holds none, so nothing is mixed or hidden. Nothing was changed.',
      'Bu kasada zaten kayıt var. Kayıtlar yalnız hiç kayıt olmayan bir kasaya getirilir; böylece hiçbir şey karışmaz ya da gizlenmez. Hiçbir şey değişmedi.',
    ),
    _ => _t(
      'This file is not a Human OS backup or export from the development build. Nothing was changed.',
      'Bu dosya geliştirme sürümünden bir Human OS yedeği ya da dışa aktarımı değil. Hiçbir şey değişmedi.',
    ),
  };
  String get dataUnencrypted => _t(
    'Backups and exports are not encrypted yet (development build). Keep the files private.',
    'Yedekler ve dışa aktarımlar henüz şifreli değil (geliştirme sürümü). Dosyaları gizli tut.',
  );
  String get createBackup => _t('Create backup', 'Yedek oluştur');
  String get exportJson =>
      _t('Export records (JSON)', 'Kayıtları dışa aktar (JSON)');
  String savedTo(String where) => _t('Saved: $where', 'Kaydedildi: $where');
  String get savedInApp => _t(
    'Saved inside the app on this phone. To keep it somewhere else too (Downloads, a cloud folder, a USB drive), save a copy.',
    'Bu telefonda uygulamanın içine kaydedildi. Başka bir yerde de tutmak için (İndirilenler, bir bulut klasörü, USB bellek) bir kopyasını kaydet.',
  );
  String get copyNotEncrypted => _t(
    'This file is not encrypted: anyone who can open the place you choose can read it.',
    'Bu dosya şifreli değil: seçtiğin yeri açabilen herkes okuyabilir.',
  );
  String get copyRefusedNotEncrypted => _t(
    'This backup is not encrypted, so this build does not copy it out. Nothing was copied.',
    'Bu yedek şifreli değil; bu sürüm onu dışarı kopyalamaz. Hiçbir şey kopyalanmadı.',
  );

  /// A listed backup whose manifest could not be read, asked to be copied
  /// out of an encrypted build (U060): its kind is not guessed.
  String get copyRefusedKindUnknown => _t(
    'This backup could not be read, so it is not known whether it is encrypted. This build does not copy it out. Nothing was copied.',
    'Bu yedek okunamadı; bu yüzden şifreli olup olmadığı bilinmiyor. Bu sürüm onu dışarı kopyalamaz. Hiçbir şey kopyalanmadı.',
  );

  /// A listed file that is not a backup, asked to be copied out of an
  /// encrypted build (U061).
  String get copyRefusedNotABackup => _t(
    'This file is not a backup, so this build does not copy it out. Nothing was copied.',
    'Bu dosya bir yedek değil; bu sürüm onu dışarı kopyalamaz. Hiçbir şey kopyalanmadı.',
  );

  // Each listed backup, from its manifest (U060).
  String get backupKindEncrypted => _t('Encrypted', 'Şifreli');
  String get backupKindPlain => _t('Not encrypted', 'Şifreli değil');
  String get backupKindUnknown => _t(
    'Could not be read: not known whether encrypted',
    'Okunamadı: şifreli olup olmadığı bilinmiyor',
  );

  /// A listed file that was read and is not a backup (U061).
  String get backupKindNotABackup => _t('Not a backup', 'Yedek değil');

  /// Above the list in a development build, about the rows marked
  /// [backupKindPlain] only (U060).
  String get backupsPlainWarning => _t(
    'A backup marked "Not encrypted" is not encrypted, and neither is its copy: anyone who can open the place you choose can read it.',
    '"Şifreli değil" diye işaretli bir yedek şifreli değildir, kopyası da değildir: seçtiğin yeri açabilen herkes onu okuyabilir.',
  );

  /// About the rows marked [backupKindUnknown] (U060).
  String get backupsUnknownWarning => _t(
    'For a backup marked "Could not be read", it is not known whether its copy would be encrypted.',
    '"Okunamadı" diye işaretli bir yedeğin kopyasının şifreli olup olmayacağı bilinmiyor.',
  );

  /// About the rows marked [backupKindNotABackup] (U061).
  String get backupsNotABackupWarning => _t(
    'A file marked "Not a backup" cannot be restored, and it is not known whether its copy would be encrypted.',
    '"Yedek değil" diye işaretli bir dosya geri yüklenemez; kopyasının şifreli olup olmayacağı da bilinmiyor.',
  );

  /// After a restore, under "Backups on this device" (U060).
  String get backupsOffAfterRestore => _t(
    'Until you close and reopen Human OS, the buttons for these backups stay off, so nothing here replaces what the restore said about your data file.',
    'Human OS\'u kapatıp yeniden açana kadar bu yedeklerin düğmeleri kapalı kalır; böylece geri yüklemenin veri dosyan hakkında söyledikleri burada başka bir şeyle değişmez.',
  );
  String get saveCopy => _t(
    'Save a copy where I can find it',
    'Bulabileceğim bir yere kopyasını kaydet',
  );
  String copySaved(String name) =>
      _t('Copy saved: $name', 'Kopya kaydedildi: $name');
  String get backupsTitle =>
      _t('Backups on this device', 'Bu cihazdaki yedekler');
  String get noBackups => _t('No backups yet.', 'Henüz yedek yok.');
  String get checkBackup => _t('Check', 'Kontrol et');
  String get restoreBackup => _t('Restore', 'Geri yükle');
  // Restoring a chosen backup file in the browser (G-29).
  String get restoreFromFile =>
      _t('Restore from a backup file', 'Bir yedek dosyasından geri yükle');
  String get chooseBackupTitle =>
      _t('Choose a Human OS backup file', 'Bir Human OS yedek dosyası seç');
  String get browserRestoreExplain => _t(
    'In the browser a backup downloads as a file. To restore one, choose it here: it is checked first (that its content is whole and not damaged, its version, what it holds) and you see its contents before anything changes.',
    'Tarayıcıda yedek bir dosya olarak iner. Geri yüklemek için burada seç: önce kontrol edilir (içeriği eksiksiz ve bozulmamış mı, sürümü, içinde ne var) ve bir şey değişmeden önce içeriğini görürsün.',
  );
  String get sessionRestoreNotice => _t(
    'This browser build saves nothing. A restored backup stays only in this tab: when you close or reload it, the records are gone again. Your backup file is not changed.',
    'Bu tarayıcı sürümü hiçbir şey kaydetmez. Geri yüklenen yedek yalnız bu sekmede kalır: sekmeyi kapatınca ya da yenileyince kayıtlar yine gider. Yedek dosyan değişmez.',
  );
  String get noFileChosen => _t(
    'No file chosen. Nothing was changed.',
    'Dosya seçilmedi. Hiçbir şey değişmedi.',
  );
  String get restoreCancelled => _t(
    'Restore cancelled. Nothing was changed.',
    'Geri yükleme iptal edildi. Hiçbir şey değişmedi.',
  );
  String get busyReading => _t('Reading the file…', 'Dosya okunuyor…');
  String get busyChecking =>
      _t('Checking the backup…', 'Yedek kontrol ediliyor…');
  String get busyRestoring => _t('Restoring…', 'Geri yükleniyor…');
  String get busyWorking => _t('Working…', 'Çalışıyor…');
  String restorePreview(
    String name,
    int records,
    int profiles,
    String made,
    String version,
  ) => _t(
    'File: $name\nMade $made by Human OS $version.\nIt holds $records records and $profiles profiles. Its content is whole and not damaged; its version and records were checked.',
    'Dosya: $name\nOluşturma: $made, Human OS $version.\n$records kayıt ve $profiles profil içeriyor. İçeriği eksiksiz ve bozulmamış; sürümü ve kayıtları kontrol edildi.',
  );
  String get restoreKeepsCurrent => _t(
    'Nothing changes until you choose Restore. The data here now is kept, not deleted, and a restore is refused while it holds any records.',
    'Geri yükle\'yi seçene kadar hiçbir şey değişmez. Şu anki veriler saklanır, silinmez; içlerinde kayıt varken geri yükleme reddedilir.',
  );
  String restoredInBrowser(int n, String? keptAt) =>
      _t(
        'Restored $n records into this browser. Reload the page to use them.',
        '$n kayıt bu tarayıcıya geri yüklendi. Kullanmak için sayfayı yenile.',
      ) +
      (keptAt == null
          ? ''
          : _t(
              ' The data that was here before held no records; it is kept in this browser\'s storage as "$keptAt", not deleted.',
              ' Daha önce burada olan veriler kayıt içermiyordu; bu tarayıcının deposunda "$keptAt" olarak saklandı, silinmedi.',
            ));
  String restoredInSession(int n) => _t(
    'Restored $n records into this tab. Nothing is saved in this browser build: they are gone when you close or reload the tab, which is also the way back to an empty session.',
    '$n kayıt bu sekmeye geri yüklendi. Bu tarayıcı sürümünde hiçbir şey kaydedilmez: sekmeyi kapatınca ya da yenileyince giderler; boş bir oturuma dönmenin yolu da budur.',
  );
  String get restartToUseBrowser => _t(
    'A restore ran in this tab: reload the page before going on. Saving, backups and exports are paused until then.',
    'Bu sekmede bir geri yükleme çalıştı: devam etmeden önce sayfayı yenile. O zamana kadar kaydetme, yedekleme ve dışa aktarma duraklatıldı.',
  );

  /// After a restore ran in the browser, finished or not: the only way on.
  String get reloadToGoOn => _t(
    'Reload the page to go on. Saving, backups and exports are paused until then.',
    'Devam etmek için sayfayı yenile. O zamana kadar kaydetme, yedekleme ve dışa aktarma duraklatıldı.',
  );
  String get reloadPage => _t('Reload the page', 'Sayfayı yenile');

  /// A restore in the browser that failed after this session stopped
  /// writing (R018): browser storage, not files, and a reload, not a
  /// restart. Null for any other code. [importing]: the records of a
  /// development build were being brought in, not a backup restored (U040).
  String? browserRestoreFailed(
    String code,
    String? detail, {
    bool importing = false,
  }) => switch (code) {
    'RESTORE_NOT_SWITCHED' when detail == 'VAULT_CHANGED' => _t(
      '${importing ? 'The records were not brought in: a record was saved while they were' : 'The restore was not finished: a record was saved while it was'} being prepared, and Human OS never replaces it. Nothing was changed in this browser\'s storage. Reload the page to go on; saving is paused until then.',
      '${importing ? 'Kayıtlar getirilmedi' : 'Geri yükleme tamamlanmadı'}: hazırlanırken bir kayıt kaydedildi ve Human OS onun üzerine asla yazmaz. Bu tarayıcının deposunda hiçbir şey değişmedi. Devam etmek için sayfayı yenile; o zamana kadar kaydetme duraklatıldı.',
    ),
    'RESTORE_NOT_SWITCHED' => _t(
      '${importing ? 'The records could not be brought in' : 'The restore could not be finished'}: this browser\'s storage refused the write (it may be full). Nothing was changed in it. Reload the page to go on; saving is paused until then.',
      '${importing ? 'Kayıtlar getirilemedi' : 'Geri yükleme tamamlanamadı'}: bu tarayıcının deposu yazmayı reddetti (dolu olabilir). Depoda hiçbir şey değişmedi. Devam etmek için sayfayı yenile; o zamana kadar kaydetme duraklatıldı.',
    ),
    'RESTORE_SWITCH_FAILED' when detail == null || detail.isEmpty => _t(
      '${importing ? 'The records could not be brought in' : 'The restore could not be finished'}: this browser\'s storage refused the ${importing ? 'updated' : 'restored'} copy (it may be full). The data that was here before is back in place. Reload the page before saving anything.',
      '${importing ? 'Kayıtlar getirilemedi' : 'Geri yükleme tamamlanamadı'}: bu tarayıcının deposu ${importing ? 'güncellenen' : 'geri yüklenen'} kopyayı kabul etmedi (dolu olabilir). Daha önce burada olan veriler yerinde. Bir şey kaydetmeden önce sayfayı yenile.',
    ),
    'RESTORE_SWITCH_FAILED' => _t(
      '${importing ? 'The records could not be brought in' : 'The restore could not be finished'}: this browser\'s storage refused the ${importing ? 'updated' : 'restored'} copy (it may be full). The data that was here before is kept in this browser\'s storage as "$detail". Nothing was deleted. Reload the page before saving anything.',
      '${importing ? 'Kayıtlar getirilemedi' : 'Geri yükleme tamamlanamadı'}: bu tarayıcının deposu ${importing ? 'güncellenen' : 'geri yüklenen'} kopyayı kabul etmedi (dolu olabilir). Daha önce burada olan veriler bu tarayıcının deposunda "$detail" olarak saklanıyor. Hiçbir şey silinmedi. Bir şey kaydetmeden önce sayfayı yenile.',
    ),
    _ => null,
  };

  /// [bytes] in MB with one decimal, in the language's decimal mark.
  String megabytes(int bytes) {
    final mb = (bytes / (1024 * 1024)).toStringAsFixed(1);
    final shown = mb.endsWith('.0') ? mb.substring(0, mb.length - 2) : mb;
    return '${_t(shown, shown.replaceAll('.', ','))} MB';
  }

  String get tryAnotherFile => _t(
    'You can choose another file to try again.',
    'Yeniden denemek için başka bir dosya seçebilirsin.',
  );
  String backupChecked(int records, int profiles, String made) => _t(
    'Checked: $records records and $profiles profiles; the backup\'s content is whole and not damaged. Made $made.',
    'Kontrol edildi: $records kayıt ve $profiles profil; yedeğin içeriği eksiksiz ve bozulmamış. Oluşturma: $made.',
  );
  String backupCheckedEncrypted(int records, String made) => _t(
    'Checked: the backup\'s content is whole and not damaged; encrypted; $records records according to its description. What it holds is verified when you restore it with its passphrase or recovery key. Made $made.',
    'Kontrol edildi: yedeğin içeriği eksiksiz ve bozulmamış; şifreli; tanımına göre $records kayıt. İçinde ne olduğu, yedek parolası ya da kurtarma anahtarıyla geri yüklenirken doğrulanır. Oluşturma: $made.',
  );
  String get openBackupTitle => _t('Open this backup', 'Bu yedeği aç');
  String get openBackupExplain => _t(
    'Enter the passphrase of the vault this backup was made from, as it was then, or that vault\'s recovery key. A vault created later has other keys. The backup is opened and checked in memory before anything is written.',
    'Bu yedeğin alındığı kasanın o zamanki parolasını ya da o kasanın kurtarma anahtarını gir. Sonradan oluşturulan bir kasanın anahtarları farklıdır. Yedek, hiçbir şey yazılmadan önce bellekte açılır ve kontrol edilir.',
  );
  String dataFileFailed(String code) => code == 'KEY_SLOTS_CHANGED'
      // S008: a backup or an import read line 1 again and this session's
      // key does not prove it.
      ? _t(
          'That did not work: the list of keys at the start of the vault file was changed outside Human OS while it was open. Nothing was changed. $keySlotsChangedWayOn\n${technicalDetail(code)}',
          'Bu işlem yapılamadı: kasa açıkken dosyasının başındaki anahtar listesi Human OS dışında değiştirilmiş. Hiçbir şey değişmedi. $keySlotsChangedWayOn\n${technicalDetail(code)}',
        )
      : _t(
          'That did not work. Nothing was changed.\n${technicalDetail(code)}',
          'Bu işlem yapılamadı. Hiçbir şey değişmedi.\n${technicalDetail(code)}',
        );
  String get useRecoveryKeyInstead => _t(
    'Use the recovery key instead',
    'Bunun yerine kurtarma anahtarını kullan',
  );
  String restoredEncrypted(int n, String? keptAt) =>
      _t(
        'Restored $n records. Close and reopen Human OS, then unlock it with the backup\'s passphrase or recovery key.',
        '$n kayıt geri yüklendi. Uygulamayı kapatıp yeniden aç, sonra yedeğin parolası ya da kurtarma anahtarıyla kilidini aç.',
      ) +
      (keptAt == null
          ? ''
          : _t(
              ' The previous vault file was kept at $keptAt.',
              ' Önceki kasa dosyası şurada saklandı: $keptAt.',
            ));
  String get restartToUse => _t(
    'A restore ran in this session: close and reopen Human OS before going on. Saving, backups and exports are paused until then.',
    'Bu oturumda bir geri yükleme çalıştı: devam etmeden önce uygulamayı kapatıp yeniden aç. O zamana kadar kaydetme, yedekleme ve dışa aktarma duraklatıldı.',
  );
  String get restoreTitle =>
      _t('Restore this backup?', 'Bu yedek geri yüklensin mi?');
  String get restoreExplain => _t(
    'The backup is checked again, written beside your data, read back and only then used. The current data file is kept, not deleted. A restore never replaces records: it is refused while this device holds any.',
    'Yedek yeniden kontrol edilir, verilerinin yanına yazılır, geri okunur ve ancak ondan sonra kullanılır. Mevcut veri dosyası saklanır, silinmez. Geri yükleme kayıtların yerine geçmez: bu cihazda kayıt varken reddedilir.',
  );
  String restored(int n, String? keptAt) =>
      _t(
        'Restored $n records. Close and reopen Human OS to use them.',
        '$n kayıt geri yüklendi. Kullanmak için uygulamayı kapatıp yeniden aç.',
      ) +
      (keptAt == null
          ? ''
          : _t(
              ' The previous data file was kept at $keptAt.',
              ' Önceki veri dosyası şurada saklandı: $keptAt.',
            ));

  /// [importing]: the records of a development build were being brought
  /// in, not a backup restored; the words name that (U040).
  String backupError(
    String code, [
    String? detail,
    bool importing = false,
  ]) => switch (code) {
    'DIGEST_MISMATCH' => _t(
      'This backup is damaged: part of the file is missing or was changed after it was made. Nothing was changed.',
      'Bu yedek bozuk: dosyanın bir kısmı eksik ya da yedek alındıktan sonra değiştirilmiş. Hiçbir şey değişmedi.',
    ),
    'BACKUP_NEWER' => _t(
      'This backup was made by a newer Human OS. Update the app to use it.',
      'Bu yedek daha yeni bir Human OS ile yapılmış. Kullanmak için uygulamayı güncelle.',
    ),
    'BACKUP_ENCRYPTED_UNSUPPORTED' => _t(
      'This backup uses an encryption this version cannot open. Nothing was changed.',
      'Bu yedek, bu sürümün açamadığı bir şifreleme kullanıyor. Hiçbir şey değişmedi.',
    ),
    'BACKUP_KEY_NEEDED' => _t(
      'This encrypted backup needs its passphrase or recovery key.',
      'Bu şifreli yedeği açmak için parolası ya da kurtarma anahtarı gerekiyor.',
    ),
    'BACKUP_KEY_WRONG' => _t(
      'This passphrase or recovery key does not open the backup. Nothing was changed.',
      'Bu parola ya da kurtarma anahtarı yedeği açmıyor. Hiçbir şey değişmedi.',
    ),
    // S007, G-39.
    'BACKUP_KEY_SLOTS_CHANGED' => _t(
      'This backup is not restored: the list of keys at its start was changed outside Human OS, so it could put back a key that was replaced. Nothing was changed. Another backup of this vault can still be restored.',
      'Bu yedek geri yüklenmedi: başındaki anahtar listesi Human OS dışında değiştirilmiş; yerine yenisi konmuş bir anahtarı geri getirebilir. Hiçbir şey değişmedi. Bu kasanın başka bir yedeği yine de geri yüklenebilir.',
    ),
    'BACKUP_KIND_MISMATCH' => _t(
      'This backup and this vault are not the same kind (encrypted or not), so it cannot be restored here. Nothing was changed.',
      'Bu yedek ile bu kasa aynı türde değil (şifreli ya da değil); bu yüzden burada geri yüklenemez. Hiçbir şey değişmedi.',
    ),
    'RESTORE_TARGET_NEWER' => _t(
      'The data on this device was written by a newer Human OS. Restoring would hide it, so it was not done.',
      'Bu cihazdaki veriler daha yeni bir Human OS ile yazılmış. Geri yükleme onları gizleyeceği için yapılmadı.',
    ),
    'RESTORE_TARGET_HAS_RECORDS' => _t(
      'This device already holds records. Restoring would replace them, so it was not done.',
      'Bu cihazda zaten kayıt var. Geri yükleme onların yerine geçeceği için yapılmadı.',
    ),
    'BACKUP_ENCRYPTED_BROWSER' => _t(
      'This backup is encrypted. The browser cannot open encrypted backups yet; restore it in the Human OS desktop or phone app. Nothing was changed.',
      'Bu yedek şifreli. Tarayıcı şifreli yedekleri henüz açamıyor; onu Human OS masaüstü ya da telefon uygulamasında geri yükle. Hiçbir şey değişmedi.',
    ),
    'BACKUP_TOO_LARGE' => _t(
      'This file is larger than any Human OS backup, so it was not read. Nothing was changed.',
      'Bu dosya herhangi bir Human OS yedeğinden büyük; bu yüzden okunmadı. Hiçbir şey değişmedi.',
    ),
    'BACKUP_TOO_LARGE_BROWSER' => _t(
      'This backup is larger than this browser can keep (${megabytes(int.tryParse(detail ?? '') ?? 0)}; the limit here is ${megabytes(maxBrowserBackupBytes)}), so it was not read. Restore it in the desktop app. Nothing was changed.',
      'Bu yedek, bu tarayıcının saklayabileceğinden büyük (${megabytes(int.tryParse(detail ?? '') ?? 0)}; buradaki sınır ${megabytes(maxBrowserBackupBytes)}); bu yüzden okunmadı. Onu masaüstü uygulamasında geri yükle. Hiçbir şey değişmedi.',
    ),
    'VAULT_INCOMPATIBLE'
        when detail == 'RECORD_SCHEMA_NEWER' || detail == 'VAULT_NEWER' =>
      _t(
        'This backup holds data from a newer Human OS. Update the app to restore it. Nothing was changed.',
        'Bu yedekte uygulamanın daha yeni bir sürümüne ait veriler var. Geri yüklemek için uygulamayı güncelle. Hiçbir şey değişmedi.',
      ),
    'VAULT_INCOMPATIBLE' => _t(
      'The data in this backup cannot be read by this version (${detail ?? '?'}). Nothing was changed.',
      'Bu yedekteki veriler bu sürümle okunamıyor (${detail ?? '?'}). Hiçbir şey değişmedi.',
    ),
    'COUNT_MISMATCH' || 'VAULT_ID_MISMATCH' => _t(
      'This backup does not match its own description. Nothing was changed.',
      'Bu yedek kendi tanımıyla uyuşmuyor. Hiçbir şey değişmedi.',
    ),
    'RESTORE_NOT_SWITCHED' when detail == 'VAULT_CHANGED' && importing => _t(
      'The records were not brought in: a record was saved while they were being prepared, and Human OS never replaces it. Nothing was changed on disk. Saving stays paused until Human OS restarts.',
      'Kayıtlar getirilmedi: hazırlanırken bir kayıt kaydedildi ve Human OS onun üzerine asla yazmaz. Diskte hiçbir şey değişmedi. Human OS yeniden başlayana kadar kaydetme duraklatıldı.',
    ),
    'RESTORE_NOT_SWITCHED' when detail == 'VAULT_CHANGED' => _t(
      'The restore was not finished: a record was saved while it was being prepared, and Human OS never replaces it. Nothing was changed on disk. Saving stays paused until Human OS restarts. A backup can be restored only into a vault that holds no records, and this vault now holds one.',
      'Geri yükleme tamamlanmadı: hazırlanırken bir kayıt kaydedildi ve Human OS onun üzerine asla yazmaz. Diskte hiçbir şey değişmedi. Human OS yeniden başlayana kadar kaydetme duraklatıldı. Bir yedek yalnız kayıt olmayan bir kasaya geri yüklenebilir; bu kasada artık bir kayıt var.',
    ),
    'RESTORE_NOT_SWITCHED' => _t(
      '${importing ? 'The records could not be brought in' : 'The restore could not be finished'}: the data files could not be moved (another program may be using them). Nothing was changed on disk. Saving stays paused until Human OS restarts.',
      '${importing ? 'Kayıtlar getirilemedi' : 'Geri yükleme tamamlanamadı'}: veri dosyaları taşınamadı (başka bir program kullanıyor olabilir). Diskte hiçbir şey değişmedi. Human OS yeniden başlayana kadar kaydetme duraklatıldı.',
    ),
    'RESTORE_SWITCH_FAILED' when detail == null || detail.isEmpty => _t(
      '${importing ? 'The records could not be brought in: the updated data file' : 'The restore could not be finished: the restored copy'} could not be moved into place. The previous data file is back where it was. Restart Human OS before saving anything.',
      '${importing ? 'Kayıtlar getirilemedi: güncellenen veri dosyası' : 'Geri yükleme tamamlanamadı: geri yüklenen kopya'} yerine taşınamadı. Önceki veri dosyası eski yerinde. Bir şey kaydetmeden önce uygulamayı yeniden başlat.',
    ),
    'RESTORE_SWITCH_FAILED' => _t(
      '${importing ? 'The records could not be brought in: the updated data file' : 'The restore could not be finished: the restored copy'} could not be moved into place, and the previous data file is now at $detail. Nothing was deleted. Restart Human OS before saving anything.',
      '${importing ? 'Kayıtlar getirilemedi: güncellenen veri dosyası' : 'Geri yükleme tamamlanamadı: geri yüklenen kopya'} yerine taşınamadı; önceki veri dosyası şimdi şurada: $detail. Hiçbir şey silinmedi. Bir şey kaydetmeden önce uygulamayı yeniden başlat.',
    ),
    'RESTORE_VERIFY_FAILED' when importing => _t(
      'The records could not be brought in: the updated data file did not read back identically. Nothing was changed.',
      'Kayıtlar getirilemedi: güncellenen veri dosyası aynı şekilde geri okunamadı. Hiçbir şey değişmedi.',
    ),
    'RESTORE_VERIFY_FAILED' => _t(
      'The restored copy did not read back identically. Nothing was changed.',
      'Geri yüklenen kopya aynı şekilde geri okunamadı. Hiçbir şey değişmedi.',
    ),
    _ => _t(
      'This file is not a readable Human OS backup. Nothing was changed.',
      'Bu dosya okunabilir bir Human OS yedeği değil. Hiçbir şey değişmedi.',
    ),
  };

  // The vault gate (F006): create, unlock, recover; key lost; unreadable.
  String get gateCreateTitle =>
      _t('Protect your health data', 'Sağlık verilerini koru');
  String get gateCreateBody => _t(
    'Human OS keeps your records in an encrypted vault on this device. Choose a passphrase: it is needed every time the app starts, and nobody can reset it for you.',
    'Human OS kayıtlarını bu cihazda şifreli bir kasada tutar. Bir parola seç: uygulama her açıldığında gerekir ve kimse onu senin yerine sıfırlayamaz.',
  );
  String get passphrase => _t('Passphrase', 'Parola');
  String get passphraseRepeat =>
      _t('Repeat the passphrase', 'Parolayı tekrar yaz');
  String passphraseHint(int n) => _t(
    'At least $n characters. A few unrelated words are easy to remember and hard to guess.',
    'En az $n karakter. Birbiriyle ilgisiz birkaç sözcük hem kolay hatırlanır hem zor tahmin edilir.',
  );
  String passphraseTooShort(int n) =>
      _t('Use at least $n characters.', 'En az $n karakter kullan.');
  String get passphrasesDiffer =>
      _t('The two passphrases differ.', 'İki parola birbirini tutmuyor.');
  String get showPassphrase => _t('Show passphrase', 'Parolayı göster');
  String get gateContinue => _t('Continue', 'Devam');
  String get gateBack => _t('Back', 'Geri');
  String get gateMemoryOnly => _t(
    'Not now: use it without saving anything',
    'Şimdi değil: hiçbir şey kaydetmeden kullan',
  );
  String get recoveryKeyTitle => _t('Your recovery key', 'Kurtarma anahtarın');
  String get recoveryKeyBody => _t(
    'If you forget the passphrase, this key is the only other way into the vault. Write it down and keep it somewhere safe, away from this device. It is shown only now. Anyone who has it can open your vault.',
    'Parolayı unutursan kasaya girmenin tek diğer yolu bu anahtardır. Bir yere yaz ve bu cihazdan uzakta, güvenli bir yerde sakla. Yalnız şimdi gösteriliyor. Ona sahip olan herkes kasanı açabilir.',
  );
  // Recovery key confirmation (G-38, D-046).
  String get recoveryKeyWrittenContinue =>
      _t('I wrote it down, check it', 'Yazdım, kontrol et');
  String get confirmKeyTitle =>
      _t('Check the recovery key', 'Kurtarma anahtarını kontrol et');
  String confirmKeyBody(int a, int b) => _t(
    'Type groups $a and $b of the key, from where you wrote it down. Groups are counted from the left, 1 to 8. Pasting from a password manager is fine.',
    'Anahtarın $a. ve $b. gruplarını, yazdığın yerden bakarak gir. Gruplar soldan 1’den 8’e sayılır. Bir parola yöneticisinden yapıştırmak da olur.',
  );
  String confirmGroupLabel(int n) => _t('Group $n', '$n. grup');
  String get confirmGroupHint =>
      _t('4 characters, like K7QM', '4 karakter, örneğin K7QM');
  String confirmGroupEmpty(int n) => _t('Type group $n.', '$n. grubu yaz.');
  String confirmGroupWrong(int n) => _t(
    'This is not group $n of the key shown. Check what you wrote, or show the key again.',
    'Bu, gösterilen anahtarın $n. grubu değil. Yazdığını kontrol et ya da anahtarı yeniden göster.',
  );
  String get confirmKeySummary => _t(
    'A group does not match. Try again; there is no limit on tries.',
    'Bir grup uyuşmuyor. Yeniden dene; deneme sınırı yok.',
  );
  String get showKeyAgain =>
      _t('Show the key again', 'Anahtarı yeniden göster');

  // The app lock (G-36, D-046).
  String get lockTitle =>
      _t('Lock after inactivity', 'Kullanılmayınca kilitle');
  String get lockOff => _t('Off', 'Kapalı');
  String lockMinutes(int n) => _t('$n min', '$n dk');
  String lockMinutesSpoken(int n) =>
      _t(n == 1 ? 'after 1 minute' : 'after $n minutes', '$n dakika sonra');
  String get lockHidden =>
      _t('Lock when the app is hidden', 'Uygulama gizlenince kilitle');
  String get lockHiddenNote => _t(
    'When you switch to another app, minimise the window or the screen turns off.',
    'Başka bir uygulamaya geçince, pencereyi küçültünce ya da ekran kapanınca.',
  );
  String get lockExplain => _t(
    'When it locks, the key is dropped from memory and the vault opens again only with your passphrase or recovery key. Every saved record is kept; text you have not saved is cleared. A notice appears 30 seconds before. Any tap, click, scroll or key press keeps the app open, and so do typing in a field (an on-screen keyboard too), moving between fields and a screen reader’s gestures. Lock-when-hidden waits 2 seconds and does not lock while a system file chooser or save dialog is open.',
    'Kilitlenince anahtar bellekten silinir; kasa yalnız parolan ya da kurtarma anahtarınla yeniden açılır. Kaydedilen her kayıt korunur; kaydetmediğin yazılar silinir. 30 saniye önce bir uyarı çıkar. Herhangi bir dokunuş, tıklama, kaydırma ya da tuş uygulamayı açık tutar; bir alana yazmak (ekran klavyesiyle de), alanlar arasında geçmek ve ekran okuyucu hareketleri de öyle. Gizlenince kilitleme 2 saniye bekler; sistemin dosya seçme ya da kaydetme penceresi açıkken kilitlemez.',
  );
  String get lockUnencrypted => _t(
    'Not available in this build: it saves without encryption (a development build), so there is no key to drop. The lock works in builds with an encrypted vault.',
    'Bu sürümde yok: kayıtlar şifresiz tutuluyor (geliştirme sürümü), bu yüzden bellekten silinecek bir anahtar yok. Kilit, şifreli kasası olan sürümlerde çalışır.',
  );
  String get lockNothingSaved => _t(
    'Not available in this session: nothing is kept in an encrypted vault, so there is nothing to lock. Closing the app clears this session.',
    'Bu oturumda yok: şifreli kasada hiçbir şey tutulmuyor, kilitlenecek bir şey yok. Uygulamayı kapatmak bu oturumu siler.',
  );
  String lockWarning(int seconds) => _t(
    'Locking in $seconds s. Tap the screen or press a key to stay open. Text you have not saved will be cleared.',
    '$seconds sn içinde kilitleniyor. Açık kalması için ekrana dokun ya da bir tuşa bas. Kaydetmediğin yazılar silinecek.',
  );
  String get lockWarningSpoken => _t(
    'Human OS locks in 30 seconds. Tap, click or press a key to stay open. Text you have not saved will be cleared.',
    'Human OS 30 saniye içinde kilitleniyor. Açık kalması için dokun, tıkla ya da bir tuşa bas. Kaydetmediğin yazılar silinecek.',
  );
  String get lockStayOpen => _t('Stay open', 'Açık kalsın');

  // Changing the passphrase while the vault is open (S001, G-33).
  String get changePassSection => _t('Passphrase and key', 'Parola ve anahtar');
  String get changePassTitle => _t('Change passphrase', 'Parolayı değiştir');
  String get changePassEntryHint => _t(
    'You need the passphrase you use now. Your recovery key stays the same.',
    'Şu an kullandığın parola gerekir. Kurtarma anahtarın aynı kalır.',
  );
  String get changePassIntro => _t(
    'Type the passphrase you use now, then the new one twice. Only the passphrase that opens this vault changes: your records stay as they are, and your recovery key keeps working.',
    'Şu an kullandığın parolayı, sonra yenisini iki kez yaz. Yalnız bu kasayı açan parola değişir: kayıtların olduğu gibi kalır, kurtarma anahtarın da çalışmaya devam eder.',
  );
  String get currentPassphrase => _t('Current passphrase', 'Şu anki parola');
  String get changePassButton => _t('Change passphrase', 'Parolayı değiştir');
  String get changePassCurrentEmpty =>
      _t('Type the passphrase you use now.', 'Şu an kullandığın parolayı yaz.');
  String get changePassWrongCurrent => _t(
    'This is not the passphrase that opens this vault now. Nothing was changed. Check it and try again.',
    'Bu, kasayı şu an açan parola değil. Hiçbir şey değişmedi. Kontrol edip tekrar dene.',
  );
  String get changePassNewDiffer => _t(
    'The two new passphrases are not the same. Type the new one again in both fields.',
    'İki yeni parola aynı değil. Yeni parolayı iki alana da yeniden yaz.',
  );
  String get changePassSame => _t(
    'The new passphrase is the same as the current one. Choose a different one.',
    'Yeni parola şu ankiyle aynı. Farklı bir parola seç.',
  );
  // S008 (S007 review F-2): reopening does not help when the list itself
  // lacks a key (it opens the same way again); rotating the key does.
  String changePassRefused(String code) => code == 'KEY_SLOTS_CHANGED'
      ? _t(
          'The passphrase cannot be changed: the list of keys at the start of the vault file is not the one Human OS keeps (a key was removed or changed outside Human OS). Nothing was changed.\nWhat helps: "$rotateKeyTitle" in Settings. It writes a new list with your passphrase and gives you a new recovery key. After that the passphrase can be changed.\nIf the key cannot be rotated either, close Human OS and open it again with your passphrase. If the passphrase no longer opens it, choose "$keySlotsUseRecovery".\n${technicalDetail(code)}',
          'Parola değiştirilemiyor: kasa dosyasının başındaki anahtar listesi Human OS\'un tuttuğu liste değil (bir anahtar Human OS dışında çıkarılmış ya da değiştirilmiş). Hiçbir şey değişmedi.\nİşe yarayan: Ayarlar\'daki "$rotateKeyTitle". Parolanla yeni bir liste yazar ve sana yeni bir kurtarma anahtarı verir. Ondan sonra parola değiştirilebilir.\nAnahtar da yenilenemezse Human OS\'u kapatıp parolanla yeniden aç. Parola artık açmazsa "$keySlotsUseRecovery" seçeneğini seç.\n${technicalDetail(code)}',
        )
      : _t(
          'The passphrase cannot be changed in this session. Nothing was changed.\n${technicalDetail(code)}',
          'Parola bu oturumda değiştirilemiyor. Hiçbir şey değişmedi.\n${technicalDetail(code)}',
        );
  String changePassFailed(String code) => _t(
    'The passphrase could not be changed. Your records were not touched. The vault opens with one of the two passphrases: try the one you used before first, then the new one.\n${technicalDetail(code)}',
    'Parola değiştirilemedi. Kayıtlarına dokunulmadı. Kasa iki paroladan biriyle açılır: önce eskisini, sonra yenisini dene.\n${technicalDetail(code)}',
  );
  // U052: while the new passphrase's key is derived (processor work, not
  // the disk), and while the change reads or writes the file.
  String get changePassPreparing => _t(
    'Preparing the new passphrase… This takes a moment.',
    'Yeni parola hazırlanıyor… Bu biraz sürer.',
  );
  String get changePassWorking =>
      _t('Changing the passphrase…', 'Parola değiştiriliyor…');
  String get changePassDoneTitle =>
      _t('Passphrase changed', 'Parola değiştirildi');
  String get changePassDoneBody => _t(
    'From now on this vault opens with the new passphrase. Your recovery key is the same as before.',
    'Bu kasa bundan sonra yeni parolayla açılır. Kurtarma anahtarın öncekiyle aynı.',
  );
  String get changePassOlderCopies => _t(
    'Copies and backups made before this change still open with the old passphrase. Changing the passphrase does not encrypt your records again with a new key (it is not a full re-encryption), and it does not change files saved earlier.',
    'Bu değişiklikten önce alınan kopyalar ve yedekler hâlâ eski parolayla açılır. Parolayı değiştirmek kayıtlarını yeni bir anahtarla baştan şifrelemez (tam bir yeniden şifreleme değildir) ve daha önce kaydedilen dosyaları değiştirmez.',
  );
  String get changePassDone => _t('Done', 'Tamam');

  // Rotating the data key while the vault is open (S005, G-33).
  String get rotateKeyTitle => _t('Rotate the key', 'Anahtarı yenile');
  String get rotateKeyEntryHint => _t(
    'Encrypts every record again with a new key and gives you a new recovery key. Backups and copies made before still open with the old passphrase and the old recovery key.',
    'Her kaydı yeni bir anahtarla yeniden şifreler ve sana yeni bir kurtarma anahtarı verir. Daha önce alınan yedekler ve kopyalar eski parola ve eski kurtarma anahtarıyla açılmaya devam eder.',
  );
  String get rotateKeyIntro => _t(
    'Every record in this vault is encrypted again with a new key. Your passphrase stays the same. You get a new recovery key, and the old one stops opening this vault. Backups and copies made before still open with the old passphrase and the old recovery key. Type the passphrase you use now to begin.',
    'Bu kasadaki her kayıt yeni bir anahtarla yeniden şifrelenir. Parolan aynı kalır. Yeni bir kurtarma anahtarı alırsın; eskisi bu kasayı artık açmaz. Daha önce alınan yedekler ve kopyalar eski parola ve eski kurtarma anahtarıyla açılmaya devam eder. Başlamak için şu an kullandığın parolayı yaz.',
  );
  String get rotateKeyChecking =>
      _t('Checking the passphrase…', 'Parola kontrol ediliyor…');
  String get rotateKeyNewTitle =>
      _t('Your new recovery key', 'Yeni kurtarma anahtarın');
  String get rotateKeyNewBody => _t(
    'Once the key is rotated, this is the only other way into the vault if you forget the passphrase. Write it down and keep it somewhere safe, away from this device. It is shown only now. Anyone who has it can open your vault. Keep your old recovery key too: backups made before still need it.',
    'Anahtar yenilendikten sonra, parolayı unutursan kasaya girmenin tek diğer yolu budur. Bir yere yaz ve bu cihazdan uzakta, güvenli bir yerde sakla. Yalnız şimdi gösteriliyor. Ona sahip olan herkes kasanı açabilir. Eski kurtarma anahtarını da sakla: daha önce alınan yedekler hâlâ ona ihtiyaç duyar.',
  );
  String get rotateKeyButton => _t('Rotate the key', 'Anahtarı yenile');
  String get rotateKeyPreparing => _t(
    'Preparing the new key… This takes a moment.',
    'Yeni anahtar hazırlanıyor… Bu biraz sürer.',
  );
  String get rotateKeyWorking =>
      _t('Encrypting every record again…', 'Her kayıt yeniden şifreleniyor…');
  String rotateKeyRefused(String code) => switch (code) {
    'VAULT_NOT_WHOLE' => _t(
      'Some entries of this vault cannot be read, so they cannot be encrypted again without being lost. Nothing was changed. Your records, the passphrase and the old recovery key stay as they are.\n${technicalDetail(code)}',
      'Bu kasadaki bazı girdiler okunamıyor; kaybolmadan yeniden şifrelenemezler. Hiçbir şey değişmedi. Kayıtların, parolan ve eski kurtarma anahtarın olduğu gibi kalır.\n${technicalDetail(code)}',
    ),
    'KEY_ROTATION_RUNNING' => _t(
      'The key is already being rotated. Wait until it ends.\n${technicalDetail(code)}',
      'Anahtar zaten yenileniyor. Bitmesini bekle.\n${technicalDetail(code)}',
    ),
    // S007, G-39.
    'KEY_SLOTS_CHANGED' => _t(
      'The key cannot be rotated: the list of keys at the start of the vault file was changed outside Human OS while it was open. Nothing was changed. $keySlotsChangedWayOn\n${technicalDetail(code)}',
      'Anahtar yenilenemiyor: kasa açıkken dosyasının başındaki anahtar listesi Human OS dışında değiştirilmiş. Hiçbir şey değişmedi. $keySlotsChangedWayOn\n${technicalDetail(code)}',
    ),
    // S007, S006 review F-2: a display setting's save did not end in time.
    'PREFERENCES_NOT_RESPONDING' => _t(
      'The key was not rotated: a display setting is still being saved and the disk has not answered. Nothing was changed: the old recovery key still opens this vault. Try again in a moment.\n${technicalDetail(code)}',
      'Anahtar yenilenmedi: bir görünüm ayarı hâlâ kaydediliyor ve disk yanıt vermedi. Hiçbir şey değişmedi: eski kurtarma anahtarın bu kasayı hâlâ açar. Biraz sonra tekrar dene.\n${technicalDetail(code)}',
    ),
    _ => _t(
      'The key cannot be rotated in this session. Nothing was changed: the old recovery key still opens this vault.\n${technicalDetail(code)}',
      'Anahtar bu oturumda yenilenemiyor. Hiçbir şey değişmedi: eski kurtarma anahtarın bu kasayı hâlâ açar.\n${technicalDetail(code)}',
    ),
  };
  String rotateKeyFailed(String code) => _t(
    'It is not known whether the key was rotated. No record was lost, and your passphrase opens the vault either way. If the new recovery key does not open it, the old one does: keep both.\n${technicalDetail(code)}',
    'Anahtarın yenilenip yenilenmediği bilinmiyor. Hiçbir kayıt kaybolmadı; kasa her iki durumda da parolanla açılır. Yeni kurtarma anahtarı açmazsa eskisi açar: ikisini de sakla.\n${technicalDetail(code)}',
  );
  String get rotateKeyDoneTitle => _t('Key rotated', 'Anahtar yenilendi');
  String get rotateKeyDoneBody => _t(
    'Every record is now encrypted with the new key. The vault opens with the same passphrase and with the new recovery key; the old recovery key no longer opens it.',
    'Her kayıt artık yeni anahtarla şifreli. Kasa aynı parolayla ve yeni kurtarma anahtarıyla açılır; eski kurtarma anahtarı artık açmaz.',
  );
  String get rotateKeyOlderCopies => _t(
    'Backups and copies made before still open with the old passphrase and the old recovery key. Rotating the key does not change files saved earlier.',
    'Daha önce alınan yedekler ve kopyalar hâlâ eski parola ve eski kurtarma anahtarıyla açılır. Anahtarı yenilemek daha önce kaydedilen dosyaları değiştirmez.',
  );
  String get appLockedNotice => _t(
    'Human OS locked itself. Every saved record is kept; text you had not saved was cleared.',
    'Human OS kendini kilitledi. Kaydedilen her kayıt korunuyor; kaydetmediğin yazılar silindi.',
  );

  String get createVault =>
      _t('Create the encrypted vault', 'Şifreli kasayı oluştur');
  String get derivingKey => _t(
    'Working on the key. This takes a moment.',
    'Anahtar hazırlanıyor. Bu biraz sürer.',
  );
  String get unlockTitle => _t('Unlock your vault', 'Kasanın kilidini aç');
  String get unlockBody => _t(
    'Enter the passphrase of the encrypted vault on this device.',
    'Bu cihazdaki şifreli kasanın parolasını gir.',
  );
  String get unlock => _t('Unlock', 'Kilidi aç');
  String get wrongPassphrase => _t(
    'This passphrase did not open the vault. Check it and try again, or use the recovery key.',
    'Bu parola kasayı açmadı. Kontrol edip tekrar dene ya da kurtarma anahtarını kullan.',
  );
  String get useRecoveryKey => _t(
    'Forgot the passphrase? Use the recovery key',
    'Parolayı mı unuttun? Kurtarma anahtarını kullan',
  );
  String get recoverTitle =>
      _t('Recover with the recovery key', 'Kurtarma anahtarıyla kurtar');
  String get recoverBody => _t(
    'Enter the recovery key you wrote down when the vault was created, and choose a new passphrase. The old passphrase will no longer open this vault.',
    'Kasa oluşturulurken yazdığın kurtarma anahtarını gir ve yeni bir parola seç. Eski parola artık bu kasayı açmayacak.',
  );
  String get recoveryKeyLabel => _t('Recovery key', 'Kurtarma anahtarı');
  String get newPassphrase => _t('New passphrase', 'Yeni parola');
  String get newPassphraseRepeat =>
      _t('Repeat the new passphrase', 'Yeni parolayı tekrar yaz');
  String get recoverButton =>
      _t('Open and set the new passphrase', 'Aç ve yeni parolayı kaydet');

  // S007, G-39: line 1's key slots are not proven as a set.
  String get keySlotsChangedBody => _t(
    'The list of keys at the start of this vault was changed outside Human OS: a key was removed, put back from an older copy, or edited. So that a passphrase that was replaced cannot open it again, the vault is not opened with this list. The file was not changed. If you have the recovery key, use it: Human OS can then rebuild the list.',
    'Bu kasanın başındaki anahtar listesi Human OS dışında değiştirilmiş: bir anahtar çıkarılmış, eski bir kopyadan geri konmuş ya da düzenlenmiş. Yerine yenisi konmuş bir parola kasayı yeniden açamasın diye kasa bu listeyle açılmıyor. Dosya değiştirilmedi. Kurtarma anahtarın varsa onu kullan: Human OS listeyi o zaman yeniden kurabilir.',
  );
  String get keySlotsUseRecovery =>
      _t('Use the recovery key', 'Kurtarma anahtarını kullan');
  // S008 (S007 review F-2): the way on after KEY_SLOTS_CHANGED in an open
  // session (a save, a rotation, a backup). Reopening leads to the gate,
  // which refuses a list it cannot prove and offers the recovery key.
  String get keySlotsChangedWayOn => _t(
    'Close Human OS and open it again with your passphrase. If the passphrase no longer opens it, choose "$keySlotsUseRecovery": Human OS explains why and can rebuild the list.',
    'Human OS\'u kapatıp parolanla yeniden aç. Parola artık açmazsa "$keySlotsUseRecovery" seçeneğini seç: Human OS nedenini açıklar ve listeyi yeniden kurabilir.',
  );
  String get keySlotsRebuildExplain => _t(
    'Your recovery key opens this vault, but the list of keys at its start was changed outside Human OS: a key was removed, put back from an older copy, or edited. Nothing has been changed yet. If you go on, Human OS rebuilds the list: afterwards only the new passphrase you typed and this recovery key open the vault, and every other key on the list stops opening it.',
    'Kurtarma anahtarın bu kasayı açıyor, ama başındaki anahtar listesi Human OS dışında değiştirilmiş: bir anahtar çıkarılmış, eski bir kopyadan geri konmuş ya da düzenlenmiş. Henüz hiçbir şey değiştirilmedi. Devam edersen Human OS listeyi yeniden kurar: bundan sonra kasayı yalnız yazdığın yeni parola ve bu kurtarma anahtarı açar; listedeki başka her anahtar artık açmaz.',
  );
  String get keySlotsRebuildButton => _t(
    'Rebuild the key list and open',
    'Anahtar listesini yeniden kur ve aç',
  );
  String get wrongRecoveryKey => _t(
    'This recovery key did not open the vault.',
    'Bu kurtarma anahtarı kasayı açmadı.',
  );
  String get recoveryKeyFormat => _t(
    'A recovery key has 32 letters and digits (A–Z and 2–7), written in groups of four.',
    'Bir kurtarma anahtarında 32 harf ve rakam (A–Z ve 2–7) vardır; dörderli gruplar hâlinde yazılır.',
  );
  // S009 (S008 review F-4): a recovery found no recovery slot on line 1
  // (removed outside Human OS, or never there). A key-slot state, never
  // "damaged": the passphrase is the way on; when it is refused too, only
  // a backup helps.
  String get noRecoveryKeyTitle =>
      _t('This copy has no recovery key', 'Bu kopyada kurtarma anahtarı yok');
  String get noRecoveryKeyBody => _t(
    'This copy of the vault no longer has a recovery key: the list of keys at its start holds none, so no recovery key can open it. This is about that list, not about your records, and nothing was changed. Unlock it with your passphrase instead. If the passphrase does not open it either, your data cannot be opened from this copy: a backup you made earlier can bring it back, with that backup\'s passphrase or recovery key.',
    'Kasanın bu kopyasında artık kurtarma anahtarı yok: başındaki anahtar listesinde hiç yok, bu yüzden onu hiçbir kurtarma anahtarı açamaz. Bu durum kayıtlarınla değil o listeyle ilgili ve hiçbir şey değiştirilmedi. Bunun yerine parolanla kilidini aç. Parola da açmazsa verilerin bu kopyadan açılamaz: daha önce aldığın bir yedek, o yedeğin parolası ya da kurtarma anahtarıyla onları geri getirebilir.',
  );
  String get unlockWithPassphrase =>
      _t('Unlock with the passphrase', 'Parolayla kilidi aç');
  String get noKeyOpensTitle =>
      _t('This copy cannot be opened', 'Bu kopya açılamıyor');
  String get noKeyOpensBody => _t(
    'This copy of the vault no longer has a recovery key, and its passphrase cannot open it either: the list of keys at its start was changed outside Human OS. So your data cannot be opened from this copy, not by you and not by Human OS. This is about that list, not about your records, and nothing was changed. If you have a backup made earlier, start a new vault (this copy is kept, not deleted) and restore the backup under "$yourData": it opens with that backup\'s passphrase or recovery key.',
    'Kasanın bu kopyasında artık kurtarma anahtarı yok ve parolası da onu açamıyor: başındaki anahtar listesi Human OS dışında değiştirilmiş. Bu yüzden verilerin bu kopyadan açılamaz; ne sen ne de Human OS açabilir. Bu durum kayıtlarınla değil o listeyle ilgili ve hiçbir şey değiştirilmedi. Daha önce aldığın bir yedek varsa yeni bir kasa başlat (bu kopya silinmez, saklanır) ve yedeği "$yourData" bölümünden geri yükle: o yedeğin parolası ya da kurtarma anahtarıyla açılır.',
  );
  String get wrongPassphraseNoRecovery => _t(
    'This passphrase did not open the vault. Check it and try again. This copy has no recovery key, so if the passphrase is lost, only a backup made earlier can bring your data back.',
    'Bu parola kasayı açmadı. Kontrol edip tekrar dene. Bu kopyada kurtarma anahtarı yok; parola kaybolduysa verilerini yalnız daha önce aldığın bir yedek geri getirebilir.',
  );
  String get lostBoth => _t('I have lost both', 'İkisini de kaybettim');
  String get keyLostTitle => _t(
    'Without the passphrase or the recovery key',
    'Parola ya da kurtarma anahtarı olmadan',
  );
  String get keyLostBody => _t(
    'The vault on this device is encrypted. Without its passphrase or recovery key nobody can open it: not you, not Human OS, not its developers. Human OS will not open it, reset it or delete it. A backup helps only if you know that backup\'s passphrase or recovery key.',
    'Bu cihazdaki kasa şifreli. Parolası ya da kurtarma anahtarı olmadan onu kimse açamaz: ne sen, ne Human OS, ne de geliştiricileri. Human OS onu açmaz, sıfırlamaz, silmez. Bir yedek ancak o yedeğin parolasını ya da kurtarma anahtarını biliyorsan işe yarar.',
  );
  String get backToUnlock => _t('Back to unlock', 'Kilit açmaya dön');
  String get startNewVault => _t(
    'Keep the locked vault and start a new one',
    'Kilitli kasayı sakla ve yeni bir kasa başlat',
  );
  String get startNewTitle =>
      _t('Start a new vault?', 'Yeni bir kasa başlatılsın mı?');
  String get startNewBody => _t(
    'The current vault file is kept on this device under a new name. Nothing is deleted. A new, empty vault is created next.',
    'Mevcut kasa dosyası bu cihazda yeni bir adla saklanır. Hiçbir şey silinmez. Ardından yeni, boş bir kasa oluşturulur.',
  );
  String vaultKeptAt(String path) => _t(
    'The previous vault was kept as $path.',
    'Önceki kasa şu adla saklandı: $path.',
  );
  String get inUseTitle =>
      _t('Open in another window', 'Başka bir pencerede açık');
  String get inUseBody => _t(
    'Your data is already open in another Human OS window. Only one window can open it at a time. Close that window, then try again.',
    'Verilerin başka bir Human OS penceresinde zaten açık. Aynı anda yalnızca bir pencere açabilir. O pencereyi kapat, sonra tekrar dene.',
  );
  // S003: this app's own last save still waits for the disk after the app
  // lock, so the vault's lock is not given up yet.
  String get savePendingTitle => _t('Waiting for the disk', 'Disk bekleniyor');
  String get savePendingBody => _t(
    'Human OS is still waiting for the disk to finish your last save, so it cannot open your data again yet. Try again in a moment.',
    'Human OS son kaydının bitmesi için hâlâ diski bekliyor; bu yüzden verilerini henüz yeniden açamıyor. Biraz sonra tekrar dene.',
  );
  String get savePendingStill => _t(
    'The disk has still not answered. If this keeps happening, close Human OS or restart this computer or phone; your data stays as the disk kept it.',
    'Disk hâlâ yanıt vermedi. Bu sürerse Human OS\'u kapat ya da bu bilgisayarı veya telefonu yeniden başlat; verilerin diskin tuttuğu gibi kalır.',
  );
  // S003: shown above every page while a save waits for the disk.
  String get saveSlow => _t(
    'Still saving: the disk is slow to answer.',
    'Hâlâ kaydediliyor: disk geç yanıt veriyor.',
  );
  String saveStopped(int seconds) => _t(
    'Saving stopped: the disk did not answer within $seconds seconds. Your last entry may or may not be saved. Close Human OS and open it again to see what was kept.',
    'Kaydetme durdu: disk $seconds saniye içinde yanıt vermedi. Son kaydın kaydedilmiş de olabilir, kaydedilmemiş de. Neyin tutulduğunu görmek için Human OS\'u kapatıp yeniden aç.',
  );
  String get inUseStill => _t(
    'It is still open in another window. Close that window first. If you cannot find it, restart this computer or phone: that closes it, and your data stays as it is.',
    'Hâlâ başka bir pencerede açık. Önce o pencereyi kapat. Bulamıyorsan bu bilgisayarı ya da telefonu yeniden başlat: bu onu kapatır, verilerin olduğu gibi kalır.',
  );
  String get unreadableTitle =>
      _t('The saved vault cannot be opened', 'Kayıtlı kasa açılamıyor');
  String unreadableBody(String code) => code == 'KEY_SLOTS_CHANGED'
      ? keySlotsChangedBody
      : code == 'VAULT_READ_FAILED'
      ? _t(
          'The vault file could not be read: another program may be using it, or your user may not be allowed to read it. It was not changed. Close Human OS and try again, or use it without saving anything.',
          'Kasa dosyası okunamadı: başka bir program onu kullanıyor olabilir ya da kullanıcının onu okuma izni olmayabilir. Dosya değiştirilmedi. Uygulamayı kapatıp tekrar dene ya da hiçbir şey kaydetmeden kullan.',
        )
      : const {
          'ENVELOPE_NEWER',
          'VAULT_NEWER',
          'RECORD_SCHEMA_NEWER',
        }.contains(code)
      ? _t(
          'It was written by a newer version of Human OS. Update the app to open it. The file was not changed.',
          'Uygulamanın daha yeni bir sürümüyle yazılmış. Açmak için uygulamayı güncelle. Dosya değiştirilmedi.',
        )
      : _t(
          'The vault file is damaged or not a Human OS vault ($code). It was not changed.',
          'Kasa dosyası hasarlı ya da bir Human OS kasası değil ($code). Dosya değiştirilmedi.',
        );
  String passphraseReplacedNotOpened(String code) => _t(
    'The new passphrase is set, but the vault could not be opened. Unlock it with the new passphrase.\n${technicalDetail(code)}',
    'Yeni parola ayarlandı ama kasa açılamadı. Yeni parolayla kilidini aç.\n${technicalDetail(code)}',
  );
  String vaultCreatedNotOpened(String code) => _t(
    'The vault was created, but it could not be opened. Unlock it with the passphrase you just chose.\n${technicalDetail(code)}',
    'Kasa oluşturuldu ama açılamadı. Az önce seçtiğin parolayla kilidini aç.\n${technicalDetail(code)}',
  );
  String gateFailed(String code) => _t(
    'Something went wrong. Nothing was changed.\n${technicalDetail(code)}',
    'Bir şey ters gitti. Hiçbir şey değiştirilmedi.\n${technicalDetail(code)}',
  );

  String storageLabel(String durability, bool encrypted) {
    final enc = encrypted
        ? _t(' · encrypted', ' · şifreli')
        : _t(' · not encrypted (development)', ' · şifresiz (geliştirme)');
    return switch (durability) {
      'localFile' => _t('Saved on this device', 'Bu cihazda saklanıyor') + enc,
      'browserStorage' =>
        _t(
              'Saved in this browser (it may be cleared)',
              'Bu tarayıcıda saklanıyor (silinebilir)',
            ) +
            enc,
      _ => _t(
        'Not saved: kept only until Human OS closes',
        'Kaydedilmiyor: yalnız Human OS kapanana kadar',
      ),
    };
  }

  // U031-S3: every area explains itself; words open the glossary; a first
  // step and a named loading line. No praise, no score, no judgement.
  String get areaWhatThis => _t('What this is', 'Bu ne?');
  String get areaCanDo => _t('What you can do here', 'Burada ne yapabilirsin?');
  String get areaNever =>
      _t('What the app never does', 'Uygulama asla ne yapmaz?');
  String get areaClose => _t('Close', 'Kapat');
  String get areaShow => _t('What is this area?', 'Bu alan ne?');
  String get termsHere => _t('Words used here', 'Burada geçen sözcükler');
  String termWhat(String term) => _t('What is $term?', '$term nedir?');
  String get termOpenGlossary => _t('Open in glossary', 'Sözlükte aç');
  String get loadingRecords =>
      _t('Opening your records…', 'Kayıtların açılıyor…');
  String get labsFirstStep => _t(
    'Type one result exactly as your report prints it.',
    'Bir sonucu raporunda yazdığı gibi yaz.',
  );
  String get timelineFirstStep => _t(
    'What you save on Today appears here, newest first.',
    'Bugün ekranında kaydettiklerin burada görünür, en yenisi üstte.',
  );
  String get goToToday => _t('Go to Today', 'Bugün ekranına git');
  String get showOnTimeline =>
      _t('Show on Timeline', 'Zaman çizelgesinde göster');

  /// Neutral lines shown beside Aion: where things appear, how a correction
  /// works, what stays private. Never a value, a count or praise, and never a
  /// claim that data is kept: memory-only web builds keep nothing (G-32).
  List<String> get aionLines => lang == AppLang.tr
      ? const [
          'Buraya yazdığın hiçbir şey bir yere gönderilmez; yedek yalnızca sen istediğinde alınır.',
          'Düzeltme yeni bir sürüm ekler; eskisi geçmişte kalır.',
          'Bir değeri raporda ya da cihazda yazdığı gibi yazabilirsin; uygulama yazdığını değiştirmez.',
          'Boş bıraktığın bir alan boş kalır; uygulama onu kendisi doldurmaz.',
          'Kayıtların Zaman çizelgesinde, en yenisi üstte görünür.',
          'Ayarlar\'dan Aion\'u gizleyebilirsin; kayıtların olduğu gibi kalır.',
        ]
      : const [
          'Nothing you enter here is sent anywhere; a backup is made only when you ask for one.',
          'A correction adds a new version; the old one stays in the history.',
          'You can type a value exactly as a report or a device shows it; the app never rewrites what you typed.',
          'A field you leave empty stays empty; the app never fills it in for you.',
          'Your records appear on the Timeline, newest first.',
          'Settings can hide Aion; your records stay as they are.',
        ];

  /// One of [aionLines], the same all day, chosen by the day of the year.
  String aionLine(DateTime day) {
    final start = DateTime(day.year);
    final dayOfYear = DateTime(
      day.year,
      day.month,
      day.day,
    ).difference(start).inDays;
    final lines = aionLines;
    return lines[dayOfYear % lines.length];
  }
}
