const maxUsernameLength = 50;
const profileLanguages = {'en', 'fr'};

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.username,
    required this.email,
    required this.preferredLanguage,
    this.createdAt,
    this.updatedAt,
  });

  final String uid;
  final String username;
  final String email;
  final String preferredLanguage;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}
