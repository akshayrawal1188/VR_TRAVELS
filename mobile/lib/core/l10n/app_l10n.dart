import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../storage/secure_storage.dart';
import '../theme/app_theme.dart';

enum AppLanguage {
  en('en', 'English', 'EN'),
  hi('hi', 'हिंदी', 'हिं'),
  gu('gu', 'ગુજરાતી', 'ગુ');

  final String code;
  final String nativeName;
  final String shortCode;
  const AppLanguage(this.code, this.nativeName, this.shortCode);

  static AppLanguage fromCode(String? code) {
    switch (code) {
      case 'hi':
        return AppLanguage.hi;
      case 'gu':
        return AppLanguage.gu;
      default:
        return AppLanguage.en;
    }
  }
}

class AppLanguageNotifier extends Notifier<AppLanguage> {
  static final _storage = SecureStorageService();

  @override
  AppLanguage build() {
    _loadSaved();
    return AppLanguage.en;
  }

  Future<void> _loadSaved() async {
    final code = await _storage.getLanguage();
    if (code != null && code.isNotEmpty) {
      final parsed = AppLanguage.fromCode(code);
      if (state != parsed) {
        state = parsed;
      }
    }
  }

  Future<void> setLanguage(AppLanguage lang) async {
    state = lang;
    await _storage.saveLanguage(lang.code);
  }
}

final appLanguageProvider =
    NotifierProvider<AppLanguageNotifier, AppLanguage>(AppLanguageNotifier.new);

class AppL10n {
  final AppLanguage lang;
  const AppL10n(this.lang);

  String tr(String key) {
    final entry = _strings[key];
    if (entry == null) return key;
    return entry[lang] ?? entry[AppLanguage.en] ?? key;
  }

  /// Replaces `{token}` placeholders with values from [args].
  String trf(String key, Map<String, Object?> args) {
    var text = tr(key);
    args.forEach((k, v) {
      text = text.replaceAll('{$k}', '${v ?? ''}');
    });
    return text;
  }

  String statusLabel(String status) {
    final upper = status.toUpperCase();
    final key = 'status_${upper.toLowerCase()}';
    if (_strings.containsKey(key)) return tr(key);
    return upper.replaceAll('_', ' ');
  }

  String paymentModeLabel(String mode) {
    final upper = mode.toUpperCase();
    return switch (upper) {
      'CASH' => tr('mode_cash'),
      'UPI' => tr('mode_upi'),
      'BANK_TRANSFER' => tr('mode_bank_transfer'),
      'CHEQUE' => tr('mode_cheque'),
      _ => upper.replaceAll('_', ' '),
    };
  }

  String categoryLabel(String raw) => switch (raw.toUpperCase()) {
        'OTHER_INCOME' => tr('other_income'),
        'FEE_PAYMENT' => tr('student_fee'),
        'FEE_REFUND' => tr('fee_refund'),
        _ => raw,
      };

  String monthShort(int month) {
    if (month < 1 || month > 12) return '';
    return tr('m_short_$month');
  }

  String monthName(int month) {
    if (month < 1 || month > 12) return '';
    return tr('m_full_$month');
  }

