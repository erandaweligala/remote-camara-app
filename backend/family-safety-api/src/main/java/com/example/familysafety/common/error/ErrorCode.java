package com.example.familysafety.common.error;

import org.springframework.http.HttpStatus;

public enum ErrorCode {
    VALIDATION_FAILED(HttpStatus.BAD_REQUEST),
    INVALID_CREDENTIALS(HttpStatus.UNAUTHORIZED),
    INVALID_REFRESH_TOKEN(HttpStatus.UNAUTHORIZED),
    EMAIL_ALREADY_REGISTERED(HttpStatus.CONFLICT),
    FORBIDDEN(HttpStatus.FORBIDDEN),
    NOT_FOUND(HttpStatus.NOT_FOUND),
    PAIRING_TOKEN_INVALID(HttpStatus.BAD_REQUEST),
    INVALID_STATE(HttpStatus.CONFLICT),
    RATE_LIMITED(HttpStatus.TOO_MANY_REQUESTS),
    EMAIL_NOT_VERIFIED(HttpStatus.FORBIDDEN),
    VERIFICATION_CODE_INVALID(HttpStatus.BAD_REQUEST),
    STEP_UP_REQUIRED(HttpStatus.FORBIDDEN),
    MFA_CHALLENGE_INVALID(HttpStatus.UNAUTHORIZED),
    MFA_CODE_INVALID(HttpStatus.UNAUTHORIZED),
    MFA_ALREADY_ENABLED(HttpStatus.CONFLICT),
    MFA_NOT_ENABLED(HttpStatus.CONFLICT),
    MFA_SETUP_NOT_STARTED(HttpStatus.CONFLICT),
    CAPABILITY_NOT_SHARED(HttpStatus.CONFLICT);

    private final HttpStatus status;

    ErrorCode(HttpStatus status) {
        this.status = status;
    }

    public HttpStatus status() {
        return status;
    }
}
