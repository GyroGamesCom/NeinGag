import 'user.dart';

class AuthSession {
  final String token;
  final int expiry;
  final AppUser? user;
  final String commentAuth;
  final String notiAuth;

  const AuthSession({
    required this.token,
    required this.expiry,
    this.user,
    this.commentAuth = '',
    this.notiAuth = '',
  });

  bool get isExpired =>
      expiry > 0 &&
      DateTime.now().millisecondsSinceEpoch ~/ 1000 >= expiry - 30;
  bool get isLoggedIn => user != null && !user!.isGuest;
}
