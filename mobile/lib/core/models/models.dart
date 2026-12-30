class AppUser {
  final int id;
  final String role; // 'ADMIN' or 'STUDENT'
  final String phone;
  final String displayName;
  final bool mustChangePassword;
  final int? studentId;
  final String? studentCode;

  const AppUser({
    required this.id,
    required this.role,
    required this.phone,
    required this.displayName,
    this.mustChangePassword = false,
    this.studentId,
    this.studentCode,
  });

  bool get isAdmin => role == 'ADMIN';
  bool get isStudent => role == 'STUDENT';

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: (j['id'] as num).toInt(),
        role: j['role']?.toString() ?? 'STUDENT',
        phone: j['phone']?.toString() ?? '',
        displayName: j['display_name']?.toString() ?? '',
        mustChangePassword: j['must_change_password'] == true || j['must_change_password'] == 1,
        studentId: j['student_id'] != null ? (j['student_id'] as num).toInt() : null,
        studentCode: j['student_code']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'role': role,
        'phone': phone,
        'display_name': displayName,
        'must_change_password': mustChangePassword,
        'student_id': studentId,
        'student_code': studentCode,
      };

  AppUser copyWith({bool? mustChangePassword}) => AppUser(
        id: id,
        role: role,
        phone: phone,
        displayName: displayName,
        mustChangePassword: mustChangePassword ?? this.mustChangePassword,
        studentId: studentId,
        studentCode: studentCode,
      );
}

class FormStopOption {
  final int? id;
  final String label;
  final String displayName;

  const FormStopOption({
    this.id,
    required this.label,
    this.displayName = '',
  });

  factory FormStopOption.fromJson(Map<String, dynamic> j) => FormStopOption(
        id: j['id'] != null ? (j['id'] as num).toInt() : null,
        label: j['label']?.toString() ?? j['form_option_label']?.toString() ?? '',
        displayName: j['display_name']?.toString() ?? '',
      );
}

class FormTripOption {
  final int? id;
  final String tripNumber;
  final String tripName;

  const FormTripOption({
    this.id,
    this.tripNumber = '',
    required this.tripName,
  });

  factory FormTripOption.fromJson(Map<String, dynamic> j) => FormTripOption(
        id: j['id'] != null ? (j['id'] as num).toInt() : null,
        tripNumber: j['trip_number']?.toString() ?? '',
        tripName: j['trip_name']?.toString() ?? '',
      );
}

class AdmissionFormModel {
  final int id;
  final String slug;
  final String title;
  final String? subtitle;
  final int? routeId;
  final String? routeCode;
  final String? routeName;
  final List<FormStopOption> stops;
  final List<FormTripOption> trips;
  final bool isActive;
  final bool isDefault;
  final int submissionCount;
  final int pendingCount;
  final String formUrl;

  const AdmissionFormModel({
    required this.id,
    required this.slug,
    required this.title,
    this.subtitle,
    this.routeId,
    this.routeCode,
    this.routeName,
    this.stops = const [],
    this.trips = const [],
    this.isActive = true,
    this.isDefault = false,
    this.submissionCount = 0,
    this.pendingCount = 0,
    required this.formUrl,
  });

  factory AdmissionFormModel.fromJson(Map<String, dynamic> j) => AdmissionFormModel(
        id: (j['id'] as num).toInt(),
        slug: j['slug']?.toString() ?? 'default',
        title: j['title']?.toString() ?? 'Admission Form',
        subtitle: j['subtitle']?.toString(),
        routeId: j['route_id'] != null ? (j['route_id'] as num).toInt() : null,
        routeCode: j['route_code']?.toString(),
        routeName: j['route_name']?.toString(),
        stops: (j['stops'] as List<dynamic>? ?? [])
            .map((e) => FormStopOption.fromJson(e as Map<String, dynamic>))
            .toList(),
        trips: (j['trips'] as List<dynamic>? ?? [])
            .map((e) => FormTripOption.fromJson(e as Map<String, dynamic>))
            .toList(),
        isActive: j['is_active'] == true || j['is_active'] == 1,
        isDefault: j['is_default'] == true || j['slug'] == 'default',
        submissionCount: (j['submission_count'] as num?)?.toInt() ?? 0,
        pendingCount: (j['pending_count'] as num?)?.toInt() ?? 0,
        formUrl: j['form_url']?.toString() ?? '',
      );
}

