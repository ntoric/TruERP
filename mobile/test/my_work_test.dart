import 'package:flutter_test/flutter_test.dart';
import 'package:truerp_mobile/core/auth/session.dart';
import 'package:truerp_mobile/features/hr/data/my_work_repository.dart';
import 'package:truerp_mobile/features/hr/ui/my_attendance_card.dart';

MyWork _work({
  bool linked = true,
  bool mark = true,
  bool active = true,
  Map<String, dynamic>? today,
  Map<String, dynamic>? open,
}) => MyWork.fromJson({
  'linked': linked,
  'can': {'attendance': true, 'mark': mark},
  'today': '2026-12-15',
  'staff': {'is_active': active},
  'attendance': today,
  'open_shift': open,
});

Map<String, dynamic> _day(String status, {String? inAt, String? outAt}) => {
  'id': 'a1',
  'date': '2026-12-15',
  'status': status,
  'check_in_time': inAt,
  'check_out_time': outAt,
  'work_hours': 0,
};

void main() {
  const staff = AppUser(id: 'u', name: 'S', email: 's@x', role: 'staff');
  const owner = AppUser(id: 'o', name: 'O', email: 'o@x', role: 'owner');

  test('unmarked day can check in, not out', () {
    final w = _work();
    expect(w.canCheckIn, isTrue);
    expect(w.canCheckOut, isFalse);
  });

  test('checked in: check out only', () {
    final day = _day('present', inAt: '2026-12-15T03:30:00Z');
    final w = _work(today: day, open: day);
    expect(w.canCheckIn, isFalse);
    expect(w.canCheckOut, isTrue);
    expect(w.attendance!.checkIn, isNotNull);
  });

  test('day a manager marked present without times can still check in', () {
    expect(_work(today: _day('present')).canCheckIn, isTrue);
    expect(_work(today: _day('absent')).canCheckIn, isFalse);
    expect(_work(today: _day('paid_leave')).canCheckIn, isFalse);
  });

  test('no marking without the permission or when inactive', () {
    expect(_work(mark: false).canCheckIn, isFalse);
    expect(_work(active: false).canCheckIn, isFalse);
    final open = _day('present', inAt: '2026-12-15T03:30:00Z');
    expect(_work(active: false, open: open).canCheckOut, isFalse);
  });

  test('card shows for linked staff, hint for unlinked staff only', () {
    expect(MyAttendanceCard.shows(staff, _work()), isTrue);
    expect(MyAttendanceCard.shows(owner, _work()), isTrue);
    expect(MyAttendanceCard.shows(staff, _work(linked: false)), isTrue);
    // Owners usually aren't staff: no nagging hint for them.
    expect(MyAttendanceCard.shows(owner, _work(linked: false)), isFalse);
    // No My Work permissions: the provider returns an empty MyWork.
    expect(MyAttendanceCard.shows(staff, const MyWork()), isFalse);
    expect(MyAttendanceCard.shows(staff, null), isFalse);
  });
}
