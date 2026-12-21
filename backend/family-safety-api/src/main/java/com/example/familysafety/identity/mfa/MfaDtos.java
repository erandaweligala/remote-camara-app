package com.example.familysafety.identity.mfa;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;
import java.util.List;

public final class MfaDtos {

    private MfaDtos() {
    }

    /** Shown once so the parent can add the account to an authenticator app. */
    public record TotpSetupResponse(String secret, String otpauthUri) { }

    public record CodeRequest(@NotBlank @Size(max = 32) String code) { }

    /** Recovery codes are shown exactly once; only hashes are stored. */
    public record RecoveryCodesResponse(List<String> recoveryCodes) { }

    public record MfaVerifyRequest(@NotBlank @Size(max = 200) String challengeToken,
                                   @NotBlank @Size(max = 32) String code) { }
}