class AdmissionApplication {
  final int id;
  final int? formId;
  final String? formSlug;
  final String? formTitle;
  final String source;
  final String submittedAt;
  final String pickupStopRaw;
  final int? matchedStopId;
  final String? matchedStopLabel;
  final double matchedStopFee;
  final String fullName;
  final String tripChoice;
  final int? matchedTripId;
  final String? matchedTripName;
  final String address;
  final String phoneNumber;
  final String? phoneNormalized;
  final String fatherMobileNo;
  final String department;
  final List<String> warnings;
  final String status;
  final int? studentId;
  final String? studentCode;
  final String? studentStatus;
  final String? rejectionReason;
  final String? adminNotes;

  const AdmissionApplication({
    required this.id,
    this.formId,
    this.formSlug,
    this.formTitle,
    required this.source,
    required this.submittedAt,
    required this.pickupStopRaw,
    this.matchedStopId,
    this.matchedStopLabel,
    this.matchedStopFee = 0,
    required this.fullName,
    required this.tripChoice,
    this.matchedTripId,
    this.matchedTripName,
    required this.address,
    required this.phoneNumber,
    this.phoneNormalized,
    required this.fatherMobileNo,
    required this.department,
    this.warnings = const [],
    required this.status,
    this.studentId,
    this.studentCode,
    this.studentStatus,
    this.rejectionReason,
    this.adminNotes,
  });

  factory AdmissionApplication.fromJson(Map<String, dynamic> j) => AdmissionApplication(
        id: (j['id'] as num).toInt(),
        formId: j['form_id'] != null ? (j['form_id'] as num).toInt() : null,
        formSlug: j['form_slug']?.toString(),
        formTitle: j['form_title']?.toString(),
        source: j['source']?.toString() ?? 'WEB_FORM',
        submittedAt: j['submitted_at']?.toString() ?? '',
        pickupStopRaw: j['pickup_stop_raw']?.toString() ?? '',
        matchedStopId: j['matched_stop_id'] != null ? (j['matched_stop_id'] as num).toInt() : null,
        matchedStopLabel: j['matched_stop_label']?.toString(),
        matchedStopFee: (j['matched_stop_fee'] as num?)?.toDouble() ?? 0,
        fullName: j['full_name']?.toString() ?? '',
        tripChoice: j['trip_choice']?.toString() ?? '',
        matchedTripId: j['matched_trip_id'] != null ? (j['matched_trip_id'] as num).toInt() : null,
        matchedTripName: j['matched_trip_name']?.toString(),
        address: j['address']?.toString() ?? '',
        phoneNumber: j['phone_number']?.toString() ?? '',
        phoneNormalized: j['phone_normalized']?.toString(),
        fatherMobileNo: j['father_mobile_no']?.toString() ?? '',
        department: j['department']?.toString() ?? '',
        warnings: (j['warnings'] as List<dynamic>? ?? []).map((e) => e.toString()).toList(),
        status: j['status']?.toString() ?? 'PENDING',
        studentId: j['student_id'] != null ? (j['student_id'] as num).toInt() : null,
        studentCode: j['student_code']?.toString(),
        studentStatus: j['student_status']?.toString(),
        rejectionReason: j['rejection_reason']?.toString(),
        adminNotes: j['admin_notes']?.toString(),
      );
}

class BusModel {
  final int id;
  final String busCode;
  final String registrationNo;
  final int capacity;
  final String? driverName;
  final String? driverPhone;
  final String? conductorName;
  final String? conductorPhone;
  final bool isActive;

