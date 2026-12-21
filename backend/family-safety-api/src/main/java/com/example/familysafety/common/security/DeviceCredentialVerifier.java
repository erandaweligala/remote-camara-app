package com.example.familysafety.common.security;

import java.util.Optional;

/** Resolves a raw device credential to a principal; implemented by the device module. */
public interface DeviceCredentialVerifier {

    String TOKEN_PREFIX = "fsd_";

    Optional<DevicePrincipal> verify(String rawCredential);
}