  static const Map<String, Map<AppLanguage, String>> _strings = {
    // ── Common Actions & Labels ──────────────────────────────────────────────
    'save': {AppLanguage.en: 'Save', AppLanguage.hi: 'सेव करें', AppLanguage.gu: 'સાચવો'},
    'save_changes': {AppLanguage.en: 'Save Changes', AppLanguage.hi: 'बदलाव सेव करें', AppLanguage.gu: 'ફેરફાર સાચવો'},
    'saving': {AppLanguage.en: 'Saving...', AppLanguage.hi: 'सेव हो रहा है...', AppLanguage.gu: 'સાચવી રહ્યા છીએ...'},
    'cancel': {AppLanguage.en: 'Cancel', AppLanguage.hi: 'रद्द करें', AppLanguage.gu: 'રદ કરો'},
    'close': {AppLanguage.en: 'Close', AppLanguage.hi: 'बंद करें', AppLanguage.gu: 'બંધ કરો'},
    'done': {AppLanguage.en: 'Done', AppLanguage.hi: 'हो गया', AppLanguage.gu: 'પૂર્ણ'},
    'ok': {AppLanguage.en: 'OK', AppLanguage.hi: 'ठीक है', AppLanguage.gu: 'બરાબર'},
    'apply': {AppLanguage.en: 'Apply', AppLanguage.hi: 'लागू करें', AppLanguage.gu: 'લાગુ કરો'},
    'clear': {AppLanguage.en: 'Clear', AppLanguage.hi: 'साफ़ करें', AppLanguage.gu: 'સાફ કરો'},
    'all': {AppLanguage.en: 'All', AppLanguage.hi: 'सभी', AppLanguage.gu: 'બધા'},
    'add': {AppLanguage.en: 'Add', AppLanguage.hi: 'जोड़ें', AppLanguage.gu: 'ઉમેરો'},
    'delete': {AppLanguage.en: 'Delete', AppLanguage.hi: 'हटाएँ', AppLanguage.gu: 'કાઢી નાખો'},
    'deleting': {AppLanguage.en: 'Deleting...', AppLanguage.hi: 'हटाया जा रहा है...', AppLanguage.gu: 'કાઢી રહ્યા છીએ...'},
    'checking': {AppLanguage.en: 'Checking...', AppLanguage.hi: 'जांच हो रही है...', AppLanguage.gu: 'તપાસી રહ્યા છીએ...'},
    'edit': {AppLanguage.en: 'Edit', AppLanguage.hi: 'संपादित करें', AppLanguage.gu: 'ફેરફાર'},
    'update': {AppLanguage.en: 'Update', AppLanguage.hi: 'अपडेट करें', AppLanguage.gu: 'અપડેટ કરો'},
    'retry': {AppLanguage.en: 'Retry', AppLanguage.hi: 'पुनः प्रयास', AppLanguage.gu: 'ફરી પ્રયાસ'},
    'open': {AppLanguage.en: 'Open', AppLanguage.hi: 'खोलें', AppLanguage.gu: 'ખોલો'},
    'copy_link': {AppLanguage.en: 'Copy Link', AppLanguage.hi: 'लिंक कॉपी करें', AppLanguage.gu: 'લિંક કૉપિ કરો'},
    'logout': {AppLanguage.en: 'Logout', AppLanguage.hi: 'लॉग आउट', AppLanguage.gu: 'લૉગ આઉટ'},
    'change_password': {AppLanguage.en: 'Change Password', AppLanguage.hi: 'पासवर्ड बदलें', AppLanguage.gu: 'પાસવર્ડ બદલો'},
    'language': {AppLanguage.en: 'Language', AppLanguage.hi: 'भाषा', AppLanguage.gu: 'ભાષા'},
    'select_language': {AppLanguage.en: 'Select Language', AppLanguage.hi: 'भाषा चुनें', AppLanguage.gu: 'ભાષા પસંદ કરો'},
    'developed_by': {AppLanguage.en: 'Developed by ', AppLanguage.hi: 'निर्माता: ', AppLanguage.gu: 'વિકસિત: '},
    'review': {AppLanguage.en: 'Review', AppLanguage.hi: 'देखें', AppLanguage.gu: 'જુઓ'},
    'refresh': {AppLanguage.en: 'Refresh', AppLanguage.hi: 'रिफ्रेश', AppLanguage.gu: 'રિફ્રેશ'},
    'send': {AppLanguage.en: 'Send', AppLanguage.hi: 'भेजें', AppLanguage.gu: 'મોકલો'},
    'send_now': {AppLanguage.en: 'Send Now', AppLanguage.hi: 'अभी भेजें', AppLanguage.gu: 'હવે મોકલો'},
    'sending': {AppLanguage.en: 'Sending...', AppLanguage.hi: 'भेजा जा रहा है...', AppLanguage.gu: 'મોકલી રહ્યા છીએ...'},
    'void': {AppLanguage.en: 'Void', AppLanguage.hi: 'रद्द (वॉइड)', AppLanguage.gu: 'રદ (વોઇડ)'},
    'void_entry': {AppLanguage.en: 'Void Entry', AppLanguage.hi: 'एंट्री रद्द करें', AppLanguage.gu: 'એન્ટ્રી રદ કરો'},
    'view_pdf': {AppLanguage.en: 'View PDF', AppLanguage.hi: 'PDF देखें', AppLanguage.gu: 'PDF જુઓ'},
    'share': {AppLanguage.en: 'Share', AppLanguage.hi: 'शेयर करें', AppLanguage.gu: 'શેર કરો'},
    'export_csv': {AppLanguage.en: 'Export CSV', AppLanguage.hi: 'CSV डाउनलोड करें', AppLanguage.gu: 'CSV ડાઉનલોડ'},
    'required_field': {AppLanguage.en: 'Required', AppLanguage.hi: 'अनिवार्य', AppLanguage.gu: 'જરૂરી'},
    'whatsapp': {AppLanguage.en: 'WhatsApp', AppLanguage.hi: 'व्हाट्सऐप', AppLanguage.gu: 'વૉટ્સએપ'},
    'read_all': {AppLanguage.en: 'Read all', AppLanguage.hi: 'सब पढ़ा', AppLanguage.gu: 'બધા વાંચ્યા'},
    'no_notifications_yet': {AppLanguage.en: 'No notifications yet', AppLanguage.hi: 'अभी कोई सूचना नहीं है', AppLanguage.gu: 'હજી કોઈ નોટિફિકેશન નથી'},
    'notifications_empty_msg': {
      AppLanguage.en: 'Fee reminders, receipts, and bus route updates will appear here.',
      AppLanguage.hi: 'फ़ीस रिमाइंडर, रसीद और बस रूट के अपडेट यहाँ दिखाई देंगे।',
      AppLanguage.gu: 'ફી રિમાઇન્ડર, રસીદ અને બસ રૂટના અપડેટ અહીં દેખાશે.',
    },
    'notes': {AppLanguage.en: 'Notes', AppLanguage.hi: 'नोट्स', AppLanguage.gu: 'નોંધ'},
    'remarks_optional': {AppLanguage.en: 'Remarks (optional)', AppLanguage.hi: 'टिप्पणी (वैकल्पिक)', AppLanguage.gu: 'ટિપ્પણી (વૈકલ્પિક)'},
    'reason_required': {AppLanguage.en: 'Reason (required)', AppLanguage.hi: 'कारण (अनिवार्य)', AppLanguage.gu: 'કારણ (જરૂરી)'},
    'void_reason_required': {AppLanguage.en: 'Reason for voiding (required)', AppLanguage.hi: 'रद्द करने का कारण (अनिवार्य)', AppLanguage.gu: 'રદ કરવાનું કારણ (જરૂરી)'},
    'amount_rs': {AppLanguage.en: 'Amount (₹)', AppLanguage.hi: 'राशि (₹)', AppLanguage.gu: 'રકમ (₹)'},
    'date_ymd': {AppLanguage.en: 'Date (YYYY-MM-DD)', AppLanguage.hi: 'तारीख (YYYY-MM-DD)', AppLanguage.gu: 'તારીખ (YYYY-MM-DD)'},
    'payment_mode': {AppLanguage.en: 'Payment Mode', AppLanguage.hi: 'भुगतान का तरीका', AppLanguage.gu: 'ચુકવણીની રીત'},
    'mode_label': {AppLanguage.en: 'Mode', AppLanguage.hi: 'तरीका', AppLanguage.gu: 'રીત'},
    'mode_cash': {AppLanguage.en: 'Cash', AppLanguage.hi: 'नकद (Cash)', AppLanguage.gu: 'રોકડ (Cash)'},
    'mode_upi': {AppLanguage.en: 'UPI', AppLanguage.hi: 'UPI', AppLanguage.gu: 'UPI'},
    'mode_bank_transfer': {AppLanguage.en: 'Bank Transfer', AppLanguage.hi: 'बैंक ट्रांसफ़र', AppLanguage.gu: 'બેંક ટ્રાન્સફર'},
    'mode_cheque': {AppLanguage.en: 'Cheque', AppLanguage.hi: 'चेक', AppLanguage.gu: 'ચેક'},

    // ── Status Labels ────────────────────────────────────────────────────────
    'status_pending': {AppLanguage.en: 'PENDING', AppLanguage.hi: 'लंबित', AppLanguage.gu: 'બાકી'},
    'status_approved': {AppLanguage.en: 'APPROVED', AppLanguage.hi: 'स्वीकृत', AppLanguage.gu: 'મંજૂર'},
    'status_rejected': {AppLanguage.en: 'REJECTED', AppLanguage.hi: 'अस्वीकृत', AppLanguage.gu: 'નામંજૂર'},
    'status_paid': {AppLanguage.en: 'PAID', AppLanguage.hi: 'भुगतान पूर्ण', AppLanguage.gu: 'ચૂકવેલ'},
    'status_unpaid': {AppLanguage.en: 'UNPAID', AppLanguage.hi: 'बकाया', AppLanguage.gu: 'બાકી'},
    'status_partial': {AppLanguage.en: 'PARTIAL', AppLanguage.hi: 'आंशिक', AppLanguage.gu: 'અંશતઃ'},
    'status_overdue': {AppLanguage.en: 'OVERDUE', AppLanguage.hi: 'अतिदेय', AppLanguage.gu: 'મુદત વીતી'},
    'status_waived': {AppLanguage.en: 'WAIVED', AppLanguage.hi: 'माफ़', AppLanguage.gu: 'માફ'},
    'status_posted': {AppLanguage.en: 'POSTED', AppLanguage.hi: 'दर्ज', AppLanguage.gu: 'નોંધાયેલ'},
    'status_voided': {AppLanguage.en: 'VOIDED', AppLanguage.hi: 'रद्द', AppLanguage.gu: 'રદ'},
    'status_sent': {AppLanguage.en: 'SENT', AppLanguage.hi: 'भेजा गया', AppLanguage.gu: 'મોકલાયું'},
    'status_failed': {AppLanguage.en: 'FAILED', AppLanguage.hi: 'विफल', AppLanguage.gu: 'નિષ્ફળ'},
    'status_skipped': {AppLanguage.en: 'SKIPPED', AppLanguage.hi: 'छोड़ा गया', AppLanguage.gu: 'છોડ્યું'},
    'status_suspended': {AppLanguage.en: 'SUSPENDED', AppLanguage.hi: 'निष्क्रिय', AppLanguage.gu: 'સ્થગિત'},
    'status_left': {AppLanguage.en: 'INACTIVE', AppLanguage.hi: 'निष्क्रिय', AppLanguage.gu: 'નિષ્ક્રિય'},
    'status_inactive': {AppLanguage.en: 'INACTIVE', AppLanguage.hi: 'निष्क्रिय', AppLanguage.gu: 'નિષ્ક્રિય'},

    // ── Months ───────────────────────────────────────────────────────────────
    'm_short_1': {AppLanguage.en: 'Jan', AppLanguage.hi: 'जन', AppLanguage.gu: 'જાન્યુ'},
    'm_short_2': {AppLanguage.en: 'Feb', AppLanguage.hi: 'फ़र', AppLanguage.gu: 'ફેબ્રુ'},
    'm_short_3': {AppLanguage.en: 'Mar', AppLanguage.hi: 'मार्च', AppLanguage.gu: 'માર્ચ'},
    'm_short_4': {AppLanguage.en: 'Apr', AppLanguage.hi: 'अप्रै', AppLanguage.gu: 'એપ્રિ'},
    'm_short_5': {AppLanguage.en: 'May', AppLanguage.hi: 'मई', AppLanguage.gu: 'મે'},
    'm_short_6': {AppLanguage.en: 'Jun', AppLanguage.hi: 'जून', AppLanguage.gu: 'જૂન'},
    'm_short_7': {AppLanguage.en: 'Jul', AppLanguage.hi: 'जुल', AppLanguage.gu: 'જુલા'},
    'm_short_8': {AppLanguage.en: 'Aug', AppLanguage.hi: 'अग', AppLanguage.gu: 'ઓગ'},
    'm_short_9': {AppLanguage.en: 'Sep', AppLanguage.hi: 'सित', AppLanguage.gu: 'સપ્ટે'},
    'm_short_10': {AppLanguage.en: 'Oct', AppLanguage.hi: 'अक्टू', AppLanguage.gu: 'ઓક્ટો'},
    'm_short_11': {AppLanguage.en: 'Nov', AppLanguage.hi: 'नव', AppLanguage.gu: 'નવે'},
    'm_short_12': {AppLanguage.en: 'Dec', AppLanguage.hi: 'दिस', AppLanguage.gu: 'ડિસે'},
    'm_full_1': {AppLanguage.en: 'January', AppLanguage.hi: 'जनवरी', AppLanguage.gu: 'જાન્યુઆરી'},
    'm_full_2': {AppLanguage.en: 'February', AppLanguage.hi: 'फ़रवरी', AppLanguage.gu: 'ફેબ્રુઆરી'},
    'm_full_3': {AppLanguage.en: 'March', AppLanguage.hi: 'मार्च', AppLanguage.gu: 'માર્ચ'},
    'm_full_4': {AppLanguage.en: 'April', AppLanguage.hi: 'अप्रैल', AppLanguage.gu: 'એપ્રિલ'},
    'm_full_5': {AppLanguage.en: 'May', AppLanguage.hi: 'मई', AppLanguage.gu: 'મે'},
    'm_full_6': {AppLanguage.en: 'June', AppLanguage.hi: 'जून', AppLanguage.gu: 'જૂન'},
    'm_full_7': {AppLanguage.en: 'July', AppLanguage.hi: 'जुलाई', AppLanguage.gu: 'જુલાઈ'},
    'm_full_8': {AppLanguage.en: 'August', AppLanguage.hi: 'अगस्त', AppLanguage.gu: 'ઓગસ્ટ'},
    'm_full_9': {AppLanguage.en: 'September', AppLanguage.hi: 'सितंबर', AppLanguage.gu: 'સપ્ટેમ્બર'},
    'm_full_10': {AppLanguage.en: 'October', AppLanguage.hi: 'अक्टूबर', AppLanguage.gu: 'ઓક્ટોબર'},
    'm_full_11': {AppLanguage.en: 'November', AppLanguage.hi: 'नवंबर', AppLanguage.gu: 'નવેમ્બર'},
    'm_full_12': {AppLanguage.en: 'December', AppLanguage.hi: 'दिसंबर', AppLanguage.gu: 'ડિસેમ્બર'},

    // ── Login & Change Password ──────────────────────────────────────────────
    'portal_tagline': {
      AppLanguage.en: 'College Bus Transportation Portal',
      AppLanguage.hi: 'कॉलेज बस परिवहन पोर्टल',
      AppLanguage.gu: 'કૉલેજ બસ પરિવહન પોર્ટલ',
    },
    'sign_in': {AppLanguage.en: 'Sign In', AppLanguage.hi: 'लॉग इन करें', AppLanguage.gu: 'સાઇન ઇન કરો'},
    'sign_in_hint': {
      AppLanguage.en: 'Enter your registered mobile number & password',
      AppLanguage.hi: 'अपना पंजीकृत मोबाइल नंबर और पासवर्ड दर्ज करें',
      AppLanguage.gu: 'તમારો રજિસ્ટર્ડ મોબાઇલ નંબર અને પાસવર્ડ નાખો',
    },
    'phone_number': {AppLanguage.en: 'Phone Number', AppLanguage.hi: 'मोबाइल नंबर', AppLanguage.gu: 'મોબાઇલ નંબર'},
    'phone_hint': {AppLanguage.en: '10-digit mobile number', AppLanguage.hi: '10 अंकों का मोबाइल नंबर', AppLanguage.gu: '10 અંકનો મોબાઇલ નંબર'},
    'phone_invalid': {AppLanguage.en: 'Enter a valid 10-digit phone number', AppLanguage.hi: 'सही 10 अंकों का फ़ोन नंबर दर्ज करें', AppLanguage.gu: 'સાચો 10 અંકનો ફોન નંબર નાખો'},
    'password': {AppLanguage.en: 'Password', AppLanguage.hi: 'पासवर्ड', AppLanguage.gu: 'પાસવર્ડ'},
    'enter_password': {AppLanguage.en: 'Enter password', AppLanguage.hi: 'पासवर्ड दर्ज करें', AppLanguage.gu: 'પાસવર્ડ નાખો'},
    'login': {AppLanguage.en: 'Login', AppLanguage.hi: 'लॉग इन', AppLanguage.gu: 'લૉગ ઇન'},
    'login_footer_note': {
      AppLanguage.en: 'New student? Submit your details via the VR Travels Admission Form link.\nLogin credentials are enabled once Admin approves your admission.',
      AppLanguage.hi: 'नए छात्र? VR Travels एडमिशन फ़ॉर्म लिंक से अपनी जानकारी भरें।\nएडमिन की मंज़ूरी के बाद ही आपका लॉग इन चालू होगा।',
      AppLanguage.gu: 'નવા વિદ્યાર્થી? VR Travels એડમિશન ફોર્મ લિંક પર વિગતો ભરો.\nએડમિન મંજૂરી આપશે પછી જ તમારું લૉગ ઇન ચાલુ થશે.',
    },
    'forced_pwd_notice': {
      AppLanguage.en: 'For security, please change your temporary password before continuing.',
      AppLanguage.hi: 'सुरक्षा के लिए कृपया आगे बढ़ने से पहले अपना अस्थायी पासवर्ड बदलें।',
      AppLanguage.gu: 'સુરક્ષા માટે કૃપા કરીને આગળ વધતા પહેલા તમારો અસ્થાયી પાસવર્ડ બદલો.',
    },
    'current_password': {AppLanguage.en: 'Current Password', AppLanguage.hi: 'वर्तमान पासवर्ड', AppLanguage.gu: 'હાલનો પાસવર્ડ'},
    'new_password_min': {AppLanguage.en: 'New Password (min 6 chars)', AppLanguage.hi: 'नया पासवर्ड (कम से कम 6 अक्षर)', AppLanguage.gu: 'નવો પાસવર્ડ (ઓછામાં ઓછા 6 અક્ષર)'},
    'confirm_new_password': {AppLanguage.en: 'Confirm New Password', AppLanguage.hi: 'नए पासवर्ड की पुष्टि करें', AppLanguage.gu: 'નવા પાસવર્ડની ખાતરી કરો'},
    'min_6_chars': {AppLanguage.en: 'At least 6 characters', AppLanguage.hi: 'कम से कम 6 अक्षर', AppLanguage.gu: 'ઓછામાં ઓછા 6 અક્ષર'},
    'passwords_no_match': {AppLanguage.en: 'Passwords do not match', AppLanguage.hi: 'पासवर्ड मेल नहीं खाते', AppLanguage.gu: 'પાસવર્ડ મેળ ખાતા નથી'},
    'update_password': {AppLanguage.en: 'Update Password', AppLanguage.hi: 'पासवर्ड अपडेट करें', AppLanguage.gu: 'પાસવર્ડ અપડેટ કરો'},
    'password_updated': {AppLanguage.en: 'Password updated successfully', AppLanguage.hi: 'पासवर्ड सफलतापूर्वक बदल गया', AppLanguage.gu: 'પાસવર્ડ સફળતાપૂર્વક અપડેટ થયો'},

    // ── Admin Shell & Dashboard ──────────────────────────────────────────────
    'dashboard': {AppLanguage.en: 'Dashboard', AppLanguage.hi: 'डैशबोर्ड', AppLanguage.gu: 'ડૅશબોર્ડ'},
    'admission_forms': {AppLanguage.en: 'Admission Forms', AppLanguage.hi: 'एडमिशन फ़ॉर्म', AppLanguage.gu: 'એડમિશન ફોર્મ'},
    'bus_routes_trips': {AppLanguage.en: 'Bus Routes & Trips', AppLanguage.hi: 'बस रूट और ट्रिप', AppLanguage.gu: 'બસ રૂટ અને ટ્રિપ'},
    'fee_entry': {AppLanguage.en: 'Fee Entry', AppLanguage.hi: 'फ़ीस एंट्री', AppLanguage.gu: 'ફી એન્ટ્રી'},
    'other_income': {AppLanguage.en: 'Other Income', AppLanguage.hi: 'अन्य आय', AppLanguage.gu: 'અન્ય આવક'},
    'expense_entry': {AppLanguage.en: 'Expense Entry', AppLanguage.hi: 'खर्च एंट्री', AppLanguage.gu: 'ખર્ચ એન્ટ્રી'},
    'accounting': {AppLanguage.en: 'Accounting', AppLanguage.hi: 'हिसाब-किताब', AppLanguage.gu: 'એકાઉન્ટિંગ'},
    'fee_reminders': {AppLanguage.en: 'Fee Reminders', AppLanguage.hi: 'फ़ीस रिमाइंडर', AppLanguage.gu: 'ફી રિમાઇન્ડર'},
    'announcements': {AppLanguage.en: 'Announcements', AppLanguage.hi: 'सूचनाएँ', AppLanguage.gu: 'જાહેરાતો'},
    'notifications': {AppLanguage.en: 'Notifications', AppLanguage.hi: 'नोटिफिकेशन', AppLanguage.gu: 'નોટિફિકેશન'},
    'admin_role': {AppLanguage.en: 'Admin', AppLanguage.hi: 'एडमिन', AppLanguage.gu: 'એડમિન'},
    'pending_banner_suffix': {
      AppLanguage.en: 'pending admission form(s) awaiting approval',
      AppLanguage.hi: 'एडमिशन फ़ॉर्म मंज़ूरी के लिए लंबित हैं',
      AppLanguage.gu: 'એડમિશન ફોર્મ મંજૂરી માટે બાકી છે',
    },
    'pending_admissions': {AppLanguage.en: 'Pending Admissions', AppLanguage.hi: 'लंबित एडमिशन', AppLanguage.gu: 'બાકી એડમિશન'},
    'admission_form_intake': {AppLanguage.en: 'Admission form intake', AppLanguage.hi: 'एडमिशन फ़ॉर्म आवेदन', AppLanguage.gu: 'એડમિશન ફોર્મ અરજીઓ'},
    'approved_students': {AppLanguage.en: 'Approved Students', AppLanguage.hi: 'स्वीकृत छात्र', AppLanguage.gu: 'મંજૂર વિદ્યાર્થીઓ'},
    'month_fee_collected': {AppLanguage.en: 'Month Fee Collected', AppLanguage.hi: 'मासिक फ़ीस वसूली', AppLanguage.gu: 'માસિક ફી આવક'},
    'month_expenses': {AppLanguage.en: 'Month Expenses', AppLanguage.hi: 'मासिक खर्च', AppLanguage.gu: 'માસિક ખર્ચ'},
    'net_surplus': {AppLanguage.en: 'Net Surplus', AppLanguage.hi: 'शुद्ध बचत', AppLanguage.gu: 'ચોખ્ખી બચત'},
    'collected_minus_expenses': {AppLanguage.en: 'Collected − Expenses', AppLanguage.hi: 'वसूली − खर्च', AppLanguage.gu: 'આવક − ખર્ચ'},
    'pending_dues': {AppLanguage.en: 'Pending Dues', AppLanguage.hi: 'बकाया फ़ीस', AppLanguage.gu: 'બાકી ફી'},
    'send_reminders_hint': {AppLanguage.en: 'Send reminders', AppLanguage.hi: 'रिमाइंडर भेजें', AppLanguage.gu: 'રિમાઇન્ડર મોકલો'},
    'trip_occupancy': {
      AppLanguage.en: 'Trip Occupancy (Approved Students)',
      AppLanguage.hi: 'ट्रिप सीट स्थिति (स्वीकृत छात्र)',
      AppLanguage.gu: 'ટ્રિપ સીટ સ્થિતિ (મંજૂર વિદ્યાર્થીઓ)',
    },
    'no_active_trips': {AppLanguage.en: 'No active trips configured.', AppLanguage.hi: 'कोई सक्रिय ट्रिप नहीं है।', AppLanguage.gu: 'કોઈ સક્રિય ટ્રિપ નથી.'},
    'quick_actions': {AppLanguage.en: 'Quick Actions', AppLanguage.hi: 'त्वरित कार्य', AppLanguage.gu: 'ઝડપી કામગીરી'},
    'record_fee': {AppLanguage.en: 'Record Fee', AppLanguage.hi: 'फ़ीस जोड़ें', AppLanguage.gu: 'ફી ઉમેરો'},
    'add_fee_payments': {AppLanguage.en: 'Add fee payments', AppLanguage.hi: 'छात्र फ़ीस दर्ज करें', AppLanguage.gu: 'વિદ્યાર્થી ફી નોંધો'},
    'log_expense': {AppLanguage.en: 'Log Expense', AppLanguage.hi: 'खर्च लिखें', AppLanguage.gu: 'ખર્ચ નોંધો'},
    'fuel_salary_bills': {AppLanguage.en: 'Fuel, salary & bills', AppLanguage.hi: 'ईंधन, वेतन और बिल', AppLanguage.gu: 'ઇંધણ, પગાર અને બિલ'},
    'send_push_alerts': {AppLanguage.en: 'Send push alerts', AppLanguage.hi: 'पुश अलर्ट भेजें', AppLanguage.gu: 'પુશ એલર્ટ મોકલો'},
    'announcement': {AppLanguage.en: 'Announcement', AppLanguage.hi: 'सूचना भेजें', AppLanguage.gu: 'જાહેરાત'},
    'notify_all_students': {AppLanguage.en: 'Notify all students', AppLanguage.hi: 'सभी छात्रों को सूचना', AppLanguage.gu: 'બધા વિદ્યાર્થીઓને જાણ'},
    'accounting_subtitle': {
      AppLanguage.en: 'Full collections, expenses & net summary',
      AppLanguage.hi: 'पूरी आय, खर्च और शुद्ध सारांश',
      AppLanguage.gu: 'સંપૂર્ણ આવક, ખર્ચ અને ચોખ્ખો સારાંશ',
    },
    'seats': {AppLanguage.en: 'seats', AppLanguage.hi: 'सीट', AppLanguage.gu: 'સીટ'},
    'payments': {AppLanguage.en: 'payments', AppLanguage.hi: 'भुगतान', AppLanguage.gu: 'ચુકવણી'},
    'entries': {AppLanguage.en: 'entries', AppLanguage.hi: 'एंट्री', AppLanguage.gu: 'એન્ટ્રી'},

    // ── Fee Entry & Other Income ─────────────────────────────────────────────
    'recent_payments': {AppLanguage.en: 'Recent Payments', AppLanguage.hi: 'हाल के भुगतान', AppLanguage.gu: 'તાજેતરની ચુકવણી'},
    'search_approved_students': {AppLanguage.en: 'Search approved students...', AppLanguage.hi: 'स्वीकृत छात्र खोजें...', AppLanguage.gu: 'મંજૂર વિદ્યાર્થીઓ શોધો...'},
    'gen_dues': {AppLanguage.en: 'Gen Dues', AppLanguage.hi: 'बकाया बनाएँ', AppLanguage.gu: 'બાકી બનાવો'},
    'add_fee': {AppLanguage.en: 'Add Fee', AppLanguage.hi: 'फ़ीस जोड़ें', AppLanguage.gu: 'ફી ઉમેરો'},
    'add_trip_income': {AppLanguage.en: 'Add Trip Income', AppLanguage.hi: 'ट्रिप आय जोड़ें', AppLanguage.gu: 'ટ્રિપ આવક ઉમેરો'},
    'only_approved_shown': {
      AppLanguage.en: 'Only active APPROVED students are shown here.',
      AppLanguage.hi: 'यहाँ केवल सक्रिय स्वीकृत छात्र दिखते हैं।',
      AppLanguage.gu: 'અહીં ફક્ત સક્રિય મંજૂર વિદ્યાર્થીઓ દેખાય છે.',
    },
    'no_approved_students': {AppLanguage.en: 'No approved students yet', AppLanguage.hi: 'अभी कोई स्वीकृत छात्र नहीं', AppLanguage.gu: 'હજી કોઈ મંજૂર વિદ્યાર્થી નથી'},
    'approve_first_for_fees': {
      AppLanguage.en: 'Approve an admission form first to record fees.',
      AppLanguage.hi: 'फ़ीस दर्ज करने के लिए पहले एडमिशन फ़ॉर्म मंज़ूर करें।',
      AppLanguage.gu: 'ફી નોંધવા માટે પહેલા એડમિશન ફોર્મ મંજૂર કરો.',
    },
    'no_fee_payments': {AppLanguage.en: 'No fee payments yet', AppLanguage.hi: 'अभी कोई फ़ीस भुगतान नहीं', AppLanguage.gu: 'હજી કોઈ ફી ચુકવણી નથી'},
    'adjust': {AppLanguage.en: 'Adjust', AppLanguage.hi: 'समायोजन', AppLanguage.gu: 'એડજસ્ટ'},
    'generate_monthly_dues': {AppLanguage.en: 'Generate Monthly Fee Dues', AppLanguage.hi: 'मासिक फ़ीस बकाया बनाएँ', AppLanguage.gu: 'માસિક ફી બાકી બનાવો'},
    'billing_month_label': {AppLanguage.en: 'Billing Month (YYYY-MM)', AppLanguage.hi: 'बिलिंग महीना (YYYY-MM)', AppLanguage.gu: 'બિલિંગ મહિનો (YYYY-MM)'},
    'generate': {AppLanguage.en: 'Generate', AppLanguage.hi: 'बनाएँ', AppLanguage.gu: 'બનાવો'},
    'all_unpaid': {AppLanguage.en: 'All Unpaid', AppLanguage.hi: 'सभी बकाया', AppLanguage.gu: 'બધા બાકી'},
    'per_month': {AppLanguage.en: 'Per Mo', AppLanguage.hi: 'प्रति माह', AppLanguage.gu: 'દર મહિને'},
    'total': {AppLanguage.en: 'Total', AppLanguage.hi: 'कुल', AppLanguage.gu: 'કુલ'},
    'student_name': {AppLanguage.en: 'Student Name', AppLanguage.hi: 'छात्र का नाम', AppLanguage.gu: 'વિદ્યાર્થીનું નામ'},
    'entry_type': {AppLanguage.en: 'Entry Type', AppLanguage.hi: 'एंट्री प्रकार', AppLanguage.gu: 'એન્ટ્રી પ્રકાર'},
    'reference_utr': {AppLanguage.en: 'Reference / UTR / Cheque No.', AppLanguage.hi: 'रेफ़रेंस / UTR / चेक नं.', AppLanguage.gu: 'રેફરન્સ / UTR / ચેક નં.'},
    'trip_description_req': {AppLanguage.en: 'Trip Description *', AppLanguage.hi: 'ट्रिप विवरण *', AppLanguage.gu: 'ટ્રિપ વર્ણન *'},
    'income_amount_req': {AppLanguage.en: 'Income Amount (₹) *', AppLanguage.hi: 'आय राशि (₹) *', AppLanguage.gu: 'આવક રકમ (₹) *'},
    'trip_date': {AppLanguage.en: 'Trip Date', AppLanguage.hi: 'ट्रिप तारीख', AppLanguage.gu: 'ટ્રિપ તારીખ'},
    'vehicle_number': {AppLanguage.en: 'Vehicle Number', AppLanguage.hi: 'गाड़ी नंबर', AppLanguage.gu: 'વાહન નંબર'},
    'trip_kms': {AppLanguage.en: 'Trip Kms', AppLanguage.hi: 'कुल किमी', AppLanguage.gu: 'કુલ કિમી'},
    'driver_name': {AppLanguage.en: 'Driver Name', AppLanguage.hi: 'ड्राइवर का नाम', AppLanguage.gu: 'ડ્રાઇવરનું નામ'},
    'driver_phone': {AppLanguage.en: 'Driver Phone', AppLanguage.hi: 'ड्राइवर फ़ोन', AppLanguage.gu: 'ડ્રાઇવર ફોન'},
    'party_client_name': {AppLanguage.en: 'Party / Client Name', AppLanguage.hi: 'पार्टी / ग्राहक का नाम', AppLanguage.gu: 'પાર્ટી / ગ્રાહકનું નામ'},
    'void_other_income_q': {AppLanguage.en: 'Void Other Income?', AppLanguage.hi: 'अन्य आय रद्द करें?', AppLanguage.gu: 'અન્ય આવક રદ કરવી છે?'},
    'no_other_income': {AppLanguage.en: 'No other income recorded yet', AppLanguage.hi: 'अभी कोई अन्य आय दर्ज नहीं है', AppLanguage.gu: 'હજી કોઈ અન્ય આવક નોંધાઈ નથી'},
    'no_other_income_msg': {
      AppLanguage.en: 'Tap "Add Trip Income" to record extra or private trip income.',
      AppLanguage.hi: 'एक्स्ट्रा या प्राइवेट ट्रिप की आय दर्ज करने के लिए "ट्रिप आय जोड़ें" पर टैप करें।',
      AppLanguage.gu: 'વધારાની અથવા પ્રાઇવેટ ટ્રિપ આવક નોંધવા "ટ્રિપ આવક ઉમેરો" પર ટેપ કરો.',
    },

    // ── Edit / Inactive / Delete Student ─────────────────────────────────────
    'edit_student': {AppLanguage.en: 'Edit Student', AppLanguage.hi: 'छात्र बदलें', AppLanguage.gu: 'વિદ્યાર્થી ફેરફાર'},
    'edit_approved_student': {AppLanguage.en: 'Edit Approved Student', AppLanguage.hi: 'स्वीकृत छात्र संपादित करें', AppLanguage.gu: 'મંજૂર વિદ્યાર્થી ફેરફાર'},
    'mark_inactive': {AppLanguage.en: 'Mark Inactive', AppLanguage.hi: 'निष्क्रिय करें', AppLanguage.gu: 'નિષ્ક્રિય કરો'},
    'mark_inactive_rec': {AppLanguage.en: 'Mark Inactive (Recommended)', AppLanguage.hi: 'निष्क्रिय करें (सुझाया गया)', AppLanguage.gu: 'નિષ્ક્રિય કરો (ભલામણ કરેલ)'},
    'mark_inactive_keep_fees': {AppLanguage.en: 'Mark Inactive (Keep Fees)', AppLanguage.hi: 'निष्क्रिय करें (फ़ीस सुरक्षित रखें)', AppLanguage.gu: 'નિષ્ક્રિય કરો (ફી સાચવો)'},
    'delete_student': {AppLanguage.en: 'Delete Student', AppLanguage.hi: 'छात्र हटाएँ', AppLanguage.gu: 'વિદ્યાર્થી કાઢી નાખો'},
    'delete_permanently': {AppLanguage.en: 'Delete Permanently', AppLanguage.hi: 'हमेशा के लिए हटाएँ', AppLanguage.gu: 'કાયમ માટે કાઢી નાખો'},
    'delete_student_and_fees': {AppLanguage.en: 'Delete Student & Fee Records', AppLanguage.hi: 'छात्र और फ़ीस रिकॉर्ड हटाएँ', AppLanguage.gu: 'વિદ્યાર્થી અને ફી રેકોર્ડ કાઢો'},
    'inactive_or_delete': {AppLanguage.en: 'Inactive / Delete', AppLanguage.hi: 'निष्क्रिय / हटाएँ', AppLanguage.gu: 'નિષ્ક્રિય / કાઢો'},
    'inactive_or_delete_q': {AppLanguage.en: 'Inactive or Delete?', AppLanguage.hi: 'निष्क्रिय या हमेशा हटाएँ?', AppLanguage.gu: 'નિષ્ક્રિય કે કાયમ કાઢી નાખો?'},
    'mark_inactive_q': {AppLanguage.en: 'Mark Student Inactive?', AppLanguage.hi: 'छात्र को निष्क्रिय करें?', AppLanguage.gu: 'વિદ્યાર્થીને નિષ્ક્રિય કરવો છે?'},
    'fee_history_found': {AppLanguage.en: 'Fee History Found', AppLanguage.hi: 'फ़ीस रिकॉर्ड मौजूद हैं', AppLanguage.gu: 'ફી રેકોર્ડ મળેલ છે'},
    'mark_inactive_bullets': {
      AppLanguage.en: '• Removed from Fee Entry, Fee Reminders & Announcements\n• Login disabled immediately & bus seat freed\n• Past paid fees stay safely in Accounting\n• You can reactivate later from Admission Forms → Approved',
      AppLanguage.hi: '• फ़ीस एंट्री, रिमाइंडर और सूचनाओं से हट जाएगा\n• लॉग इन तुरंत बंद और बस सीट खाली हो जाएगी\n• पुरानी भरी हुई फ़ीस हिसाब-किताब में सुरक्षित रहेगी\n• बाद में एडमिशन फ़ॉर्म → स्वीकृत से फिर चालू कर सकते हैं',
      AppLanguage.gu: '• ફી એન્ટ્રી, રિમાઇન્ડર અને જાહેરાતોમાંથી દૂર થશે\n• લૉગ ઇન તરત બંધ અને બસ સીટ ખાલી થશે\n• અગાઉની ચૂકવેલી ફી એકાઉન્ટિંગમાં સુરક્ષિત રહેશે\n• પછીથી એડમિશન ફોર્મ → મંજૂરમાંથી ફરી ચાલુ કરી શકાશે',
    },
    'inactive_or_delete_desc': {
      AppLanguage.en: 'Choose how to handle this student:\n\n• Mark Inactive: Hidden from Fee Entry & Reminders, login disabled, past paid fees kept in Accounting.\n• Delete Permanently: Removes student & revokes login credentials completely.',
      AppLanguage.hi: 'इस छात्र के लिए विकल्प चुनें:\n\n• निष्क्रिय करें: फ़ीस एंट्री और रिमाइंडर से छिप जाएगा, लॉग इन बंद, पुरानी फ़ीस सुरक्षित।\n• हमेशा हटाएँ: छात्र और लॉग इन हमेशा के लिए हट जाएँगे।',
      AppLanguage.gu: 'આ વિદ્યાર્થી માટે વિકલ્પ પસંદ કરો:\n\n• નિષ્ક્રિય કરો: ફી એન્ટ્રી અને રિમાઇન્ડરમાંથી દૂર, લૉગ ઇન બંધ, અગાઉની ફી સુરક્ષિત.\n• કાયમ કાઢી નાખો: વિદ્યાર્થી અને લૉગ ઇન કાયમ માટે દૂર થશે.',
    },
    'delete_already_inactive_desc': {
      AppLanguage.en: 'This will permanently delete this student and disable their login credentials. They must submit a new form from the link to reapply.',
      AppLanguage.hi: 'यह छात्र हमेशा के लिए हट जाएगा और लॉग इन बंद हो जाएगा। दोबारा जुड़ने के लिए नया फ़ॉर्म भरना होगा।',
      AppLanguage.gu: 'આ વિદ્યાર્થી કાયમ માટે દૂર થશે અને લૉગ ઇન બંધ થશે. ફરી જોડાવા માટે નવું ફોર્મ ભરવું પડશે.',
    },
    'account_status': {AppLanguage.en: 'Account Status', AppLanguage.hi: 'खाता स्थिति', AppLanguage.gu: 'ખાતાની સ્થિતિ'},
    'account_status_help': {
      AppLanguage.en: 'Inactive hides student from Fee Entry & blocks login.',
      AppLanguage.hi: 'निष्क्रिय करने पर फ़ीस एंट्री से छिपेगा और लॉग इन बंद होगा।',
      AppLanguage.gu: 'નિષ્ક્રિય કરવાથી ફી એન્ટ્રીમાંથી દૂર થશે અને લૉગ ઇન બંધ થશે.',
    },
    'status_opt_active': {AppLanguage.en: 'Active (Approved)', AppLanguage.hi: 'सक्रिय (स्वीकृत)', AppLanguage.gu: 'સક્રિય (મંજૂર)'},
    'status_opt_left': {AppLanguage.en: 'Inactive — Left Travels', AppLanguage.hi: 'निष्क्रिय — ट्रैवल्स छोड़ा', AppLanguage.gu: 'નિષ્ક્રિય — ટ્રાવેલ્સ છોડ્યું'},
    'status_opt_suspended': {AppLanguage.en: 'Inactive — Suspended', AppLanguage.hi: 'निष्क्रिय — निलंबित', AppLanguage.gu: 'નિષ્ક્રિય — સ્થગિત'},
    'full_name': {AppLanguage.en: 'Full Name', AppLanguage.hi: 'पूरा नाम', AppLanguage.gu: 'પૂરું નામ'},
    'login_phone_10': {AppLanguage.en: 'Login Phone Number (10 digits)', AppLanguage.hi: 'लॉग इन फ़ोन नंबर (10 अंक)', AppLanguage.gu: 'લૉગ ઇન ફોન નંબર (10 અંક)'},
    'login_phone_help': {
      AppLanguage.en: 'Changing this updates the student login ID.',
      AppLanguage.hi: 'इसे बदलने पर छात्र का लॉग इन नंबर बदल जाएगा।',
      AppLanguage.gu: 'આ બદલવાથી વિદ્યાર્થીનો લૉગ ઇન નંબર બદલાઈ જશે.',
    },
    'father_mobile': {AppLanguage.en: 'Father Mobile No.', AppLanguage.hi: 'पिता का मोबाइल नं.', AppLanguage.gu: 'પિતાનો મોબાઇલ નં.'},
    'department': {AppLanguage.en: 'Department', AppLanguage.hi: 'विभाग', AppLanguage.gu: 'વિભાગ'},
    'address': {AppLanguage.en: 'Address', AppLanguage.hi: 'पता', AppLanguage.gu: 'સરનામું'},
    'monthly_fee_rs': {AppLanguage.en: 'Monthly Fee (₹)', AppLanguage.hi: 'मासिक फ़ीस (₹)', AppLanguage.gu: 'માસિક ફી (₹)'},
    'concession_rs': {AppLanguage.en: 'Concession (₹)', AppLanguage.hi: 'छूट (₹)', AppLanguage.gu: 'રાહત (₹)'},
    'assigned_trip': {AppLanguage.en: 'Assigned Trip', AppLanguage.hi: 'निर्धारित ट्रिप', AppLanguage.gu: 'આપેલી ટ્રિપ'},
    'assigned_pickup_stop': {AppLanguage.en: 'Assigned Pickup Stop', AppLanguage.hi: 'निर्धारित पिकअप स्टॉप', AppLanguage.gu: 'આપેલ પિકઅપ સ્ટોપ'},
    'resend_login': {AppLanguage.en: 'Resend Login', AppLanguage.hi: 'लॉग इन फिर भेजें', AppLanguage.gu: 'લૉગ ઇન ફરી મોકલો'},
    'resend_login_q': {AppLanguage.en: 'Reset & Resend Login?', AppLanguage.hi: 'पासवर्ड रीसेट कर भेजें?', AppLanguage.gu: 'પાસવર્ડ રીસેટ કરી મોકલવો?'},
    'resend_login_desc': {
      AppLanguage.en: 'This generates a new temporary password for this student (their previous password will stop working). You can then share it on WhatsApp or copy it.',
      AppLanguage.hi: 'इससे छात्र के लिए नया अस्थायी पासवर्ड बनेगा (पुराना पासवर्ड बंद हो जाएगा)। फिर आप इसे व्हाट्सऐप पर भेज या कॉपी कर सकते हैं।',
      AppLanguage.gu: 'આનાથી વિદ્યાર્થી માટે નવો અસ્થાયી પાસવર્ડ બનશે (જૂનો પાસવર્ડ બંધ થઈ જશે). પછી તમે તેને વૉટ્સએપ પર મોકલી કે કૉપિ કરી શકશો.',
    },
    'generate_and_share': {AppLanguage.en: 'Reset & Show Login', AppLanguage.hi: 'रीसेट कर लॉग इन दिखाएँ', AppLanguage.gu: 'રીસેટ કરી લૉગ ઇન બતાવો'},
    'credentials_ready': {AppLanguage.en: 'Login Credentials Ready!', AppLanguage.hi: 'लॉग इन जानकारी तैयार!', AppLanguage.gu: 'લૉગ ઇન વિગતો તૈયાર!'},
    'student_code_label': {AppLanguage.en: 'Student Code', AppLanguage.hi: 'छात्र कोड', AppLanguage.gu: 'વિદ્યાર્થી કોડ'},
    'login_phone_label': {AppLanguage.en: 'Login Phone', AppLanguage.hi: 'लॉग इन फ़ोन', AppLanguage.gu: 'લૉગ ઇન ફોન'},
    'temp_password_label': {AppLanguage.en: 'Temp Password', AppLanguage.hi: 'अस्थायी पासवर्ड', AppLanguage.gu: 'અસ્થાયી પાસવર્ડ'},
    'share_credentials_hint': {
      AppLanguage.en: 'Share these credentials with the student. They will be asked to change the password on first login.',
      AppLanguage.hi: 'यह लॉग इन जानकारी छात्र को भेजें। पहली बार लॉग इन करने पर उन्हें पासवर्ड बदलना होगा।',
      AppLanguage.gu: 'આ લૉગ ઇન વિગતો વિદ્યાર્થીને મોકલો. પહેલી વાર લૉગ ઇન કરતી વખતે તેમને પાસવર્ડ બદલવો પડશે.',
    },
    'credentials_copied': {AppLanguage.en: 'Login credentials copied!', AppLanguage.hi: 'लॉग इन जानकारी कॉपी हो गई!', AppLanguage.gu: 'લૉગ ઇન વિગતો કૉપિ થઈ!'},
    'copy': {AppLanguage.en: 'Copy', AppLanguage.hi: 'कॉपी', AppLanguage.gu: 'કૉપિ'},

    // ── Accounting ───────────────────────────────────────────────────────────
    'this_month': {AppLanguage.en: 'This Month', AppLanguage.hi: 'इस माह', AppLanguage.gu: 'આ મહિને'},
    'last_month': {AppLanguage.en: 'Last Month', AppLanguage.hi: 'पिछला माह', AppLanguage.gu: 'ગયા મહિને'},
    'this_year': {AppLanguage.en: 'This Year', AppLanguage.hi: 'इस वर्ष', AppLanguage.gu: 'આ વર્ષે'},
    'net_fee_collected': {AppLanguage.en: 'Net Fee Collected', AppLanguage.hi: 'कुल शुद्ध आय', AppLanguage.gu: 'કુલ ચોખ્ખી આવક'},
    'student_fees': {AppLanguage.en: 'Student Fees', AppLanguage.hi: 'छात्र फ़ीस', AppLanguage.gu: 'વિદ્યાર્થી ફી'},
    'student_fee': {AppLanguage.en: 'Student Fee', AppLanguage.hi: 'छात्र फ़ीस', AppLanguage.gu: 'વિદ્યાર્થી ફી'},
    'fee_refund': {AppLanguage.en: 'Fee Refund', AppLanguage.hi: 'फ़ीस रिफ़ंड', AppLanguage.gu: 'ફી રિફંડ'},
    'total_expenses': {AppLanguage.en: 'Total Expenses', AppLanguage.hi: 'कुल खर्च', AppLanguage.gu: 'કુલ ખર્ચ'},
    'net_profit': {AppLanguage.en: 'Net Profit', AppLanguage.hi: 'शुद्ध लाभ', AppLanguage.gu: 'ચોખ્ખો નફો'},
    'income_minus_expenses': {AppLanguage.en: 'Income − Expenses', AppLanguage.hi: 'आय − खर्च', AppLanguage.gu: 'આવક − ખર્ચ'},
    'pending_student_dues': {AppLanguage.en: 'Pending Student Dues', AppLanguage.hi: 'छात्रों की बकाया फ़ीस', AppLanguage.gu: 'વિદ્યાર્થીઓની બાકી ફી'},
    'total_billed': {AppLanguage.en: 'Total Billed', AppLanguage.hi: 'कुल बिल', AppLanguage.gu: 'કુલ બિલ'},
    'income_summary': {AppLanguage.en: 'Income Summary', AppLanguage.hi: 'आय सारांश', AppLanguage.gu: 'આવક સારાંશ'},
    'total_income': {AppLanguage.en: 'Total Income', AppLanguage.hi: 'कुल आय', AppLanguage.gu: 'કુલ આવક'},
    'income': {AppLanguage.en: 'Income', AppLanguage.hi: 'आय', AppLanguage.gu: 'આવક'},
    'expenses': {AppLanguage.en: 'Expenses', AppLanguage.hi: 'खर्च', AppLanguage.gu: 'ખર્ચ'},
    'monthly_income_vs_exp': {AppLanguage.en: 'Monthly Income vs Expenses', AppLanguage.hi: 'मासिक आय बनाम खर्च', AppLanguage.gu: 'માસિક આવક વિ. ખર્ચ'},
    'expenses_by_category': {AppLanguage.en: 'Expenses by Category', AppLanguage.hi: 'श्रेणी के अनुसार खर्च', AppLanguage.gu: 'શ્રેણી મુજબ ખર્ચ'},
    'transaction_history': {AppLanguage.en: 'Transaction History', AppLanguage.hi: 'लेनदेन इतिहास', AppLanguage.gu: 'લેવડદેવડ ઇતિહાસ'},
    'no_transactions_period': {AppLanguage.en: 'No transactions in this period.', AppLanguage.hi: 'इस अवधि में कोई लेनदेन नहीं है।', AppLanguage.gu: 'આ સમયગાળામાં કોઈ લેવડદેવડ નથી.'},
    'bal_short': {AppLanguage.en: 'Bal', AppLanguage.hi: 'शेष', AppLanguage.gu: 'બેલેન્સ'},
    'trips_unit': {AppLanguage.en: 'trips', AppLanguage.hi: 'ट्रिप', AppLanguage.gu: 'ટ્રિપ'},

    // ── Expenses ─────────────────────────────────────────────────────────────
    'category': {AppLanguage.en: 'Category', AppLanguage.hi: 'श्रेणी', AppLanguage.gu: 'શ્રેણી'},
    'title_expense_hint': {AppLanguage.en: 'Title (e.g. Diesel Refill)', AppLanguage.hi: 'शीर्षक (जैसे डीज़ल)', AppLanguage.gu: 'શીર્ષક (દા.ત. ડીઝલ)'},
    'bus_optional': {AppLanguage.en: 'Bus (Optional)', AppLanguage.hi: 'बस (वैकल्पिक)', AppLanguage.gu: 'બસ (વૈકલ્પિક)'},
    'general_office': {AppLanguage.en: 'General / Office', AppLanguage.hi: 'सामान्य / ऑफ़िस', AppLanguage.gu: 'સામાન્ય / ઓફિસ'},
    'vendor_payee': {AppLanguage.en: 'Vendor / Payee', AppLanguage.hi: 'विक्रेता / पाने वाला', AppLanguage.gu: 'વેપારી / મેળવનાર'},
    'bill_ref_no': {AppLanguage.en: 'Bill / Reference No.', AppLanguage.hi: 'बिल / रेफ़रेंस नं.', AppLanguage.gu: 'બિલ / રેફરન્સ નં.'},
    'save_expense': {AppLanguage.en: 'Save Expense', AppLanguage.hi: 'खर्च सेव करें', AppLanguage.gu: 'ખર્ચ સાચવો'},
    'expense_logged': {AppLanguage.en: 'Expense logged', AppLanguage.hi: 'खर्च दर्ज हो गया', AppLanguage.gu: 'ખર્ચ નોંધાયો'},
    'upload_bill_photo': {AppLanguage.en: 'Upload Bill Photo', AppLanguage.hi: 'बिल फ़ोटो अपलोड करें', AppLanguage.gu: 'બિલ ફોટો અપલોડ કરો'},
    'bill_photo_uploaded': {AppLanguage.en: 'Bill photo uploaded', AppLanguage.hi: 'बिल फ़ोटो अपलोड हो गई', AppLanguage.gu: 'બિલ ફોટો અપલોડ થયો'},
    'void_expense': {AppLanguage.en: 'Void Expense', AppLanguage.hi: 'खर्च रद्द करें', AppLanguage.gu: 'ખર્ચ રદ કરો'},
    'void_reason': {AppLanguage.en: 'Void Reason', AppLanguage.hi: 'रद्द करने का कारण', AppLanguage.gu: 'રદ કરવાનું કારણ'},
    'total_posted_expenses': {AppLanguage.en: 'Total Posted Expenses', AppLanguage.hi: 'कुल दर्ज खर्च', AppLanguage.gu: 'કુલ નોંધાયેલ ખર્ચ'},
    'no_expenses_period': {AppLanguage.en: 'No expenses logged in this period', AppLanguage.hi: 'इस अवधि में कोई खर्च दर्ज नहीं है', AppLanguage.gu: 'આ સમયગાળામાં કોઈ ખર્ચ નથી'},
    'no_expenses_msg': {
      AppLanguage.en: 'Tap "Log Expense" to record fuel, salaries, repairs, or misc costs.',
      AppLanguage.hi: 'ईंधन, वेतन, मरम्मत या अन्य खर्च दर्ज करने के लिए "खर्च लिखें" पर टैप करें।',
      AppLanguage.gu: 'ઇંધણ, પગાર, રિપેરિંગ કે અન્ય ખર્ચ નોંધવા "ખર્ચ નોંધો" પર ટેપ કરો.',
    },

    // ── Fee Reminders ────────────────────────────────────────────────────────
    'send_reminders_tab': {AppLanguage.en: 'Send Reminders', AppLanguage.hi: 'रिमाइंडर भेजें', AppLanguage.gu: 'રિમાઇન્ડર મોકલો'},
    'history_tab': {AppLanguage.en: 'History', AppLanguage.hi: 'इतिहास', AppLanguage.gu: 'ઇતિહાસ'},
    'ay_and_months': {AppLanguage.en: 'Academic Year & Month(s)', AppLanguage.hi: 'शैक्षणिक वर्ष और महीने', AppLanguage.gu: 'શૈક્ષણિક વર્ષ અને મહિના'},
    'ay_only_pending_hint': {
      AppLanguage.en: 'Only pending students in AY {ay} receive alerts.',
      AppLanguage.hi: 'केवल AY {ay} में बकाया छात्रों को अलर्ट जाएगा।',
      AppLanguage.gu: 'ફક્ત AY {ay} ના બાકી વિદ્યાર્થીઓને એલર્ટ જશે.',
    },
    'tick_one_month': {AppLanguage.en: 'Tick at least one month', AppLanguage.hi: 'कम से कम एक महीना चुनें', AppLanguage.gu: 'ઓછામાં ઓછો એક મહિનો પસંદ કરો'},
    'no_pending_students': {AppLanguage.en: 'No Pending Students', AppLanguage.hi: 'कोई बकाया छात्र नहीं', AppLanguage.gu: 'કોઈ બાકી વિદ્યાર્થી નથી'},
    'send_reminder_to_n': {
      AppLanguage.en: 'Send Reminder to {n} Pending Student(s)',
      AppLanguage.hi: '{n} बकाया छात्र(ओं) को रिमाइंडर भेजें',
      AppLanguage.gu: '{n} બાકી વિદ્યાર્થી(ઓ)ને રિમાઇન્ડર મોકલો',
    },
    'send_reminder_btn': {AppLanguage.en: 'Send Reminder Notification', AppLanguage.hi: 'रिमाइंडर नोटिफिकेशन भेजें', AppLanguage.gu: 'રિમાઇન્ડર નોટિફિકેશન મોકલો'},
    'notification_title': {AppLanguage.en: 'Notification Title', AppLanguage.hi: 'सूचना शीर्षक', AppLanguage.gu: 'નોટિફિકેશન શીર્ષક'},
    'message_label': {AppLanguage.en: 'Message', AppLanguage.hi: 'संदेश', AppLanguage.gu: 'સંદેશ'},
    'fee_status_title': {AppLanguage.en: 'Fee Status', AppLanguage.hi: 'फ़ीस स्थिति', AppLanguage.gu: 'ફી સ્થિતિ'},
    'paid_skip_notice': {
      AppLanguage.en: 'Paid in AY {ay} — will not be notified',
      AppLanguage.hi: 'AY {ay} में भुगतान पूर्ण — सूचना नहीं जाएगी',
      AppLanguage.gu: 'AY {ay} માં ચૂકવેલ — એલર્ટ નહીં જાય',
    },
    'push_ready': {AppLanguage.en: 'Push ready', AppLanguage.hi: 'पुश तैयार', AppLanguage.gu: 'પુશ તૈયાર'},
    'in_app_only': {AppLanguage.en: 'In-app only', AppLanguage.hi: 'केवल ऐप में', AppLanguage.gu: 'ફક્ત એપમાં'},
    'no_reminders_sent': {AppLanguage.en: 'No reminder batches sent yet', AppLanguage.hi: 'अभी कोई रिमाइंडर नहीं भेजा गया', AppLanguage.gu: 'હજી કોઈ રિમાઇન્ડર મોકલાયું નથી'},
    'select_month_title': {AppLanguage.en: 'Select month(s) in AY {ay}', AppLanguage.hi: 'AY {ay} के महीने चुनें', AppLanguage.gu: 'AY {ay} ના મહિના પસંદ કરો'},
    'select_month_msg': {
      AppLanguage.en: 'Check one or more months to see who still has pending fees for this academic year.',
      AppLanguage.hi: 'बकाया फ़ीस वाले छात्र देखने के लिए एक या अधिक महीने चुनें।',
      AppLanguage.gu: 'બાકી ફી વાળા વિદ્યાર્થીઓ જોવા એક કે વધુ મહિના પસંદ કરો.',
    },

    // ── Announcements ────────────────────────────────────────────────────────
    'new_announcement': {AppLanguage.en: 'New Announcement', AppLanguage.hi: 'नई सूचना', AppLanguage.gu: 'નવી જાહેરાત'},
    'sends_to_all_n': {
      AppLanguage.en: 'Sends to all {n} approved student(s)',
      AppLanguage.hi: 'सभी {n} स्वीकृत छात्रों को भेजी जाएगी',
      AppLanguage.gu: 'બધા {n} મંજૂર વિદ્યાર્થીઓને મોકલાશે',
    },
    'title_label': {AppLanguage.en: 'Title', AppLanguage.hi: 'शीर्षक', AppLanguage.gu: 'શીર્ષક'},
    'title_ann_hint': {AppLanguage.en: 'e.g. Bus Timing Update', AppLanguage.hi: 'जैसे बस समय में बदलाव', AppLanguage.gu: 'દા.ત. બસ સમયમાં ફેરફાર'},
    'message_ann_hint': {AppLanguage.en: 'Write your message for all students...', AppLanguage.hi: 'सभी छात्रों के लिए अपना संदेश लिखें...', AppLanguage.gu: 'બધા વિદ્યાર્થીઓ માટે તમારો સંદેશ લખો...'},
    'send_announcement': {AppLanguage.en: 'Send Announcement', AppLanguage.hi: 'सूचना भेजें', AppLanguage.gu: 'જાહેરાત મોકલો'},
    'send_announcement_q': {AppLanguage.en: 'Send Announcement?', AppLanguage.hi: 'सूचना भेजें?', AppLanguage.gu: 'જાહેરાત મોકલવી છે?'},
    'sent_announcements': {AppLanguage.en: 'Sent Announcements', AppLanguage.hi: 'भेजी गई सूचनाएँ', AppLanguage.gu: 'મોકલેલી જાહેરાતો'},
    'no_announcements_yet': {AppLanguage.en: 'No announcements sent yet', AppLanguage.hi: 'अभी कोई सूचना नहीं भेजी गई', AppLanguage.gu: 'હજી કોઈ જાહેરાત મોકલાઈ નથી'},
    'announcements_empty_msg': {
      AppLanguage.en: 'Messages you broadcast to students will appear here.',
      AppLanguage.hi: 'छात्रों को भेजी गई सभी सूचनाएँ यहाँ दिखेंगी।',
      AppLanguage.gu: 'વિદ્યાર્થીઓને મોકલેલા સંદેશા અહીં દેખાશે.',
    },

    // ── Routes, Trips & Stops ────────────────────────────────────────────────
    'trips': {AppLanguage.en: 'Trips', AppLanguage.hi: 'ट्रिप', AppLanguage.gu: 'ટ્રિપ'},
    'stops': {AppLanguage.en: 'Stops', AppLanguage.hi: 'स्टॉप', AppLanguage.gu: 'સ્ટોપ'},
    'buses': {AppLanguage.en: 'Buses', AppLanguage.hi: 'बसें', AppLanguage.gu: 'બસો'},
    'add_trip': {AppLanguage.en: 'Add Trip', AppLanguage.hi: 'ट्रिप जोड़ें', AppLanguage.gu: 'ટ્રિપ ઉમેરો'},
    'new_route': {AppLanguage.en: 'New Route', AppLanguage.hi: 'नया रूट', AppLanguage.gu: 'નવો રૂટ'},
    'add_new_route': {AppLanguage.en: 'Add New Route', AppLanguage.hi: 'नया रूट जोड़ें', AppLanguage.gu: 'નવો રૂટ ઉમેરો'},
    'add_new_trip': {AppLanguage.en: 'Add New Trip', AppLanguage.hi: 'नई ट्रिप जोड़ें', AppLanguage.gu: 'નવી ટ્રિપ ઉમેરો'},
    'add_stop': {AppLanguage.en: 'Add Stop', AppLanguage.hi: 'स्टॉप जोड़ें', AppLanguage.gu: 'સ્ટોપ ઉમેરો'},
    'add_bus': {AppLanguage.en: 'Add Bus', AppLanguage.hi: 'बस जोड़ें', AppLanguage.gu: 'બસ ઉમેરો'},
    'all_trips': {AppLanguage.en: 'All Trips', AppLanguage.hi: 'सभी ट्रिप', AppLanguage.gu: 'બધી ટ્રિપ'},
    'trips_tip': {
      AppLanguage.en: 'Tap any trip to see & edit its stops and timings. Use New Route to create an independent bus route.',
      AppLanguage.hi: 'किसी भी ट्रिप पर टैप करके उसके स्टॉप और समय बदलें। अलग रूट बनाने के लिए नया रूट दबाएँ।',
      AppLanguage.gu: 'કોઈપણ ટ્રિપ પર ટેપ કરી તેના સ્ટોપ અને સમય બદલો. નવો રૂટ બનાવવા "નવો રૂટ" દબાવો.',
    },
    'no_trips_yet': {AppLanguage.en: 'No trips configured yet', AppLanguage.hi: 'अभी कोई ट्रिप नहीं है', AppLanguage.gu: 'હજી કોઈ ટ્રિપ નથી'},
    'no_stops_trip': {AppLanguage.en: 'No stops on this trip yet', AppLanguage.hi: 'इस ट्रिप में अभी कोई स्टॉप नहीं है', AppLanguage.gu: 'આ ટ્રિપમાં હજી કોઈ સ્ટોપ નથી'},
    'no_timings': {AppLanguage.en: 'No timings set yet', AppLanguage.hi: 'समय सेट नहीं है', AppLanguage.gu: 'સમય સેટ નથી'},
    'pickup': {AppLanguage.en: 'Pickup', AppLanguage.hi: 'पिकअप', AppLanguage.gu: 'પિકઅપ'},
    'drop': {AppLanguage.en: 'Drop', AppLanguage.hi: 'ड्रॉप', AppLanguage.gu: 'ડ્રોપ'},
    'open_route': {AppLanguage.en: 'Open Route', AppLanguage.hi: 'रूट खोलें', AppLanguage.gu: 'રૂટ ખોલો'},
    'edit_stop': {AppLanguage.en: 'Edit Stop', AppLanguage.hi: 'स्टॉप बदलें', AppLanguage.gu: 'સ્ટોપ બદલો'},
    'delete_stop': {AppLanguage.en: 'Delete Stop?', AppLanguage.hi: 'स्टॉप हटाएँ?', AppLanguage.gu: 'સ્ટોપ કાઢી નાખો?'},
    'delete_trip_q': {AppLanguage.en: 'Delete Trip?', AppLanguage.hi: 'ट्रिप हटाएँ?', AppLanguage.gu: 'ટ્રિપ કાઢી નાખો?'},
    'edit_route_details': {AppLanguage.en: 'Edit Route Details', AppLanguage.hi: 'रूट विवरण बदलें', AppLanguage.gu: 'રૂટ વિગતો બદલો'},
    'delete_entire_route_q': {AppLanguage.en: 'Delete Entire Route?', AppLanguage.hi: 'पूरा रूट हटाएँ?', AppLanguage.gu: 'આખો રૂટ કાઢી નાખો?'},
    'route_label': {AppLanguage.en: 'Route', AppLanguage.hi: 'रूट', AppLanguage.gu: 'રૂટ'},
    'reorder': {AppLanguage.en: 'Reorder', AppLanguage.hi: 'क्रम बदलें', AppLanguage.gu: 'ક્રમ બદલો'},
    'stop_added_synced': {
      AppLanguage.en: 'Stop added to route!',
      AppLanguage.hi: 'स्टॉप रूट में जुड़ गया!',
      AppLanguage.gu: 'સ્ટોપ રૂટમાં ઉમેરાયો!',
    },
    'select_trip_stops': {AppLanguage.en: 'Select a trip to manage its stops', AppLanguage.hi: 'स्टॉप मैनेज करने के लिए ट्रिप चुनें', AppLanguage.gu: 'સ્ટોપ મેનેજ કરવા માટે ટ્રિપ પસંદ કરો'},
    'timings': {AppLanguage.en: 'Timings', AppLanguage.hi: 'समय', AppLanguage.gu: 'સમય'},
    'bus': {AppLanguage.en: 'Bus', AppLanguage.hi: 'बस', AppLanguage.gu: 'બસ'},
    'driver': {AppLanguage.en: 'Driver', AppLanguage.hi: 'ड्राइवर', AppLanguage.gu: 'ડ્રાઇવર'},
    'trip_route': {AppLanguage.en: 'Trip Route', AppLanguage.hi: 'ट्रिप रूट', AppLanguage.gu: 'ટ્રિપ રૂટ'},

    // ── Admissions & Form Builder ────────────────────────────────────────────
    'student_form_link': {AppLanguage.en: 'Student Admission Form Link', AppLanguage.hi: 'छात्र एडमिशन फ़ॉर्म लिंक', AppLanguage.gu: 'વિદ્યાર્થી એડમિશન ફોર્મ લિંક'},
    'edit_new_form': {AppLanguage.en: 'Edit / New Form', AppLanguage.hi: 'फ़ॉर्म बदलें / नया', AppLanguage.gu: 'ફોર્મ બદલો / નવું'},
    'add_form': {AppLanguage.en: 'Add Form', AppLanguage.hi: 'फ़ॉर्म जोड़ें', AppLanguage.gu: 'ફોર્મ ઉમેરો'},
    'new_form': {AppLanguage.en: 'New Form', AppLanguage.hi: 'नया फ़ॉर्म', AppLanguage.gu: 'નવું ફોર્મ'},
    'edit_form': {AppLanguage.en: 'Edit Form', AppLanguage.hi: 'फ़ॉर्म बदलें', AppLanguage.gu: 'ફોર્મ બદલો'},
    'approve': {AppLanguage.en: 'Approve', AppLanguage.hi: 'मंज़ूर करें', AppLanguage.gu: 'મંજૂર કરો'},
    'reject': {AppLanguage.en: 'Reject', AppLanguage.hi: 'अस्वीकार', AppLanguage.gu: 'નામંજૂર'},
    'pending': {AppLanguage.en: 'PENDING', AppLanguage.hi: 'लंबित', AppLanguage.gu: 'બાકી'},
    'approved': {AppLanguage.en: 'APPROVED', AppLanguage.hi: 'स्वीकृत', AppLanguage.gu: 'મંજૂર'},
    'rejected': {AppLanguage.en: 'REJECTED', AppLanguage.hi: 'अस्वीकृत', AppLanguage.gu: 'નામંજૂર'},
    'open_status': {AppLanguage.en: 'OPEN', AppLanguage.hi: 'चालू', AppLanguage.gu: 'ચાલુ'},
    'closed_status': {AppLanguage.en: 'CLOSED', AppLanguage.hi: 'बंद', AppLanguage.gu: 'બંધ'},
    'form_title': {AppLanguage.en: 'Form Title *', AppLanguage.hi: 'फ़ॉर्म शीर्षक *', AppLanguage.gu: 'ફોર્મ શીર્ષક *'},
    'form_description': {AppLanguage.en: 'Form Description (optional)', AppLanguage.hi: 'फ़ॉर्म विवरण (वैकल्पिक)', AppLanguage.gu: 'ફોર્મ વર્ણન (વૈકલ્પિક)'},
    'accepting_responses': {AppLanguage.en: 'Accepting responses', AppLanguage.hi: 'आवेदन स्वीकार कर रहे हैं', AppLanguage.gu: 'અરજીઓ સ્વીકારી રહ્યા છીએ'},
    'add_stop_opt': {AppLanguage.en: 'Add stop', AppLanguage.hi: 'स्टॉप जोड़ें', AppLanguage.gu: 'સ્ટોપ ઉમેરો'},
    'add_trip_opt': {AppLanguage.en: 'Add trip', AppLanguage.hi: 'ट्रिप जोड़ें', AppLanguage.gu: 'ટ્રિપ ઉમેરો'},
    'create_form_btn': {AppLanguage.en: 'Create Form', AppLanguage.hi: 'फ़ॉर्म बनाएँ', AppLanguage.gu: 'ફોર્મ બનાવો'},
    'save_form_btn': {AppLanguage.en: 'Save Form Changes', AppLanguage.hi: 'फ़ॉर्म बदलाव सेव करें', AppLanguage.gu: 'ફોર્મ ફેરફાર સાચવો'},
    'standard_fields': {
      AppLanguage.en: 'Standard Student Fields (Always Included)',
      AppLanguage.hi: 'सामान्य छात्र विवरण (हमेशा शामिल)',
      AppLanguage.gu: 'સામાન્ય વિદ્યાર્થી વિગતો (હંમેશા સામેલ)',
    },
    'new_admission_form': {AppLanguage.en: 'New Admission Form', AppLanguage.hi: 'नया एडमिशन फ़ॉर्म', AppLanguage.gu: 'નવું એડમિશન ફોર્મ'},
    'edit_admission_form': {AppLanguage.en: 'Edit Admission Form', AppLanguage.hi: 'एडमिशन फ़ॉर्म संपादित करें', AppLanguage.gu: 'એડમિશન ફોર્મ સંપાદિત કરો'},
    'stops_builder_hint': {
      AppLanguage.en: 'Standalone form options — separate from Bus Routes & Trips.',
      AppLanguage.hi: 'अलग फ़ॉर्म विकल्प — बस रूट और ट्रिप से स्वतंत्र।',
      AppLanguage.gu: 'સ્વતંત્ર ફોર્મ વિકલ્પો — બસ રૂટ અને ટ્રિપથી અલગ.',
    },
    'trips_builder_hint': {
      AppLanguage.en: 'Standalone trip options shown to students on this form.',
      AppLanguage.hi: 'इस फ़ॉर्म पर छात्रों को दिखने वाले स्वतंत्र ट्रिप विकल्प।',
      AppLanguage.gu: 'આ ફોર્મ પર વિદ્યાર્થીઓને દેખાતા સ્વતંત્ર ટ્રિપ વિકલ્પો.',
    },
    'search_admissions': {
      AppLanguage.en: 'Search name, phone, stop, dept...',
      AppLanguage.hi: 'नाम, फ़ोन, स्टॉप, विभाग खोजें...',
      AppLanguage.gu: 'નામ, ફોન, સ્ટોપ, વિભાગ શોધો...',
    },
    'student_approved_title': {AppLanguage.en: 'Student Approved!', AppLanguage.hi: 'छात्र मंज़ूर हो गया!', AppLanguage.gu: 'વિદ્યાર્થી મંજૂર થયો!'},
    'import_from_route': {
      AppLanguage.en: 'Import Stops & Trips from Route (One-time Copy)',
      AppLanguage.hi: 'रूट से स्टॉप और ट्रिप कॉपी करें (एक बार)',
      AppLanguage.gu: 'રૂટમાંથી સ્ટોપ અને ટ્રિપ કૉપિ કરો (એક વાર)',
    },

    // ── Student Shell, Route, Fees & Profile ─────────────────────────────────
    'my_bus_route': {AppLanguage.en: 'My Bus Route', AppLanguage.hi: 'मेरा बस रूट', AppLanguage.gu: 'મારો બસ રૂટ'},
    'fee_details_receipts': {AppLanguage.en: 'Fee Details & Receipts', AppLanguage.hi: 'फ़ीस विवरण और रसीद', AppLanguage.gu: 'ફી વિગતો અને રસીદ'},
    'student_profile_card': {AppLanguage.en: 'Student Profile Card', AppLanguage.hi: 'छात्र प्रोफ़ाइल कार्ड', AppLanguage.gu: 'વિદ્યાર્થી પ્રોફાઇલ કાર્ડ'},
    'bus_route': {AppLanguage.en: 'Bus Route', AppLanguage.hi: 'बस रूट', AppLanguage.gu: 'બસ રૂટ'},
    'fees': {AppLanguage.en: 'Fees', AppLanguage.hi: 'फ़ीस', AppLanguage.gu: 'ફી'},
    'profile_card': {AppLanguage.en: 'Profile Card', AppLanguage.hi: 'प्रोफ़ाइल', AppLanguage.gu: 'પ્રોફાઇલ'},
    'pending_balance': {AppLanguage.en: 'Pending Balance', AppLanguage.hi: 'बकाया राशि', AppLanguage.gu: 'બાકી રકમ'},
    'total_paid': {AppLanguage.en: 'Total Paid', AppLanguage.hi: 'कुल भुगतान', AppLanguage.gu: 'કુલ ચૂકવેલ'},
    'all_clear': {AppLanguage.en: 'All clear!', AppLanguage.hi: 'सब चुका दिया!', AppLanguage.gu: 'બધું ચૂકવાયેલ!'},
    'monthly_label': {AppLanguage.en: 'Monthly', AppLanguage.hi: 'मासिक', AppLanguage.gu: 'માસિક'},
    'payments_receipts_tab': {AppLanguage.en: 'Payments & Receipts', AppLanguage.hi: 'भुगतान और रसीद', AppLanguage.gu: 'ચુકવણી અને રસીદ'},
    'monthly_dues_tab': {AppLanguage.en: 'Monthly Dues', AppLanguage.hi: 'मासिक बकाया', AppLanguage.gu: 'માસિક બાકી'},
    'no_payments_student': {AppLanguage.en: 'No payments recorded yet', AppLanguage.hi: 'अभी कोई भुगतान दर्ज नहीं है', AppLanguage.gu: 'હજી કોઈ ચુકવણી નોંધાઈ નથી'},
    'no_payments_student_msg': {
      AppLanguage.en: 'Once Admin logs your fee payment, your receipt will appear here.',
      AppLanguage.hi: 'एडमिन द्वारा फ़ीस दर्ज करने पर आपकी रसीद यहाँ दिखेगी।',
      AppLanguage.gu: 'એડમિન ફી નોંધશે એટલે તમારી રસીદ અહીં દેખાશે.',
    },
    'student_label': {AppLanguage.en: 'Student', AppLanguage.hi: 'छात्र', AppLanguage.gu: 'વિદ્યાર્થી'},
    'for_month': {AppLanguage.en: 'For', AppLanguage.hi: 'माह', AppLanguage.gu: 'માટે'},
    'view_receipt': {AppLanguage.en: 'View Receipt', AppLanguage.hi: 'रसीद देखें', AppLanguage.gu: 'રસીદ જુઓ'},
    'share_receipt': {AppLanguage.en: 'Share Receipt', AppLanguage.hi: 'रसीद शेयर करें', AppLanguage.gu: 'રસીદ શેર કરો'},
    'no_monthly_dues': {AppLanguage.en: 'No monthly dues generated yet', AppLanguage.hi: 'अभी कोई मासिक बकाया नहीं बना', AppLanguage.gu: 'હજી કોઈ માસિક બાકી બન્યું નથી'},
    'base_label': {AppLanguage.en: 'Base', AppLanguage.hi: 'मूल', AppLanguage.gu: 'મૂળ'},
    'paid_label': {AppLanguage.en: 'Paid', AppLanguage.hi: 'भुगतान', AppLanguage.gu: 'ચૂકવેલ'},
    'pending_label': {AppLanguage.en: 'Pending', AppLanguage.hi: 'बकाया', AppLanguage.gu: 'બાકી'},
    'due_date': {AppLanguage.en: 'Due Date', AppLanguage.hi: 'अंतिम तिथि', AppLanguage.gu: 'છેલ્લી તારીખ'},
    'no_trip_assigned': {AppLanguage.en: 'No bus trip assigned yet', AppLanguage.hi: 'अभी कोई बस ट्रिप नहीं मिली', AppLanguage.gu: 'હજી કોઈ બસ ટ્રિપ મળી નથી'},
    'no_trip_assigned_msg': {
      AppLanguage.en: 'Please contact VR Travels Admin to assign your trip and pickup stop.',
      AppLanguage.hi: 'अपनी ट्रिप और पिकअप स्टॉप के लिए कृपया VR Travels एडमिन से संपर्क करें।',
      AppLanguage.gu: 'તમારી ટ્રિપ અને પિકઅપ સ્ટોપ માટે કૃપા કરીને VR Travels એડમિનનો સંપર્ક કરો.',
    },
    'departs': {AppLanguage.en: 'Departs', AppLanguage.hi: 'प्रस्थान', AppLanguage.gu: 'ઉપડવાનો સમય'},
    'arrives': {AppLanguage.en: 'Arrives', AppLanguage.hi: 'आगमन', AppLanguage.gu: 'પહોંચવાનો સમય'},
    'your_pickup_stop': {AppLanguage.en: 'YOUR PICK UP (STOP)', AppLanguage.hi: 'आपका पिकअप स्टॉप', AppLanguage.gu: 'તમારો પિકઅપ સ્ટોપ'},
    'pickup_eta': {AppLanguage.en: 'Pickup ETA', AppLanguage.hi: 'पिकअप समय', AppLanguage.gu: 'પિકઅપ સમય'},
    'driver_pending': {AppLanguage.en: 'Driver details pending', AppLanguage.hi: 'ड्राइवर विवरण लंबित', AppLanguage.gu: 'ડ્રાઇવર વિગત બાકી'},
    'bus_driver': {AppLanguage.en: 'Bus Driver', AppLanguage.hi: 'बस ड्राइवर', AppLanguage.gu: 'બસ ડ્રાઇવર'},
    'phone_not_updated': {AppLanguage.en: 'Phone not updated yet', AppLanguage.hi: 'फ़ोन नंबर उपलब्ध नहीं', AppLanguage.gu: 'ફોન નંબર અપડેટ નથી'},
    'call_driver': {AppLanguage.en: 'Call Driver', AppLanguage.hi: 'ड्राइवर को कॉल करें', AppLanguage.gu: 'ડ્રાઇવરને કૉલ કરો'},
    'all_route_stops': {AppLanguage.en: 'All Route Stops', AppLanguage.hi: 'सभी रूट स्टॉप', AppLanguage.gu: 'બધા રૂટ સ્ટોપ'},
    'your_boarding_stop': {AppLanguage.en: 'Your assigned boarding stop', AppLanguage.hi: 'आपका निर्धारित पिकअप स्टॉप', AppLanguage.gu: 'તમારો નિર્ધારિત પિકઅપ સ્ટોપ'},
    'student_bus_pass': {AppLanguage.en: 'STUDENT BUS PASS', AppLanguage.hi: 'छात्र बस पास', AppLanguage.gu: 'વિદ્યાર્થી બસ પાસ'},
    'student_id': {AppLanguage.en: 'Student ID', AppLanguage.hi: 'छात्र आईडी', AppLanguage.gu: 'વિદ્યાર્થી આઈડી'},
    'pickup_stop_label': {AppLanguage.en: 'Pick Up (Stop)', AppLanguage.hi: 'पिकअप स्टॉप', AppLanguage.gu: 'પિકઅપ સ્ટોપ'},
    'trip_label': {AppLanguage.en: 'Trip', AppLanguage.hi: 'ट्रिप', AppLanguage.gu: 'ટ્રિપ'},
    'monthly_fee': {AppLanguage.en: 'Monthly Fee', AppLanguage.hi: 'मासिक फ़ीस', AppLanguage.gu: 'માસિક ફી'},
    'qr_hint': {
      AppLanguage.en: 'Show this pass QR for boarding verification',
      AppLanguage.hi: 'बस में चढ़ते समय यह QR पास दिखाएँ',
      AppLanguage.gu: 'બસમાં ચડતી વખતે આ QR પાસ બતાવો',
    },

    // ── Error Pages & Offline Cache Banner ───────────────────────────────────
    'err_offline_title': {
      AppLanguage.en: 'No Internet / Server Unreachable',
      AppLanguage.hi: 'इंटरनेट या सर्वर उपलब्ध नहीं है',
      AppLanguage.gu: 'ઇન્ટરનેટ અથવા સર્વર ઉપલબ્ધ નથી',
    },
    'err_offline_hint': {
      AppLanguage.en: 'Please check your mobile data or Wi-Fi and tap Retry. Previously opened screens remain saved on your phone.',
      AppLanguage.hi: 'कृपया अपना मोबाइल डेटा या वाई-फ़ाई जांचें और पुनः प्रयास करें। पहले खोले गए पेज फ़ोन में सुरक्षित हैं।',
      AppLanguage.gu: 'કૃપા કરીને તમારું મોબાઇલ ડેટા અથવા વાઇ-ફાઇ તપાસો અને ફરી પ્રયાસ કરો. પહેલા ખોલેલા પેજ ફોનમાં સાચવેલા છે.',
    },
    'err_timeout_title': {
      AppLanguage.en: 'Connection Timed Out',
      AppLanguage.hi: 'कनेक्शन का समय समाप्त',
      AppLanguage.gu: 'કનેક્શનનો સમય પૂર્ણ થયો',
    },
    'err_timeout_hint': {
      AppLanguage.en: 'The server is taking too long to respond. Please try again in a moment.',
      AppLanguage.hi: 'सर्वर से जवाब आने में अधिक समय लग रहा है। कृपया थोड़ी देर में पुनः प्रयास करें।',
      AppLanguage.gu: 'સર્વરમાંથી જવાબ આવવામાં વધુ સમય લાગી રહ્યો છે. કૃપા કરીને થોડી વાર પછી ફરી પ્રયાસ કરો.',
    },
    'err_server_title': {
      AppLanguage.en: 'Temporary Server Issue',
      AppLanguage.hi: 'अस्थायी सर्वर समस्या',
      AppLanguage.gu: 'હંગામી સર્વર સમસ્યા',
    },
    'err_server_hint': {
      AppLanguage.en: 'VR Travels server returned an unexpected response. Please tap Retry in a moment.',
      AppLanguage.hi: 'VR Travels सर्वर से अनपेक्षित उत्तर मिला। कृपया कुछ देर बाद पुनः प्रयास करें।',
      AppLanguage.gu: 'VR Travels સર્વરમાંથી અનપેક્ષિત જવાબ મળ્યો. કૃપા કરીને થોડી વારમાં ફરી પ્રયાસ કરો.',
    },
    'err_not_found_title': {
      AppLanguage.en: 'Page Not Found',
      AppLanguage.hi: 'पेज नहीं मिला',
      AppLanguage.gu: 'પેજ મળ્યું નથી',
    },
    'err_not_found_hint': {
      AppLanguage.en: 'The screen or data you tried to open could not be found.',
      AppLanguage.hi: 'आप जो पेज या जानकारी खोलना चाहते थे वह नहीं मिली।',
      AppLanguage.gu: 'તમે જે પેજ અથવા માહિતી ખોલવા માંગતા હતા તે મળી નથી.',
    },
    'err_generic_title': {
      AppLanguage.en: 'Something Went Wrong',
      AppLanguage.hi: 'कुछ गड़बड़ हो गई',
      AppLanguage.gu: 'કંઈક ખોટું થયું છે',
    },
    'err_generic_hint': {
      AppLanguage.en: 'We hit an unexpected issue while loading this page. Tap Retry to reload cleanly.',
      AppLanguage.hi: 'यह पेज लोड करते समय समस्या आई। कृपया पुनः प्रयास करें।',
      AppLanguage.gu: 'આ પેજ લોડ કરતી વખતે સમસ્યા આવી. કૃપા કરીને ફરી પ્રયાસ કરો.',
    },
    'go_home': {AppLanguage.en: 'Go Home', AppLanguage.hi: 'होम पर जाएँ', AppLanguage.gu: 'હોમ પર જાઓ'},
    'offline_banner': {
      AppLanguage.en: 'Offline mode · Showing saved data',
      AppLanguage.hi: 'ऑफ़लाइन मोड · सहेजा गया डेटा दिखा रहे हैं',
      AppLanguage.gu: 'ઑફલાઇન મોડ · સાચવેલો ડેટા બતાવી રહ્યા છીએ',
    },
  };
}

