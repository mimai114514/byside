import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const String _keyObsPassword = 'obs_password';

  Future<void> saveObsPassword(String password) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyObsPassword, password);
  }

  Future<String?> getObsPassword() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyObsPassword);
  }
}