  const BusModel({
    required this.id,
    required this.busCode,
    required this.registrationNo,
    required this.capacity,
    this.driverName,
    this.driverPhone,
    this.conductorName,
    this.conductorPhone,
    this.isActive = true,
  });

  factory BusModel.fromJson(Map<String, dynamic> j) => BusModel(
        id: (j['id'] as num).toInt(),
        busCode: j['bus_code']?.toString() ?? '',
        registrationNo: j['registration_no']?.toString() ?? '',
        capacity: (j['capacity'] as num?)?.toInt() ?? 40,
        driverName: j['driver_name']?.toString(),
        driverPhone: j['driver_phone']?.toString(),
        conductorName: j['conductor_name']?.toString(),
        conductorPhone: j['conductor_phone']?.toString(),
        isActive: j['is_active'] == 1 || j['is_active'] == true,
      );
}

class RouteStop {
  final int id;
  final int routeId;
  final String stopCode;
  final String formOptionLabel;
  final String displayName;
  final int stopOrder;
  final double defaultMonthlyFee;
  final String? pickupEtaTime;
  final String? dropEtaTime;
  final bool isMyStop;

  const RouteStop({
    required this.id,
    this.routeId = 0,
    required this.stopCode,
    required this.formOptionLabel,
    required this.displayName,
    required this.stopOrder,
    this.defaultMonthlyFee = 0,
    this.pickupEtaTime,
    this.dropEtaTime,
    this.isMyStop = false,
  });

  factory RouteStop.fromJson(Map<String, dynamic> j) => RouteStop(
        id: (j['id'] as num).toInt(),
        routeId: (j['route_id'] as num?)?.toInt() ?? 0,
        stopCode: j['stop_code']?.toString() ?? '',
        formOptionLabel: j['form_option_label']?.toString() ?? '',
        displayName: j['display_name']?.toString() ?? '',
        stopOrder: (j['stop_order'] as num?)?.toInt() ?? 0,
        defaultMonthlyFee: (j['default_monthly_fee'] as num?)?.toDouble() ?? 0,
        pickupEtaTime: j['pickup_eta_time']?.toString(),
        dropEtaTime: j['drop_eta_time']?.toString(),
        isMyStop: j['is_my_stop'] == true,
      );
}

class TripModel {
  final int id;
  final int routeId;
  final int? busId;
  final String routeCode;
  final String routeName;
  final String tripNumber;
  final String tripName;
  final String direction;
  final String? departureTime;
  final String? arrivalTime;
  final String? busCode;
  final String? registrationNo;
  final String? driverName;
  final String? driverPhone;
  final int assignedCount;
  final int? effectiveCapacity;

  const TripModel({
    required this.id,
    required this.routeId,
    this.busId,
    this.routeCode = '',
    required this.routeName,
    required this.tripNumber,
    required this.tripName,
    required this.direction,
    this.departureTime,
    this.arrivalTime,
    this.busCode,
    this.registrationNo,
    this.driverName,
    this.driverPhone,
    this.assignedCount = 0,
    this.effectiveCapacity,
  });

  factory TripModel.fromJson(Map<String, dynamic> j) => TripModel(
        id: (j['id'] as num).toInt(),
        routeId: (j['route_id'] as num?)?.toInt() ?? 0,
        busId: j['bus_id'] != null ? (j['bus_id'] as num).toInt() : null,
        routeCode: j['route_code']?.toString() ?? '',
        routeName: j['route_name']?.toString() ?? '',
        tripNumber: j['trip_number']?.toString() ?? '',
        tripName: j['trip_name']?.toString() ?? '',
        direction: j['direction']?.toString() ?? 'BOTH',
        departureTime: j['departure_time']?.toString(),
        arrivalTime: j['arrival_time']?.toString(),
        busCode: j['bus_code']?.toString(),
        registrationNo: j['registration_no']?.toString(),
        driverName: j['driver_name']?.toString(),
        driverPhone: j['driver_phone']?.toString(),
        assignedCount: (j['assigned_count'] as num?)?.toInt() ?? 0,
        effectiveCapacity: j['effective_capacity'] != null
            ? (j['effective_capacity'] as num).toInt()
            : null,
      );
}