extension AppL10nContext on BuildContext {
  String tr(WidgetRef ref, String key) {
    return AppL10n(ref.watch(appLanguageProvider)).tr(key);
  }
}

Future<void> showLanguagePickerDialog(BuildContext context, WidgetRef ref) async {
  final current = ref.read(appLanguageProvider);
  final selected = await showDialog<AppLanguage>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: Text(AppL10n(current).tr('select_language')),
      children: [
        for (final lang in AppLanguage.values)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, lang),
            child: Row(
              children: [
                Icon(
                  lang == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: lang == current
                      ? AppColors.primary
                      : AppColors.textSecondary,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Text(
                  lang.nativeName,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: lang == current ? FontWeight.w800 : FontWeight.w500,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
  if (selected != null && selected != current) {
    await ref.read(appLanguageProvider.notifier).setLanguage(selected);
  }
}

/// Compact language switcher button for AppBars and the Login screen.
class LanguagePickerButton extends ConsumerWidget {
  final bool lightOnDark;
  const LanguagePickerButton({super.key, this.lightOnDark = true});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appLanguageProvider);
    final fg = lightOnDark ? Colors.white : AppColors.primaryDark;
    final bg = lightOnDark
        ? Colors.white.withValues(alpha: 0.16)
        : AppColors.surface;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => showLanguagePickerDialog(context, ref),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: lightOnDark
                  ? Colors.white.withValues(alpha: 0.35)
                  : AppColors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.translate_rounded, size: 16, color: fg),
              const SizedBox(width: 4),
              Text(
                lang.shortCode,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
