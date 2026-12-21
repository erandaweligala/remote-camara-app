package com.example.familysafety.common.security;

import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import java.time.Clock;
import java.time.Instant;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;
import org.springframework.stereotype.Component;

/**
 * Sensitive actions require that the parent authenticated recently (password, or MFA code when MFA is on).
 * Refreshing tokens does not reset this: the {@code auth_time} claim carries the original sign-in time.
 */
@Component
public class StepUpPolicy {

    private final SecurityProperties props;
    private final Clock clock;

    public StepUpPolicy(SecurityProperties props, Clock clock) {
        this.props = props;
        this.clock = clock;
    }

    public void requireRecentAuthentication() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth instanceof JwtAuthenticationToken jwt) {
            Object claim = jwt.getToken().getClaims().get(TokenService.AUTH_TIME_CLAIM);
            Instant authTime = claim instanceof Instant i ? i
                    : claim instanceof Number n ? Instant.ofEpochSecond(n.longValue()) : null;
            if (authTime != null && !authTime.plus(props.stepUpMaxAge()).isBefore(clock.instant())) {
                return;
            }
        }
        throw new ApiException(ErrorCode.STEP_UP_REQUIRED, "Please confirm it's you to continue");
    }
}