class StudentRecord {
  final int id;
  final String studentCode;
  final String fullName;
  final String department;
  final String address;
  final String phoneNumber;
  final String fatherMobileNo;
  final String admissionStatus;
  final double assignedMonthlyFee;
  final double defaultConcession;
  final int? tripId;
  final String? tripName;
  final int? routeStopId;
  final String? stopLabel;

  const StudentRecord({
    required this.id,
    required this.studentCode,
    required this.fullName,
    required this.department,
    required this.address,
    required this.phoneNumber,
    required this.fatherMobileNo,
    required this.admissionStatus,
    required this.assignedMonthlyFee,
    this.defaultConcession = 0,
    this.tripId,
    this.tripName,
    this.routeStopId,
    this.stopLabel,
  });

  factory StudentRecord.fromJson(Map<String, dynamic> j) => StudentRecord(
        id: (j['id'] as num).toInt(),
        studentCode: j['student_code']?.toString() ?? '',
        fullName: j['full_name']?.toString() ?? '',
        department: j['department']?.toString() ?? '',
        address: j['address']?.toString() ?? '',
        phoneNumber: j['phone_number']?.toString() ?? '',
        fatherMobileNo: j['father_mobile_no']?.toString() ?? '',
        admissionStatus: j['admission_status']?.toString() ?? 'APPROVED',
        assignedMonthlyFee: (j['assigned_monthly_fee'] as num?)?.toDouble() ?? 0,
        defaultConcession: (j['default_concession'] as num?)?.toDouble() ?? 0,
        tripId: j['trip_id'] != null ? (j['trip_id'] as num).toInt() : null,
        tripName: j['trip_name']?.toString(),
        routeStopId: j['route_stop_id'] != null ? (j['route_stop_id'] as num).toInt() : null,
        stopLabel: j['stop_label']?.toString(),
      );
}

class FeeDue {
  final int id;
  final String billingMonth;
  final double baseAmount;
  final double additionsAmount;
  final double deductionsAmount;
  final double paidAmount;
  final double netDueAmount;
  final double pendingAmount;
  final String dueDate;
  final String status;

  const FeeDue({
    required this.id,
    required this.billingMonth,
    required this.baseAmount,
    required this.additionsAmount,
    required this.deductionsAmount,
    required this.paidAmount,
    required this.netDueAmount,
    required this.pendingAmount,
    required this.dueDate,
    required this.status,
  });

  factory FeeDue.fromJson(Map<String, dynamic> j) => FeeDue(
        id: (j['id'] as num).toInt(),
        billingMonth: j['billing_month']?.toString() ?? '',
        baseAmount: (j['base_amount'] as num?)?.toDouble() ?? 0,
        additionsAmount: (j['additions_amount'] as num?)?.toDouble() ?? 0,
        deductionsAmount: (j['deductions_amount'] as num?)?.toDouble() ?? 0,
        paidAmount: (j['paid_amount'] as num?)?.toDouble() ?? 0,
        netDueAmount: (j['net_due_amount'] as num?)?.toDouble() ?? 0,
        pendingAmount: (j['pending_amount'] as num?)?.toDouble() ?? 0,
        dueDate: j['due_date']?.toString() ?? '',
        status: j['status']?.toString() ?? 'UNPAID',
      );
}

class FeePayment {
  final int id;
  final String receiptNo;
  final int? studentId;
  final String? studentName;
  final String? studentCode;
  final String entryKind;
  final double amount;
  final String paymentDate;
  final String paymentMode;
  final String? referenceNo;
  final String? remarks;
  final String status;
  final String? voidReason;
  final String? billingMonth;

