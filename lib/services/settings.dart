import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User preferences (prices, alerts, security, report header).
class AppSettings extends ChangeNotifier {
  final SharedPreferences _p;
  AppSettings(this._p);

  static Future<AppSettings> load() async => AppSettings(await SharedPreferences.getInstance());

  int _int(String k, int d) => _p.getInt(k) ?? d;
  bool _bool(String k, bool d) => _p.getBool(k) ?? d;
  String _str(String k, String d) => _p.getString(k) ?? d;

  Future<void> _set(String k, Object v) async {
    if (v is int) await _p.setInt(k, v);
    if (v is bool) await _p.setBool(k, v);
    if (v is String) await _p.setString(k, v);
    notifyListeners();
  }

  // Default prices per sheet, in piasters.
  int get sellDouble => _int('sellDouble', 50);
  int get costDouble => _int('costDouble', 35);
  int get sellSingle => _int('sellSingle', 35);
  int get costSingle => _int('costSingle', 25);
  Future<void> setPrices({int? sellDouble, int? costDouble, int? sellSingle, int? costSingle}) async {
    if (sellDouble != null) await _p.setInt('sellDouble', sellDouble);
    if (costDouble != null) await _p.setInt('costDouble', costDouble);
    if (sellSingle != null) await _p.setInt('sellSingle', sellSingle);
    if (costSingle != null) await _p.setInt('costSingle', costSingle);
    notifyListeners();
  }

  // Alerts
  int get overdueDays => _int('overdueDays', 14);
  set overdueDays(int v) => _set('overdueDays', v);
  int get shopLateDays => _int('shopLateDays', 3);
  set shopLateDays(int v) => _set('shopLateDays', v);
  bool get sounds => _bool('sounds', true);
  set sounds(bool v) => _set('sounds', v);
  bool get pushAlerts => _bool('pushAlerts', true);
  set pushAlerts(bool v) => _set('pushAlerts', v);

  // Security
  bool get biometric => _bool('biometric', true);
  set biometric(bool v) => _set('biometric', v);
  bool get autoLock => _bool('autoLock', true);
  set autoLock(bool v) => _set('autoLock', v);
  bool get hideBalances => _bool('hideBalances', false);
  set hideBalances(bool v) => _set('hideBalances', v);

  // Report header
  String get businessName => _str('businessName', '');
  set businessName(String v) => _set('businessName', v);
  String get businessPhone => _str('businessPhone', '');
  set businessPhone(String v) => _set('businessPhone', v);
  String get logoPath => _str('logoPath', '');
  set logoPath(String v) => _set('logoPath', v);

  // Backup
  bool get driveEnabled => _bool('driveEnabled', false);
  set driveEnabled(bool v) => _set('driveEnabled', v);
  String get driveAccount => _str('driveAccount', '');
  set driveAccount(String v) => _set('driveAccount', v);
  int get lastBackupMs => _int('lastBackupMs', 0);
  set lastBackupMs(int v) => _set('lastBackupMs', v);
  DateTime? get lastBackup => lastBackupMs == 0 ? null : DateTime.fromMillisecondsSinceEpoch(lastBackupMs);
  int get lastDataChangeMs => _int('lastDataChangeMs', 0);
  set lastDataChangeMs(int v) => _set('lastDataChangeMs', v);

  bool get onboarded => _bool('onboarded', false);
  set onboarded(bool v) => _set('onboarded', v);
}
