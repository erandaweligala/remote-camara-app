package com.example.familysafety.device;

import com.example.familysafety.audit.AuditEvent.ActorType;
import com.example.familysafety.audit.AuditEventType;
import com.example.familysafety.audit.AuditService;
import com.example.familysafety.common.crypto.SecureTokens;
import com.example.familysafety.common.error.ApiException;
import com.example.familysafety.common.error.ErrorCode;
import com.example.familysafety.common.security.CurrentActor;
import com.example.familysafety.common.security.DeviceCredentialVerifier;
import com.example.familysafety.common.security.DevicePrincipal;
import com.example.familysafety.common.security.SecurityProperties;
import com.example.familysafety.device.DeviceDtos.DeviceResponse;
import com.example.familysafety.family.FamilyAccess;
import com.example.familysafety.realtime.FamilyEvent;
import com.example.familysafety.realtime.FamilyEvents;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class DeviceService implements DeviceCredentialVerifier {

    private final DeviceRepository devices;
    private final DeviceCredentialRepository credentials;
    private final FamilyAccess access;
    private final AuditService audit;
    private final SecurityProperties securityProps;
    private final DeviceStatusAssembler assembler;
    private final FamilyEvents events;
    private final Clock clock;

    public DeviceService(DeviceRepository devices, DeviceCredentialRepository credentials, FamilyAccess access,
                         AuditService audit, SecurityProperties securityProps, DeviceStatusAssembler assembler,
                         FamilyEvents events, Clock clock) {
        this.devices = devices;
        this.credentials = credentials;
        this.access = access;
        this.audit = audit;
        this.securityProps = securityProps;
        this.assembler = assembler;
        this.events = events;
        this.clock = clock;
    }

    public record IssuedDevice(Device device, String rawCredential, Instant credentialExpiresAt) { }

    /** Called by pairing after a code was consumed. The device stays pending until a parent confirms. */
    @Transactional(propagation = org.springframework.transaction.annotation.Propagation.MANDATORY)
    public IssuedDevice registerPendingDevice(UUID familyId, UUID childProfileId, UUID pairingRequestId,
                                              Device.Platform platform, String name, String model,
                                              String appVersion, List<Capability> consentedCapabilities) {
        Instant now = clock.instant();
        Device device = devices.save(new Device(familyId, childProfileId, pairingRequestId, platform, name, model,
                appVersion, consentedCapabilities, now));
        String raw = SecureTokens.randomToken(TOKEN_PREFIX, 32);
        Instant exp = now.plus(securityProps.deviceCredentialTtl());
        credentials.save(new DeviceCredential(device.getId(), SecureTokens.sha256Hex(raw), exp, now));
        statusChanged(device, "PAIRED");
        return new IssuedDevice(device, raw, exp);
    }

    @Override
    @Transactional(readOnly = true)
    public Optional<DevicePrincipal> verify(String rawCredential) {
        Instant now = clock.instant();
        return credentials.findByCredentialHash(SecureTokens.sha256Hex(rawCredential))
                .filter(c -> c.isUsable(now))
                .flatMap(c -> devices.findById(c.getDeviceId()))
                .filter(d -> d.getStatus() != Device.Status.REVOKED)
                .map(d -> new DevicePrincipal(d.getId(), d.getFamilyId(), d.getStatus() == Device.Status.ACTIVE));
    }

    @Transactional(readOnly = true)
    public List<DeviceResponse> listForFamily(UUID userId, UUID familyId) {
        access.requireGuardian(familyId, userId);
        return devices.findByFamilyIdAndStatusNotOrderByCreatedAt(familyId, Device.Status.REVOKED).stream()
                .map(assembler::response).toList();
    }

    /** Guardians of the device's family may read it; a device may read only itself. */
    @Transactional(readOnly = true)
    public DeviceResponse get(CurrentActor.Actor actor, UUID deviceId) {
        return assembler.response(loadVisible(actor, deviceId));
    }

    @Transactional
    public DeviceResponse confirm(UUID userId, UUID deviceId) {
        Device device = devices.findById(deviceId).orElseThrow(() -> ApiException.notFound("Device"));
        access.requireGuardian(device.getFamilyId(), userId);
        if (device.getStatus() != Device.Status.PENDING_CONFIRMATION) {
            throw new ApiException(ErrorCode.INVALID_STATE, "Device is not awaiting confirmation");
        }
        device.confirm(clock.instant());
        audit.record(ActorType.USER, userId, device.getFamilyId(), device.getId(),
                AuditEventType.DEVICE_PAIRING_CONFIRMED, Map.of());
        statusChanged(device, "CONFIRMED");
        return assembler.response(device);
    }

    /**
     * Unlinks a device and revokes all its credentials. Allowed for a guardian of the family or the device
     * itself (child-side unlink). Idempotent.
     */
    @Transactional
    public void unlink(CurrentActor.Actor actor, UUID deviceId) {
        Device device = loadVisible(actor, deviceId);
        Instant now = clock.instant();
        credentials.revokeAllForDevice(device.getId(), now);
        if (device.revoke(now)) {
            boolean byParent = actor instanceof CurrentActor.Parent;
            audit.record(byParent ? ActorType.USER : ActorType.DEVICE,
                    byParent ? ((CurrentActor.Parent) actor).userId() : device.getId(),
                    device.getFamilyId(), device.getId(), AuditEventType.DEVICE_UNLINKED,
                    Map.of("initiatedBy", byParent ? "PARENT" : "DEVICE"));
            events.publish(FamilyEvent.Type.DEVICE_STATUS_CHANGED, device.getFamilyId(), device.getId(),
                    Map.of("reason", "UNLINKED", "initiatedBy", byParent ? "PARENT" : "DEVICE"));
        }
    }

    /** Guardians of the device's family, or the device itself. */
    @Transactional(readOnly = true)
    public DeviceDtos.DeviceStatusResponse status(CurrentActor.Actor actor, UUID deviceId) {
        return assembler.status(loadVisible(actor, deviceId));
    }

    private void statusChanged(Device device, String reason) {
        events.publish(FamilyEvent.Type.DEVICE_STATUS_CHANGED, device.getFamilyId(), device.getId(),
                Map.of("reason", reason));
    }

    private Device loadVisible(CurrentActor.Actor actor, UUID deviceId) {
        Device device = devices.findById(deviceId).orElseThrow(() -> ApiException.notFound("Device"));
        switch (actor) {
            case CurrentActor.Parent p -> access.requireGuardian(device.getFamilyId(), p.userId());
            case CurrentActor.Device d -> {
                if (!d.principal().deviceId().equals(deviceId)) {
                    throw ApiException.notFound("Device");
                }
            }
        }
        return device;
    }
}
