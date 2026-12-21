package com.example.familysafety.common.security;

import java.util.UUID;

/** Authenticated child device, resolved from a device credential. */
public record DevicePrincipal(UUID deviceId, UUID familyId, boolean confirmed) {
}
