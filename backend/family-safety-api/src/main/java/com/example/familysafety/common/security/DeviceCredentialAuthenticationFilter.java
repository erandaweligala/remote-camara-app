package com.example.familysafety.common.security;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.Optional;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Authenticates "Authorization: Bearer fsd_..." device credentials. Parent JWTs are left to the
 * OAuth2 resource-server filter. An invalid, expired or revoked device credential is rejected with 401.
 */
public class DeviceCredentialAuthenticationFilter extends OncePerRequestFilter {

    private static final String BEARER = "Bearer ";

    private final DeviceCredentialVerifier verifier;

    public DeviceCredentialAuthenticationFilter(DeviceCredentialVerifier verifier) {
        this.verifier = verifier;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String token = deviceToken(request);
        if (token != null) {
            Optional<DevicePrincipal> principal = verifier.verify(token);
            if (principal.isEmpty()) {
                response.setStatus(HttpServletResponse.SC_UNAUTHORIZED);
                response.setContentType(MediaType.APPLICATION_PROBLEM_JSON_VALUE);
                response.getWriter().write(
                        "{\"status\":401,\"code\":\"INVALID_DEVICE_CREDENTIAL\",\"detail\":\"Device credential invalid or revoked\"}");
                return;
            }
            SecurityContext ctx = SecurityContextHolder.createEmptyContext();
            ctx.setAuthentication(new DeviceAuthentication(principal.get()));
            SecurityContextHolder.setContext(ctx);
        }
        chain.doFilter(request, response);
    }

    static String deviceToken(HttpServletRequest request) {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (header != null && header.startsWith(BEARER)) {
            String token = header.substring(BEARER.length()).trim();
            if (token.startsWith(DeviceCredentialVerifier.TOKEN_PREFIX)) {
                return token;
            }
        }
        return null;
    }
}
