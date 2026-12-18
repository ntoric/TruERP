import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/json.dart';
import '../../../core/api/revision.dart';
import '../../../core/auth/permissions.dart';
import '../../../core/auth/session_controller.dart';

/// One day of the signed-in staff member's own attendance.
class MyAttendance {
  const MyAttendance({
    required this.id,
    required this.date,
    required this.status,
    this.checkIn,
    this.checkOut,
    this.workHours = 0,
  });

  final String id;

  /// Calendar day as the server sends it (`yyyy-MM-dd`).
  final String date;
  final String status;
  final DateTime? checkIn;
  final DateTime? checkOut;
  final double workHours;

  bool get isWorking => status == 'present' || status == 'half_day';

  static MyAttendance? fromJson(Object? v) {
    final j = asMap(v);
    if (j.isEmpty) return null;
    return MyAttendance(
      id: asString(j['id']),
      date: asString(j['date']),
      status: asString(j['status']),
      checkIn: asDate(j['check_in_time']),
      checkOut: asDate(j['check_out_time']),
      workHours: asDouble(j['work_hours']),
    );
  }
}

/// `GET /my-work`: who the caller is as staff and what they may do.
/// Mirrors the web app's My Work page.
class MyWork {
  const MyWork({
    this.linked = false,
    this.canView = false,
    this.canMark = false,
    this.today = '',
    this.staffActive = true,
    this.attendance,
    this.openShift,
  });

  /// The login is linked to a staff record in the active store.
  final bool linked;
  final bool canView;
  final bool canMark;

  /// Today in the store's time zone (`yyyy-MM-dd`); the server decides the day.
  final String today;
  final bool staffActive;

  /// Today's record, if any.
  final MyAttendance? attendance;

  /// The latest check-in that can still be checked out (may be yesterday's).
  final MyAttendance? openShift;

  /// Marking is allowed right now.
  bool get markable => linked && canMark && staffActive;

  /// Check in (or add the check-in to a day a manager marked without times).
  bool get canCheckIn {
    final a = attendance;
    return markable && (a == null || (a.isWorking && a.checkIn == null));
  }

  bool get canCheckOut => markable && openShift != null;

  factory MyWork.fromJson(JsonMap j) {
    final can = asMap(j['can']);
    return MyWork(
      linked: asBool(j['linked']),
      canView: asBool(can['attendance']),
      canMark: asBool(can['mark']),
      today: asString(j['today']),
      staffActive: asBool(pick(j, 'staff.is_active') ?? true),
      attendance: MyAttendance.fromJson(j['attendance']),
      openShift: MyAttendance.fromJson(j['open_shift']),
    );
  }
}

class MyWorkRepository {
  MyWorkRepository(this._api);
  final ApiClient _api;

  Future<MyWork> load() async => MyWork.fromJson(await _api.getMap('/my-work'));

  /// Marks today as `present`, `half_day` or `absent`, at the server's time.
  Future<void> mark(String status) =>
      _api.post('/my-work/attendance', body: {'status': status});

  Future<void> checkOut() => _api.post('/my-work/attendance/check-out');
}

final myWorkRepositoryProvider = Provider(
  (ref) => MyWorkRepository(ref.watch(apiClientProvider)),
);

/// The caller's own attendance for today. Without either My Work permission
/// nothing is fetched (the API would refuse it).
final myWorkProvider = FutureProvider.autoDispose<MyWork>((ref) async {
  ref.watch(activeStoreIdProvider);
  ref.watch(dataRevisionProvider);
  final user = ref.watch(currentUserProvider);
  if (user == null ||
      !user.canAny(const ['my_work.attendance', 'my_work.mark'])) {
    return const MyWork();
  }
  return ref.watch(myWorkRepositoryProvider).load();
});
