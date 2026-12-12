class AppUser {
  final String userId;
  final String accountId;
  final String loginName;
  final String fullName;
  final String email;
  final String profileUrl;
  final String avatarUrl;
  final String about;
  final String emojiStatus;
  final int creationTs;
  final bool isVerified;
  final bool isPro;
  final bool isProPlus;
  final bool emailVerified;
  final bool ageVerified;
  final bool hasPassword;
  final String googleUserId;
  final String facebookUserId;
  final String appleUserId;

  /// Account content preferences from the 9GAG profile. `safeMode` covers
  /// NSFW media in feeds; `offensiveMode` hides comments 9GAG marks as
  /// offensive.
  final bool safeMode;
  final bool offensiveMode;

  const AppUser({
    this.userId = '',
    this.accountId = '',
    this.loginName = '',
    this.fullName = '',
    this.email = '',
    this.profileUrl = '',
    this.avatarUrl = '',
    this.about = '',
    this.emojiStatus = '',
    this.creationTs = 0,
    this.isVerified = false,
    this.isPro = false,
    this.isProPlus = false,
    this.emailVerified = false,
    this.ageVerified = false,
    this.hasPassword = true,
    this.googleUserId = '',
    this.facebookUserId = '',
    this.appleUserId = '',
    this.safeMode = false,
    this.offensiveMode = false,
  });

  bool get isGuest => loginName.isEmpty || loginName == 'guest';
  bool get hasAvatar => avatarUrl.isNotEmpty;
  String get handle => loginName.isEmpty ? 'anonymous' : loginName;
  String get displayName => fullName.isNotEmpty ? fullName : handle;

  AppUser copyWith({
    String? userId,
    String? accountId,
    String? loginName,
    String? fullName,
    String? email,
    String? profileUrl,
    String? avatarUrl,
    String? about,
    String? emojiStatus,
    int? creationTs,
    bool? isVerified,
    bool? isPro,
    bool? isProPlus,
    bool? emailVerified,
    bool? ageVerified,
    bool? hasPassword,
    String? googleUserId,
    String? facebookUserId,
    String? appleUserId,
    bool? safeMode,
    bool? offensiveMode,
  }) {
    return AppUser(
      userId: userId ?? this.userId,
      accountId: accountId ?? this.accountId,
      loginName: loginName ?? this.loginName,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      profileUrl: profileUrl ?? this.profileUrl,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      about: about ?? this.about,
      emojiStatus: emojiStatus ?? this.emojiStatus,
      creationTs: creationTs ?? this.creationTs,
      isVerified: isVerified ?? this.isVerified,
      isPro: isPro ?? this.isPro,
      isProPlus: isProPlus ?? this.isProPlus,
      emailVerified: emailVerified ?? this.emailVerified,
      ageVerified: ageVerified ?? this.ageVerified,
      hasPassword: hasPassword ?? this.hasPassword,
      googleUserId: googleUserId ?? this.googleUserId,
      facebookUserId: facebookUserId ?? this.facebookUserId,
      appleUserId: appleUserId ?? this.appleUserId,
      safeMode: safeMode ?? this.safeMode,
      offensiveMode: offensiveMode ?? this.offensiveMode,
    );
  }

  /// Days since the account was created, or 0 when the API did not provide it.
  int get accountAgeDays {
    if (creationTs <= 0) return 0;
    final days = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(creationTs * 1000))
        .inDays;
    return days < 0 ? 0 : days;
  }

  bool get hasProfile => userId.isNotEmpty || accountId.isNotEmpty;

  static bool _flag(dynamic value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final text = value?.toString().trim().toLowerCase();
    return text == '1' || text == 'true' || text == 'yes';
  }

  factory AppUser.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const AppUser();
    String pick(List<String> keys) {
      for (final k in keys) {
        final v = json[k];
        if (v is String && v.isNotEmpty) return v;
      }
      return '';
    }

    final verified = (json['isVerified'] is Map)
        ? (json['isVerified'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};

    return AppUser(
      userId: pick(['userId']),
      accountId: pick(['accountId']),
      loginName: pick(['loginName', 'displayName', 'userName']),
      fullName: pick(['fullName']),
      email: pick(['email']),
      profileUrl: pick(['profileUrl']),
      avatarUrl: pick([
        'avatarUrlLarge',
        'avatarUrlMedium',
        'avatarUrlSmall',
        'avatarUrlTiny',
        'avatarUrl',
      ]),
      about: pick(['about']),
      emojiStatus: pick(['emojiStatus']),
      creationTs: (json['creationTs'] as num?)?.toInt() ?? 0,
      isVerified: _flag(json['isVerifiedAccount']),
      isPro: _flag(json['isActivePro']),
      isProPlus: _flag(json['isActiveProPlus']),
      emailVerified: _flag(verified['email']),
      ageVerified: _flag(verified['age']),
      hasPassword: json.containsKey('hasPassword')
          ? _flag(json['hasPassword'])
          : true,
      googleUserId: pick(['gplusUserId']),
      facebookUserId: pick(['fbUserId']),
      appleUserId: pick(['appleUserId']),
      safeMode: _flag(json['safeMode']),
      offensiveMode: _flag(json['offensiveMode']),
    );
  }

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'accountId': accountId,
    'loginName': loginName,
    'fullName': fullName,
    'email': email,
    'profileUrl': profileUrl,
    'avatarUrlLarge': avatarUrl,
    'about': about,
    'emojiStatus': emojiStatus,
    'creationTs': creationTs,
    'isVerifiedAccount': isVerified ? 1 : 0,
    'isActivePro': isPro ? 1 : 0,
    'isActiveProPlus': isProPlus ? 1 : 0,
    'isVerified': {'email': emailVerified ? 1 : 0, 'age': ageVerified ? 1 : 0},
    'hasPassword': hasPassword ? 1 : 0,
    'gplusUserId': googleUserId,
    'fbUserId': facebookUserId,
    'appleUserId': appleUserId,
    'safeMode': safeMode ? 1 : 0,
    'offensiveMode': offensiveMode ? 1 : 0,
  };
}
