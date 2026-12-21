package com.example.familysafety.common.security;

import java.util.List;
import org.springframework.security.authentication.AbstractAuthenticationToken;
import org.springframework.security.core.authority.SimpleGrantedAuthority;

public class DeviceAuthentication extends AbstractAuthenticationToken {

    private final DevicePrincipal principal;

    public DeviceAuthentication(DevicePrincipal principal) {
        super(List.of(new SimpleGrantedAuthority("ROLE_DEVICE")));
        this.principal = principal;
        setAuthenticated(true);
    }

    @Override
    public Object getCredentials() {
        return "";
    }

    @Override
    public DevicePrincipal getPrincipal() {
        return principal;
    }
}
