/// Lightweight, serialization-free snapshot of the authenticated user used by
/// settings screens. Keeps widgets decoupled from the Firebase `User` type so
/// they can be driven by fake data in widget tests.
class AppUser {
  const AppUser({required this.uid, this.displayName, this.email});

  final String uid;
  final String? displayName;
  final String? email;
}
