package com.example.familysafety.pairing;

/**
 * Features a parent asks for when pairing. Each is shown to the child before they accept, and each still
 * requires its own OS permission on the device; pairing alone grants no data access.
 */
public enum Capability {
    DEVICE_STATUS,
    APP_USAGE,
    SCREEN_TIME_RULES,
    LOCATION,
    SCREEN_SHARING_ON_REQUEST
}
