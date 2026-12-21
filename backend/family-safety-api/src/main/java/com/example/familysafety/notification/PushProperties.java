package com.example.familysafety.notification;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * @param fcmProjectId       Firebase project id
 * @param fcmCredentialsFile path to a Firebase service-account JSON (a mounted secret, never in the repository)
 * @param fcmEndpoint        FCM base URL; overridden only in tests
 */
@ConfigurationProperties(prefix = "familysafety.push")
public record PushProperties(String fcmProjectId, String fcmCredentialsFile, String fcmEndpoint) {

    public boolean configured() {
        return fcmProjectId != null && !fcmProjectId.isBlank()
                && fcmCredentialsFile != null && !fcmCredentialsFile.isBlank();
    }
}