  const FeePayment({
    required this.id,
    required this.receiptNo,
    this.studentId,
    this.studentName,
    this.studentCode,
    required this.entryKind,
    required this.amount,
    required this.paymentDate,
    required this.paymentMode,
    this.referenceNo,
    this.remarks,
    required this.status,
    this.voidReason,
    this.billingMonth,
  });

  factory FeePayment.fromJson(Map<String, dynamic> j) => FeePayment(
        id: (j['id'] as num).toInt(),
        receiptNo: j['receipt_no']?.toString() ?? '',
        studentId: j['student_id'] != null ? (j['student_id'] as num).toInt() : null,
        studentName: j['full_name']?.toString(),
        studentCode: j['student_code']?.toString(),
        entryKind: j['entry_kind']?.toString() ?? 'PAYMENT',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        paymentDate: j['payment_date']?.toString() ?? '',
        paymentMode: j['payment_mode']?.toString() ?? 'CASH',
        referenceNo: j['reference_no']?.toString(),
        remarks: j['remarks']?.toString(),
        status: j['status']?.toString() ?? 'POSTED',
        voidReason: j['void_reason']?.toString(),
        billingMonth: j['billing_month']?.toString(),
      );
}

class ExpenseCategory {
  final int id;
  final String code;
  final String name;

  const ExpenseCategory({required this.id, required this.code, required this.name});

  factory ExpenseCategory.fromJson(Map<String, dynamic> j) => ExpenseCategory(
        id: (j['id'] as num).toInt(),
        code: j['code']?.toString() ?? '',
        name: j['name']?.toString() ?? '',
      );
}

class ExpenseItem {
  final int id;
  final int categoryId;
  final String categoryName;
  final int? busId;
  final String? busCode;
  final String title;
  final String? vendorName;
  final double amount;
  final String expenseDate;
  final String paymentMode;
  final String? referenceNo;
  final String? notes;
  final String status;
  final String? voidReason;
  final String? attachmentUrl;

  const ExpenseItem({
    required this.id,
    required this.categoryId,
    required this.categoryName,
    this.busId,
    this.busCode,
    required this.title,
    this.vendorName,
    required this.amount,
    required this.expenseDate,
    required this.paymentMode,
    this.referenceNo,
    this.notes,
    required this.status,
    this.voidReason,
    this.attachmentUrl,
  });

  factory ExpenseItem.fromJson(Map<String, dynamic> j) => ExpenseItem(
        id: (j['id'] as num).toInt(),
        categoryId: (j['category_id'] as num?)?.toInt() ?? 0,
        categoryName: j['category_name']?.toString() ?? '',
        busId: j['bus_id'] != null ? (j['bus_id'] as num).toInt() : null,
        busCode: j['bus_code']?.toString(),
        title: j['title']?.toString() ?? '',
        vendorName: j['vendor_name']?.toString(),
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        expenseDate: j['expense_date']?.toString() ?? '',
        paymentMode: j['payment_mode']?.toString() ?? 'CASH',
        referenceNo: j['reference_no']?.toString(),
        notes: j['notes']?.toString(),
        status: j['status']?.toString() ?? 'POSTED',
        voidReason: j['void_reason']?.toString(),
        attachmentUrl: j['attachment_url']?.toString(),
      );
}

class OtherIncomeItem {
  final int id;
  final String tripDescription;
  final double amount;
  final String incomeDate;
  final String paymentMode;
  final String? vehicleNumber;
  final double? tripKms;
  final String? driverName;
  final String? partyName;
  final String? referenceNo;
  final String? notes;
  final String status;
  final String? voidReason;
  final String? recordedByName;

  const OtherIncomeItem({
    required this.id,
    required this.tripDescription,
    required this.amount,
    required this.incomeDate,
    required this.paymentMode,
    this.vehicleNumber,
    this.tripKms,
    this.driverName,
    this.partyName,
    this.referenceNo,
    this.notes,
    required this.status,
    this.voidReason,
    this.recordedByName,
  });

