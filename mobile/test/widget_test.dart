import 'package:flutter_test/flutter_test.dart';
import 'package:vr_travels/core/config/app_config.dart';
import 'package:vr_travels/core/models/models.dart';
import 'package:vr_travels/core/utils/formatters.dart';

void main() {
  test('Formatters formats INR currency cleanly', () {
    expect(Formatters.money(1500, decimals: false), '₹1,500');
    expect(Formatters.time12h('07:30:00'), '07:30 AM');
    expect(Formatters.time12h('16:45:00'), '04:45 PM');
  });

  test('AdmissionApplication parses VR Travels web form fields', () {
    final app = AdmissionApplication.fromJson({
      'id': 1,
      'source': 'WEB_FORM',
      'submitted_at': '2026-12-25 12:55:10',
      'pickup_stop_raw': 'J. CANDDEL WOOD',
      'full_name': 'Aarav Shah',
      'trip_choice': '2',
      'address': '14, Shantiniketan Society',
      'phone_number': '9876543210',
      'father_mobile_no': '9876501234',
      'department': 'Mechanical',
      'warnings': [],
      'status': 'PENDING',
    });

    expect(app.pickupStopRaw, 'J. CANDDEL WOOD');
    expect(app.source, 'WEB_FORM');
    expect(app.tripChoice, '2');
    expect(app.department, 'Mechanical');
    expect(app.status, 'PENDING');
  });

  test('AppConfig derives admission form URL cleanly', () {
    expect(AppConfig.admissionFormUrl.endsWith('/admission-form'), isTrue);
  });

  test('AppUser role helpers work accurately', () {
    final admin = AppUser.fromJson({
      'id': 1,
      'role': 'ADMIN',
      'phone': '9999999999',
      'display_name': 'VR Admin',
      'must_change_password': 1,
    });
    expect(admin.isAdmin, isTrue);
    expect(admin.isStudent, isFalse);
    expect(admin.mustChangePassword, isTrue);
  });
}
