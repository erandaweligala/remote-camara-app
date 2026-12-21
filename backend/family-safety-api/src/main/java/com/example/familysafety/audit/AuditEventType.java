package com.example.familysafety.audit;

public final class AuditEventType {

    public static final String USER_REGISTERED = "USER_REGISTERED";
    public static final String FAMILY_CREATED = "FAMILY_CREATED";
    public static final String CHILD_PROFILE_CREATED = "CHILD_PROFILE_CREATED";
    public static final String PAIRING_REQUEST_CREATED = "PAIRING_REQUEST_CREATED";
    public static final String DEVICE_PAIRING_REDEEMED = "DEVICE_PAIRING_REDEEMED";
    public static final String DEVICE_PAIRING_CONFIRMED = "DEVICE_PAIRING_CONFIRMED";
    public static final String DEVICE_UNLINKED = "DEVICE_UNLINKED";

    private AuditEventType() {
    }
}