  factory OtherIncomeItem.fromJson(Map<String, dynamic> j) => OtherIncomeItem(
        id: (j['id'] as num).toInt(),
        tripDescription: j['trip_description']?.toString() ?? '',
        amount: (j['amount'] as num?)?.toDouble() ?? 0,
        incomeDate: j['income_date']?.toString() ?? '',
        paymentMode: j['payment_mode']?.toString() ?? 'CASH',
        vehicleNumber: j['vehicle_number']?.toString(),
        tripKms: j['trip_kms'] != null ? (j['trip_kms'] as num).toDouble() : null,
        driverName: j['driver_name']?.toString(),
        partyName: j['party_name']?.toString(),
        referenceNo: j['reference_no']?.toString(),
        notes: j['notes']?.toString(),
        status: j['status']?.toString() ?? 'POSTED',
        voidReason: j['void_reason']?.toString(),
        recordedByName: j['recorded_by_name']?.toString(),
      );
}

class ReminderStudent {
  final int studentId;
  final String studentCode;
  final String fullName;
  final String department;
  final String phoneNumber;
  final String fatherMobileNo;
  final String? tripName;
  final String? stopLabel;
  final double dueAmount;
  final double paidAmount;
  final double pendingAmount;
  final String? dueDate;
  final String dueStatus;
  final String? lastPaymentDate;
  final String? lastRemindedAt;
  final bool hasPushToken;

  const ReminderStudent({
    required this.studentId,
    required this.studentCode,
    required this.fullName,
    required this.department,
    required this.phoneNumber,
    required this.fatherMobileNo,
    this.tripName,
    this.stopLabel,
    required this.dueAmount,
    required this.paidAmount,
    required this.pendingAmount,
    this.dueDate,
    required this.dueStatus,
    this.lastPaymentDate,
    this.lastRemindedAt,
    this.hasPushToken = false,
  });

  factory ReminderStudent.fromJson(Map<String, dynamic> j) => ReminderStudent(
        studentId: (j['student_id'] as num).toInt(),
        studentCode: j['student_code']?.toString() ?? '',
        fullName: j['full_name']?.toString() ?? '',
        department: j['department']?.toString() ?? '',
        phoneNumber: j['phone_number']?.toString() ?? '',
        fatherMobileNo: j['father_mobile_no']?.toString() ?? '',
        tripName: j['trip_name']?.toString(),
        stopLabel: j['stop_label']?.toString(),
        dueAmount: (j['due_amount'] as num?)?.toDouble() ?? 0,
        paidAmount: (j['paid_amount'] as num?)?.toDouble() ?? 0,
        pendingAmount: (j['pending_amount'] as num?)?.toDouble() ?? 0,
        dueDate: j['due_date']?.toString(),
        dueStatus: j['due_status']?.toString() ?? 'NO_DUE',
        lastPaymentDate: j['last_payment_date']?.toString(),
        lastRemindedAt: j['last_reminded_at']?.toString(),
        hasPushToken: j['has_push_token'] == true,
      );
}

class AppNotification {
  final int id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic>? data;
  final bool isRead;
  final String pushStatus;
  final String createdAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.data,
    required this.isRead,
    required this.pushStatus,
    required this.createdAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: (j['id'] as num).toInt(),
        type: j['type']?.toString() ?? 'ANNOUNCEMENT',
        title: j['title']?.toString() ?? '',
        body: j['body']?.toString() ?? '',
        data: j['data'] is Map<String, dynamic> ? j['data'] as Map<String, dynamic> : null,
        isRead: j['is_read'] == true || j['is_read'] == 1,
        pushStatus: j['push_status']?.toString() ?? 'PENDING',
        createdAt: j['created_at']?.toString() ?? '',
      );
}
