package com.example.familysafety.audit;

public final class AuditEventType {

    public static final String USER_REGISTERED = "USER_REGISTERED";
    public static final String FAMILY_CREATED = "FAMILY_CREATED";
    public static final String CHILD_PROFILE_CREATED = "CHILD_PROFILE_CREATED";
    public static final String PAIRING_REQUEST_CREATED = "PAIRING_REQUEST_CREATED";
    public static final String DEVICE_PAIRING_REDEEMED = "DEVICE_PAIRING_REDEEMED";
    public static final String DEVICE_PAIRING_CONFIRMED = "DEVICE_PAIRING_CONFIRMED";
    public static final String DEVICE_UNLINKED = "DEVICE_UNLINKED";
    public static final String EMAIL_VERIFIED = "EMAIL_VERIFIED";
    public static final String MFA_ENABLED = "MFA_ENABLED";
    public static final String MFA_DISABLED = "MFA_DISABLED";
    public static final String MFA_RECOVERY_CODES_REGENERATED = "MFA_RECOVERY_CODES_REGENERATED";
    public static final String MFA_RECOVERY_CODE_USED = "MFA_RECOVERY_CODE_USED";
    public static final String STEP_UP_COMPLETED = "STEP_UP_COMPLETED";
    public static final String DEVICE_SHARING_PAUSED = "DEVICE_SHARING_PAUSED";
    public static final String DEVICE_SHARING_RESUMED = "DEVICE_SHARING_RESUMED";
    public static final String DEVICE_BACKGROUND_REPORTING_ON = "DEVICE_BACKGROUND_REPORTING_ON";
    public static final String DEVICE_BACKGROUND_REPORTING_OFF = "DEVICE_BACKGROUND_REPORTING_OFF";
    public static final String DEVICE_USAGE_ACCESS_GRANTED = "DEVICE_USAGE_ACCESS_GRANTED";
    public static final String DEVICE_USAGE_ACCESS_REVOKED = "DEVICE_USAGE_ACCESS_REVOKED";
    public static final String RULES_UPDATED = "RULES_UPDATED";

    private AuditEventType() {
    }
}
