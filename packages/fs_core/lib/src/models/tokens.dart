class TokenPair {
  const TokenPair({
    required this.accessToken,
    required this.accessTokenExpiresAt,
    required this.refreshToken,
    required this.refreshTokenExpiresAt,
  });

  factory TokenPair.fromJson(Map<String, dynamic> json) => TokenPair(
    accessToken: json['accessToken'] as String,
    accessTokenExpiresAt: DateTime.parse(json['accessTokenExpiresAt'] as String),
    refreshToken: json['refreshToken'] as String,
    refreshTokenExpiresAt: DateTime.parse(json['refreshTokenExpiresAt'] as String),
  );

  final String accessToken;
  final DateTime accessTokenExpiresAt;
  final String refreshToken;
  final DateTime refreshTokenExpiresAt;
}

class Me {
  const Me({
    required this.id,
    required this.email,
    required this.displayName,
    required this.emailVerified,
    required this.mfaEnabled,
  });

  factory Me.fromJson(Map<String, dynamic> json) => Me(
    id: json['id'] as String,
    email: json['email'] as String,
    displayName: json['displayName'] as String,
    emailVerified: json['emailVerified'] as bool? ?? false,
    mfaEnabled: json['mfaEnabled'] as bool? ?? false,
  );

  final String id;
  final String email;
  final String displayName;
  final bool emailVerified;
  final bool mfaEnabled;
}

/// Result of a password login: either tokens, or a second-factor challenge.
sealed class LoginResult {
  const LoginResult();

  factory LoginResult.fromJson(Map<String, dynamic> json) => switch (json['status']) {
    'MFA_REQUIRED' => LoginMfaRequired(
      challengeToken: json['mfaChallengeToken'] as String,
      expiresAt: DateTime.parse(json['mfaChallengeExpiresAt'] as String),
    ),
    _ => LoginAuthenticated(TokenPair.fromJson(json)),
  };
}

class LoginAuthenticated extends LoginResult {
  const LoginAuthenticated(this.tokens);
  final TokenPair tokens;
}

class LoginMfaRequired extends LoginResult {
  const LoginMfaRequired({required this.challengeToken, required this.expiresAt});
  final String challengeToken;
  final DateTime expiresAt;
}

/// Access token returned by step-up (the refresh token is unchanged).
class AccessToken {
  const AccessToken({required this.token, required this.expiresAt});

  factory AccessToken.fromJson(Map<String, dynamic> json) => AccessToken(
    token: json['accessToken'] as String,
    expiresAt: DateTime.parse(json['accessTokenExpiresAt'] as String),
  );

  final String token;
  final DateTime expiresAt;
}

/// Shown once when setting up an authenticator app.
class TotpSetup {
  const TotpSetup({required this.secret, required this.otpauthUri});

  factory TotpSetup.fromJson(Map<String, dynamic> json) =>
      TotpSetup(secret: json['secret'] as String, otpauthUri: json['otpauthUri'] as String);

  final String secret;
  final String otpauthUri;

  /// Secret split into groups of four for manual entry.
  String get groupedSecret => RegExp('.{1,4}').allMatches(secret).map((m) => m.group(0)).join(' ');
}

/// Backend error codes the apps react to.
abstract final class ApiErrorCodes {
  static const stepUpRequired = 'STEP_UP_REQUIRED';
  static const emailNotVerified = 'EMAIL_NOT_VERIFIED';
  static const mfaChallengeInvalid = 'MFA_CHALLENGE_INVALID';
  static const mfaCodeInvalid = 'MFA_CODE_INVALID';
  static const rateLimited = 'RATE_LIMITED';
}
