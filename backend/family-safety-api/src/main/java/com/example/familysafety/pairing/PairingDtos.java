package com.example.familysafety.pairing;

import com.example.familysafety.device.Capability;
import com.example.familysafety.device.Device;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;
import java.util.List;
import java.util.UUID;

public final class PairingDtos {

    private PairingDtos() {
    }

    public record CreatePairingRequest(
            @NotNull UUID childProfileId,
            @Size(max = 10) List<@NotNull Capability> capabilities) { }

    /** The pairing code is returned once and is never retrievable again. */
    public record PairingRequestCreated(
            UUID pairingRequestId,
            String pairingCode,
            String qrPayload,
            Instant expiresAt,
            List<Capability> requestedCapabilities) { }

    public record PairingCodeRequest(@NotBlank @Size(max = 32) String pairingCode) { }

    public record PairingPreview(
            String familyName,
            String childDisplayName,
            List<Capability> requestedCapabilities,
            Instant expiresAt) { }

    public record RedeemPairingRequest(
            @NotBlank @Size(max = 32) String pairingCode,
            @NotNull Device.Platform platform,
            @NotBlank @Size(max = 100) String deviceName,
            @Size(max = 100) String deviceModel,
            @Size(max = 32) String appVersion) { }

    /** The device credential is returned once; the child app must keep it in secure storage. */
    public record PairingRedeemed(
            UUID deviceId,
            UUID familyId,
            Device.Status status,
            String deviceCredential,
            Instant credentialExpiresAt) { }
}
