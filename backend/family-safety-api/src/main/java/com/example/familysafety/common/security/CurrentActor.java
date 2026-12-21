package com.example.familysafety.common.security;

import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import java.util.UUID;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.security.oauth2.server.resource.authentication.JwtAuthenticationToken;

/** Resolves who is calling. Controllers use this rather than reading the security context directly. */
public final class CurrentActor {

    public sealed interface Actor permits Parent, Device { }

    public record Parent(UUID userId) implements Actor { }

    public record Device(DevicePrincipal principal) implements Actor { }

    private CurrentActor() {
    }

    public static Actor get() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        if (auth instanceof DeviceAuthentication da) {
            return new Device(da.getPrincipal());
        }
        if (auth instanceof JwtAuthenticationToken jwt
                && TokenService.PARENT_SCOPE.equals(jwt.getToken().getClaimAsString("scope"))) {
            return new Parent(UUID.fromString(jwt.getToken().getSubject()));
        }
        throw new ApiException(ErrorCode.FORBIDDEN, "Access denied");
    }

    public static UUID parentUserId() {
        if (get() instanceof Parent p) {
            return p.userId();
        }
        throw new ApiException(ErrorCode.FORBIDDEN, "Parent account required");
    }

    public static DevicePrincipal device() {
        if (get() instanceof Device d) {
            return d.principal();
        }
        throw new ApiException(ErrorCode.FORBIDDEN, "Device credential required");
    }
}
