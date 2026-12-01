import 'package:petal/models/profile.dart';
import 'package:shadcn_flutter/shadcn_flutter_experimental.dart';

class AuthState extends ChangeNotifier {
  bool loggedIn = false;
  bool initializing = true;
  bool isAdmin = false;

  String? id = "";
  String? email = "";
  String? username = "";
  int? iat = -1;

  Profile? selectedProfile;

  void setLoggedIn(Map<String, dynamic>? jwt) {
    if (jwt != null) {
      loggedIn = true;
      isAdmin = jwt['is_admin'] == true;
      id = jwt['id'];
      email = jwt['email'];
      username = jwt['username'];
      iat = jwt['iat'];
    } else {
      loggedIn = false;
      isAdmin = false;
      selectedProfile = null;
      id = null;
      email = null;
      username = null;
      iat = null;
    }
    notifyListeners();
  }

  void setInitializing(bool value) {
    initializing = value;
    notifyListeners();
  }

  void setProfile(Profile profile) {
    selectedProfile = profile;
    notifyListeners();
  }
}
