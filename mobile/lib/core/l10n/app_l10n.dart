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

  static const Map<String, Map<AppLanguage, String>> _strings = {
    // Common
    'save': {AppLanguage.en: 'Save', AppLanguage.hi: 'सेव करें', AppLanguage.gu: 'સાચવો'},
    'cancel': {AppLanguage.en: 'Cancel', AppLanguage.hi: 'रद्द करें', AppLanguage.gu: 'રદ કરો'},
    'delete': {AppLanguage.en: 'Delete', AppLanguage.hi: 'हटाएँ', AppLanguage.gu: 'કાઢી નાખો'},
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
    'search_admissions': {
      AppLanguage.en: 'Search name, phone, stop, dept...',
      AppLanguage.hi: 'नाम, फ़ोन, स्टॉप, विभाग खोजें...',
      AppLanguage.gu: 'નામ, ફોન, સ્ટોપ, વિભાગ શોધો...',
    },
    'review': {AppLanguage.en: 'Review', AppLanguage.hi: 'देखें', AppLanguage.gu: 'જુઓ'},
    'refresh': {AppLanguage.en: 'Refresh', AppLanguage.hi: 'रिफ्रेश', AppLanguage.gu: 'રિફ્રેશ'},

    // Login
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

    // Admin Shell
    'dashboard': {AppLanguage.en: 'Dashboard', AppLanguage.hi: 'डैशबोर्ड', AppLanguage.gu: 'ડૅશબોર્ડ'},
    'admission_forms': {AppLanguage.en: 'Admission Forms', AppLanguage.hi: 'एडमिशन फ़ॉर्म', AppLanguage.gu: 'એડમિશન ફોર્મ'},
    'bus_routes_trips': {AppLanguage.en: 'Bus Routes & Trips', AppLanguage.hi: 'बस रूट और ट्रिप', AppLanguage.gu: 'બસ રૂટ અને ટ્રિપ'},
    'fee_entry': {AppLanguage.en: 'Fee Entry', AppLanguage.hi: 'फ़ीस एंट्री', AppLanguage.gu: 'ફી એન્ટ્રી'},
    'expense_entry': {AppLanguage.en: 'Expense Entry', AppLanguage.hi: 'खर्च एंट्री', AppLanguage.gu: 'ખર્ચ એન્ટ્રી'},
    'accounting': {AppLanguage.en: 'Accounting', AppLanguage.hi: 'हिसाब-किताब', AppLanguage.gu: 'એકાઉન્ટિંગ'},
    'fee_reminders': {AppLanguage.en: 'Fee Reminders', AppLanguage.hi: 'फ़ीस रिमाइंडर', AppLanguage.gu: 'ફી રિમાઇન્ડર'},
    'announcements': {AppLanguage.en: 'Announcements', AppLanguage.hi: 'सूचनाएँ', AppLanguage.gu: 'જાહેરાતો'},
    'notifications': {AppLanguage.en: 'Notifications', AppLanguage.hi: 'नोटिफिकेशन', AppLanguage.gu: 'નોટિફિકેશન'},
    'admin_role': {AppLanguage.en: 'Admin', AppLanguage.hi: 'एडमिन', AppLanguage.gu: 'એડમિન'},

    // Admin Dashboard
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

    // Routes, Trips & Stops
    'trips': {AppLanguage.en: 'Trips', AppLanguage.hi: 'ट्रिप', AppLanguage.gu: 'ટ્રિપ'},
    'stops': {AppLanguage.en: 'Stops', AppLanguage.hi: 'स्टॉप', AppLanguage.gu: 'સ્ટોપ'},
    'buses': {AppLanguage.en: 'Buses', AppLanguage.hi: 'बसें', AppLanguage.gu: 'બસો'},
    'add_trip': {AppLanguage.en: 'Add Trip', AppLanguage.hi: 'ट्रिप जोड़ें', AppLanguage.gu: 'ટ્રિપ ઉમેરો'},
    'add_stop': {AppLanguage.en: 'Add Stop', AppLanguage.hi: 'स्टॉप जोड़ें', AppLanguage.gu: 'સ્ટોપ ઉમેરો'},
    'add_bus': {AppLanguage.en: 'Add Bus', AppLanguage.hi: 'बस जोड़ें', AppLanguage.gu: 'બસ ઉમેરો'},
    'all_trips': {AppLanguage.en: 'All Trips', AppLanguage.hi: 'सभी ट्रिप', AppLanguage.gu: 'બધી ટ્રિપ'},
    'trips_tip': {
      AppLanguage.en: 'Tap any trip to see & edit its stops and timings. New Admission Forms add trips & stops here automatically.',
      AppLanguage.hi: 'किसी भी ट्रिप पर टैप करके उसके स्टॉप और समय देखें/बदलें। नए एडमिशन फ़ॉर्म से ट्रिप और स्टॉप अपने आप जुड़ते हैं।',
      AppLanguage.gu: 'કોઈપણ ટ્રિપ પર ટેપ કરી તેના સ્ટોપ અને સમય જુઓ/બદલો. નવા એડમિશન ફોર્મથી ટ્રિપ અને સ્ટોપ આપમેળે ઉમેરાય છે.',
    },
    'no_trips_yet': {AppLanguage.en: 'No trips configured yet', AppLanguage.hi: 'अभी कोई ट्रिप नहीं है', AppLanguage.gu: 'હજી કોઈ ટ્રિપ નથી'},
    'no_stops_trip': {AppLanguage.en: 'No stops on this trip yet', AppLanguage.hi: 'इस ट्रिप में अभी कोई स्टॉप नहीं है', AppLanguage.gu: 'આ ટ્રિપમાં હજી કોઈ સ્ટોપ નથી'},
    'no_timings': {AppLanguage.en: 'No timings set yet', AppLanguage.hi: 'समय सेट नहीं है', AppLanguage.gu: 'સમય સેટ નથી'},
    'pickup': {AppLanguage.en: 'Pickup', AppLanguage.hi: 'पिकअप', AppLanguage.gu: 'પિકઅપ'},
    'drop': {AppLanguage.en: 'Drop', AppLanguage.hi: 'ड्रॉप', AppLanguage.gu: 'ડ્રોપ'},
    'open_route': {AppLanguage.en: 'Open Route', AppLanguage.hi: 'रूट खोलें', AppLanguage.gu: 'રૂટ ખોલો'},
    'edit_stop': {AppLanguage.en: 'Edit Stop', AppLanguage.hi: 'स्टॉप बदलें', AppLanguage.gu: 'સ્ટોપ બદલો'},
    'delete_stop': {AppLanguage.en: 'Delete Stop?', AppLanguage.hi: 'स्टॉप हटाएँ?', AppLanguage.gu: 'સ્ટોપ કાઢી નાખો?'},
    'stop_added_synced': {
      AppLanguage.en: 'Stop added and synced to the Admission Form!',
      AppLanguage.hi: 'स्टॉप जुड़ गया और एडमिशन फ़ॉर्म में सिंक हो गया!',
      AppLanguage.gu: 'સ્ટોપ ઉમેરાયો અને એડમિશન ફોર્મમાં સિંક થઈ ગયો!',
    },
    'select_trip_stops': {AppLanguage.en: 'Select a trip to manage its stops', AppLanguage.hi: 'स्टॉप मैनेज करने के लिए ट्रिप चुनें', AppLanguage.gu: 'સ્ટોપ મેનેજ કરવા માટે ટ્રિપ પસંદ કરો'},
    'timings': {AppLanguage.en: 'Timings', AppLanguage.hi: 'समय', AppLanguage.gu: 'સમય'},
    'bus': {AppLanguage.en: 'Bus', AppLanguage.hi: 'बस', AppLanguage.gu: 'બસ'},
    'driver': {AppLanguage.en: 'Driver', AppLanguage.hi: 'ड्राइवर', AppLanguage.gu: 'ડ્રાઇવર'},

    // Admissions & Form Builder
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
    'create_form_btn': {AppLanguage.en: 'Create Form & Add Trips', AppLanguage.hi: 'फ़ॉर्म बनाएँ और ट्रिप जोड़ें', AppLanguage.gu: 'ફોર્મ બનાવો અને ટ્રિપ ઉમેરો'},
    'save_form_btn': {AppLanguage.en: 'Save Form Changes', AppLanguage.hi: 'फ़ॉर्म बदलाव सेव करें', AppLanguage.gu: 'ફોર્મ ફેરફાર સાચવો'},
    'standard_fields': {
      AppLanguage.en: 'Standard Student Fields (Always Included)',
      AppLanguage.hi: 'सामान्य छात्र विवरण (हमेशा शामिल)',
      AppLanguage.gu: 'સામાન્ય વિદ્યાર્થી વિગતો (હંમેશા સામેલ)',
    },
    'new_admission_form': {AppLanguage.en: 'New Admission Form', AppLanguage.hi: 'नया एडमिशन फ़ॉर्म', AppLanguage.gu: 'નવું એડમિશન ફોર્મ'},
    'edit_admission_form': {AppLanguage.en: 'Edit Admission Form', AppLanguage.hi: 'एडमिशन फ़ॉर्म संपादित करें', AppLanguage.gu: 'એડમિશન ફોર્મ સંપાદિત કરો'},
    'stops_builder_hint': {
      AppLanguage.en: 'Editable radio options — automatically synced to Stops & Trips.',
      AppLanguage.hi: 'बदलने योग्य विकल्प — स्टॉप और ट्रिप में अपने आप सिंक होंगे।',
      AppLanguage.gu: 'બદલી શકાય તેવા વિકલ્પો — સ્ટોપ અને ટ્રિપમાં આપમેળે સિંક થશે.',
    },
    'trips_builder_hint': {
      AppLanguage.en: 'Editable trip options — each one appears automatically in Trips.',
      AppLanguage.hi: 'बदलने योग्य ट्रिप — हर ट्रिप अपने आप ट्रिप सूची में दिखेगी।',
      AppLanguage.gu: 'બદલી શકાય તેવી ટ્રિપ — દરેક ટ્રિપ આપમેળે ટ્રિપ વિભાગમાં દેખાશે.',
    },

    // Student Shell & Pages
    'my_bus_route': {AppLanguage.en: 'My Bus Route', AppLanguage.hi: 'मेरा बस रूट', AppLanguage.gu: 'મારો બસ રૂટ'},
    'fee_details_receipts': {AppLanguage.en: 'Fee Details & Receipts', AppLanguage.hi: 'फ़ीस विवरण और रसीद', AppLanguage.gu: 'ફી વિગતો અને રસીદ'},
    'student_profile_card': {AppLanguage.en: 'Student Profile Card', AppLanguage.hi: 'छात्र प्रोफ़ाइल कार्ड', AppLanguage.gu: 'વિદ્યાર્થી પ્રોફાઇલ કાર્ડ'},
    'bus_route': {AppLanguage.en: 'Bus Route', AppLanguage.hi: 'बस रूट', AppLanguage.gu: 'બસ રૂટ'},
    'fees': {AppLanguage.en: 'Fees', AppLanguage.hi: 'फ़ीस', AppLanguage.gu: 'ફી'},
    'profile_card': {AppLanguage.en: 'Profile Card', AppLanguage.hi: 'प्रोफ़ाइल', AppLanguage.gu: 'પ્રોફાઇલ'},

    // Error Pages & Offline Cache Banner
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
