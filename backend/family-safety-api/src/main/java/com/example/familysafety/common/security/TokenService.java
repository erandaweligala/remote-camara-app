package com.example.familysafety.common.security;

import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.springframework.security.oauth2.jose.jws.MacAlgorithm;
import org.springframework.security.oauth2.jwt.JwsHeader;
import org.springframework.security.oauth2.jwt.JwtClaimsSet;
import org.springframework.security.oauth2.jwt.JwtEncoder;
import org.springframework.security.oauth2.jwt.JwtEncoderParameters;
import org.springframework.stereotype.Service;

/** Issues short-lived parent access tokens (JWT, HS256). */
@Service
public class TokenService {

    public static final String PARENT_SCOPE = "parent";
    /** When the user last authenticated (OIDC-style), used for step-up checks. */
    public static final String AUTH_TIME_CLAIM = "auth_time";
    /** Authentication methods used: pwd, mfa (TOTP), rcv (recovery code). */
    public static final String AMR_CLAIM = "amr";

    private final JwtEncoder encoder;
    private final SecurityProperties props;
    private final Clock clock;

    public TokenService(JwtEncoder encoder, SecurityProperties props, Clock clock) {
        this.encoder = encoder;
        this.props = props;
        this.clock = clock;
    }

    public IssuedAccessToken issueParentAccessToken(UUID userId, Instant authTime, List<String> amr) {
        Instant now = clock.instant();
        Instant exp = now.plus(props.accessTokenTtl());
        JwtClaimsSet claims = JwtClaimsSet.builder()
                .issuer(props.jwtIssuer())
                .subject(userId.toString())
                .id(UUID.randomUUID().toString())
                .issuedAt(now)
                .expiresAt(exp)
                .claim("scope", PARENT_SCOPE)
                .claim(AUTH_TIME_CLAIM, authTime.getEpochSecond())
                .claim(AMR_CLAIM, amr)
                .build();
        JwsHeader header = JwsHeader.with(MacAlgorithm.HS256).build();
        String token = encoder.encode(JwtEncoderParameters.from(header, claims)).getTokenValue();
        return new IssuedAccessToken(token, exp);
    }

    public record IssuedAccessToken(String token, Instant expiresAt) { }
}
